#!/usr/bin/env bash
# Real plugin smoke test in a disposable HOME (requires network, Vim and Prettier on PATH).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v prettier >/dev/null || { echo "Prettier is required for the runtime smoke test" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
mkdir -p "$HOME/.vim/pack/custom/start/extra"
printf 'custom fixture\n' > "$HOME/.vim/pack/custom/start/extra/keep"
"$ROOT/install.sh" --no-deps
[ "$(cat "$HOME/.vim/pack/custom/start/extra/keep")" = 'custom fixture' ]
[ -s "$HOME/.vim/pack/z-vim/start/ale/doc/tags" ]
SHELL=/bin/sh vim -n -i NONE -es -u "$HOME/.vimrc" -V1"$TMP/vim.log" -S "$ROOT/tests/runtime-test.vim" || {
    cat "$TMP/vim.log" >&2
    [ ! -f "$HOME/errors" ] || cat "$HOME/errors" >&2
    exit 1
}
echo 'PASS real plugin startup, custom package preservation, JSON save/manual formatting, invalid input preservation and Ruff configuration'
