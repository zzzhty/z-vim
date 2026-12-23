#!/usr/bin/env bash
# Deterministic installer integration tests. No network or user's HOME writes.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
TEST_BASH="${TEST_BASH:-$BASH}"
REAL_MV="$(command -v mv)"
REAL_GIT="$(command -v git)"
export REAL_MV REAL_GIT
cat > "$TMP/bin/git" <<'SH'
#!/usr/bin/env bash
set -eu
if [ "$1" = config ]; then exec "$REAL_GIT" "$@"; fi
if [ "${FAIL_DOWNLOAD:-0}" = 1 ]; then exit 7; fi
if [ "$1" = clone ]; then
    target="${@: -1}"
    mkdir -p "$target/plugin"
    echo fixture > "$target/plugin/fixture.vim"
fi
SH
cat > "$TMP/bin/vim" <<'SH'
#!/usr/bin/env bash
set -eu
# Even a zero exit without verified plugins must be treated as failure.
if [ "${1:-}" = -Nu ]; then
    [ "${FAIL_VIM_CAPABILITIES:-0}" = 0 ] || exit 1
    exit 0
fi
if [ "${EXPECT_ISOLATED_TOOLS:-0}" = 1 ]; then
    [ -d "$HOME/.vim/tools" ] && [ ! -L "$HOME/.vim/tools" ] || exit 1
fi
if [ "${FAIL_PLUGIN:-0}" = 1 ]; then exit 0; fi
if [ "${FAIL_STARTUP:-0}" = 1 ]; then exit 1; fi
if [ -n "${Z_VIM_PLUGIN_MARKER:-}" ]; then
    printf 'verified\n' > "$Z_VIM_PLUGIN_MARKER"
fi
SH
cat > "$TMP/bin/mv" <<'SH'
#!/usr/bin/env bash
set -eu
if [ "${FAIL_FIRST_ACTIVATION:-0}" = 1 ] && [[ "$1" = */home/.vim ]]; then exit 9; fi
if [ "${FAIL_ROLLBACK:-0}" = 1 ] && [[ "$2" = */failed-.vim ]]; then exit 9; fi
if [ "${FAIL_ACTIVATION:-0}" = 1 ] && [[ "$1" = */home/.vimrc ]]; then exit 9; fi
exec "$REAL_MV" "$@"
SH
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH"
new_home() { HOME="$TMP/$1"; export HOME; mkdir -p "$HOME"; }
run() { "$TEST_BASH" "$ROOT/install.sh" --no-deps "$@" > "$TMP/output" 2>&1; }
expect_failure() { if run "$@"; then cat "$TMP/output"; echo 'Expected failure' >&2; exit 1; fi; }
assert_original() {
    [ -L "$HOME/.vim" ] && [ "$(readlink "$HOME/.vim")" = "$TMP/original" ]
    [ -L "$HOME/.vimrc" ] && [ "$(readlink "$HOME/.vimrc")" = 'missing-relative-target' ]
    [ "$(cat "$TMP/original/pack/custom/start/extra/keep")" = precious ]
}
new_home 'first home'
run
cmp "$ROOT/vimrc" "$HOME/.vimrc"
[ -d "$HOME/.vim/pack/z-vim/start/ale/plugin" ]
[ "$(find "$HOME/.vim/pack/z-vim/start" -mindepth 1 -maxdepth 1 -type d | wc -l)" -eq 5 ]
mkdir -p "$HOME/.vim/pack/custom/start/extra"
echo precious > "$HOME/.vim/pack/custom/start/extra/keep"
run
[ "$(cat "$HOME/.vim/pack/custom/start/extra/keep")" = precious ]
[ "$(find "$HOME" -path '*/backup/.vimrc' | wc -l)" -eq 1 ]
echo 'PASS first/repeat install; undeclared plugins retained'
# Model a previous install's venv with an entry point that cannot relocate.
new_home 'preserve-tools'
mkdir -p "$HOME/.vim" "$HOME/earlier-install/tools/bin"
ln -s /usr/bin/true "$HOME/earlier-install/tools/bin/python"
printf '#!%s/earlier-install/tools/bin/python\n' "$HOME" > "$HOME/earlier-install/tools/bin/ruff"
chmod +x "$HOME/earlier-install/tools/bin/ruff"
ln -s ../earlier-install/tools "$HOME/.vim/tools"
EXPECT_ISOLATED_TOOLS=1 run
if [ ! -L "$HOME/.vim/tools" ]; then
    echo 'FAIL --no-deps replaced the tools symlink with a directory' >&2
    exit 1
fi
actual_tools_link="$(readlink "$HOME/.vim/tools")"
if [ "$actual_tools_link" != ../earlier-install/tools ]; then
    printf 'FAIL --no-deps changed the tools link: %s\n' "$actual_tools_link" >&2
    exit 1
fi
if ! "$HOME/.vim/tools/bin/ruff"; then
    echo 'FAIL --no-deps tools entry point did not run' >&2
    exit 1
fi
echo 'PASS --no-deps preserves prior tools symlink and runnable entry point'

# The relative tools link is anchored in the external tree until activation.
new_home relocated-tools
external="$TMP/external vim"
mkdir -p "$external/vim" "$external/tools/bin"
ln -s "$external/vim" "$HOME/.vim"
ln -s ../tools "$external/vim/tools"
printf '#!/bin/sh\necho external-ruff\n' > "$external/tools/bin/ruff"
chmod +x "$external/tools/bin/ruff"

EXPECT_ISOLATED_TOOLS=1 FAIL_ACTIVATION=1 expect_failure
[ -d "$HOME"/.z-vim-install.*/failed-.vim ]
[ "$(readlink "$HOME/.vim")" = "$external/vim" ]
[ "$(readlink "$HOME/.vim/tools")" = ../tools ]
[ "$("$HOME/.vim/tools/bin/ruff" --version)" = external-ruff ]
[ ! -e "$HOME/.z-vim-install.lock" ]
echo 'PASS activation rollback restores nested links and runnable Ruff'

EXPECT_ISOLATED_TOOLS=1 run
[ ! -L "$HOME/.vim" ]
[ -L "$HOME/.vim/tools" ]
[ "$HOME/.vim/tools" -ef "$external/tools" ]
[ "$("$HOME/.vim/tools/bin/ruff" --version)" = external-ruff ]
[ "$(readlink "$external/vim/tools")" = ../tools ]
echo 'PASS activated tools link still reaches external Ruff'

mkdir -p "$TMP/original/pack/custom/start/extra"
echo precious > "$TMP/original/pack/custom/start/extra/keep"
for failure in FAIL_DOWNLOAD FAIL_PLUGIN FAIL_STARTUP FAIL_ACTIVATION FAIL_FIRST_ACTIVATION; do
    new_home "$failure"
    ln -s "$TMP/original" "$HOME/.vim"
    ln -s missing-relative-target "$HOME/.vimrc"
    export "$failure=1"
    expect_failure
    unset "$failure"
    assert_original
    [ ! -e "$HOME/.z-vim-install.lock" ]
    echo "PASS $failure leaves original links and plugin data intact"
done
# No original paths means both rollback arrays can be empty on macOS Bash.
new_home first-activation-failure
FAIL_FIRST_ACTIVATION=1 expect_failure
[ ! -e "$HOME/.vim" ]
[ ! -e "$HOME/.z-vim-install.lock" ]
echo 'PASS first activation failure on empty HOME releases lock'
new_home rollback-failure
mkdir -p "$HOME/.vim"
echo precious > "$HOME/.vim/original"
FAIL_ACTIVATION=1 FAIL_ROLLBACK=1 expect_failure
backup="$(find "$HOME" -type d -name backup)"
[ "$(cat "$backup/.vim/original")" = precious ]
[ ! -e "$HOME/.vim/.vim" ]
grep -q 'Rollback incomplete' "$TMP/output"
[ ! -e "$HOME/.z-vim-install.lock" ]
echo 'PASS failed rollback keeps original at the documented backup path'
new_home links
ln -s "$TMP/original" "$HOME/.vim"
ln -s missing-relative-target "$HOME/.vimrc"
ln -s original-gvimrc "$HOME/.gvimrc"
run
[ ! -L "$HOME/.vim" ]
[ -L "$HOME/.gvimrc" ]
backup="$(find "$HOME" -type d -name backup)"
[ -L "$backup/.vim" ] && [ -L "$backup/.vimrc" ]
[ "$(readlink "$backup/.vimrc")" = missing-relative-target ]
[ "$(cat "$TMP/original/pack/custom/start/extra/keep")" = precious ]
echo 'PASS existing/dangling symlinks backed up; gvimrc and external targets untouched'
new_home nested
mkdir -p "$HOME/.vim/pack/custom/start"
ln -s "$TMP/original/pack/custom/start/extra" "$HOME/.vim/pack/custom/start/extra"
run
[ "$(cat "$TMP/original/pack/custom/start/extra/keep")" = precious ]
backup="$(find "$HOME" -type d -name backup)"
[ -L "$backup/.vim/pack/custom/start/extra" ]
echo 'PASS staged nested symlink never changes external target'
new_home worktree
mkdir -p "$HOME/.vim/pack/z-vim/start/worktree"
echo 'gitdir: /external/metadata' > "$HOME/.vim/pack/z-vim/start/worktree/.git"
expect_failure
[ -f "$HOME/.vim/pack/z-vim/start/worktree/.git" ]
echo 'PASS external worktree metadata rejected before plugin updates'
new_home shared-git
mkdir -p "$HOME/.vim/pack/z-vim/start/extra/.git"
echo /external/metadata > "$HOME/.vim/pack/z-vim/start/extra/.git/commondir"
expect_failure
grep -q 'shared Git metadata' "$TMP/output"
echo 'PASS shared Git metadata rejected before updates'
new_home redirected-git
mkdir -p "$HOME/.vim/pack/z-vim/start/extra/.git"
"$REAL_GIT" config --file "$HOME/.vim/pack/z-vim/start/extra/.git/config" core.worktree "$TMP/original"
expect_failure
grep -q 'core.worktree overrides' "$TMP/output"
[ "$(cat "$TMP/original/pack/custom/start/extra/keep")" = precious ]
echo 'PASS Git worktree override rejected before external files can change'
new_home unsupported-vim
FAIL_VIM_CAPABILITIES=1 expect_failure
[ ! -e "$HOME/.vim" ]
echo 'PASS unsupported Vim rejected before writes'
new_home locked
mkdir "$HOME/.z-vim-install.lock"
expect_failure
[ ! -e "$HOME/.vim" ]
echo 'PASS concurrent/stale lock fails safely'

# Exercise Python tool staging without pip or package-manager network access.
cat > "$TMP/bin/python3" <<'SH'
#!/usr/bin/env bash
set -eu
if [ "${1:-}" = -m ] && [ "${2:-}" = venv ]; then
    mkdir -p "$3/bin"
    cat > "$3/bin/python" <<'PY'
#!/usr/bin/env bash
set -eu
if [ "${FAIL_PIP:-0}" = 1 ]; then exit 8; fi
PY
    printf '#!/bin/sh\necho ruff-fixture\n' > "$3/bin/ruff"
    chmod +x "$3/bin/python" "$3/bin/ruff"
else
    echo python-fixture
fi
SH
chmod +x "$TMP/bin/python3"
new_home python-failure
echo original > "$HOME/.vimrc"
if FAIL_PIP=1 "$TEST_BASH" "$ROOT/install.sh" > "$TMP/output" 2>&1; then exit 1; fi
[ "$(cat "$HOME/.vimrc")" = original ]
[ ! -e "$HOME/.vim" ]
echo 'PASS Python tool failure leaves original config untouched'
new_home python-success
"$TEST_BASH" "$ROOT/install.sh" > "$TMP/output" 2>&1
[ -L "$HOME/.vim/tools" ]
[ "$("$HOME/.vim/tools/bin/ruff" --version)" = ruff-fixture ]
"$HOME/.vim/tools/bin/python" -m pip --version
"$TEST_BASH" "$ROOT/install.sh" > "$TMP/output" 2>&1
[ "$("$HOME/.vim/tools/bin/ruff" --version)" = ruff-fixture ]
echo 'PASS repeated Python install retains a working stable tools link'
