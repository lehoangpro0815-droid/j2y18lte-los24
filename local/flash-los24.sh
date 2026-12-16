#!/usr/bin/env bash
#
# Flash the CI artifacts to the handset from a Linux host over adb.
#
#   ./flash-los24.sh <artifact-dir> [--system-only] [--boot-only]
#
# <artifact-dir> is what `gh run download -n los24-armv7-out -D <dir>` gives
# you: system.img, boot.img/ramdisk.img (if the CI managed to build them) and
# the logs.  The phone has to be in TWRP (adb shell works there, fastboot does
# not exist on Samsung).
#
# Layout on the phone:
#   /data/merge/system.img        raw ext4 system image from the build
#   /data/merge/boot.img          kernel + ramdisk (optional, can be packed
#                                 locally with mkbootimg-los24.sh)
#   /data/merge/vendor_tree.tar.gz  the LOS 18.1 blobs, merged afterwards
#
# The vendor merge happens inside TWRP with local/twrp-merge-vendor.sh: this
# handset has no vendor partition, so the blobs have to end up in
# /system/vendor inside the system partition itself.
set -euo pipefail

ART=${1:?usage: $0 <artifact-dir> [--system-only] [--boot-only]}
shift || true
MODE=all
for a in "$@"; do
    case $a in
        --system-only) MODE=system ;;
        --boot-only)   MODE=boot ;;
        *) echo "unknown option $a" >&2; exit 1 ;;
    esac
done

HERE=$(cd "$(dirname "$0")" && pwd)
VENDOR_TAR=${VENDOR_TAR:-/run/media/ubuntu/FurrOS/tmp/vendor_tree.tar.gz}
SYS=/dev/block/bootdevice/by-name/system
BOOT=/dev/block/bootdevice/by-name/boot

[ -f "$ART/system.img" ] || { echo "missing $ART/system.img" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no adb device - boot TWRP first" >&2; exit 1; }

adb shell 'mkdir -p /data/merge'

if [ "$MODE" != boot ]; then
    echo "[1/4] push system.img ($(du -h "$ART/system.img" | cut -f1))"
    adb push "$ART/system.img" /data/merge/system.img
    echo "[2/4] write it to $SYS (this takes a few minutes)"
    adb shell "dd if=/data/merge/system.img of=$SYS bs=4M && sync"
fi

if [ "$MODE" != system ]; then
    if [ -f "$ART/boot.img" ]; then
        echo "[3/4] push and flash boot.img"
        adb push "$ART/boot.img" /data/merge/boot.img
        adb shell "dd if=/data/merge/boot.img of=$BOOT bs=1M && sync"
    else
        echo "[3/4] no boot.img in $ART - pack one with local/mkbootimg-los24.sh" >&2
        [ "$MODE" = boot ] && exit 1
    fi
fi

if [ "$MODE" != boot ]; then
    if [ -f "$VENDOR_TAR" ]; then
        echo "[4/4] merge the vendor blobs into /system/vendor"
        adb push "$VENDOR_TAR" /data/merge/vendor_tree.tar.gz
        adb push "$HERE/twrp-merge-vendor.sh" /data/merge/twrp-merge-vendor.sh
        adb shell 'sh /data/merge/twrp-merge-vendor.sh'
    else
        echo "[4/4] $VENDOR_TAR not found: system.img has no vendor blobs" >&2
    fi
fi

echo "[+] done.  Reboot to system: adb reboot"
