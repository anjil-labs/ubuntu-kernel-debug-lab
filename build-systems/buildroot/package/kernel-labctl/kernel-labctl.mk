# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Buildroot package for components/kernel-labctl/.
# Selected by BR2_PACKAGE_KERNEL_LABCTL. It cross-compiles the two project-owned
# userspace helpers, installs both Lab 16 PID 1 entry points, and writes the
# Buildroot runtime marker consumed by kernel_labctl.

################################################################################
#
# kernel-labctl
#
################################################################################

KERNEL_LABCTL_VERSION = 1.0
KERNEL_LABCTL_SITE = $(BR2_EXTERNAL_KERNEL_LAB_PATH)/../../components/kernel-labctl
KERNEL_LABCTL_SITE_METHOD = local
KERNEL_LABCTL_LICENSE = MIT
KERNEL_LABCTL_LICENSE_FILES = LICENSE

# TARGET_CC and the target flags are the Buildroot cross-toolchain context for
# this image. The same component files are compiled separately by Yocto's target
# compiler in the equivalent recipe.
define KERNEL_LABCTL_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror \
		-o $(@D)/kernel_labctl $(@D)/kernel_labctl.c $(TARGET_LDFLAGS)
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror \
		-o $(@D)/kernel_lab_console $(@D)/kernel_lab_console.c $(TARGET_LDFLAGS)
endef

# Keep paths identical between Buildroot and Yocto so the target-side init and
# host QEMU scripts do not need build-system-specific runtime behaviour.
define KERNEL_LABCTL_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/kernel_labctl \
		$(TARGET_DIR)/usr/bin/kernel_labctl
	$(INSTALL) -D -m 0755 $(@D)/kernel_lab_console \
		$(TARGET_DIR)/usr/bin/kernel_lab_console
	$(INSTALL) -D -m 0755 $(@D)/kernel-lab16-init \
		$(TARGET_DIR)/sbin/kernel-lab16-init
	$(INSTALL) -D -m 0755 $(@D)/kernel-lab16-console \
		$(TARGET_DIR)/sbin/kernel-lab16-console
	printf '%s\n' 'Buildroot' > $(TARGET_DIR)/etc/kernel-lab-build-system
endef

$(eval $(generic-package))
