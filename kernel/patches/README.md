# Kernel patches

Patches that are applied to the kernel tree before building (the workflow runs
`git apply` on `kernel/patches/*.patch` in the source tree).

| Patch | Why |
|---|---|
| `0002-fix-trace-include-paths.patch` | `rndis_ipa_trace.h` and the two `ipa_trace.h` files set `TRACE_INCLUDE_PATH .` at the bottom of the header. `include/trace/define_trace.h` turns that into `./<file>.h` and resolves it relative to `include/trace/`, where the file does not exist, so `rndis_ipa.o` and `ipa.o` could not compile. This tree does not add `-I$(srctree)/$(src)`, so the fix is to point `TRACE_INCLUDE_PATH` at the real directory (relative to `include/trace/`) in all three headers, instead of dropping USB RNDIS/IPA tethering. The old patch put the define at the top of the file, where the header's own trailing `#undef`/`#define` overwrote it. |
| `0001-bpf-verifier-print-bpf-insn-type.patch` | Samsung's `kernel/bpf/verifier.c` is a 3.18 file with one function copied from 4.1 (`print_bpf_insn`), which refers to `struct bpf_verifier_env` and `env->allow_ptr_leaks`. Neither exists here, so the file cannot compile once `CONFIG_BPF_SYSCALL` is enabled - which is exactly what this port turns on. Rename the parameter back to the tree's own `struct verifier_env` and add the field the print path reads. |

Nothing else is patched. The rest of the Android 17 gap is handled by
`android17.fragment` (Kconfig) and by the userspace patches in `patches/`.

| `0003-gadget-dba-export-own-include-dirs.patch` | `drivers/usb/gadget/android.c` includes `function/f_midi.c`, which asks for `"u_f.h"`; that header is one level up in `drivers/usb/gadget/`, but the gadget Makefile only exports `udc/` and `function/`, so USB MIDI (enabled by `CONFIG_SND_RAWMIDI` through `CONFIG_SND_USB_AUDIO`) cannot compile. In the same way `msm_dba.c` includes `<msm_dba_internal.h>` while its Makefile exports no include directory (`CONFIG_MSM_DBA=y` in `j2y18lte_defconfig`). Add the two missing `-I` flags; no code or configuration is changed. |
