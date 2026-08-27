# Lab 00: Explore the disposable kernel lab

## Goal

Understand the boundaries between Windows/WSL, the Docker controller, the QEMU virtual machine and the Ubuntu kernel that later exercises will crash.

## Why these boundaries exist

A Docker container shares the kernel of the Linux environment hosting it. WSL2 is also part of the developer workstation. Neither is the correct target for a deliberate kernel panic.

In this project:

```text
Windows 11
  ↓
Ubuntu WSL2 control shell
  ↓
Docker controller
  ↓
QEMU Ubuntu VM
  ↓
THIS guest kernel is the panic target
```

On native Linux, the same final two boundaries remain: Docker packages the tooling and QEMU supplies the disposable kernel.

## Exercise

Before starting the VM, inspect the host/controller environment:

```bash
make preflight
make doctor
```

Start the lab and open a guest shell:

```bash
make vm-start
make vm-wait
make vm-shell
```

Inside the guest, inspect:

```bash
uname -a
cat /proc/cmdline
cat /proc/version
ls /sys/module | head
cat /proc/modules | head
cat /proc/sys/kernel/sysrq
lspci
```

## Questions

1. Which kernel release is the QEMU guest running?
2. On Windows, how is that guest kernel different from the WSL2 kernel?
3. Which QEMU device model appears in `lspci`?
4. What is the difference between `/proc/modules` and `/sys/module`?
5. Why can the QEMU VM be safely panicked while Windows, WSL2 and the Docker controller remain alive?
6. Why does Windows use TCG in v0.1 while native Linux may use KVM?

## Success criteria

You can identify every execution boundary, explain which kernel is being debugged and explain why the crash command is fixed to the disposable guest.
