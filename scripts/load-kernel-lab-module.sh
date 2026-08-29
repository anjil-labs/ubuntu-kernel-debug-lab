#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Load the selected misc character driver in the disposable guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "load-kernel-lab-module.sh"

guest="$root_dir/scripts/guest.sh"
module_folder="${MODULE:-kernel_lab08}"

# MODULE is a folder name, not a path. Restrict it before using it below.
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

if "$guest" 'test -d /sys/module/kernel_lab'; then
    log_error "Kernel module [kernel_lab] is already loaded"
    log_error "Unload it before loading module source [$module_folder]"
    exit 1
fi

if ! "$guest" "test -f ~/lab/modules/$module_folder/kernel_lab.ko"; then
    log_error "Built module was not found [$module_folder/kernel_lab.ko]"
    log_error "Build module source [$module_folder] first"
    exit 1
fi

log_info "Loading kernel module [kernel_lab.ko] from [$module_folder]"
"$guest" "cd ~/lab/modules/$module_folder && sudo insmod ./kernel_lab.ko"

log_info "Kernel module [kernel_lab] loaded from [$module_folder]"
