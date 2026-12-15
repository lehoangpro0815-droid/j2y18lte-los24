#!/usr/bin/env bash
#
# Fetch the LineageOS 24.0 tree into a directory of your choice, with the
# settings that keep an AOSP checkout as small as possible:
#
#   --depth=1          one commit per project (no history)
#   --partial-clone    blobs are only fetched when a file is checked out, so the
#                      tree is not stored twice (once as git objects, once as
#                      files).  This is what makes an 80-100 GiB disk enough.
#   -c                 current branch only
#
#   ./local/prepare-build.sh /run/media/ubuntu/FurrOS/tmp/los24
#
# Re-running resumes: repo init is skipped when .repo exists, repo sync picks up
# where it stopped.
set -euo pipefail

ROOT="${1:-}"
[ -n "$ROOT" ] || { echo "usage: $0 <build-dir>" >&2; exit 1; }

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$ROOT"
ROOT="$(cd "$ROOT" && pwd)"

say() { echo; echo "== $*"; }

df -h "$ROOT" | tail -1

cd "$ROOT"

if [ ! -d .repo ]; then
    say "repo init (lineage-24.0, shallow + partial clone)"
    repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 \
        --depth=1 --partial-clone --clone-filter=blob:limit=2m --git-lfs
fi

say "local manifest"
mkdir -p .repo/local_manifests
cp -f "$HERE/local_manifests/j2y18lte-24.0.xml" .repo/local_manifests/

say "repo sync (this is the long step: ~30-40 GiB, hours on a slow link)"
repo sync -c -j"$(nproc)" --no-tags --no-clone-bundle --force-sync

say "link device trees from the port repository"
mkdir -p device/samsung
ln -sfn "$HERE/device/samsung/j2y18lte"        device/samsung/j2y18lte
ln -sfn "$HERE/device/samsung/msm8917-common"  device/samsung/msm8917-common

say "disk after sync"
df -h "$ROOT" | tail -1
du -sh .repo 2>/dev/null || true
du -sh --exclude=.repo . 2>/dev/null || true

say "done"
echo "next: ./local/build-here.sh $ROOT"
