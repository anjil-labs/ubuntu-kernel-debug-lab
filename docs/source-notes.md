# Source notes and attribution

Project implementation and exercises written by Anjil Alyas. External
references are collected here and, where useful, repeated beside the relevant
lab.

## OneUptime kernel panic article

OneUptime's **“How to Debug Kernel Panics on Ubuntu”** (2 March 2026) was one
of the starting references for the first set of topics: panic anatomy, serial
capture, kdump, previous boot logs, call traces, symbol decoding, `crash`,
Magic SysRq and driver investigation.

The repository does not copy the article as tutorial text. The Docker/QEMU lab
design, scripts, safety controls and exercises are implemented specifically for
this project.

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

The kdump explanations and exercises are checked against Ubuntu Server and
upstream Linux kernel documentation. These are the preferred sources where a
tutorial or blog differs from current kernel behaviour.

- https://documentation.ubuntu.com/server/how-to/software/kernel-crash-dump/
- https://docs.kernel.org/admin-guide/kdump/kdump.html
- https://manpages.ubuntu.com/manpages/noble/man8/makedumpfile.8.html

## Debug symbols and crash analysis

Ubuntu's debug symbol documentation is the reference for the
`ddebs.ubuntu.com` repository and `-dbgsym` packages. The `crash` manual is the
command reference for post-mortem analysis.

- https://wiki.ubuntu.com/Debug%20Symbol%20Packages
- https://manpages.ubuntu.com/manpages/noble/man8/crash.8.html

## Character-driver labs

Labs 08 to 10 use the Linux 6.8 misc-device and VFS interfaces. The pinned
kernel documentation is preferred where API details are version-sensitive.

The misc device documentation is the reference for `misc_register()`,
`misc_deregister()` and `MISC_DYNAMIC_MINOR`. The VFS documentation describes
`struct file_operations` and the `open`, `release`, `read` and `write`
callbacks used by the labs. The kernel hacking guide and v6.8 headers are the
references for `copy_to_user()`, `copy_from_user()` and `__user`. Driver Basics
is the reference for the `module_init()` and `module_exit()` lifecycle.

- https://docs.kernel.org/6.8/driver-api/misc_devices.html
- https://docs.kernel.org/6.8/filesystems/vfs.html
- https://docs.kernel.org/6.8/kernel-hacking/hacking.html
- https://docs.kernel.org/6.8/driver-api/basics.html
- https://github.com/torvalds/linux/blob/v6.8/include/linux/miscdevice.h
- https://github.com/torvalds/linux/blob/v6.8/include/linux/fs.h
- https://github.com/torvalds/linux/blob/v6.8/include/linux/uaccess.h
- https://github.com/torvalds/linux/blob/v6.8/include/linux/compiler_types.h
- https://man7.org/linux/man-pages/man2/write.2.html

## Platform-driver lab

Lab 11 uses the Linux device model and platform bus. The lab uses a synthetic
platform device to expose registration, matching, `probe()` and `remove()`
without introducing Device Tree, MMIO or interrupt handling at the same time.

The Linux 6.8 binding documentation identifies device registration and driver
registration as the two events that trigger binding. This is the basis for the
two load order experiments in Lab 11.

The v6.8 `struct platform_driver` definition contains the legacy `int`
`remove` callback and the transitional `void` `remove_new` callback. Its source
comment says new drivers should use `remove_new` while the conversion to a
`void` `remove` callback is in progress. Lab 11 follows that pinned v6.8 API.
The rendered platform driver guide still shows the older `int remove` form, so
the v6.8 header is the reference for this version specific detail.

The kernel documentation notes that `platform_device_register_simple()` style
enumeration is primarily associated with legacy direct-probing arrangements.
The synthetic device is therefore a training mechanism rather than a
recommended replacement for firmware, Device Tree, ACPI or platform-based
enumeration.

- https://docs.kernel.org/6.8/driver-api/driver-model/platform.html
- https://docs.kernel.org/6.8/driver-api/driver-model/binding.html
- https://docs.kernel.org/6.8/driver-api/driver-model/overview.html
- https://docs.kernel.org/6.8/driver-api/infrastructure.html
- https://github.com/torvalds/linux/blob/v6.8/include/linux/platform_device.h
- https://github.com/torvalds/linux/blob/v6.8/drivers/base/platform.c

## Host and virtualisation setup

The Windows setup follows Docker Desktop's WSL2 guidance and Microsoft's WSL
documentation. QEMU documentation is the reference for QEMU behaviour and
command line options.

- https://docs.docker.com/desktop/features/wsl/
- https://learn.microsoft.com/windows/wsl/
- https://www.qemu.org/documentation/

## Adding future sources

Add future external explanations, examples or implementations here or beside
the relevant lab. If source code is copied or adapted, keep the attribution and
licence terms required by that source.

## Buildroot and Yocto integration

Lab 15 uses Buildroot and the Yocto Project as independent embedded Linux build
paths for the same project userspace source.

Buildroot is pinned to the 2025.02.17 LTS tag. The protected upstream tag
resolves to commit `d0820dd09916edcefc44e525355afbea30d5bee4`. The external
tree layout and package integration follow the Buildroot manual sections for
`BR2_EXTERNAL` and adding packages. The Lab 15 defconfig starts from Buildroot's
upstream `qemu_x86_64_defconfig` for that release and adds the project package
selection.

The Yocto path uses the Scarthgap 5.0.19 LTS release. The official release notes
identify Poky commit `bb98354685781296e3b3737e7762412100f359c2`, which is
pinned in the Kas configuration. The local `meta-kernel-lab` layer contains the
project recipe and image metadata.

Kas 5.4 is used as the build setup tool. Its documented project configuration
format supports fixed repository commits and local layers. The official
`5.4-debian-bookworm` container keeps the OpenEmbedded build host separate from
the existing kernel-debug controller.

- https://buildroot.org/downloads/manual/manual.html
- https://gitlab.com/buildroot.org/buildroot/-/tags/2025.02.17
- https://docs.yoctoproject.org/scarthgap/
- https://docs.yoctoproject.org/scarthgap/migration-guides/release-notes-5.0.19.html
- https://kas.readthedocs.io/en/5.4/userguide/project-configuration.html
- https://kas.readthedocs.io/en/5.4/userguide/kas-container.html

## External kernel module integration

Lab 16 uses the normal external-module mechanisms supplied by Buildroot and the
Yocto Project rather than scripting compiler calls around either build system.

Buildroot's `kernel-module` package infrastructure adds the Linux dependency,
builds external modules against Buildroot's selected kernel tree and installs
them into the target module directory. The package still uses
`generic-package` for the normal package lifecycle.

Yocto's `module` class implements the compile and install tasks for out-of-tree
kernel modules and supplies `KERNEL_SRC`/`KERNEL_PATH` for the staged kernel
build information. The project module Makefile follows that normal interface.

- https://buildroot.org/downloads/manual/manual.html#_infrastructure_for_packages_building_kernel_modules
- https://docs.yoctoproject.org/5.0.16/ref-manual/classes.html#module
- https://docs.yoctoproject.org/5.0.6/kernel-dev/common.html#incorporating-out-of-tree-modules
