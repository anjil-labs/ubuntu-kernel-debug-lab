# Lab 16 blueprint - custom system composition

## Purpose

This document maps the files that make Lab 16 work and explains how the same
project components enter the Buildroot and Yocto images.

Use it when changing the Lab 16 image, adding another component, or tracing why
a file appears in the target root filesystem. The Lab 16 README is the exercise
and validation guide. This blueprint is the implementation map behind it.

Lab 16 intentionally keeps every kernel component loadable. Device Tree is
introduced in Lab 17 and built-in driver integration follows in Lab 18.

## Component map

The repository owns the component source code. Buildroot and Yocto provide two
different integration paths around those same files.

```text
project-owned component code
|
+-- components/kernel-lab-driver/
|   +-- kernel_lab.c
|   +-- Makefile
|
+-- components/kernel-labctl/
|   +-- kernel_labctl.c
|   +-- kernel_lab_console.c
|   +-- kernel-lab16-init
|   +-- kernel-lab16-console
|
+-- modules/platform_lab11/
|   +-- platform_device_lab11.c
|   +-- platform_driver_lab11.c
|   +-- Makefile
|
+-- modules/panic_lab/
    +-- panic_lab.c
    +-- Makefile

                    same component files
                           |
             +-------------+-------------+
             |                           |
             v                           v
         Buildroot                     Yocto
             |                           |
       package .mk files             .bb recipes
             |                           |
       Buildroot Linux              Yocto Linux
             |                           |
       generated rootfs             generated rootfs
             |                           |
             +-------------+-------------+
                           |
                           v
                          QEMU
```

The output image contains four loadable kernel modules and the Lab 16 userspace
runtime helpers:

```text
/lib/modules/<kernel-release>/updates/kernel_lab.ko
/lib/modules/<kernel-release>/updates/platform_driver_lab11.ko
/lib/modules/<kernel-release>/updates/platform_device_lab11.ko
/lib/modules/<kernel-release>/updates/panic_lab.ko
/usr/bin/kernel_labctl
/usr/bin/kernel_lab_console
/sbin/kernel-lab16-init
/sbin/kernel-lab16-console
/etc/kernel-lab-build-system
```

## What `kernel_labctl` is

`kernel_labctl` is a project-owned userspace program. It is not a standard Linux,
Buildroot, Yocto, or kernel utility.

The `ctl` suffix means control/verification client. In Lab 16 its job is kept
small and deterministic:

1. Read `/etc/kernel-lab-build-system` so the runtime output identifies whether
   the image came from Buildroot or Yocto.
2. Report the running kernel release from `uname()`.
3. Open `/dev/kernel_lab` and write a known 33-byte message.
4. Close and reopen the device so the new file descriptor starts with file
   offset zero.
5. Read the message back and compare the exact bytes.

The close and reopen step is intentional. A successful `write()` advances the
file position. Reading from the same descriptor immediately afterwards would
start at the end of the written data and could return end-of-file instead of
verifying the driver's stored buffer.

`kernel_labctl` therefore proves the complete userspace-to-driver data path. It
is separate from `kernel_lab_console`, which exists only to create a correct
interactive controlling terminal on `ttyS0`.

## Buildroot integration map

### Image selection

`build-systems/buildroot/configs/kernel_lab16_x86_64_defconfig`

This is the Lab 16 Buildroot image definition. `make buildroot-build
PROFILE=lab16` selects it through the profile mapping in the top-level
`Makefile`.

The defconfig controls important image-wide decisions:

- x86_64 QEMU target
- Linux 6.12.27
- ext2 root filesystem
- `kmod` and its command-line tools
- the four project package selections used by Lab 16

The package selection lines are what pull the project components into the
Buildroot dependency graph.

```text
BR2_PACKAGE_KERNEL_LAB_DRIVER=y
BR2_PACKAGE_KERNEL_LAB_PLATFORM=y
BR2_PACKAGE_KERNEL_LAB_PANIC=y
BR2_PACKAGE_KERNEL_LABCTL=y
```

### External tree registration

`build-systems/buildroot/external.desc`

Names the BR2_EXTERNAL tree as `KERNEL_LAB`.

`build-systems/buildroot/Config.in`

Makes the project package options visible to Buildroot configuration.

`build-systems/buildroot/external.mk`

Includes the package `.mk` files so Buildroot can instantiate the selected
packages.

### Kernel module packages

`build-systems/buildroot/package/kernel-lab-driver/kernel-lab-driver.mk`

Maps `components/kernel-lab-driver/` into Buildroot. `kernel-module` builds
`kernel_lab.ko` against the exact Linux tree selected by the image and installs
it into the target module tree.

`build-systems/buildroot/package/kernel-lab-platform/kernel-lab-platform.mk`

Maps `modules/platform_lab11/` into Buildroot. One Kbuild directory produces the
synthetic platform device and platform driver modules.

`build-systems/buildroot/package/kernel-lab-panic/kernel-lab-panic.mk`

Maps `modules/panic_lab/` into Buildroot. The module is installed but Lab 16
never loads it because loading it intentionally panics the guest.

### Userspace package

`build-systems/buildroot/package/kernel-labctl/kernel-labctl.mk`

Builds and installs the userspace runtime components:

```text
kernel_labctl.c       -> /usr/bin/kernel_labctl
kernel_lab_console.c  -> /usr/bin/kernel_lab_console
kernel-lab16-init     -> /sbin/kernel-lab16-init
kernel-lab16-console  -> /sbin/kernel-lab16-console
```

It also writes `/etc/kernel-lab-build-system` with the value `Buildroot`.

All Lab 16 project packages use `SITE_METHOD=local`. Buildroot copies those
repository files into a package work directory and then records completed
package stages with stamps. If an already-built package's component code is
edited, use the explicit refresh target to force Buildroot to copy the current
files again:

```bash
make buildroot-refresh PROFILE=lab16 BUILDROOT_COMPONENT=kernel-labctl
```

That behaviour was explored directly in Lab 15.

### Build and export path

```text
Makefile
  |
  | PROFILE=lab16 selects kernel_lab16_x86_64_defconfig
  v
scripts/buildroot-build.sh
  |
  | BR2_EXTERNAL points at build-systems/buildroot
  v
Buildroot
  |
  +-- build Linux
  +-- build project packages
  +-- assemble rootfs.ext2
  v
artifacts/lab16/buildroot/
  +-- bzImage
  +-- rootfs.ext2
  +-- build-info.txt
  +-- checksums.sha256
```

## Yocto integration map

### Kas entry point

`build-systems/yocto/kas/kernel-lab16.yml`

This is the Lab 16 OpenEmbedded build entry point. It selects:

- `qemux86-64`
- Poky `scarthgap`
- pinned Poky commit
- the project `meta-kernel-lab` layer
- `kernel-lab16-image` as the BitBake target

The file does not define the image contents itself. Its main job is to make the
correct repositories, layers, machine and target reproducible.

### Image recipe

`build-systems/yocto/meta-kernel-lab/recipes-core/images/kernel-lab16-image.bb`

Starts from `core-image-minimal` and adds the project recipe packages:

```text
kernel-labctl
kernel-lab-driver
kernel-lab-platform
kernel-lab-panic
kmod
```

The image names the module recipe packages rather than hard-coding generated
`kernel-module-*` split-package names. `module.bbclass` creates the versioned
kernel module packages and connects the recipe package to them during
packaging.

### Kernel module recipes

The following recipes all inherit `module`:

```text
recipes-kernel/kernel-lab-driver/kernel-lab-driver_1.0.bb
recipes-kernel/kernel-lab-platform/kernel-lab-platform_1.0.bb
recipes-kernel/kernel-lab-panic/kernel-lab-panic_1.0.bb
```

`FILESEXTRAPATHS` points BitBake at the project-owned component directories
rather than duplicating the C files under the layer.

The module class supplies the target kernel build context, including
`KERNEL_SRC`. The external-module Makefiles honour that value. They must not use
host `uname -r` to choose the kernel when BitBake has already supplied the
correct target kernel tree.

This distinction matters under WSL2 because host `uname -r` describes the WSL
kernel, not the qemux86-64 kernel being built by Yocto.

### Userspace recipe

`build-systems/yocto/meta-kernel-lab/recipes-apps/kernel-labctl/kernel-labctl_1.0.bb`

Builds the same two userspace C files with Yocto's target `${CC}`, `${CFLAGS}`
and `${LDFLAGS}`, then installs the same runtime scripts as the Buildroot
package.

It writes `/etc/kernel-lab-build-system` with the value `Yocto`.

### Build and export path

```text
Makefile
  |
  | PROFILE=lab16 selects kernel-lab16.yml and kernel-lab16-image
  v
Kas
  |
  v
BitBake
  |
  +-- build target Linux
  +-- build project recipes
  +-- create versioned module packages
  +-- assemble rootfs.ext4
  v
scripts/yocto-export.sh
  |
  v
artifacts/lab16/yocto/
  +-- bzImage
  +-- rootfs.ext4
  +-- build-info.txt
  +-- checksums.sha256
```

Kas shells do not automatically forward every environment variable passed to
the container. The top-level Makefile therefore sets the selected image,
profile and export directory inside the `kas shell` command that runs
`yocto-export.sh`.

## Runtime verification path

The automated and persistent QEMU modes use the same image but choose different
PID 1 entry points.

### Automated verification

```text
scripts/embedded-run.sh
        |
        | QEMU kernel command line
        | init=/sbin/kernel-lab16-init
        v
kernel-lab16-init
        |
        +-- mount proc and sysfs because normal init is bypassed
        +-- verify each module exists
        +-- verify each module vermagic starts with uname -r
        +-- skip loading panic_lab
        +-- load kernel_lab
        +-- run kernel_labctl
        +-- unload kernel_lab
        +-- load platform driver and synthetic device
        +-- verify sysfs binding and probe path
        +-- unload device and driver
        v
poweroff
```

The host treats the target's final serial marker as the test result. QEMU's exit
code alone is not enough because a verified guest can still reach the host
runtime timeout if guest shutdown is unavailable.

### Persistent serial console

```text
scripts/embedded-vm.sh
        |
        | init=/sbin/kernel-lab16-console
        | ttyS0 -> Unix socket + persistent logfile
        v
kernel-lab16-console
        |
        | KERNEL_LAB_CONSOLE=1
        v
kernel-lab16-init
        |
        | run the same component verification
        v
kernel_lab_console
        |
        +-- setsid()
        +-- open /dev/ttyS0
        +-- TIOCSCTTY
        +-- dup ttyS0 onto stdin/stdout/stderr
        v
/bin/sh -i
```

Redirecting file descriptors to `/dev/ttyS0` was not sufficient for a usable
interactive shell. A shell also needs a controlling terminal for normal input,
echo and signal handling. `kernel_lab_console` performs that small piece of
session and TTY setup explicitly.

PID 1 remains alive and restarts the interactive shell if it exits. Returning
from PID 1 would terminate init and create an unrelated kernel failure, which
would hide the result of the lab.

`scripts/serial-console.sh` connects the host terminal to the QEMU Unix socket
with `socat`. `Ctrl+]` disconnects the client only. QEMU keeps running until
`make image-stop` is used.

## Design decisions

### Share component code, not copies

Buildroot and Yocto both compile files from the same project component
directories. Keeping one implementation avoids two build paths silently
carrying different driver or userspace code.

### Keep drivers loadable in Lab 16

All kernel components remain `.ko` files. This makes package location, module
metadata, `modprobe`, load order, probe, remove and unload behaviour visible.
Built-in integration is intentionally isolated in Lab 18.

### Keep the platform device synthetic

The Lab 11 platform device is created by a module so platform bus matching can
be verified without introducing Device Tree at the same time. Device Tree is a
separate conceptual transition in Lab 17.

### Package the panic module without executing it

`panic_lab.ko` is included so the composed image already contains an earlier
project component. Loading it would intentionally crash the guest, so Lab 16
checks only presence and kernel compatibility.

### Verify module/kernel compatibility at runtime

The same project modules are built against different generated kernels:

```text
Buildroot: 6.12.27
Yocto:     6.6.142-yocto-standard
```

`kernel-lab16-init` checks module `vermagic` against the running `uname -r`
before loading safe modules. This catches an image assembled with a module from
the wrong kernel build.

### Keep automated and interactive QEMU modes separate

The one-shot path is deterministic and suitable for regression checks. The
persistent path exposes an interactive serial shell needed by later platform,
Device Tree and fault-analysis work. Both use the same exported kernel and root
filesystem.

## Which file should I change?

| Goal | Primary file(s) |
|---|---|
| Change which Buildroot packages enter Lab 16 | `build-systems/buildroot/configs/kernel_lab16_x86_64_defconfig` |
| Change how a component is packaged by Buildroot | matching `build-systems/buildroot/package/*/*.mk` |
| Change which Yocto packages enter Lab 16 | `recipes-core/images/kernel-lab16-image.bb` |
| Change how a component is built by Yocto | matching `.bb` recipe |
| Change the misc driver behaviour | `components/kernel-lab-driver/kernel_lab.c` |
| Change the userspace driver check | `components/kernel-labctl/kernel_labctl.c` |
| Change target-side verification/load order | `components/kernel-labctl/kernel-lab16-init` |
| Change interactive TTY setup | `components/kernel-labctl/kernel_lab_console.c` |
| Change persistent QEMU lifecycle/socket handling | `scripts/embedded-vm.sh` |
| Change one-shot QEMU verification | `scripts/embedded-run.sh` |
| Change host serial attachment | `scripts/serial-console.sh` |
| Change the Yocto machine, release or target | `build-systems/yocto/kas/kernel-lab16.yml` |

## Change propagation notes

A change is not complete until the relevant build system has noticed it.

For Buildroot packages using `SITE_METHOD=local`, an ordinary image build may
retain the previously copied package work directory. Refresh the package when
its repository files changed:

```bash
make buildroot-refresh PROFILE=lab16 BUILDROOT_COMPONENT=<package-name>
```

Yocto hashes recipe inputs and normally invalidates affected tasks when files in
`SRC_URI` change. Keep the existing build tree and sstate unless the exercise is
specifically testing clean-state behaviour.
