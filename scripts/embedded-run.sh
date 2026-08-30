#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Boot an embedded Linux image and verify the expected userspace component.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "embedded-run.sh"

# Supported values: buildroot | yocto
build_system=${BUILD_SYSTEM:-}

# Three minutes covers the slower TCG path while still bounding a failed boot.
timeout_seconds=${EMBEDDED_BOOT_TIMEOUT_SECONDS:-180}

# Keep each kernel paired with the root filesystem format produced by its
# build system. Both paths then use the same QEMU command below.
case "$build_system" in
    buildroot)
        artifact_root=${EMBEDDED_ARTIFACT_ROOT:-"$root_dir/artifacts/lab15"}
        artifact_dir="$artifact_root/buildroot"
        rootfs_image="$artifact_dir/rootfs.ext2"
        rootfs_type="ext2"
        expected_build_system="Buildroot"
        ;;
    yocto)
        artifact_root=${EMBEDDED_ARTIFACT_ROOT:-"$root_dir/artifacts/lab15"}
        artifact_dir="$artifact_root/yocto"
        rootfs_image="$artifact_dir/rootfs.ext4"
        rootfs_type="ext4"
        expected_build_system="Yocto"
        ;;
    *)
        log_error "BUILD_SYSTEM [$build_system] is invalid. Expected [buildroot|yocto]"
        exit 1
        ;;
esac

kernel_image="$artifact_dir/bzImage"
serial_log="$artifact_dir/runtime-serial.log"
# Replace the normal init system with the small verification helper. This
# keeps runtime validation independent of Buildroot or Yocto init choices.
kernel_command_line="rootwait root=/dev/vda rootfstype=$rootfs_type"
init_program=${EMBEDDED_INIT:-/sbin/kernel-lab15-init}
kernel_command_line+=" console=ttyS0 init=$init_program"

if [[ ! -f "$kernel_image" || ! -f "$rootfs_image" ]]; then
    log_error "Embedded boot artifacts are incomplete [$artifact_dir]"
    exit 1
fi

log_info "Booting embedded image [build_system=$build_system]"

# The timeout command and QEMU can return nonzero after useful serial output.
# Capture that status without allowing set -e to skip marker verification.
qemu_rc=0
set +e
# Small fixed resources are enough for both minimal images and keep the
# comparison independent of the normal kernel debug VM sizing.
timeout --signal=TERM "$timeout_seconds" \
    qemu-system-x86_64 \
        -M pc \
        -m 512 \
        -smp 2 \
        -kernel "$kernel_image" \
        -drive "file=$rootfs_image,if=virtio,format=raw" \
        -append "$kernel_command_line" \
        -display none \
        -serial stdio \
        -net none \
        -no-reboot \
        > "$serial_log" 2>&1
qemu_rc=$?
set -e

# Treat the target-side serial markers as the runtime result. QEMU exit status
# alone cannot distinguish a verified image from a failed boot.
if ! grep -Fq '[Info] Lab 15 runtime verification [complete] [rc=0]' "$serial_log"; then
    log_error "Runtime verification marker was not found [qemu_rc=$qemu_rc] [log=$serial_log]"
    tail -n 80 "$serial_log" >&2
    exit 1
fi

if ! grep -Fq "[Info] Build system [$expected_build_system]" "$serial_log"; then
    log_error "Runtime build system marker did not match [$expected_build_system]"
    tail -n 80 "$serial_log" >&2
    exit 1
fi

# A successful marker can be followed by a timeout if the minimal init cannot
# power off the emulated machine. Preserve that distinction in the result.
if [[ "$qemu_rc" -eq 124 ]]; then
    log_warning \
        "QEMU reached the host timeout after runtime verification [seconds=$timeout_seconds]"
fi

log_info "Runtime verification passed [build_system=$build_system] [qemu_rc=$qemu_rc]"
