# kdump explained

`kdump` preserves a crashed kernel's memory by reserving memory at boot for a small dump kernel. When the production kernel panics, `kexec` transfers control to that capture kernel instead of performing a normal firmware reboot. The capture kernel can then read the previous kernel's memory through `/proc/vmcore` and write a dump to durable storage.

## Why `crashkernel=` matters

The capture kernel needs memory that the first kernel cannot use. The `crashkernel=` kernel parameter reserves that memory during normal boot. Installing `kdump-tools` on its own is not enough.

## Matching symbols

A memory dump contains addresses and kernel data structures. Useful crash analysis requires symbols that match the exact kernel build that created the dump. Mixing a `vmcore` with a different `vmlinux` can produce misleading or unusable analysis.
