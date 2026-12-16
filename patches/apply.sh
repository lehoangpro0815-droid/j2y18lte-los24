#!/usr/bin/env bash
#
# Apply patches/<group>/*.patch into <source>/<path> with `git am --3way`.
#
#   ./apply.sh [source-dir] [path-list]
#
# With path-list, only the repositories whose tree path appears on a line of
# that file are considered.  The build workflow calls it once per sync chunk,
# while the objects for that chunk are still on disk (they are dropped after
# the chunk to keep the runner inside its disk budget).
#
# A repository that fails is left in the middle of `git am` so the conflict can
# be inspected: assemble with `git am --continue`, throw away with
# `./revert.sh <source-dir>`.
set -uo pipefail

# `git am` creates a commit, so it needs a committer identity.  The author and
# the message come from each patch file, so this only affects the committer.
export GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-LineageOS port}"
export GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-port@localhost}"
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-LineageOS port}"
export GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-port@localhost}"

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$HERE/../source}"
MAP="$HERE/repos.map"
ONLY="${2:-}"

[ -d "$SRC/.repo" ] || { echo "not a repo checkout: $SRC" >&2; exit 1; }
[ -f "$MAP" ] || { echo "missing $MAP" >&2; exit 1; }
[ -z "$ONLY" ] || [ -f "$ONLY" ] || { echo "missing path list: $ONLY" >&2; exit 1; }

in_only() {
    [ -z "$ONLY" ] || grep -qxF -- "$1" "$ONLY"
}

ok=0; skipped=0; failed=0

while IFS=$'\t' read -r path group; do
    case "$path" in ''|'#'*) continue ;; esac
    in_only "$path" || continue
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
        tail -12 "$log" | sed 's/^/    /'
        failed=$((failed + 1))
    fi
done < "$MAP"

echo
echo "applied: $ok   skipped: $skipped   failed: $failed"
[ "$failed" -eq 0 ]
