# Lab 16 - Custom system composition with Buildroot and Yocto

## Goal

Take the custom runtime components developed earlier in the project and place
those components into complete Linux systems generated independently by
Buildroot and Yocto.

Lab 15 established the two embedded build paths and their reuse mechanisms.
Lab 16 moves the focus to image composition: which project components belong in
the kernel module tree, which belong in the root filesystem, how they are
packaged, and whether they behave correctly after the generated system boots.

Device Tree is intentionally deferred to future Lab.

## Runtime component inventory

Lab 16 carries these distinct project components into both generated images:

```text
kernel modules
├── kernel_lab.ko
│   reusable misc character driver used by the Lab 16 userspace check
├── platform_driver_lab11.ko
│   synthetic platform driver from Lab 11
├── platform_device_lab11.ko
│   synthetic platform device from Lab 11
└── panic_lab.ko
    deliberately destructive teaching module from Lab 06

root filesystem
├── /usr/bin/kernel_labctl
├── /usr/bin/kernel_lab_console
├── /sbin/kernel-lab16-init
├── /sbin/kernel-lab16-console
├── /etc/kernel-lab-build-system
└── normal kmod/module dependency metadata
```

The Lab 08, 09 and 10 misc drivers are progressive revisions of the same
`kernel_lab` module and `/dev/kernel_lab` interface. They cannot be installed as
separate normal modules under their existing names without colliding with each
other. Their final read/write behaviour is carried forward by the reusable
`components/kernel-lab-driver/kernel_lab.c` implementation instead.

`panic_lab.ko` is packaged but never loaded by the Lab 16 verification. Loading
it intentionally panics the kernel and belongs in the later fault exercises.

### What `kernel_labctl` is

`kernel_labctl` is a project-owned userspace executable, not a standard Linux
or build-system command. In Lab 16 it acts as the control/verification client
for `/dev/kernel_lab`. It writes a known message to the misc driver, closes and
reopens the device so the file offset returns to zero, then reads the bytes back
and checks the exact result. It also reports the image build-system marker and
running kernel release.

The separate `kernel_lab_console` executable is not part of that data-path
check. It creates the controlling `ttyS0` terminal needed by the persistent
interactive shell.

## Image composition

Both build systems compile the module sources against their own generated
kernel. This means the resulting `.ko` files are build-system-specific even
though their project source is shared.

```text
                            project repository
                                    |
             +----------------------+----------------------+
             |                      |                      |
             v                      v                      v
      kernel_lab driver      platform modules        panic module
             |                      |                      |
             +----------------------+----------------------+
                                    |
                         +----------+----------+
                         |                     |
                         v                     v
                     Buildroot                Yocto
                         |                     |
                  kernel 6.12.27     kernel 6.6.142-yocto-standard
                         |                     |
                         v                     v
                  generated rootfs      generated rootfs
                         |                     |
                         +----------+----------+
                                    |
                                    v
                                   QEMU
```

## Buildroot integration

Buildroot uses separate external packages for the distinct components:

```text
kernel-lab-driver
    -> kernel_lab.ko

kernel-lab-platform
    -> platform_driver_lab11.ko
    -> platform_device_lab11.ko

kernel-lab-panic
    -> panic_lab.ko

kernel-labctl
    -> kernel_labctl
    -> kernel_lab_console
    -> kernel-lab16-init
    -> kernel-lab16-console
```

The kernel-module packages use Buildroot's `kernel-module` infrastructure, so
they build against the same Linux tree that produces the image kernel.

Build and automatically verify the image:

```bash
make buildroot-build PROFILE=lab16
make buildroot-run PROFILE=lab16
```

Artifacts are exported under:

```text
artifacts/lab16/buildroot/
```

Buildroot packages that use `SITE_METHOD=local` retain their copied package
work state. When files belonging to an already-built package change, use the
explicit refresh path so Buildroot recopies the current repository files:

```bash
make buildroot-refresh PROFILE=lab16 BUILDROOT_COMPONENT=kernel-labctl
```

## Yocto integration

The Yocto layer contains a recipe for each distinct module component:

```text
kernel-lab-driver_1.0.bb
kernel-lab-platform_1.0.bb
kernel-lab-panic_1.0.bb
kernel-labctl_1.0.bb
```

The module recipes inherit `module`. OpenEmbedded therefore builds them against
the staged target kernel build information and creates the normal versioned
`kernel-module-*` packages. External-module Makefiles accept `KERNEL_SRC` from
that build environment instead of deriving a target kernel from the host
`uname -r` value.

The Lab 16 image installs the component recipe packages rather than depending
directly on generated split-package names.

Build and automatically verify the image:

```bash
make yocto-build PROFILE=lab16
make yocto-run PROFILE=lab16
```

Artifacts are exported under:

```text
artifacts/lab16/yocto/
```

## Automated runtime verification

The normal `buildroot-run` and `yocto-run` targets use a bounded,
non-interactive QEMU test. `/sbin/kernel-lab16-init` becomes PID 1 and checks the
root filesystem component inventory before exercising the safe kernel
components.

```text
verify console wrapper and controlling-TTY helper exist
        |
        v
verify kernel_lab.ko exists and matches running kernel
verify platform_driver_lab11.ko exists and matches running kernel
verify platform_device_lab11.ko exists and matches running kernel
verify panic_lab.ko exists and matches running kernel
        |
        +--> panic_lab load deliberately skipped
        |
        v
modprobe kernel_lab
        |
        v
/dev/kernel_lab read/write round trip
        |
        v
unload kernel_lab
        |
        v
load platform driver
        |
        v
load synthetic platform device
        |
        v
platform bus match -> probe()
        |
        v
verify sysfs binding
        |
        v
unload platform device -> remove()
        |
        v
unload platform driver
        |
        v
runtime verification complete
```

This establishes that the components are present, built for the correct kernel,
and usable through their intended runtime mechanisms without triggering a
kernel crash.

## Automated run versus persistent console

The two QEMU paths intentionally serve different purposes.

| Mode | Command | Behaviour |
|---|---|---|
| Automated verification | `make buildroot-run PROFILE=lab16` or `make yocto-run PROFILE=lab16` | Runs the checks, records serial evidence, powers the guest off |
| Persistent console | `make image-start PROFILE=lab16 SYSTEM=<buildroot|yocto>` | Runs the same checks, then keeps the guest alive with an interactive `ttyS0` shell |

The automated path is suitable for repeatable regression checks. The persistent
path is for inspecting the generated system and will be reused by later kernel,
Device Tree and fault-analysis labs.

## Interactive serial console

Start a persistent Buildroot image:

```bash
make image-start PROFILE=lab16 SYSTEM=buildroot
```

Or start the Yocto image:

```bash
make image-start PROFILE=lab16 SYSTEM=yocto
```

Check which persistent image is running:

```bash
make image-status
```

Then attach from a second terminal:

```bash
make image-serial
```

The guest may finish booting before the second terminal attaches, so output
already written to `ttyS0` remains in `console-serial.log` rather than being
replayed to a new socket client. Press Enter after attachment to redraw the
shell prompt if necessary.

The console path has two root filesystem components with different jobs:

```text
/sbin/kernel-lab16-console
        |
        | PID 1 wrapper
        v
/sbin/kernel-lab16-init
        |
        | run normal Lab 16 verification
        v
/usr/bin/kernel_lab_console
        |
        | setsid + TIOCSCTTY
        v
/dev/ttyS0 becomes controlling terminal
        |
        v
/bin/sh -i
        |
        v
kernel-lab16#
```

`kernel_lab_console` creates a new session and acquires `ttyS0` as the shell's
controlling terminal. This provides normal input, echo, signals and interactive
shell behaviour rather than relying on file-descriptor redirection alone. PID 1
stays alive and restarts the shell if it exits.

Disconnect the serial client with `Ctrl+]`. This does not stop QEMU. Confirm the
guest is still running with `make image-status`, then stop it explicitly with:

```bash
make image-stop
```

The serial stream is retained even when no terminal is attached:

```bash
make image-log PROFILE=lab16 SYSTEM=buildroot
make image-log PROFILE=lab16 SYSTEM=yocto
```

Only one persistent embedded QEMU guest is managed at a time. This keeps the
socket and PID handling simple and avoids accidentally operating on the wrong
image during later labs.

## Observed validation

The complete Lab 16 composition has been exercised on both embedded build
paths.

| Check | Buildroot | Yocto |
|---|---|---|
| Generated kernel | `6.12.27` | `6.6.142-yocto-standard` |
| `kernel_lab.ko` release match | passed | passed |
| `/dev/kernel_lab` 33-byte round trip | passed | passed |
| Synthetic platform device/driver bind and `probe()` | passed | passed |
| Platform `remove()` and module unload | passed | passed |
| `panic_lab.ko` present but not loaded | passed | passed |
| Automated runtime verification | `rc=0` | `rc=0` |
| Persistent serial shell | passed | passed |
| Serial client disconnect leaves guest running | passed | passed |

The generated module paths also show that each build system packaged the module
for its own kernel:

```text
Buildroot: /lib/modules/6.12.27/updates/kernel_lab.ko
Yocto:     /lib/modules/6.6.142-yocto-standard/updates/kernel_lab.ko
```

The misc-device minor differs between the two boots because the driver requests
a dynamic misc minor. `/dev/kernel_lab`, not the numeric minor, is the stable
userspace interface.

## What to inspect

For automatic runs:

```text
artifacts/lab16/buildroot/runtime-serial.log
artifacts/lab16/yocto/runtime-serial.log
```

For persistent console runs:

```text
artifacts/lab16/buildroot/console-serial.log
artifacts/lab16/yocto/console-serial.log
```

Useful runtime markers include:

```text
[Info] Kernel module [panic_lab] [available] [role=destructive panic module] [...]
[Info] Destructive module [panic_lab] [load=skipped]
[Info] Driver round trip [passed] [...]
[Info] Platform device binding [passed] [...]
[Info] Lab 16 runtime verification [complete] [rc=0]
```

## Lab boundary

Lab 16 is complete at the custom system composition boundary. It deliberately
keeps the current x86-64 synthetic platform-device model so the next concepts
can be introduced independently.
