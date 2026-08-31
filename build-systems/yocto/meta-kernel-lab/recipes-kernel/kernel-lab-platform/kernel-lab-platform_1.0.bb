# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Yocto recipe for the Lab 11 synthetic platform device/driver pair.
# One external Kbuild directory produces two modules. Lab 16 loads them in a
# controlled order to show registration, platform-bus matching, probe and
# remove behaviour inside the Yocto-generated image.

SUMMARY = "Kernel Lab synthetic platform modules"
DESCRIPTION = "Lab 11 platform device and driver modules packaged into the embedded image."
LICENSE = "GPL-2.0-only"
LIC_FILES_CHKSUM = "file://platform_device_lab11.c;beginline=1;endline=1;md5=fcab174c20ea2e2bc0be64b493708266"

inherit module

# Point BitBake at the original Lab 11 module directory rather than duplicating
# those project files under the layer.
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../modules/platform_lab11:"

SRC_URI = "file://Makefile \
           file://platform_device_lab11.c \
           file://platform_driver_lab11.c"

S = "${WORKDIR}"
