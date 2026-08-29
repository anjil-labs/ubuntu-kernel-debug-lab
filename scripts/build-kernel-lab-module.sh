#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Build the selected misc character driver against the running guest kernel.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "build-kernel-lab-module.sh"

guest="$root_dir/scripts/guest.sh"
module_folder="${MODULE:-kernel_lab08}"

# MODULE is a folder name, not a path. Restrict it before using it below.
if [[ ! "$module_folder" =~ ^[A-Za-z0-9_-]+$ ]]; then
    log_error "Invalid module folder [$module_folder]"
    exit 1
fi

module_dir="$root_dir/modules/$module_folder"

if [[ ! -d "$module_dir" ]]; then
    log_error "Module folder was not found [$module_dir]"
    exit 1
fi

if [[ ! -f "$module_dir/kernel_lab.c" || ! -f "$module_dir/Makefile" ]]; then
    log_error "Kernel module source is incomplete [$module_folder]"
    exit 1
fi

log_info "Copying module source [$module_folder] into the guest"

# Remove previous output for this source version so only current source is built.
tar -C "$root_dir" -czf - \
    "modules/$module_folder/kernel_lab.c" \
    "modules/$module_folder/Makefile" \
    | "$guest" "
set -e
rm -rf ~/lab/modules/$module_folder
mkdir -p ~/lab/modules
tar -xzf - -C ~/lab
"

# Build in the guest so the module uses headers for the kernel that loads it.
log_info "Building [kernel_lab.ko] from [$module_folder] against the running guest kernel"
"$guest" "
set -e
cd ~/lab/modules/$module_folder
make
modinfo ./kernel_lab.ko
"

log_info "Kernel module [kernel_lab.ko] built from [$module_folder] inside the guest"
