# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Lab 16 Yocto image definition.
# `make yocto-build PROFILE=lab16` selects this image through kernel-lab16.yml.
# The recipe starts from core-image-minimal and adds the project-owned module and
# userspace recipe packages needed by the composition/runtime checks.

SUMMARY = "Minimal qemux86-64 image for the Lab 16 external module exercise"
LICENSE = "MIT"

require recipes-core/images/core-image-minimal.bb

# Install the external-module recipe packages rather than naming generated split
# module packages directly. module.bbclass makes each recipe package depend on
# its versioned kernel-module package created during packaging. This also gives
# BitBake explicit recipe dependencies before do_rootfs runs.
#
# kmod supplies modinfo, modprobe and unload support used by kernel-lab16-init.
IMAGE_INSTALL:append = " kernel-labctl kernel-lab-driver kernel-lab-platform kernel-lab-panic kmod"

# The shared host QEMU runner expects the Yocto profile to export an ext4 rootfs.
IMAGE_FSTYPES:append = " ext4"
