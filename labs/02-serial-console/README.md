# Lab 02: Treat the serial console as evidence

## Goal

Observe kernel output independently of SSH. A panic can terminate the network session before the most useful diagnostic text reaches an interactive terminal.

## Exercise

In terminal 1:

```bash
make serial
```

In terminal 2:

```bash
make vm-shell
sudo dmesg -w
```

Compare what you can observe through the guest session with what is retained in `artifacts/serial.log`.

## Questions

1. Why is a serial channel valuable during early boot?
2. Why is an SSH transcript an unreliable sole source for a panic?
3. Which QEMU option in `vm/start.sh` creates this evidence stream?

## Success criteria

You can explain why diagnostic capture must survive failure of the system path being investigated.
