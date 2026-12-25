#!/sbin/sh
#
# TWRP helper: merge the Samsung vendor blobs into an already flashed system.
#
#   adb push vendor_tree.tar.gz /data/merge/
#   adb push twrp-merge-vendor.sh /data/merge/
#   adb shell 'sh /data/merge/twrp-merge-vendor.sh'
#
# Why a tar and not vendor.img: this handset has no vendor partition and TWRP
# cannot loop-mount an image here (mount -o loop fails with EINVAL), but TWRP
# can mount the real system partition.  The tar keeps uid/gid (--numeric-owner)
# so the blobs land with the ownership SELinux/init expect.
#
# The tar is extracted with -k (keep existing files): the source build already
# produced the Android 17 versions of the HALs and libraries, so the 18.1 copy
# of a file only fills in what the build does not have - the actual
# proprietary blobs, firmware and configs.  Without -k the old 18.1 HAL
# binaries would overwrite the freshly built ones.
set -e

WORK=${WORK:-/data/merge}
SYS=/dev/block/bootdevice/by-name/system
TAR=$WORK/vendor_tree.tar.gz
MNT=/system

[ -f "$TAR" ] || { echo "[-] $TAR is missing"; exit 1; }

echo "[1/4] mount /data"
mount -o rw /data 2>/dev/null || true

echo "[2/4] mount system partition read-write"
mount | grep -q " $MNT " && umount "$MNT" 2>/dev/null || true
mkdir -p "$MNT"
mount -t ext4 -o rw "$SYS" "$MNT" || {
    echo "[-] cannot mount $SYS on $MNT"
    exit 1
}

# The Android 17 image is system-as-root: its root has a real /system
# directory plus compatibility symlinks (/vendor -> /system/vendor,
# /bin -> /system/bin, ...).  TWRP mounts that image at /system, so the real
# vendor tree is at /system/system/vendor here; extracting to /system/vendor
# would follow the image's own symlink (/system/vendor -> /system/vendor) into
# an ELOOP.  Legacy non-SAR images keep vendor directly at /system/vendor.
VENDOR_DIR="$MNT/vendor"
if [ -d "$MNT/system/vendor" ]; then
    VENDOR_DIR="$MNT/system/vendor"
    echo "[3/4] extract blobs into $VENDOR_DIR (system-as-root image)"
else
    echo "[3/4] extract blobs into $VENDOR_DIR"
fi
mkdir -p "$VENDOR_DIR"
FREE=$(df -k "$MNT" | awk 'NR==2 {print $4}')
NEED=$(gzip -l "$TAR" 2>/dev/null | awk 'NR==2 {print int($2/1024)}')
echo "      free KiB on system: $FREE, tar unpacks to ~$NEED KiB"
if [ -n "$NEED" ] && [ "$FREE" -lt "$((NEED + 32768))" ]; then
    echo "[-] not enough space in /system for the blobs" >&2
    echo "    delete some optional apps first, or rebuild with fewer packages" >&2
    umount "$MNT" 2>/dev/null || true
    exit 1
fi
# -k: keep files that already exist (the Android 17 build wins).  If this
# tar does not know -k, fall back to a plain overwrite extract.
if tar -xkzf "$TAR" -C "$VENDOR_DIR" --numeric-owner 2>/dev/null; then
    echo "      extracted, existing files kept"
else
    echo "      tar -k failed, retrying with overwrite"
    tar -xzf "$TAR" -C "$VENDOR_DIR" --numeric-owner
fi
sync
echo "      entries now in vendor dir: $(ls "$VENDOR_DIR" | wc -l)"

echo "[4/4] verify and unmount"
MAGIC=$(dd if="$SYS" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')
echo "      ext4 magic on $SYS: $MAGIC (53ef is good)"
ls "$VENDOR_DIR" | head -20
umount "$MNT" 2>/dev/null || true
sync

echo "[+] done - reboot to system"
