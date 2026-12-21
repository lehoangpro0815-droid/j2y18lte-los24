#!/usr/bin/env python3
"""Drop checked-out repo projects that the requested ninja target never uses.

The full LineageOS 24 tree is ~104 GiB; after the pre-analysis prune the
systemimage build still only has ~20 GiB free, and out/ fills that before the
build ends (the hosted runner then dies with "lost communication").  Soong
has already generated the complete ninja graph before this runs, so any repo
project whose files never appear in the target's declared inputs or in any
command reachable from the target can be removed.

Usage: prune-unused-projects.py <ninja> <ninja-file> <target> [extra-target...]
Run from the source root.  The repo manifest generated during sync is expected
at /tmp/manifest.xml.
"""

import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET


# Projects used by the workflow itself or by make-style recursive builds
# rather than by files declared in the ninja graph.
ALWAYS_KEEP = (
    "build/make",
    "build/soong",
    "build/blueprint",
    "device/samsung",
    "kernel/samsung",
    "prebuilts/build-tools",   # the ninja binary running this build
    # soong_ui.bash bootstraps soong_ui/mk2rbc/rbcrun/release-config with
    # microfactory on every invocation and scans these Go pkg-paths even
    # when the binaries are already up to date.  They are not ninja inputs.
    "prebuilts/go",            # GOROOT for microfactory/go
    "prebuilts/bazel/common/proto",
    "external/golang-protobuf",  # google.golang.org/protobuf
    "external/starlark-go",    # go.starlark.net -> rbcrun, soong_ui
    # htmlnotice reads license text paths from metadata instead of declaring
    # them as ninja inputs; the mainline runtime SDK licenses live here.
    "prebuilts/runtime",
    "vendor/samsung",
)


def ancestors(path):
    parts = path.split("/")
    return {"/".join(parts[:i]) for i in range(1, len(parts) + 1)}


# htmlnotice reads license text paths out of license metadata, so those files
# are never ninja inputs and a graph-driven prune cannot see them.  Keep any
# file/directory that looks like a license text when dropping a project.
LICENSE_PREFIXES = ("notice", "license", "licence", "copying", "copyright")
LICENSE_DIRS = ("licenses", "license", "licences", "licence")


def is_license_path(parts, name):
    low = name.lower()
    if any(low.startswith(p) for p in LICENSE_PREFIXES):
        return True
    return any(part.lower() in LICENSE_DIRS for part in parts)


def remove_project(path):
    """Delete a project but keep its license text files.

    Returns True if the directory existed.
    """
    if not os.path.isdir(path) or os.path.islink(path):
        return False
    for dirpath, dirnames, filenames in os.walk(path, topdown=False):
        for name in filenames:
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, path).split(os.sep)
            if is_license_path(rel[:-1], name):
                continue
            try:
                os.unlink(full)
            except FileNotFoundError:
                pass
        for name in dirnames:
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, path).split(os.sep)
            if is_license_path(rel[:-1], name):
                continue
            try:
                if os.path.islink(full):
                    os.unlink(full)
                else:
                    os.rmdir(full)
            except OSError:
                # Still holds a kept license file, so leave the directory.
                pass
    return True


def remove_list(list_path):
    cwd = os.path.realpath(os.getcwd()) + os.sep
    keep = ALWAYS_KEEP
    removed = kept = 0
    with open(list_path) as f:
        for line in f:
            p = line.strip()
            if not p or p.startswith("/") or ".." in p.split("/"):
                continue
            if any(p == k or k.startswith(p + "/") or p.startswith(k + "/")
                   for k in keep):
                print("keep %s" % p)
                kept += 1
                continue
            real = os.path.realpath(p)
            if not real.startswith(cwd):
                print("skip %s (outside source root)" % p)
                continue
            if remove_project(p):
                removed += 1
    print("remove-list: removed contents of %d projects, kept %d bootstrap projects"
          % (removed, kept), flush=True)


def main():
    if len(sys.argv) == 2 and sys.argv[1] == "--keep-list":
        print("\n".join(ALWAYS_KEEP))
        return
    if len(sys.argv) == 3 and sys.argv[1] == "--remove-list":
        remove_list(sys.argv[2])
        return
    if len(sys.argv) < 4:
        raise SystemExit("usage: %s <ninja> <ninja-file> <target> [...]" % sys.argv[0])
    ninja, ninja_file = sys.argv[1:3]
    targets = sys.argv[3:]
    cwd = os.getcwd()
    cwd_b = cwd.encode()

    root = ET.parse("/tmp/manifest.xml").getroot()
    projects = set()
    for p in root.findall("project"):
        path = (p.get("path") or p.get("name") or "").strip("/")
        if path and not path.startswith("/") and ".." not in path.split("/"):
            projects.add(path)
    # Copied in by the workflow rather than checked out via the manifest.
    projects.update({"device/samsung/j2y18lte",
                     "device/samsung/msm8917-common",
                     "vendor/samsung/j2y18lte",
                     "vendor/samsung/msm8917-common"})

    needed = set()
    for p in projects:
        if any(p == k or p.startswith(k + "/") for k in ALWAYS_KEEP):
            needed |= ancestors(p) & projects

    def mark(raw):
        tok = raw.strip()
        if not tok:
            return
        # Strip option/key prefixes first, so -I/abs/path and --foo=/abs/path
        # still get checked against the source root.
        while tok:
            for pre in (b"-isystem", b"-iquote", b"-idirafter", b"-include",
                        b"-I", b"-L", b"-B", b"-Wl,", b"-Wp,", b"--sysroot="):
                if tok.startswith(pre):
                    tok = tok[len(pre):]
                    break
            else:
                break
        if tok.startswith(cwd_b + b"/"):
            tok = tok[len(cwd_b) + 1:]
        elif tok.startswith(b"/"):
            return
        while tok.startswith(b"./"):
            tok = tok[2:]
        if tok.startswith(b"../"):
            return
        tok = tok.rstrip(b".,;:'\"()[]{}")
        if b"$" in tok or b"*" in tok:
            return
        parts = tok.decode("utf-8", "replace").split("/")
        for i in range(1, len(parts) + 1):
            prefix = "/".join(parts[:i])
            if prefix in projects:
                needed.add(prefix)

    def run_ninja(tool):
        return subprocess.Popen([ninja, "-f", ninja_file] + tool + targets,
                                stdout=subprocess.PIPE)

    inputs = 0
    proc = run_ninja(["-t", "inputs"])
    for line in proc.stdout:
        inputs += 1
        mark(line.strip())
    rc = proc.wait()
    if rc != 0:
        raise SystemExit("ninja -t inputs failed with %d" % rc)

    token_re = re.compile(rb"[A-Za-z0-9_./+$-]+/[A-Za-z0-9_./+$-]+")
    commands = 0
    proc = run_ninja(["-t", "commands"])
    for line in proc.stdout:
        commands += 1
        for tok in token_re.findall(line):
            mark(tok)
    rc = proc.wait()
    if rc != 0:
        raise SystemExit("ninja -t commands failed with %d" % rc)

    # Never remove an ancestor directory of something that is needed (repo
    # projects can theoretically be nested, e.g. cts/libs/json).
    protected = set()
    for p in needed:
        protected |= ancestors(p)
    # Compute the full prune set, even for projects already deleted before a
    # checkpoint restore, so /tmp/pruned-projects.txt still lists them for the
    # next resume's pre-restore deletion.
    prune = sorted((p for p in projects if p not in protected),
                   key=lambda p: (p.count("/"), p))

    before = shutil.disk_usage(cwd).free
    print("prune: %d projects, %d input files, %d commands, "
          "%d projects referenced, %d to remove (targets: %s)"
          % (len(projects), inputs, commands, len(needed), len(prune),
             " ".join(targets)), flush=True)
    cwd_real = os.path.realpath(cwd) + os.sep
    removed = 0
    for p in prune:
        real = os.path.realpath(p)
        if not real.startswith(cwd_real):
            print("prune: skipping %s (outside source root)" % p)
            continue
        if remove_project(p):
            removed += 1
    after = shutil.disk_usage(cwd).free
    print("prune: removed %d projects, freed %.1f GiB (free %.1f GiB)"
          % (removed, (after - before) / 2**30, after / 2**30), flush=True)
    # On resume the pruner runs once in the restore step and again in Build;
    # the second run finds nothing to remove.  Keep the first run's list.
    if prune:
        with open("/tmp/pruned-projects.txt", "w") as f:
            f.write("\n".join(prune) + "\n")


if __name__ == "__main__":
    main()
