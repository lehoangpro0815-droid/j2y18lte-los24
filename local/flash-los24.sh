#!/usr/bin/env bash
#
# Flash the CI artifacts to the handset from a Linux host over adb.
#
#   ./flash-los24.sh <artifact-dir> [--system-only] [--boot-only]
#
# <artifact-dir> is what `gh run download -n los24-armv7-out -D <dir>` gives
# you: system.img, boot.img/ramdisk.img (if the CI managed to build them) and
# the logs.  Android's build_image writes system.img as an Android sparse
# image; this script expands it with simg2img and verifies the ext4 superblock
# before writing the raw filesystem to the system partition.  The phone has to
# be in TWRP (adb shell works there, fastboot does not exist on Samsung).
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

RAW_SYS=""
cleanup() { [ -z "$RAW_SYS" ] || rm -f "$RAW_SYS"; }
trap cleanup EXIT

SYSIMG="$ART/system.img"
if [ "$MODE" != boot ] && file "$SYSIMG" | grep -q 'Android sparse image'; then
    command -v simg2img >/dev/null || {
        echo "simg2img is required to expand the sparse system.img" >&2
        exit 1
    }
    RAW_SYS="$ART/system.raw.img"
    rm -f "$RAW_SYS"
    echo "[0/4] expanding sparse system.img -> $RAW_SYS"
    simg2img "$SYSIMG" "$RAW_SYS"
    SYSIMG="$RAW_SYS"
fi

if [ "$MODE" != boot ]; then
    magic=$(dd if="$SYSIMG" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')
    [ "$magic" = "53ef" ] || { echo "$SYSIMG is not an ext4 filesystem (magic $magic)" >&2; exit 1; }
fi

adb shell 'mkdir -p /data/merge'

if [ "$MODE" != boot ]; then
    raw_bytes=$(stat -c %s "$SYSIMG")
    part_bytes=$(adb shell "blockdev --getsize64 $SYS" | tr -d '\r')
    if [ "$raw_bytes" -gt "$part_bytes" ]; then
        echo "$SYSIMG ($raw_bytes bytes) does not fit $SYS ($part_bytes bytes)" >&2
        exit 1
    fi
    echo "[1/4] push system.img ($(du -h "$SYSIMG" | cut -f1), raw $raw_bytes bytes)"
    adb push "$SYSIMG" /data/merge/system.img
    echo "[2/4] unmount /system and write the raw image to $SYS (this takes a few minutes)"
    # Writing the block device under a mounted ext4 lets dirty pages from the
    # old filesystem overwrite the freshly written image; TWRP mounts /system
    # automatically, so drop it first.
    adb shell 'umount /system 2>/dev/null; umount /vendor 2>/dev/null; true'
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
