# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Yocto recipe for the earlier panic_lab teaching module.
# The image includes the resulting .ko so the composed system contains this
# project component, but Lab 16 never loads it because module init calls panic().

SUMMARY = "Kernel Lab panic teaching module"
DESCRIPTION = "Crash-capable teaching module packaged for later fault exercises but not loaded by Lab 16."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://panic_lab.c;beginline=1;endline=1;md5=fcab174c20ea2e2bc0be64b493708266"

inherit module

FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../modules/panic_lab:"

SRC_URI = "file://Makefile \
           file://panic_lab.c"

S = "${WORKDIR}"
