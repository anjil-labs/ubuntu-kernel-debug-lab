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

Create the disposable VM and its cloud-init seed:

```bash
make setup
```

The lab pins `6.8.0-124-generic` so later crash dumps can be matched to the exact debug symbols used by the analysis lab.

Start the VM:

```bash
make vm-start
```

### Side quest: attach to the serial console

Open a second WSL terminal in the repository:

```bash
cd ~/src/ubuntu-kernel-debug-lab
make serial
```

Leave it open while the VM boots. This is a bidirectional serial connection to
the guest `ttyS0`, not a log viewer. QEMU exposes the serial device through a
Unix socket and records the same channel in `artifacts/serial.log`.

The disposable guest uses serial autologin for the `lab` user. This avoids
storing a reusable password in the repository. A production serial console
should use the normal authentication policy for that system.

Once the shell is available, try:

```bash
hostname
whoami
tty
uname -r
```

The terminal should report `/dev/ttyS0`. Press `Ctrl+]` to disconnect from the
serial console without stopping the VM.

To follow the retained serial evidence without attaching interactively:

```bash
make serial-log
```

Back in the first terminal, wait for provisioning to finish:

```bash
make vm-wait
```

The first run may reboot the guest once after cloud-init installs the pinned kernel. `make vm-wait` does not report the VM as ready until that kernel is running.

Open a guest shell:

```bash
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
7. Why does this lab pin the guest kernel instead of always booting the newest package?
8. What can the serial console show when SSH is unavailable?
9. Why does the lab keep a serial log as well as an interactive console?

## Success criteria

You can identify every execution boundary, explain which kernel is being debugged and explain why the crash command is fixed to the disposable guest.
