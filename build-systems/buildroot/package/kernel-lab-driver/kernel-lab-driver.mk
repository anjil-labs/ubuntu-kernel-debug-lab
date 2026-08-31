# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Buildroot package for components/kernel-lab-driver/.
# Selected by BR2_PACKAGE_KERNEL_LAB_DRIVER. The kernel-module helper builds the
# external Kbuild directory against the same Linux tree used by this image and
# installs kernel_lab.ko into the target module tree.

################################################################################
#
# kernel-lab-driver
#
################################################################################

KERNEL_LAB_DRIVER_VERSION = 1.0
KERNEL_LAB_DRIVER_SITE = $(BR2_EXTERNAL_KERNEL_LAB_PATH)/../../components/kernel-lab-driver
KERNEL_LAB_DRIVER_SITE_METHOD = local
KERNEL_LAB_DRIVER_LICENSE = GPL-2.0-only
KERNEL_LAB_DRIVER_LICENSE_FILES = kernel_lab.c

# SITE_METHOD=local copies the repository component into Buildroot's package work
# directory. An explicit package dirclean is needed when a retained work tree
# must be refreshed with newly edited repository files.
$(eval $(kernel-module))
$(eval $(generic-package))
