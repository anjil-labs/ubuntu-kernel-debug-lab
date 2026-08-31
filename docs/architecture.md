# Architecture

## Design objective

Goal: a repeatable kernel debugging environment without putting the developer's host kernel at risk.

## Primary Windows architecture

```text
Windows 11 host
│
├── Ubuntu WSL2 distribution
│   └── developer control shell
│       ├── git
│       ├── make
│       └── Docker CLI
│
└── Docker Desktop (WSL2 backend)
    └── lab-controller container
        ├── QEMU tooling
        ├── cloud-init tooling
        ├── SSH client
        └── QEMU virtual machine (TCG)
            └── Ubuntu 24.04 guest kernel  ← destructive exercises happen here

WSL/Linux filesystem
└── repository bind mount
    ├── artifacts/serial.log
    ├── disposable QCOW2 overlay
    └── lab scripts/documentation
```

The WSL2 kernel and Docker Desktop Linux environment are part of the host setup. Only the QEMU virtual machine is crashed.

## Native Linux architecture

```text
Linux developer host
│
└── Docker Engine
    └── lab-controller
        └── QEMU
            ├── KVM when /dev/kvm is safely available
            └── TCG otherwise
```

## Why Docker is not the panic target

Containers isolate processes but normally share their host kernel. Put the kernel panic inside a virtual machine with its own kernel. Docker packages QEMU and the tools around it. QEMU provides the kernel isolation.

## Why WSL is not the panic target

WSL2 provides a Linux shell on Windows. It is still part of the workstation. Crashing it could affect Docker Desktop or other work, so keep the QEMU guest as the crash target.

## Image strategy

The downloaded Ubuntu cloud image is immutable. `vm/create-overlay.sh` creates a QCOW2 overlay backed by the base image. Resetting the lab deletes only that overlay and creates a fresh one.

This gives:

- repeatable setup
- fast recovery
- a clear trust boundary
- protection against permanently damaging the base image
- a simple future way to keep snapshots for each lab

## Acceleration strategy

### Windows 11 / WSL2

For v0.1 on Windows, use QEMU TCG. Do not depend on nested KVM through Docker Desktop.

### Native Linux

`scripts/compose.sh` adds the KVM Compose override only when the host is native Linux and `/dev/kvm` is actually usable. Otherwise it falls back to TCG.

KVM is optional. The lab works without it.

## Networking

QEMU uses user mode networking. Guest SSH port 22 is forwarded to port 2222 inside the controller. Compose can also expose it on the host. The crash scripts use the fixed guest endpoint and do not accept an arbitrary SSH target.

## Serial console

The guest serial port is separate from the SSH path:

```text
                           +--> artifacts/serial.log
                           |
guest ttyS0 <--> QEMU character backend
                           |
                           +--> .state/qemu-serial.sock
                                      ^
                                      |
                                 make serial
```

QEMU exposes `ttyS0` through a Unix socket inside the controller. `make serial`
uses `socat` to provide a bidirectional terminal connection. The QEMU character
backend also writes the serial traffic to `artifacts/serial.log`.

The Unix socket is not exposed as a host TCP port. `make serial-log` follows the
saved log without creating an interactive console connection.

## Filesystem strategy on Windows

On Windows, keep the repository in the Ubuntu WSL filesystem instead of `/mnt/c`. QCOW2 disk I/O is faster there, and Windows editors can still open the files through WSL.

Use `.gitattributes` to keep LF line endings for files that run on Linux, even when Git is configured on Windows.

## Bind mount ownership model

The controller image is built as root. The controller process does not run as root. `scripts/compose.sh` exports the invoking Linux/WSL user's numeric UID and GID and Compose runs the controller with those IDs.

The repository is bind mounted at `/workspace`, so file ownership follows the container process. Running the controller with the host UID/GID keeps SSH keys, overlays, seed images, QEMU state and serial logs from becoming `root:root`.

On native Linux with KVM, pass only `/dev/kvm` and its group into the controller. Do not use a privileged container just to get hardware acceleration.

## Diagnostic output and execution tracing

`scripts/lib-log.sh` contains the small logging helpers used by the shell scripts. Keeping them there keeps the output format consistent without adding a logging framework.

Normal progress uses `[Info]`. Warnings use `[Warning]`. Failures use `[Error]`. Optional execution tracing uses `[Debug]` and is enabled with `DEBUG=1`.

Debug traces show script and function entry/exit. Sending debug output to stderr lets helpers such as `lab_host_kind()` still return data on stdout.

Wrapper scripts that replace themselves with QEMU or Docker Compose record a handoff trace instead of inventing an exit status that does not exist yet.

## Embedded Linux build architecture

The embedded labs use two build environments without changing the crash isolation
model. A profile selects the image configuration while the same shared build and
QEMU helpers are reused.

```text
Windows 11 / WSL2 or native Linux
│
└── Docker
    ├── buildroot-builder
    │   ├── BR2_EXTERNAL project tree from the repository
    │   ├── Buildroot work and download volumes
    │   └── artifacts/<profile>/buildroot/
    │       ├── bzImage
    │       └── rootfs.ext2
    │
    ├── yocto-builder
    │   ├── Kas project configuration
    │   ├── project OpenEmbedded layer
    │   ├── build, download and sstate volumes
    │   └── artifacts/<profile>/yocto/
    │       ├── bzImage
    │       └── rootfs.ext4
    │
    └── lab-controller
        └── QEMU x86-64
            └── boot and runtime verification
```

The source checkout is mounted read only into both build containers. Buildroot
and Yocto write their large working trees and reusable caches to Docker volumes.
Only the kernel, root filesystem, checksums, build metadata and runtime logs are
kept under `artifacts/<profile>/`. Lab 15 exports userspace integration images.
Lab 16 composes the reusable misc driver, platform device and driver modules,
panic teaching module, userspace verifier and serial-console glue into both
generated root filesystems.

Keeping the build environments separate avoids adding the Buildroot and
OpenEmbedded host dependencies to `lab-controller`. The same QEMU runtime is
used for both generated images so the comparison stays focused on the build
systems rather than differences in the execution environment.
