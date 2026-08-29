#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Load the misc character driver in the disposable guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "load-kernel-lab-module.sh"

guest="$root_dir/scripts/guest.sh"

identity=$("$guest" '
hostname
test -f /var/tmp/kernel-lab-ready && echo READY
')
# Kernel module changes are only allowed against the disposable lab guest.
if ! grep -q '^kernel-lab$' <<<"$identity" || ! grep -q '^READY$' <<<"$identity"; then
    log_error "Target identity [$identity] does not match the disposable kernel-lab VM"
    exit 1
fi

if "$guest" 'test -d /sys/module/kernel_lab'; then
    log_warning "Kernel module [kernel_lab] is already loaded"
    exit 0
fi

log_info "Loading kernel module [kernel_lab.ko]"
"$guest" 'cd ~/lab/modules/kernel_lab && sudo insmod ./kernel_lab.ko'

log_info "Kernel module [kernel_lab] loaded"
