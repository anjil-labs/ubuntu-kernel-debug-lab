# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Yocto recipe for the Lab 16 userspace/runtime component bundle.
# It cross-compiles kernel_labctl and kernel_lab_console, installs both PID 1
# scripts, and writes the Yocto build-system marker read by kernel_labctl.

SUMMARY = "Lab 16 kernel driver verification tool"
DESCRIPTION = "Userspace verifier and PID 1 helper for the external kernel module integration path."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://LICENSE;md5=2901e9d52f7d5c71f2272d1d3f66df21"

# Reuse the same repository files as the Buildroot kernel-labctl package.
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../components/kernel-labctl:"

SRC_URI = "file://kernel_labctl.c \
           file://kernel_lab_console.c \
           file://kernel-lab16-init \
           file://kernel-lab16-console \
           file://LICENSE"

S = "${WORKDIR}"

do_compile() {
    # ${CC}, ${CFLAGS} and ${LDFLAGS} describe the Yocto target toolchain, not
    # the container host compiler. Both helpers must run inside the target rootfs.
    ${CC} ${CFLAGS} -Wall -Wextra -Werror \
        ${WORKDIR}/kernel_labctl.c -o kernel_labctl ${LDFLAGS}
    ${CC} ${CFLAGS} -Wall -Wextra -Werror \
        ${WORKDIR}/kernel_lab_console.c -o kernel_lab_console ${LDFLAGS}
}

do_install() {
    # Keep target paths aligned with the Buildroot image so the common init and
    # QEMU verification logic is independent of the build system.
    install -d ${D}${bindir} ${D}${base_sbindir} ${D}${sysconfdir}
    install -m 0755 kernel_labctl ${D}${bindir}/kernel_labctl
    install -m 0755 kernel_lab_console ${D}${bindir}/kernel_lab_console
    install -m 0755 ${WORKDIR}/kernel-lab16-init \
        ${D}${base_sbindir}/kernel-lab16-init
    install -m 0755 ${WORKDIR}/kernel-lab16-console \
        ${D}${base_sbindir}/kernel-lab16-console
    printf '%s\n' 'Yocto' > ${D}${sysconfdir}/kernel-lab-build-system
}

# Keep the PID 1 scripts and image marker explicitly associated with the main
# package so the Lab 16 runtime contents remain obvious in the recipe.
FILES:${PN} += "${base_sbindir}/kernel-lab16-init \
                ${base_sbindir}/kernel-lab16-console \
                ${sysconfdir}/kernel-lab-build-system"
