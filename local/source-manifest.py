#!/usr/bin/env python3
"""Hash source files in a checkpoint and restore source mtimes on resume.

A build checkpoint restores out/ with its original mtimes, but a fresh
`repo sync` gives every source file the current time.  Ninja would therefore
consider every object stale.  We save a content manifest next to out/; on
resume, source files whose content is unchanged are backdated so ninja keeps
the restored objects, while modified or new files keep the current time so
ninja rebuilds everything that depends on them.

Directories are backdated too: some rules list a source directory (for
example bindgen inputs) rather than individual files, and a fresh sync gives
those directories the current time.

Usage:
  source-manifest.py write <source-root> <manifest>
  source-manifest.py restore-mtimes <source-root> <manifest>
"""

import hashlib
import multiprocessing
import os
import sys
import time

ROOT = b""
OLD_NS = 1577836800 * 1_000_000_000  # 2020-01-01T00:00:00Z
# out/ is saved in the checkpoint tar; .repo and the workflow's own logs are
# not build inputs and would only bloat the manifest.
EXCLUDE_TOP = {b"out", b".repo", b"build.log", b"soong.log", b"sync.log",
               b"patch-apply.log"}
BATCH = 64
CHUNK = 1 << 20


def iter_files(root):
    """Yield relative paths (bytes) of regular files and symlinks."""
    root = os.fsencode(root)
    for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
        rel_dir = os.path.relpath(dirpath, root)
        kept = []
        for d in dirnames:
            if d == b".git" or (rel_dir == b"." and d in EXCLUDE_TOP):
                continue
            full = os.path.join(dirpath, d)
            rel = d if rel_dir == b"." else rel_dir + b"/" + d
            if os.path.islink(full):
                # os.walk does not descend into directory symlinks, but the
                # link itself (and its target path) must still be hashed.
                yield rel
            else:
                kept.append(d)
        dirnames[:] = kept
        for name in filenames:
            if (rel_dir == b"." and name in EXCLUDE_TOP) or name == b".git":
                continue
            if name in (b".checkpoint-source.sha1",
                        b".checkpoint-source.sha1.tmp"):
                continue
            full = os.path.join(dirpath, name)
            rel = name if rel_dir == b"." else rel_dir + b"/" + name
            if os.path.islink(full):
                yield rel
            elif os.path.isfile(full):
                yield rel


def digest_one(rel):
    full = os.path.join(ROOT, rel)
    h = hashlib.sha1()
    if os.path.islink(full):
        h.update(b"L")
        h.update(os.readlink(full))
    else:
        h.update(b"F")
        with open(full, "rb") as f:
            while True:
                block = f.read(CHUNK)
                if not block:
                    break
                h.update(block)
    return h.hexdigest().encode(), rel


def digest_batch(rels):
    return [digest_one(rel) for rel in rels]


def init_worker(root):
    global ROOT
    ROOT = root


def hashes(root, files):
    workers = min(4, os.cpu_count() or 1)
    batches = [files[i:i + BATCH] for i in range(0, len(files), BATCH)]
    if not batches:
        return
    with multiprocessing.Pool(workers, initializer=init_worker,
                              initargs=(os.fsencode(root),)) as pool:
        for result in pool.imap_unordered(digest_batch, batches):
            for item in result:
                yield item


def read_manifest(path):
    data = open(path, "rb").read()
    parts = data.split(b"\0")
    out = {}
    for i in range(0, len(parts) - 1, 2):
        out[parts[i + 1]] = parts[i]
    return out


def write_cmd(root, manifest):
    files = sorted(iter_files(root))
    tmp = manifest + ".tmp"
    n = 0
    with open(tmp, "wb") as f:
        for digest, rel in hashes(root, files):
            f.write(digest)
            f.write(b"\0")
            f.write(rel)
            f.write(b"\0")
            n += 1
    os.replace(tmp, manifest)
    print("source-manifest: wrote %d files" % n, flush=True)


def backdate_dirs(root, keep_current):
    """Backdate all source directories except ancestors of changed files."""
    root_b = os.fsencode(root)
    keep = set()
    for rel in keep_current:
        parts = rel.split(b"/")[:-1]
        for i in range(1, len(parts) + 1):
            keep.add(b"/".join(parts[:i]))
    old = changed = 0
    for dirpath, dirnames, _ in os.walk(root_b, followlinks=False):
        rel_dir = os.path.relpath(dirpath, root_b)
        kept = []
        for d in dirnames:
            rel = d if rel_dir == b"." else rel_dir + b"/" + d
            if d == b".git" or (rel_dir == b"." and d in EXCLUDE_TOP):
                continue
            full = os.path.join(dirpath, d)
            if os.path.islink(full):
                continue
            kept.append(d)
            if rel in keep:
                changed += 1
                continue
            try:
                os.utime(full, ns=(OLD_NS, OLD_NS))
                old += 1
            except OSError:
                pass
        dirnames[:] = kept
    print("source-manifest: %d directories backdated, %d kept current"
          % (old, changed), flush=True)


def restore_cmd(root, manifest):
    old = read_manifest(manifest)
    files = sorted(iter_files(root))
    now_ns = time.time_ns()
    unchanged = changed = 0
    changed_files = []
    for digest, rel in hashes(root, files):
        full = os.path.join(os.fsencode(root), rel)
        if old.get(rel) == digest:
            target_ns = OLD_NS
            unchanged += 1
        else:
            target_ns = now_ns
            changed += 1
            changed_files.append(rel)
            if changed <= 20:
                print("source-manifest: changed/new %s"
                      % rel.decode("utf-8", "replace"), flush=True)
        try:
            os.utime(full, ns=(target_ns, target_ns), follow_symlinks=False)
        except (OSError, NotImplementedError):
            pass
    backdate_dirs(root, changed_files)
    print("source-manifest: %d unchanged backdated, %d changed/new kept current"
          % (unchanged, changed), flush=True)


def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    cmd, root, manifest = sys.argv[1:4]
    if cmd == "write":
        write_cmd(root, manifest)
    elif cmd == "restore-mtimes":
        restore_cmd(root, manifest)
    else:
        raise SystemExit("unknown command: %s" % cmd)


if __name__ == "__main__":
    main()
