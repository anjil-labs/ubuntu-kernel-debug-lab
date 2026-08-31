# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Buildroot package for modules/panic_lab/.
# Selected by BR2_PACKAGE_KERNEL_LAB_PANIC. The package proves that an earlier
# crash-capable project component can be composed into the image. Lab 16 checks
# its presence and kernel compatibility but deliberately never loads it.

################################################################################
#
# kernel-lab-panic
#
################################################################################

KERNEL_LAB_PANIC_VERSION = 1.0
KERNEL_LAB_PANIC_SITE = $(BR2_EXTERNAL_KERNEL_LAB_PATH)/../../modules/panic_lab
KERNEL_LAB_PANIC_SITE_METHOD = local
KERNEL_LAB_PANIC_LICENSE = GPL-2.0-only
KERNEL_LAB_PANIC_LICENSE_FILES = panic_lab.c

$(eval $(kernel-module))
$(eval $(generic-package))
