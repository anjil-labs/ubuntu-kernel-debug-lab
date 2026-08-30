# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

SUMMARY = "Minimal qemux86-64 image for the Lab 15 integration exercise"
LICENSE = "MIT"

# Start from the standard minimal image so the comparison focuses on the
# project component rather than a custom distribution definition.
require recipes-core/images/core-image-minimal.bb

# Add the shared component and emit an ext4 image for the common QEMU runner.
IMAGE_INSTALL:append = " kernel-lab15ctl"
IMAGE_FSTYPES:append = " ext4"
