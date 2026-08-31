# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Buildroot package for modules/platform_lab11/.
# Selected by BR2_PACKAGE_KERNEL_LAB_PLATFORM. One Kbuild directory produces the
# synthetic platform device and platform driver .ko files so Lab 16 can show the
# load, match, probe, remove and unload lifecycle inside the generated image.

################################################################################
#
# kernel-lab-platform
#
################################################################################

KERNEL_LAB_PLATFORM_VERSION = 1.0
KERNEL_LAB_PLATFORM_SITE = $(BR2_EXTERNAL_KERNEL_LAB_PATH)/../../modules/platform_lab11
KERNEL_LAB_PLATFORM_SITE_METHOD = local
KERNEL_LAB_PLATFORM_LICENSE = GPL-2.0-only
KERNEL_LAB_PLATFORM_LICENSE_FILES = platform_device_lab11.c platform_driver_lab11.c

$(eval $(kernel-module))
$(eval $(generic-package))
