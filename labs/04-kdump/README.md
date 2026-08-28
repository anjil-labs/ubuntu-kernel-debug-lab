# Lab 04: Configure kdump

## Goal

Understand why kernel crash analysis needs preserved memory, not just text logs.

## Architecture

```text
normal kernel
    │ reserves crashkernel memory
    ▼
kernel panic
    │
    ▼
kexec into dump-capture kernel
    │
    ▼
original kernel memory exposed as /proc/vmcore
    │
    ▼
kdump/makedumpfile writes crash evidence
```

## Inspect the Ubuntu defaults

Before changing anything, open a guest shell:

```bash
make vm-shell
```

Ubuntu already supplies some of the configuration needed by this lab. Inspect
it before applying the tutorial settings:

```bash
sudo cat /etc/default/grub.d/50-cloudimg-settings.cfg
sudo cat /etc/default/grub.d/kdump-tools.cfg
```

The cloud image owns its normal boot command line and includes serial console
settings. The `kdump-tools` package owns the default `crashkernel=` sizing and
normally chooses the reservation from the amount of RAM in the machine.

GRUB reads the files in `/etc/default/grub.d/` in filename order. The lab uses a
later file for its debug command line. `kdump-tools.cfg` then appends the fixed
`crashkernel=` value.

This tutorial sets both areas manually. Keeping the values visible makes it
easier to understand what they do, change them and verify the result. A real
system may keep the distribution defaults or use values chosen for that
machine and workload.

Exit the guest shell:

```bash
exit
```

## Configure

```bash
make kdump-configure
make vm-reboot
make vm-wait
make verify
make vm-shell
```

The lab writes these debug boot arguments:

```text
console=tty1
console=ttyS0,115200n8
sysrq_always_enabled=1
crashkernel=512M
```

`console=tty1` keeps the normal virtual console. `console=ttyS0,115200n8` keeps
kernel output on the QEMU serial console. `sysrq_always_enabled=1` keeps Magic
SysRq available even if the runtime sysctl is changed. `crashkernel=512M`
reserves memory for the dump capture kernel.

The pinned kernel remains separate in
`/etc/default/grub.d/98-kernel-debug-lab-kernel.cfg`. The lab debug arguments
are in `/etc/default/grub.d/99-kernel-debug-lab-debug.cfg`. Ubuntu's
`/etc/default/grub.d/kdump-tools.cfg` remains the owner of `crashkernel=`.

Inside the guest, check the configuration that produced the boot command line:

```bash
sudo grep -H '^GRUB_' \
    /etc/default/grub.d/50-cloudimg-settings.cfg \
    /etc/default/grub.d/98-kernel-debug-lab-kernel.cfg \
    /etc/default/grub.d/99-kernel-debug-lab-debug.cfg \
    /etc/default/grub.d/kdump-tools.cfg
```

Then check what the running kernel actually received:

```bash
cat /proc/cmdline
sudo grep -i crash /proc/iomem
sudo kdump-config show
systemctl status kdump-tools --no-pager
```

Do not stop at a service status of `active`. Check that `/proc/cmdline` has one
`crashkernel=512M` argument, `/proc/iomem` contains a `Crash kernel` region and
`kdump-config show` reports `ready to kdump`.

### Side quest: change the crashkernel reservation

The fixed value is there to make the setting easy to experiment with. Edit:

```bash
sudoedit /etc/default/grub.d/kdump-tools.cfg
```

Check the `crashkernel suggested size` from `sudo kdump-config show`. Change
`crashkernel=512M` to another value above that suggestion, such as `768M` on
this VM. Then:

```bash
sudo update-grub
sudo reboot
```

After the guest returns, compare:

```bash
cat /proc/cmdline
sudo grep -i crash /proc/iomem
sudo kdump-config show
```

Restore `crashkernel=512M`, run `sudo update-grub` and reboot before continuing
with the main exercise.

## Exercise

Once those checks pass, repeat the controlled panic from Lab 03 and inspect
`/var/crash` after recovery.

## Success criteria

The pinned lab kernel must still be running and `crashkernel=512M` must appear
once on the kernel command line. A `Crash kernel` memory region must be
reserved and kdump must report itself ready.

A panic should then create evidence for later analysis. Dump filenames vary
with the Ubuntu/kdump setup, so the exercise finds the files instead of
assuming one fixed path.
