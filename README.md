# z-vim

Personal Vim configuration for terminal Vim, with native Vim packages,
Python linting, Python and JSON formatting, file search, Git integration, and
small editing defaults. Python lines beyond visual column 120 are highlighted.

## Quick Install

```bash
./install.sh
```

The default installer is intended to be one-command for the normal setup. It:

- installs missing required `git`/`vim` dependencies when a supported package
  manager is available;
- stages config, a copy of existing plugins, and Python tools in an isolated HOME;
- installs five packages using shallow Git clones and verifies a headless Vim startup before
  activating the new config;
- preserves other native package namespaces;
- moves original `~/.vim` and `~/.vimrc` (including dangling symlinks) into
  a unique `~/.z-vim-install.*/backup` directory;
- leaves `~/.gvimrc` untouched;
- restores those originals if activation fails;
- links `~/.vim/tools` to the new Python virtualenv in that stable install directory
  and installs/upgrades `ruff` there.

The staged copy dereferences existing plugin/config-directory links so updates
cannot alter their external targets. Originals keep their exact link text in the
backup. Managed Git worktree/submodule plugins (`.git` files), shared Git metadata, and
`core.worktree` overrides are rejected rather than updating external files. A staged copy requires free disk space. Normal installs skip copying the
old Python venv because it will be replaced. Retain backups needed for recovery;
prune only obsolete install directories after verifying that no active tools or
other links reference them. Concurrent installs are rejected.

Useful modes:

```bash
./install.sh --check     # print dependency status
./install.sh --no-deps   # only copy Vim config and update Vim plugins
./install.sh --help
```

## Required Dependencies

The default installer can install these automatically on macOS with Homebrew,
Debian/Ubuntu with `apt-get`, Fedora with `dnf`, and Arch with `pacman`:

- `git`
- Vim 8.2+ with job, channel, timers and persistent undo

If automatic installation is not available, install them manually first.

macOS:

```bash
brew install git vim
```

Debian/Ubuntu:

```bash
sudo apt-get update
sudo apt-get install -y git vim
```

Fedora:

```bash
sudo dnf install -y git vim
```

Arch:

```bash
sudo pacman -Sy --needed git vim
```

## Python Tools

ALE is configured to use:

```text
~/.vim/tools/bin/ruff
```

`./install.sh` creates and updates that environment automatically when it can
find a Python that can create virtual environments. It searches in this order:

- `python3` then `python` from `PATH`;
- `uv python find 3`, if `uv` is installed.

If neither source works, install Python in user space and rerun the installer.
For example:

```bash
uv python install 3
./install.sh
```

To create the tools environment manually:

```bash
python3 -m venv ~/.vim/tools
~/.vim/tools/bin/python -m pip install --upgrade pip
~/.vim/tools/bin/python -m pip install --upgrade ruff
```

## Editing tools

Five packages in `~/.vim/pack/z-vim/start/` load automatically at startup:

| Plugin | Purpose |
| --- | --- |
| ALE | Ruff linting/formatting and JSON formatting |
| NERDCommenter | Comment and uncomment code |
| CtrlP | File search and recent files |
| Fugitive | Git commands |
| Lightline | Statusline with Git and lint indicators |

### JSON formatting

Open a `.json` file and save (`:w`) to format it, or run `:ALEFix` manually.
ALE uses Prettier for JSON (two-space indentation, no tabs, standard line
wrapping). The editor's default indentation remains four spaces for other
filetypes. Prettier's project configuration is respected except for the
explicit two-space indentation and spaces rather than tabs. Install Prettier in your project or on PATH:

```bash
npm install -g prettier
```

Node.js and Prettier are only needed for JSON formatting; the installer does
not install or update them globally. If no Prettier executable is available,
JSON formatting is unavailable. Formatting is asynchronous; wait for it to
finish before quitting Vim (a direct `:wq` can skip ALE formatting).

## Maintenance

For routine updates, run:

```bash
./install.sh
```

The installer refreshes only the five managed packages. Other native
package namespaces are preserved. Use `:scriptnames` to inspect loaded scripts
and `:help packages` for Vim's native package mechanism.

Swap and persistent undo live in `~/.vim/swap/` and `~/.vim/undo/`;
temporary write backups are enabled, permanent backup files are disabled.

### Recovery and verification

Every install prints its unique `~/.z-vim-install.*` directory. Keep successful
install directories: the active Python tools may link into one of them. Failures
retain staged files, `plugins.log` and `startup.log` when available.
The original HOME config is untouched until all staging checks succeed. System
package-manager changes are not rolled back. Interruptions during activation are
rolled back where possible; SIGKILL, power loss, or filesystem errors may require
manual recovery. If the lock remains after such an interruption, first confirm no
installer is running before removing the empty `~/.z-vim-install.lock` directory.

To restore, close Vim, move the newly installed `.vim` and `.vimrc` aside, and move each original from the chosen install's `backup`
directory back to its exact HOME path. Missing backup entries mean the path did
not exist before that installation. Restore symlinks themselves, not their targets;
relative links resolve correctly again at their original locations. Do not remove
an install directory while `~/.vim/tools` still points into it. Backups may contain
private config and history; install directories are created with private permissions.

Run deterministic, offline installer regression tests with:

```bash
bash tests/install-test.sh
```

These use temporary HOME directories and stub Git/Vim to exercise transaction
boundaries. They do not prove network availability or compatibility of upstream
plugins; an actual install also verifies native package startup.

GitHub Actions runs these isolated tests on Linux and macOS, using `/bin/bash`
(including the macOS system Bash 3.2). Git, Vim, and pip downloads are stubbed;
system package managers and the runner's real HOME are not modified.

CI also runs an end-to-end smoke test. To run it manually (real Vim plugins,
Prettier on PATH, network required, isolated HOME):

```bash
bash tests/runtime-test.sh
```
