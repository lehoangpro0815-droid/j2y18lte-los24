#!/usr/bin/env bash
#
# Apply patches/<group>/*.patch into <source>/<path> with `git am --3way`.
#
#   ./apply.sh [source-dir]
#
# A repository that fails is left in the middle of `git am` so the conflict can
# be inspected: assemble with `git am --continue`, throw away with
# `./revert.sh <source-dir>`.
set -uo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$HERE/../source}"
MAP="$HERE/repos.map"

[ -d "$SRC/.repo" ] || { echo "not a repo checkout: $SRC" >&2; exit 1; }
[ -f "$MAP" ] || { echo "missing $MAP" >&2; exit 1; }

ok=0; skipped=0; failed=0

while IFS=$'\t' read -r path group; do
    case "$path" in ''|'#'*) continue ;; esac
    dir="$HERE/$group"
    repo="$SRC/$path"

    if [ ! -d "$dir" ]; then
        printf '%-34s skip   (no such patch group)\n' "$path"
        skipped=$((skipped + 1)); continue
    fi
    if [ ! -d "$repo" ]; then
        printf '%-34s skip   (not in the tree)\n' "$path"
        skipped=$((skipped + 1)); continue
    fi

    mapfile -t patches < <(find "$dir" -maxdepth 1 -name '*.patch' | sort)
    if [ "${#patches[@]}" -eq 0 ]; then
        printf '%-34s skip   (no patches)\n' "$path"
        skipped=$((skipped + 1)); continue
    fi

    log="$HERE/.apply-$(echo "$path" | tr '/' '_').log"
    if git -C "$repo" am --3way "${patches[@]}" > "$log" 2>&1; then
        printf '%-34s ok     %d patch(es)\n' "$path" "${#patches[@]}"
        ok=$((ok + 1))
    else
        printf '%-34s FAILED %s\n' "$path" "$(grep -m1 '^Patch failed at' "$log" || echo "see $log")"
        failed=$((failed + 1))
    fi
done < "$MAP"

echo
echo "applied: $ok   skipped: $skipped   failed: $failed"
[ "$failed" -eq 0 ]
