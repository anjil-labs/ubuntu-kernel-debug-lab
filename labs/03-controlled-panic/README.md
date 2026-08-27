# Lab 03: Trigger and capture a controlled panic

## Goal

Generate a real kernel panic in the disposable QEMU guest and preserve the console evidence without affecting the Docker host.

## Before you start

Confirm the VM is disposable:

```bash
make verify
```

Follow the serial log:

```bash
make serial
```

In a second terminal, trigger the lab panic:

```bash
make panic
```

The SSH connection will disappear. That is expected. The guest is configured to reboot after a short delay.

After it becomes reachable again:

```bash
make vm-wait
make collect
```

## Investigate

From `artifacts/serial.log`, identify:

1. the text stating that the kernel is panicking
2. the active CPU/PID/task
3. the stack frames around the SysRq trigger path
4. the reboot/startup boundary after the panic

Then inspect the previous boot:

```bash
make vm-shell
journalctl -b -1 -k --no-pager | less
```

## Why this comes before kdump

Start with the limits of console and log evidence. Lab 04 then adds a second capture mechanism: a memory dump produced by kdump.

## Success criteria

- the host and Docker controller remain healthy
- the guest panics and reboots
- the panic is visible in `artifacts/serial.log`
- evidence can be collected after recovery
