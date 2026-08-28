# Source notes and attribution

Project implementation and exercises written by Anjil Alyas. External references are kept here instead of repeated in every source file.

## OneUptime kernel panic article

OneUptime's **“How to Debug Kernel Panics on Ubuntu”** (2 March 2026) was one of the starting references for the first set of topics: panic anatomy, serial capture, kdump, previous boot logs, call traces, symbol decoding, `crash`, Magic SysRq and driver investigation.

The repository does not copy the article as tutorial text. The Docker/QEMU lab design, scripts, safety controls and exercises are implemented specifically for this project.

Source:

- https://oneuptime.com/blog/post/2026-03-02-how-to-debug-kernel-panics-on-ubuntu/view

## Serial console

OneUptime's serial console guide describes connecting to a physical serial
device with tools such as `screen` or `minicom`. The equivalent here is an
emulated QEMU serial port. A Unix socket provides the interactive path and QEMU
keeps a persistent log of the character stream.

The QEMU character device documentation is the reference for the socket and
logging behaviour. systemd documentation is the reference for the serial getty.

- https://oneuptime.com/blog/post/2026-03-02-how-to-configure-serial-console-access-on-ubuntu/view
- https://www.qemu.org/docs/master/system/invocation.html
- https://manpages.ubuntu.com/manpages/noble/man8/systemd-getty-generator.8.html

## kdump and Linux kernel behaviour

The kdump explanations and exercises are checked against Ubuntu Server and upstream Linux kernel documentation. These are the preferred sources where a tutorial or blog differs from current kernel behaviour.

- https://documentation.ubuntu.com/server/how-to/software/kernel-crash-dump/
- https://docs.kernel.org/admin-guide/kdump/kdump.html
- https://manpages.ubuntu.com/manpages/noble/man8/makedumpfile.8.html

## Debug symbols and crash analysis

Ubuntu's debug symbol documentation is the reference for the `ddebs.ubuntu.com`
repository and `-dbgsym` packages. The `crash` manual is the command reference
for post-mortem analysis.

- https://wiki.ubuntu.com/Debug%20Symbol%20Packages
- https://manpages.ubuntu.com/manpages/noble/man8/crash.8.html

## Host and virtualisation setup

The Windows setup follows Docker Desktop's WSL2 guidance and Microsoft's WSL documentation. QEMU documentation is the reference for QEMU behaviour and command line options.

- https://docs.docker.com/desktop/features/wsl/
- https://learn.microsoft.com/windows/wsl/
- https://www.qemu.org/documentation/

## Adding future sources

Add future external explanations, examples or implementations here or beside the relevant lab. If source code is copied or adapted, keep the attribution and licence terms required by that source.
