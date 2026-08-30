# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

################################################################################
#
# kernel-lab15ctl
#
################################################################################

KERNEL_LAB15CTL_VERSION = 1.0

# Reuse the same project source from both build systems. The local site method
# copies it into Buildroot's package work directory before the build step.
KERNEL_LAB15CTL_SITE = $(BR2_EXTERNAL_KERNEL_LAB15_PATH)/../../components/lab15-stack-component/app
KERNEL_LAB15CTL_SITE_METHOD = local
KERNEL_LAB15CTL_LICENSE = MIT
KERNEL_LAB15CTL_LICENSE_FILES = LICENSE

# TARGET_CC/CFLAGS/LDFLAGS come from Buildroot's selected cross toolchain.
# Keep compilation separate from linking because ccache caches compiler output
# from a single source-file compilation rather than the final link step.
define KERNEL_LAB15CTL_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) -Wall -Wextra -Werror -c \
		-o $(@D)/kernel_lab15ctl.o $(@D)/kernel_lab15ctl.c
	$(TARGET_CC) -o $(@D)/kernel_lab15ctl \
		$(@D)/kernel_lab15ctl.o $(TARGET_LDFLAGS)
endef

# Install both the test program and the minimal PID 1 helper into the target.
define KERNEL_LAB15CTL_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/kernel_lab15ctl \
		$(TARGET_DIR)/usr/bin/kernel_lab15ctl
	$(INSTALL) -D -m 0755 $(@D)/kernel-lab15-init \
		$(TARGET_DIR)/sbin/kernel-lab15-init
	printf '%s\n' 'Buildroot' > $(TARGET_DIR)/etc/kernel-lab15-build-system
endef

$(eval $(generic-package))
