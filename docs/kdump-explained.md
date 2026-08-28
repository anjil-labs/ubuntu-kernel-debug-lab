# kdump explained

`kdump` preserves a crashed kernel's memory by reserving memory at boot for a
small dump kernel. When the normal kernel panics, `kexec` transfers control to
that capture kernel instead of performing a normal firmware reboot. The
capture kernel can then read the previous kernel's memory through
`/proc/vmcore` and write a dump to durable storage.

## Why `crashkernel=` matters

The capture kernel needs memory that the first kernel cannot use. The
`crashkernel=` kernel parameter reserves that memory during normal boot.
Installing `kdump-tools` on its own is not enough.

Ubuntu's `kdump-tools` package normally manages the parameter through
`/etc/default/grub.d/kdump-tools.cfg`. Current Ubuntu defaults can choose a
different reservation for different amounts of RAM.

The tutorial uses a fixed `crashkernel=512M` value instead. This keeps the
setting visible and reproducible while learning how GRUB configuration becomes
a kernel command line and then a reserved memory region. A production system
should use a reservation suitable for its kernel, hardware and workload.

## Serial output and SysRq

Ubuntu cloud images normally include serial console settings in
`/etc/default/grub.d/50-cloudimg-settings.cfg`. The lab sets its serial console
arguments again in a later lab specific GRUB file. This makes the settings used
for kernel debugging visible rather than relying on an image default.

The lab also enables Magic SysRq at boot and through sysctl. The boot setting
keeps the facility available even if the runtime sysctl is changed. The sysctl
shows the normal runtime control used on systems without that boot override.

## Matching symbols

A memory dump contains addresses and kernel data structures. Useful crash
analysis requires symbols that match the exact kernel build that created the
dump. Mixing a `vmcore` with a different `vmlinux` can produce misleading or
unusable analysis.

## Flattened and analysis-ready dumps

Ubuntu `kdump-tools` may use `makedumpfile -F` while saving a crash. `-F`
produces a flattened stream intended for transport rather than direct analysis.
The file can still contain a compressed and filtered kdump image. The
flattened wrapper must be rearranged first.

The equivalent manual conversion is:

```bash
makedumpfile -R vmcore < dump.<timestamp>
```

The lab performs that conversion in the controller after exporting the original
dump from the guest. Both files are retained. This keeps the original crash
evidence and provides a separate `vmcore` for analysis.
