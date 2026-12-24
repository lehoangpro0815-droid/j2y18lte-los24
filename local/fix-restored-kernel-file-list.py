#!/usr/bin/env python3
"""Normalize a restored system image file list.

Checkpoints made before the device tree dropped trailing slashes from its RFS
mount-point targets contain directory entries such as
`vendor/rfs/apq/gnss/`.  Android 17's build_image.py rejects any entry that is
not os.path.normpath()'d, and CopyInputDirectory handles the normalized
directory entry itself.

Checkpoints made before kernel.mk prefixed module entries contain old
`lib/modules/...` lines.  On devices without a vendor partition the system
file list is relative to $(TARGET_OUT), so entries appended as
`lib/modules/...` must instead be `vendor/lib/modules/...` to match the files
installed under system/vendor/lib/modules.

Rewrite both forms in an existing restored file list, then set the list's
mtime and move the kernel image timestamp past it.  Otherwise ninja considers
the kernel image older than its file-list prerequisite and reruns the stale
kernel recipe, which would overwrite the list with the old entries again.

Usage: fix-restored-kernel-file-list.py [source-root]
"""

import glob
import os
import sys
import time


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    products = glob.glob(os.path.join(root, "out/target/product/*"))
    fixed = 0
    for product in sorted(products):
        file_list = os.path.join(
            product, "obj/PACKAGING/system_intermediates/file_list.txt")
        if not os.path.isfile(file_list):
            continue

        with open(file_list, "r", encoding="utf-8",
                  errors="surrogateescape") as f:
            lines = [line.rstrip("\n") for line in f]
        new_lines = []
        seen = set()
        rewritten = 0
        for line in lines:
            original = line
            # build_image.py's CopyInputDirectory requires every entry to be
            # normalized; a trailing slash also makes its isdir/link handling
            # inconsistent.
            line = os.path.normpath(line)
            if line.startswith("lib/modules/"):
                # Without a vendor partition these modules are installed
                # under system/vendor/lib/modules, so the old unprefixed
                # entries in the system image list are always wrong.
                line = "vendor/" + line
            if line != original:
                rewritten += 1
            if line and line not in seen:
                seen.add(line)
                new_lines.append(line)
        if not rewritten:
            continue

        zimages = glob.glob(
            os.path.join(product, "obj/KERNEL_OBJ/arch/*/boot/zImage"))
        if not zimages:
            raise SystemExit(
                "fix-restored-kernel-file-list: no kernel image for %s"
                % product)

        tmp = file_list + ".tmp"
        with open(tmp, "w", encoding="utf-8",
                  errors="surrogateescape") as f:
            for line in new_lines:
                f.write(line + "\n")
        os.replace(tmp, file_list)

        # file_list is newer than zImage after the old kernel recipe appended
        # to it; move both timestamps forward so the restored graph sees the
        # normalized list and leaves the kernel recipe alone.  zImage must be
        # strictly newer than its file-list input.
        now_ns = time.time_ns()
        os.utime(file_list, ns=(now_ns, now_ns))
        newer_ns = now_ns + 1_000_000_000
        for zimage in zimages:
            os.utime(zimage, ns=(newer_ns, newer_ns))

        print("fix-restored-kernel-file-list: normalized %d entries in %s; "
              "touched %s" % (rewritten, file_list, ", ".join(zimages)),
              flush=True)
        fixed += 1

    if not fixed:
        print("fix-restored-kernel-file-list: nothing to normalize", flush=True)


if __name__ == "__main__":
    main()
