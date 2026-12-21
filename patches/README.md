# Framework patches

The upstream LineageOS 24.0 tree assumes a Treble device with a 64-bit kernel,
binderfs, eBPF, APEX and vendor HALs that were updated for Android 17.  This
handset has none of that: **32-bit armv7 kernel (3.18.120), no vendor partition,
Android 7.1.1 HALs**.  The patches in this directory teach the framework to
accept that - they are the same class of changes the Galaxy S2 (i9100) port
needs, and they come from there.

Source: <https://github.com/rINanDO/galaxys2-patches>, directory `LOS-24.0/`
(180 patches, updated 2026-12-14).  Every patch keeps its original author,
commit message and `Signed-off-by` line; `import-s2.sh` only copies files.

## What each group is for

| Repo | Patches | Why it is needed here |
|---|---|---|
| `bionic` | 11 | Dynamic `SHIM_LIBS` (bionic 15 dropped `TARGET_LD_SHIM_LIBS`), per-process target SDK override for 7.1.1 blobs, pre-P mutex behaviour, `close_range`/`MADV_WIPEONFORK` fallbacks (kernel 3.18 has neither), `inaddr.h` |
| `build/make` | 5 | Uncompressed APEX, old kernel header handling, link-type errors as warnings |
| `build/soong` | 3 | **Disable Treble** (no vendor partition), fsgen without a vendor image |
| `device/lineage/sepolicy` | 3 | Revert the removal of legacy **camera HAL1**, GNSS and Wi-Fi labels |
| `system/bpf`, `system/zygote` | 6 | Run without the eBPF programs Android 12+ assumes |
| `packages/modules/NetworkStack`, `Connectivity`, `Wifi`, `system/netd`, `DnsResolver` | 44 | Traffic accounting / tethering / DNS on a kernel without Android's eBPF backports |
| `frameworks/base`, `av`, `native`, `opt/telephony` | 67 | Old-vendor compatibility (SDK overrides, legacy HALs, codec list) |
| `hardware/ril`, `hardware/libhardware_legacy`, `hardware/lineage/interfaces` | 15 | Legacy RIL for the 7.1.1 Samsung radio blobs, legacy Wi-Fi HAL |
| `hardware/qcom-caf/common` | 1 (local) | Not from rINanDO: fix the `%ld` format specifier for 64-bit `sizeInBytes` in the memtrack kgsl debug log, which fails `-Werror,-Wformat` on 32-bit armv7 |
| `hardware/qcom-caf/msm8953/media` | 1 (local) | Not from rINanDO: keep the LineageOS 24.0 venc/vdec HAL compiling against the Samsung 3.18 UAPI (ION guard/pointer layout, missing CAF 4.9 V4L2 aliases) |
| `system/core`, `vold`, `sepolicy`, `linkerconfig`, `libhwbinder`, `lmkd` | 17 | Old-kernel mount/`lmkd`/linker behaviour, no vendor partition |
| `external/erofs-utils` | 1 | Static `fsck.erofs` for APEX verification |
| `vendor/lineage` | 5 | Build glue for non-Treble devices |
| `art`, `external/perfetto` | 2 | Make the `memfd_create()` version check conditional, so the same images also run on kernels without a backport; kernel 3.18 has the syscall, so this is a harmless no-op here |
| `bootable/recovery`, `packages/apps/{FMRadio,Messaging,SetupWizard,Updater}` | 5 | The remaining i9100 patches (uncrypt arguments for TWRP, SIM display-name crash, 3-button navigation, low-RAM Updater, Si4709 FM vendor). Kept so this tree carries the **complete** `LOS-24.0` set from the S2 repository; they are not required to boot the system image |

## Usage

```bash
./import-s2.sh          # one-off: copy the patch files next to this README
./apply.sh ../source    # git am --3way in every repository listed in repos.map
./revert.sh ../source   # undo (git am --abort / git reset --hard to the sync point)
```

`apply.sh` prints one line per repository and leaves a failed repository in the
middle of `git am` on purpose, so the conflict can be fixed by hand.
`repos.map` is the list of `<path in tree><TAB><directory here>`; delete a line
to drop a whole group.

**Expect pruning.**  All 180 patches are imported; on the first successful
build some groups will turn out to be unnecessary for a 3.18 kernel (the S2
kernel is 3.0).  Removing a line from `repos.map` and re-running `./setup.sh`
is the way to test that.
