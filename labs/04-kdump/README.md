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
make vm-shell
```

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

A panic creates evidence for later analysis. Dump filenames vary with the Ubuntu/kdump setup, so the exercise finds the files instead of assuming one fixed path.
