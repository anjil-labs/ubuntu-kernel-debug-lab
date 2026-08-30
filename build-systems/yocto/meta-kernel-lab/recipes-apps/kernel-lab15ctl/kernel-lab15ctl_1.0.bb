# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

SUMMARY = "Lab 15 embedded Linux runtime identity tool"
DESCRIPTION = "Small userspace component shared by the Buildroot and Yocto integration paths."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://LICENSE;md5=2901e9d52f7d5c71f2272d1d3f66df21"

# Point file:// lookups at the common component source shared with Buildroot.
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../components/lab15-stack-component/app:"

SRC_URI = "file://kernel_lab15ctl.c \
           file://kernel-lab15-init \
           file://LICENSE"

# SRC_URI contains individual local files, so WORKDIR is the source tree.
S = "${WORKDIR}"

# CC/CFLAGS/LDFLAGS are supplied by the OpenEmbedded cross build environment.
do_compile() {
    ${CC} ${CFLAGS} -Wall -Wextra -Werror \
        ${WORKDIR}/kernel_lab15ctl.c -o kernel_lab15ctl ${LDFLAGS}
}

# Install the test program, minimal init helper and a build-system marker.
do_install() {
    install -d ${D}${bindir} ${D}${base_sbindir} ${D}${sysconfdir}
    install -m 0755 kernel_lab15ctl ${D}${bindir}/kernel_lab15ctl
    install -m 0755 ${WORKDIR}/kernel-lab15-init \
        ${D}${base_sbindir}/kernel-lab15-init
    printf '%s\n' 'Yocto' > ${D}${sysconfdir}/kernel-lab15-build-system
}

FILES:${PN} += "${base_sbindir}/kernel-lab15-init \
                ${sysconfdir}/kernel-lab15-build-system"
