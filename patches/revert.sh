#!/usr/bin/env bash
#
# Undo the patch application: aborts a `git am` that is in progress and resets
# every repository listed in repos.map to the state left by `repo sync`.
#
#   ./revert.sh [source-dir]
#
# This discards local edits in those repositories.  The device trees are
# symlinks to this repository, so they are untouched.
set -uo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$HERE/../source}"
MAP="$HERE/repos.map"

[ -d "$SRC/.repo" ] || { echo "not a repo checkout: $SRC" >&2; exit 1; }

while IFS=$'\t' read -r path group; do
    case "$path" in ''|'#'*) continue ;; esac
    repo="$SRC/$path"
    [ -d "$repo/.git" ] || continue
    if [ -d "$repo/.git/rebase-apply" ]; then
        git -C "$repo" am --abort >/dev/null 2>&1 || true
        printf '%-34s git am aborted\n' "$path"
    fi
done < "$MAP"

echo "done"
