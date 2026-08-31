# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Kbuild entry point for the panic_lab external module.
#
# Lab 16 packages this module into both generated images but never loads it.
# Loading panic_lab intentionally panics the guest, so execution is reserved for
# the later fault and crash labs.

obj-m += panic_lab.o

# Yocto supplies KERNEL_SRC for the target kernel. The fallback preserves the
# original standalone module build used by the earlier panic-module lab.
KERNEL_SRC ?= /lib/modules/$(shell uname -r)/build
SRC := $(shell pwd)

.PHONY: all modules_install clean

all:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) modules

modules_install:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) modules_install

clean:
	$(MAKE) -C $(KERNEL_SRC) M=$(SRC) clean
