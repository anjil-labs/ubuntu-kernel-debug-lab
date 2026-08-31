# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Kbuild entry point for the Lab 11 synthetic platform device and driver.
#
# Lab 16 reuses both modules as one packaged component. They remain separate
# .ko files so load order can demonstrate driver registration, device creation,
# platform-bus matching, probe, remove and unload.

obj-m += platform_device_lab11.o
obj-m += platform_driver_lab11.o

# Yocto supplies KERNEL_SRC for the qemux86-64 target kernel. The fallback keeps
# the earlier standalone module-build workflow working outside BitBake.
KERNEL_SRC ?= /lib/modules/$(shell uname -r)/build
SRC := $(shell pwd)

.PHONY: all modules_install clean

all:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) modules

# The build systems call this target when assembling their target module trees.
modules_install:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) modules_install

clean:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) clean
