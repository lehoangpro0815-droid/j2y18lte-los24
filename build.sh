#!/usr/bin/env bash
#
# Build the flashable LineageOS 24.0 zip for j2y18lte.
#
#   ./build.sh [source-dir]
#
# The output is out/target/product/j2y18lte/lineage-24.0-*-UNOFFICIAL-j2y18lte.zip
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$HERE/source}"
JOBS="${JOBS:-$(nproc)}"

cd "$SRC"
[ -d .repo ] || { echo "run ./setup.sh $SRC first" >&2; exit 1; }

# shellcheck disable=SC1091
. build/envsetup.sh

# userdebug: adb root, and it is what the 18.1 install on the handset uses
breakfast lineage_j2y18lte userdebug

# bacon = the OTA zip (system + boot; there is no vendor partition to flash)
mka bacon -j"$JOBS"

echo
ls -l "out/target/product/j2y18lte/"lineage-24.0-*.zip
