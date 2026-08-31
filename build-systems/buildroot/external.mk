# SPDX-License-Identifier: MIT
#
# Buildroot make entry point for the project BR2_EXTERNAL tree.
# Include every package .mk file below package/. Config.in controls whether a
# package is selected. Its .mk file defines how that selected package is built.

include $(sort $(wildcard $(BR2_EXTERNAL_KERNEL_LAB_PATH)/package/*/*.mk))
