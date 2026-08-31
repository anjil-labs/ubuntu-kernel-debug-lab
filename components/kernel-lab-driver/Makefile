# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Kbuild entry point for the reusable kernel_lab external module.
#
# Buildroot and Yocto both call this file while supplying the target kernel
# build context. A normal standalone build can omit KERNEL_SRC and use the
# running system's matching kernel build directory instead.

obj-m := kernel_lab.o

# Yocto's module class supplies KERNEL_SRC. Buildroot's kernel-module helper
# also invokes Kbuild with the selected target kernel context. The fallback is
# retained for the original external-module workflow outside those build systems.
KERNEL_SRC ?= /lib/modules/$(shell uname -r)/build
SRC := $(shell pwd)

# M=$(SRC) tells the kernel build system that this directory is an external
# module tree rather than part of the kernel source tree.
all:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) modules

# Buildroot and OpenEmbedded use the normal kernel modules_install mechanism to
# place the .ko under /lib/modules/<kernel-release>/ in the generated rootfs.
modules_install:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) modules_install

clean:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) clean
