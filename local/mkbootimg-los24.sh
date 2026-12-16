#!/usr/bin/env bash
#
# Pack a boot.img for j2y18lte from a zImage and a ramdisk.
#
#   ./mkbootimg-los24.sh <zImage> <ramdisk.cpio.gz|ramdisk.img> [out/boot.img]
#
# The layout is the one the handset already boots (read back from the LineageOS
# 18.1 boot.img header), so it matches BOARD_KERNEL_BASE / BOARD_MKBOOTIMG_ARGS
# in device/samsung/msm8917-common/BoardConfigCommon.mk:
#
#   base 0x80000000  kernel 0x80008000  ramdisk 0x82000000  tags 0x81e00000
#   page size 2048    BOARD_KERNEL_SEPARATED_DT (no dtb inside boot.img)
#
# mkbootimg.py comes from AOSP system/tools/mkbootimg; set TOOLS to the
# directory that holds it if it is not in /home/ubuntu/bootwork/tools.
set -euo pipefail

KERNEL=${1:?usage: $0 <zImage> <ramdisk> [out/boot.img]}
RAMDISK=${2:?usage: $0 <zImage> <ramdisk> [out/boot.img]}
OUT=${3:-boot-j2y18lte.img}

TOOLS=${TOOLS:-/home/ubuntu/bootwork/tools}
MKBOOTIMG="$TOOLS/mkbootimg.py"
[ -f "$MKBOOTIMG" ] || { echo "missing $MKBOOTIMG" >&2; exit 1; }
[ -f "$KERNEL" ] || { echo "missing kernel: $KERNEL" >&2; exit 1; }
[ -f "$RAMDISK" ] || { echo "missing ramdisk: $RAMDISK" >&2; exit 1; }

python3 "$MKBOOTIMG" \
    --kernel "$KERNEL" \
    --ramdisk "$RAMDISK" \
    --base 0x80000000 \
    --kernel_offset 0x00008000 \
    --ramdisk_offset 0x02000000 \
    --tags_offset 0x01e00000 \
    --pagesize 2048 \
    --os_version 13.0.0 \
    --os_patch_level 2026-12 \
    --cmdline "console=null androidboot.hardware=qcom msm_rtb.filter=0x237 ehci-hcd.park=3 androidboot.bootdevice=7824900.sdhci lpm_levels.sleep_disabled=1 androidboot.selinux=permissive loop.max_part=7" \
    --output "$OUT"

ls -l "$OUT"
python3 - "$OUT" <<'PY'
import struct, sys
with open(sys.argv[1], 'rb') as f:
    d = f.read(1632)
magic, ksize, kaddr, rsize, raddr = struct.unpack('<8s4I', d[:24])
print('magic', magic, 'kernel', ksize, hex(kaddr), 'ramdisk', rsize, hex(raddr))
PY
