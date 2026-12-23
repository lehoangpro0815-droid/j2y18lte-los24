#!/usr/bin/env python3
"""Recreate the depfiles that ninja deleted when run without -d keepdepfile.

A restored checkpoint has .ninja_log and .ninja_deps, but the previous direct
ninja runs were not given -d keepdepfile, so every generated .d file was
removed after ninja read it.  Soong declares the .d path as an output of the
edge, so a missing .d makes ninja mark that edge dirty and rebuild everything
downstream.  Recreate each missing .d as an empty file with the mtime the
edge recorded in .ninja_log: rules with deps=gcc load their dependencies from
.ninja_deps rather than from the .d contents, and the recorded mtime keeps
the output considered up to date.

Usage: restore-depfiles.py <ninja-log>
"""

import os
import sys


def main():
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    log_path = sys.argv[1]
    # .ninja_log is append-only and an output may have several entries from
    # different runs; the last one is the current one.
    latest = {}
    with open(log_path, "rb") as f:
        first = f.readline()
        if not first.startswith(b"# ninja log v"):
            raise SystemExit("%s: not a ninja log" % log_path)
        for raw in f:
            parts = raw.rstrip(b"\n").split(b"\t")
            if len(parts) < 5:
                continue
            output = parts[3]
            if not output.endswith(b".d"):
                continue
            try:
                latest[output] = int(parts[2])
            except ValueError:
                continue
    created = present = skipped = 0
    for output, mtime in latest.items():
        path = os.fsdecode(output)
        if os.path.lexists(path):
            present += 1
            continue
        parent = os.path.dirname(path)
        if (parent and not os.path.isdir(parent)) or mtime <= 0:
            skipped += 1
            continue
        try:
            with open(path, "wb"):
                pass
            os.utime(path, ns=(mtime, mtime))
            created += 1
        except OSError as e:
            print("restore-depfiles: failed %s: %s" % (path, e), flush=True)
            skipped += 1
    print("restore-depfiles: %d created, %d already present, %d skipped"
          % (created, present, skipped), flush=True)


if __name__ == "__main__":
    main()
