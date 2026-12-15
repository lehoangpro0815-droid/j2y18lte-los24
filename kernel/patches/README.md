# Kernel patches

Patches that are applied to the kernel tree before building (the workflow runs
`git apply` on `kernel/patches/*.patch` in the source tree).

| Patch | Why |
|---|---|
| `0002-rndis-ipa-fix-trace-include-path.patch` | `rndis_ipa_trace.h` sets `TRACE_INCLUDE_PATH .`, which `include/trace/define_trace.h` expands to `./rndis_ipa_trace.h` and resolves from the kernel root, so `rndis_ipa.o` could not compile. Point it at the real directory instead of dropping USB RNDIS/IPA tethering. |
| `0001-bpf-verifier-print-bpf-insn-type.patch` | Samsung's `kernel/bpf/verifier.c` is a 3.18 file with one function copied from 4.1 (`print_bpf_insn`), which refers to `struct bpf_verifier_env` and `env->allow_ptr_leaks`. Neither exists here, so the file cannot compile once `CONFIG_BPF_SYSCALL` is enabled - which is exactly what this port turns on. Rename the parameter back to the tree's own `struct verifier_env` and add the field the print path reads. |

Nothing else is patched. The rest of the Android 17 gap is handled by
`android17.fragment` (Kconfig) and by the userspace patches in `patches/`.
