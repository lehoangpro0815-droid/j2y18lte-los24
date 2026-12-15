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

echo "[3/4] extract blobs into /system/vendor"
mkdir -p "$MNT/vendor"
FREE=$(df -k "$MNT" | awk 'NR==2 {print $4}')
NEED=$(du -k "$TAR" | awk '{print $1}')
echo "      free KiB on system: $FREE, tar is $NEED KiB"
tar -xzf "$TAR" -C "$MNT/vendor" --numeric-owner --no-same-permissions
sync
echo "      entries now in /system/vendor: $(ls "$MNT/vendor" | wc -l)"

echo "[4/4] verify and unmount"
MAGIC=$(dd if="$SYS" bs=1 skip=1080 count=2 2>/dev/null | od -An -tx1 | tr -d ' \n')
echo "      ext4 magic on $SYS: $MAGIC (53ef is good)"
ls "$MNT/vendor" | head -20
umount "$MNT" 2>/dev/null || true
sync

echo "[+] done - reboot to system"
