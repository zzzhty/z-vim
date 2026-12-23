#!/usr/bin/env bash

set -euo pipefail

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="$HOME/.vim"
TOOLS_VENV="$TARGET_DIR/tools"
INSTALL_DEPS=1
CHECK_ONLY=0
USER_HOME="$HOME"
WORK_DIR=""
ACTIVATING=0
COMPLETED=0
LOCKED=0
TOOLS_PYTHON=""
BACKED_UP=()
ACTIVATED=()

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --no-deps    Do not install or update git/vim/ruff.
  --check      Print dependency status and exit.
  -h, --help   Show this help.

By default the installer installs required git/vim dependencies when a
supported package manager is available. Config, plugins and Python tools are
prepared in isolation before activation. Existing files and symlinks are
backed up in ~/.z-vim-install.*/backup. Other native package namespaces are kept.
Python tools use a stable private directory linked from ~/.vim/tools.
EOF
}

log() {
    printf '==> %s\n' "$*"
}

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

have() {
    command -v "$1" >/dev/null 2>&1
}

python_can_create_venv() {
    local python_bin="$1"
    local tmp_dir

    [ -x "$python_bin" ] || return 1
    tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/z-vim-venv.XXXXXX")" || return 1
    if "$python_bin" -m venv "$tmp_dir/venv" >/dev/null 2>&1; then
        rm -rf "$tmp_dir"
        return 0
    fi
    rm -rf "$tmp_dir"
    return 1
}

python_display_name() {
    local python_bin="$1"

    "$python_bin" - <<'PY' 2>/dev/null || printf '%s\n' "$python_bin"
import sys

print(f"{sys.executable} ({sys.version.split()[0]})")
PY
}

find_path_python() {
    local python_bin
    local python_cmd

    for python_cmd in python3 python; do
        if have "$python_cmd"; then
            python_bin="$(command -v "$python_cmd")"
            if python_can_create_venv "$python_bin"; then
                printf '%s\n' "$python_bin"
                return 0
            fi
        fi
    done
    return 1
}

find_uv_python() {
    local python_bin

    have uv || return 1
    python_bin="$(uv python find 3 2>/dev/null || true)"
    [ -n "$python_bin" ] || return 1
    [ -x "$python_bin" ] || return 1
    if python_can_create_venv "$python_bin"; then
        printf '%s\n' "$python_bin"
        return 0
    fi
    return 1
}

find_python() {
    find_path_python || find_uv_python
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --no-deps)
            INSTALL_DEPS=0
            ;;
        --check)
            CHECK_ONLY=1
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            fail "unknown option: $1"
            ;;
    esac
    shift
done

print_check() {
    local label="$1"
    local path="$2"

    if [ -x "$path" ] || have "$path"; then
        printf 'ok      %s\n' "$label"
    else
        printf 'missing %s\n' "$label"
        return 1
    fi
}

vim_supported() {
    vim -Nu NONE -n -i NONE -es -c 'if v:version < 802 || !has("job") || !has("channel") || !has("timers") || !has("persistent_undo") | cquit | endif' -c 'qall!'
}

check_dependencies() {
    local failed=0
    local python_bin

    print_check "git" git || failed=1
    if have vim && vim_supported; then
        printf 'ok      Vim 8.2+ with job, channel, timers and persistent undo\n'
    else
        printf 'missing compatible Vim (8.2+ with job, channel, timers and persistent undo)\n'
        failed=1
    fi
    if have prettier; then
        printf 'ok      Prettier on PATH\n'
    else
        printf 'optional Prettier not on PATH (project-local Prettier also supported)\n'
    fi
    if python_bin="$(find_python)"; then
        printf 'ok      Python with venv (%s)\n' "$(python_display_name "$python_bin")"
    else
        printf 'missing Python with working venv support (PATH python3/python or uv)\n'
        failed=1
    fi
    print_check "ruff ($TOOLS_VENV/bin/ruff)" "$TOOLS_VENV/bin/ruff" || failed=1

    return "$failed"
}

install_system_dependencies() {
    local missing=0

    for cmd in git vim; do
        if ! have "$cmd"; then
            missing=1
        fi
    done

    if [ "$missing" -eq 0 ]; then
        vim_supported || fail "Vim 8.2+ with job, channel, timers and persistent undo is required"
        return
    fi

    if [ "$INSTALL_DEPS" -eq 0 ]; then
        fail "git and vim are required; rerun without --no-deps or install them manually"
    fi

    case "$(uname -s)" in
        Darwin)
            have brew || fail "Homebrew is required to install missing macOS dependencies automatically"
            log "Installing missing system dependencies with Homebrew"
            brew install git vim
            ;;
        Linux)
            if have apt-get; then
                log "Installing missing system dependencies with apt-get"
                sudo apt-get update
                sudo apt-get install -y git vim
            elif have dnf; then
                log "Installing missing system dependencies with dnf"
                sudo dnf install -y git vim
            elif have pacman; then
                log "Installing missing system dependencies with pacman"
                sudo pacman -Sy --needed git vim
            else
                fail "unsupported Linux package manager; install git and vim manually"
            fi
            ;;
        *)
            fail "unsupported OS for automatic dependency installation: $(uname -s)"
            ;;
    esac

    for cmd in git vim; do
        have "$cmd" || fail "$cmd is still missing after dependency installation"
    done
    vim_supported || fail "Vim 8.2+ with job, channel, timers and persistent undo is required"
}

# All writes before activation are isolated from the user's original config.
# Keep this directory after success: virtualenv scripts embed its absolute path.
prepare_stage() {
    # Resolve uv-managed Python while HOME still points to the user's caches.
    if [ "$INSTALL_DEPS" -eq 1 ]; then
        TOOLS_PYTHON="$(find_python)" || fail "Python with working venv support was not found in PATH or uv; install Python first (for example: uv python install 3)"
    fi
    if ! mkdir "$USER_HOME/.z-vim-install.lock" 2>/dev/null; then
        fail "another install may be running; check $USER_HOME/.z-vim-install.lock before retrying"
    fi
    LOCKED=1
    WORK_DIR="$(mktemp -d "$USER_HOME/.z-vim-install.XXXXXX")"
    mkdir -p "$WORK_DIR/home/.vim" "$WORK_DIR/backup"
    if [ -d "$USER_HOME/.vim" ]; then
        # Dereference links in the copy so staged writes cannot reach the original.
        # The Python tools directory is replaced on a normal install; do not
        # copy a virtualenv that will immediately be discarded.
        local entry name
        shopt -s dotglob nullglob
        for entry in "$USER_HOME/.vim/"*; do
            name="${entry##*/}"
            if [ "$INSTALL_DEPS" -eq 1 ] && [ "$name" = tools ]; then
                continue
            fi
            cp -RL "$entry" "$WORK_DIR/home/.vim/$name"
        done
        shopt -u dotglob nullglob
    fi
    export HOME="$WORK_DIR/home"
    export XDG_CACHE_HOME="$HOME/.cache" XDG_CONFIG_HOME="$HOME/.config"
    export XDG_DATA_HOME="$HOME/.local/share" XDG_STATE_HOME="$HOME/.local/state"
    mkdir -p "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME"
    TARGET_DIR="$HOME/.vim"
    TOOLS_VENV="$WORK_DIR/tools"
    local git_file
    for git_file in "$TARGET_DIR"/pack/z-vim/start/*/.git; do
        [ ! -f "$git_file" ] || fail "plugin Git worktrees/submodules are not safe to update in a copy: $git_file"
        if [ -d "$git_file" ]; then
            [ ! -e "$git_file/commondir" ] || fail "plugin shared Git metadata is not safe to update in a copy: $git_file"
            if git config --file "$git_file/config" --includes --get core.worktree >/dev/null 2>&1; then
                fail "plugin core.worktree overrides are not safe to update in a copy: $git_file"
            fi
        fi
    done
}

finish() {
    local status=$? name rollback_failed=0
    trap - EXIT HUP INT TERM
    if [ "$COMPLETED" -eq 0 ] && [ -n "$WORK_DIR" ]; then
        if [ "$ACTIVATING" -eq 1 ]; then
            # Bash 3.2 (macOS) treats an empty array as unset with nounset.
            for name in ${ACTIVATED[@]+"${ACTIVATED[@]}"}; do
                # Move failed new state aside; never delete the only copy.
                mv "$USER_HOME/$name" "$WORK_DIR/failed-$name" || rollback_failed=1
            done
            for name in ${BACKED_UP[@]+"${BACKED_UP[@]}"}; do
                # Never nest an original inside a new directory that could not
                # be moved aside. Leave the backup at its documented path.
                if [ -e "$USER_HOME/$name" ] || [ -L "$USER_HOME/$name" ]; then
                    rollback_failed=1
                    continue
                fi
                mv "$WORK_DIR/backup/$name" "$USER_HOME/$name" || rollback_failed=1
            done
        fi
        if [ "$rollback_failed" -eq 1 ]; then
            printf 'Rollback incomplete; recover files from %s/backup\n' "$WORK_DIR" >&2
        else
            printf 'Installation failed; original config preserved/restored.\n' >&2
        fi
        printf 'Staged files and logs retained at %s\n' "$WORK_DIR" >&2
        [ "$status" -ne 0 ] || status=1
    fi
    if [ "$LOCKED" -eq 1 ]; then rmdir "$USER_HOME/.z-vim-install.lock" || true; fi
    exit "$status"
}

preserve_tools_link() {
    local original="$USER_HOME/.vim/tools"
    local tools_dir

    if [ "$INSTALL_DEPS" -eq 0 ] && [ -L "$original" ]; then
        # Staged Vim has already exited, so it cannot touch the original tools.
        rm -rf "$TARGET_DIR/tools"
        if [ -L "$USER_HOME/.vim" ] && [[ "$(readlink "$original")" != /* ]]; then
            # Activation changes the parent of this relative tools link.
            tools_dir="$(cd -P "$original" && pwd -P)"
            ln -s "$tools_dir" "$TARGET_DIR/tools"
        else
            cp -PR "$original" "$TARGET_DIR/tools"
        fi
    fi
}

activate_config() {
    local name
    ACTIVATING=1
    for name in .vim .vimrc; do
        if [ -e "$USER_HOME/$name" ] || [ -L "$USER_HOME/$name" ]; then
            mv "$USER_HOME/$name" "$WORK_DIR/backup/$name"
            BACKED_UP+=("$name")
        fi
        mv "$HOME/$name" "$USER_HOME/$name"
        ACTIVATED+=("$name")
    done
}

install_python_tools() {
    local python_bin

    if [ "$INSTALL_DEPS" -eq 0 ]; then
        return
    fi

    # Each install has a new, private work directory: no old venv to repair.
    python_bin="$TOOLS_PYTHON"
    log "Creating Python tool environment at $TOOLS_VENV with $(python_display_name "$python_bin")"
    if ! "$python_bin" -m venv "$TOOLS_VENV"; then
        fail "$python_bin -m venv failed"
    fi

    log "Installing Python tools: ruff"
    "$TOOLS_VENV/bin/python" -m pip install --upgrade pip
    "$TOOLS_VENV/bin/python" -m pip install --upgrade ruff
    "$TOOLS_VENV/bin/ruff" --version
    # This is only a disposable staged copy, never the original tools directory.
    rm -rf "$TARGET_DIR/tools"
    ln -s "$TOOLS_VENV" "$TARGET_DIR/tools"
}

copy_config() {
    log "Copying vim config"
    cp "$CURRENT_DIR/vimrc" "$HOME/.vimrc"
}

install_plugins() {
    local package_dir="$TARGET_DIR/pack/z-vim/start"
    local repository name
    log "Installing native Vim packages in staged HOME"
    # Only this namespace belongs to z-vim. Fresh shallow clones avoid
    # inheriting plugin-local Git configuration or updating external metadata.
    rm -rf "$package_dir"
    mkdir -p "$package_dir"
    for repository in dense-analysis/ale preservim/nerdcommenter ctrlpvim/ctrlp.vim tpope/vim-fugitive itchyny/lightline.vim; do
        name="${repository##*/}"
        git clone --depth 1 "https://github.com/$repository.git" "$package_dir/$name" >> "$WORK_DIR/plugins.log" 2>&1 || fail "plugin clone failed: $repository"
        [ -d "$package_dir/$name/plugin" ] || fail "plugin files missing: $repository"
    done

    cat > "$WORK_DIR/check-plugins.vim" <<'VIM'
try
    for command in ['ALEFix', 'CtrlP', 'Git']
        if exists(':' . command) != 2
            throw 'Missing plugin command: ' . command
        endif
    endfor
    if empty(maparg('<Plug>NERDCommenterComment', 'n')) || !exists('g:loaded_lightline')
        throw 'Missing commenting or statusline plugin'
    endif
    " The user's wildignore includes */tmp/*, which hides staged docs on
    " Linux. Only clear it for this disposable verification session.
    set wildignore=
    for directory in glob($HOME . '/.vim/pack/z-vim/start/*/doc', 1, 1)
        if isdirectory(directory)
            execute 'helptags ' . fnameescape(directory)
        endif
    endfor
    if !filereadable($HOME . '/.vim/pack/z-vim/start/ale/doc/tags')
        throw 'ALE help tags missing'
    endif
    call writefile(['verified'], $Z_VIM_PLUGIN_MARKER)
catch
    echom v:exception
    cquit
endtry
qall!
VIM
    Z_VIM_PLUGIN_MARKER="$WORK_DIR/plugins-ok" SHELL=/bin/sh vim -n -i NONE -es -u "$HOME/.vimrc" \
        -V1"$WORK_DIR/startup.log" -S "$WORK_DIR/check-plugins.vim"
    [ -f "$WORK_DIR/plugins-ok" ] || fail "plugin verification did not finish; see $WORK_DIR/startup.log"
}

if [ "$CHECK_ONLY" -eq 1 ]; then
    check_dependencies
    exit "$?"
fi

trap finish EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
install_system_dependencies
prepare_stage
copy_config
install_python_tools
install_plugins
preserve_tools_link
activate_config
COMPLETED=1
log "Installation complete. Backups and logs: $WORK_DIR"
log "Keep this directory: ~/.vim/tools may link to its Python environment."
