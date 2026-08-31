# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Yocto recipe for components/kernel-lab-driver/.
# kernel-lab16-image installs this recipe package. `inherit module` supplies the
# target kernel build context and packages kernel_lab.ko using OpenEmbedded's
# normal external-module flow.

SUMMARY = "Kernel Lab external misc character driver"
DESCRIPTION = "Out-of-tree kernel module shared by the embedded Linux integration labs."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://kernel_lab.c;beginline=1;endline=1;md5=fcab174c20ea2e2bc0be64b493708266"

inherit module

# Reuse the repository component directly instead of keeping a second copy of
# the C and Kbuild files inside the metadata layer.
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../components/kernel-lab-driver:"

SRC_URI = "file://Makefile \
           file://kernel_lab.c"

# module.bbclass builds an external Kbuild tree from S and supplies KERNEL_SRC
# for the target kernel selected by the Yocto machine configuration.
S = "${WORKDIR}"
