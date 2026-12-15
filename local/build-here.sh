#!/usr/bin/env bash
#
# Build LineageOS 24.0 for j2y18lte inside an existing checkout, tuned for a
# small machine (4 threads / 6 GiB RAM / one hard disk).
#
#   ./local/build-here.sh <build-dir> [systemimage|bacon]
#
# Differences from build.sh (which is for a big build server):
#   * builds systemimage only - no OTA tools, no recovery, no image for
#     partitions this handset does not have.  The flashable zip is put together
#     separately from the boot image this project already has.
#   * WITH_DEXPREOPT=false: saves ~6-8 GiB of disk and an hour of work, at the
#     price of a slower first boot.  Fine for a bring-up.
#   * -j3: 6 GiB of RAM cannot feed more clang processes.
set -euo pipefail

ROOT="${1:-}"
TARGET_TASK="${2:-systemimage}"
[ -n "$ROOT" ] || { echo "usage: $0 <build-dir> [systemimage|bacon]" >&2; exit 1; }

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

export PATH="/home/ubuntu/bin:$PATH"
export LC_ALL=C
export USE_CCACHE=0
export WITH_DEXPREOPT=false
export ANDROID_JACK_VM_ARGS="-Xmx3g -Dfile.encoding=UTF-8"

# shellcheck disable=SC1091
. build/envsetup.sh

# The vendor tree is never committed: pull it from the handset, or unzip an
# already extracted vendor tree into vendor/samsung/j2y18lte.
if [ ! -d vendor/samsung/j2y18lte ]; then
    echo
    echo "vendor/samsung/j2y18lte is missing."
    echo "With the phone plugged in and authorised for adb, run:"
    echo "    cd $ROOT && source build/envsetup.sh && ./device/samsung/j2y18lte/extract-files.sh"
    echo
    exit 1
fi

lunch lineage_j2y18lte-userdebug

echo
echo "== make $TARGET_TASK  ($(nproc) threads, $(free -g | awk '/Mem:/{print $2}') GiB RAM)"
echo "== disk before:"; df -h "$ROOT" | tail -1

time mka "$TARGET_TASK" -j3

echo
echo "== disk after:"; df -h "$ROOT" | tail -1
ls -lh out/target/product/j2y18lte/*.img 2>/dev/null || true
