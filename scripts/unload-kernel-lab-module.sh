#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Unload the misc character driver from the disposable guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "unload-kernel-lab-module.sh"

guest="$root_dir/scripts/guest.sh"
module_folder="${MODULE:-kernel_lab08}"

# MODULE is retained on unload so the public build/load/unload interface matches.
if [[ ! "$module_folder" =~ ^[A-Za-z0-9_-]+$ ]]; then
    log_error "Invalid module folder [$module_folder]"
    exit 1
fi

identity=$("$guest" '
hostname
test -f /var/tmp/kernel-lab-ready && echo READY
')
# Kernel module changes are only allowed against the disposable lab guest.
if ! grep -q '^kernel-lab$' <<<"$identity" || ! grep -q '^READY$' <<<"$identity"; then
    log_error "Target identity [$identity] does not match the disposable kernel-lab VM"
    exit 1
fi

if ! "$guest" 'test -d /sys/module/kernel_lab'; then
    log_warning "Kernel module [kernel_lab] is not loaded"
    exit 0
fi

log_info "Unloading kernel module [kernel_lab] requested for [$module_folder]"
"$guest" 'sudo rmmod kernel_lab'

log_info "Kernel module [kernel_lab] unloaded"
