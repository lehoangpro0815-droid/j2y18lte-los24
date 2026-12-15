#!/usr/bin/env bash
#
# Build a LineageOS 24.0 (Android 17) source tree for the Galaxy J2 Pro 2018
# (SM-J250F/G, j2y18lte) - armv7 userspace on the stock Samsung 3.18 kernel,
# without a vendor partition.
#
#   ./setup.sh [source-dir]        source-dir defaults to ./source
#
# The script is re-runnable: repo init/sync are skipped when already done, the
# device trees are (re)linked afterwards, so edits in this repository are picked
# up without copying anything.
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$HERE/source}"
BRANCH="lineage-24.0"
MIN_FREE_GB=150

die() { echo "error: $*" >&2; exit 1; }
say() { echo; echo "== $*"; }

for tool in git repo; do
    command -v "$tool" >/dev/null 2>&1 || die "$tool not found in PATH"
done

# repo is a python script; LineageOS 24 needs git-lfs for some prebuilts
command -v git-lfs >/dev/null 2>&1 || die "git-lfs not found in PATH"

free_gb="$(df -BG --output=avail "$(dirname -- "$SRC")" | tail -1 | tr -dc '0-9')"
say "free space: ${free_gb} GiB (need >= ${MIN_FREE_GB} GiB)"
if [ "${free_gb:-0}" -lt "$MIN_FREE_GB" ]; then
    die "not enough disk: LineageOS 24.0 needs ~200 GiB, this filesystem has ${free_gb} GiB.
     Use a bigger machine (a 300 GiB cloud volume is enough) or set
     MIN_FREE_GB in this script only if you know what you are doing."
fi

mkdir -p "$SRC"
cd "$SRC"

if [ ! -d .repo ]; then
    say "repo init ($BRANCH)"
    repo init -u https://github.com/LineageOS/android.git -b "$BRANCH" --git-lfs
fi

say "local manifest: j2y18lte-24.0.xml"
mkdir -p .repo/local_manifests
cp -f "$HERE/local_manifests/j2y18lte-24.0.xml" .repo/local_manifests/

say "repo sync"
repo sync -c -j"$(nproc)" --force-sync --no-clone-bundle --no-tags

say "link device trees from this repository"
mkdir -p device/samsung
ln -sfn "$HERE/device/samsung/j2y18lte"        device/samsung/j2y18lte
ln -sfn "$HERE/device/samsung/msm8917-common"  device/samsung/msm8917-common

say "apply the framework patches (vendor-blob compatibility)"
if [ -x "$HERE/patches/apply.sh" ]; then
    "$HERE/patches/apply.sh" "$SRC" || die "patch application failed - see patches/README.md"
else
    echo "no patches/apply.sh yet: skipping"
fi

say "vendor blobs"
if [ -d vendor/samsung/j2y18lte ]; then
    echo "vendor/samsung/j2y18lte present"
else
    cat <<'EOF'
vendor/samsung/j2y18lte is missing (it is never committed: those are Samsung
blobs).  With the handset connected over adb, from the source root:

    source build/envsetup.sh
    ./device/samsung/j2y18lte/extract-files.sh

That pulls the blobs from the working LineageOS 18.1/21 install and writes
vendor/samsung/j2y18lte (Android.bp + Android.mk + proprietary/).
EOF
fi

say "done"
echo "next: ./build.sh $SRC"
