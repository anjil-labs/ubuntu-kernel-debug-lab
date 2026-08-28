# Lab 02: Use the serial console as an out-of-band path

## Goal

Use the guest serial console independently of SSH and compare the two access
paths. Keep the serial log as evidence that survives a guest kernel failure.

## Exercise

In terminal 1:

```bash
make serial
```

The connection is interactive. Once the guest shell is available, run:

```bash
hostname
whoami
tty
uname -r
```

`tty` should report:

```text
/dev/ttyS0
```

In terminal 2:

```bash
make vm-shell
tty
```

The SSH session normally uses a pseudo terminal under `/dev/pts/` rather than
the guest serial device.

The two paths are different:

```text
                         +--> artifacts/serial.log
                         |
guest ttyS0 <--> QEMU serial backend <--> make serial

guest network <--> sshd <--> make vm-shell
```

QEMU uses a Unix socket for the interactive serial connection. The same QEMU
character backend writes the persistent log. QEMU supports two-way socket
character devices and a `logfile` option on character backends.

Press `Ctrl+]` in terminal 1 to disconnect the serial client. The VM keeps
running. Reattach with:

```bash
make serial
```

Follow the retained serial evidence without an interactive connection:

```bash
make serial-log
```

The serial path can show boot and panic output when the network or `sshd` is
not usable. The log remains available after the guest kernel has failed.

## Questions

1. Why can a serial console remain useful when SSH is unavailable?
2. What is the difference between `/dev/ttyS0` and an SSH pseudo terminal?
3. Why keep `artifacts/serial.log` when an interactive serial console exists?
4. Which QEMU options in `vm/start.sh` create the socket and persistent log?
5. Why is serial autologin acceptable for this disposable VM but unsuitable
   as a production default?

## Success criteria

You can use the serial console interactively, disconnect and reattach without
stopping the guest, and explain why serial access is a separate diagnostic path
from SSH.
