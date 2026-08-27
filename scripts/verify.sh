#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Check the provisioned guest has the tools and settings needed by the labs.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "verify.sh"

guest="$root_dir/scripts/guest.sh"

log_info "Verifying guest identity"
"$guest" 'test "$(hostname)" = kernel-lab'
log_info "Guest identity [kernel-lab] [PASS]"

kernel=$("$guest" 'uname -r')
log_info "Linux kernel [$kernel]"

log_info "Verifying Magic SysRq"
"$guest" 'test "$(cat /proc/sys/kernel/sysrq)" != "0"'
log_info "Magic SysRq [PASS]"

log_info "Verifying build toolchain"
"$guest" 'command -v make >/dev/null && command -v gcc >/dev/null'
log_info "Build toolchain [PASS]"

log_info "Verifying kdump tooling"
"$guest" 'command -v kdump-config >/dev/null'
log_info "kdump tooling [PASS]"

log_info "Verifying crash utility"
"$guest" 'command -v crash >/dev/null'
log_info "crash utility [PASS]"
