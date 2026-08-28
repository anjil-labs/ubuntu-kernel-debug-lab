#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Check the guest and controller have the tools and settings needed by the labs.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "verify.sh"

guest="$root_dir/scripts/guest.sh"
expected_kernel=${LAB_KERNEL_RELEASE:-6.8.0-124-generic}

log_info "Verifying guest identity"
# This command runs in the guest. Keep single quotes so hostname is
# expanded there rather than on the controller.
# shellcheck disable=SC2016
"$guest" 'test "$(hostname)" = kernel-lab'
log_info "Guest identity [kernel-lab] [PASS]"

kernel=$("$guest" 'uname -r')
log_info "Expected kernel [$expected_kernel]"
log_info "Running kernel [$kernel]"
if [[ "$kernel" != "$expected_kernel" ]]; then
    log_error "Guest kernel does not match the lab kernel"
    exit 1
fi
log_info "Kernel version [PASS]"

kernel_package=$("$guest" "dpkg-query -W -f='\${Version}' 'linux-image-$kernel'")
log_info "Kernel package version [$kernel_package]"

log_info "Verifying Magic SysRq"
# This command runs in the guest. Keep single quotes so the sysrq value is
# read from the guest kernel rather than the controller.
# shellcheck disable=SC2016
"$guest" 'test "$(cat /proc/sys/kernel/sysrq)" != "0"'
log_info "Magic SysRq [PASS]"

log_info "Verifying guest build toolchain"
"$guest" 'command -v make >/dev/null && command -v gcc >/dev/null'
log_info "Guest build toolchain [PASS]"

log_info "Verifying guest kdump tooling"
"$guest" 'command -v kdump-config >/dev/null'
log_info "Guest kdump tooling [PASS]"

log_info "Verifying controller analysis tooling"
for tool in makedumpfile crash readelf nm objdump addr2line; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        log_error "Controller analysis tool not found [$tool]"
        exit 1
    fi
done
log_info "Controller analysis tooling [PASS]"
