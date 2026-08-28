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

## Configure

```bash
make kdump-configure
make vm-reboot
make vm-wait
make verify
make vm-shell
```

`make verify` checks that the pinned lab kernel is still running after the
kdump configuration reboot.

Kernel selection and kdump boot arguments use separate GRUB configuration
files. This prevents one setting from overwriting the other.

Inside the guest:

```bash
cat /proc/cmdline
kdump-config show
systemctl status kdump-tools --no-pager
```

Do not stop at a service status of "active". Check that the running kernel has a `crashkernel=` reservation and that kdump reports itself ready.

## Exercise

Once those checks pass, repeat the controlled panic from Lab 03 and inspect `/var/crash` after recovery.

## Success criteria

The pinned lab kernel must still be running and crashkernel memory must be
reserved. kdump must report itself ready.

A panic should then create evidence for later analysis. Dump filenames vary
with the Ubuntu/kdump setup, so the exercise finds the files instead of
assuming one fixed path.
