#!/usr/bin/env bash
#
# Copy the LineageOS 24.0 patch groups from rINanDO/galaxys2-patches that this
# port needs, keeping every patch file byte-identical (author, message and
# Signed-off-by included).
#
#   ./import-s2.sh [git-url]
#
# The upstream directory is cloned to patches/.upstream (git-ignored) and only
# the groups listed in repos.map are copied.
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
UPSTREAM="${1:-https://github.com/rINanDO/galaxys2-patches}"
WORK="$HERE/.upstream"
SUB="LOS-24.0"

if [ ! -d "$WORK/.git" ]; then
    GIT_LFS_SKIP_SMUDGE=1 git clone -q --depth 1 "$UPSTREAM" "$WORK"
fi

[ -d "$WORK/$SUB" ] || { echo "$UPSTREAM has no $SUB directory" >&2; exit 1; }

count=0
while IFS=$'\t' read -r path group; do
    case "$path" in ''|'#'*) continue ;; esac
    src="$WORK/$SUB/$group"
    [ -d "$src" ] || { printf '%-32s (not in %s)\n' "$group" "$SUB"; continue; }
    rm -rf "${HERE:?}/$group"
    cp -a "$src" "$HERE/$group"
    n=$(find "$HERE/$group" -maxdepth 1 -name '*.patch' | wc -l)
    printf '%-32s %d patch(es)\n' "$group" "$n"
    count=$((count + n))
done < "$HERE/repos.map"

echo
echo "$count patch(es) imported from $UPSTREAM ($SUB)"
echo "upstream HEAD: $(git -C "$WORK" log -1 --format='%H %ad' --date=short)"
