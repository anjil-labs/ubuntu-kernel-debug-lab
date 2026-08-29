#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Build the selected platform-driver lab modules against the running guest kernel.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "build-platform-lab-module.sh"

guest="$root_dir/scripts/guest.sh"
module_folder="${MODULE:-platform_lab11}"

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

if [[ ! -f "$module_dir/Makefile" ]]; then
    log_error "Platform module Makefile was not found [$module_folder]"
    exit 1
fi

mapfile -t source_files < <(
    find "$module_dir" -maxdepth 1 -type f -name '*.c' -printf '%f\n' |
        sort
)

if (( ${#source_files[@]} == 0 )); then
    log_error "Platform module source was not found [$module_folder]"
    exit 1
fi

tar_paths=("modules/$module_folder/Makefile")
for source_file in "${source_files[@]}"; do
    tar_paths+=("modules/$module_folder/$source_file")
done

log_info "Copying platform module source [$module_folder] into the guest"

# Only source inputs are copied. Previous guest build output is removed first.
tar -C "$root_dir" -czf - "${tar_paths[@]}" |
    "$guest" "
set -e
rm -rf ~/lab/modules/$module_folder
mkdir -p ~/lab/modules
tar -xzf - -C ~/lab
"

log_info "Building platform modules from [$module_folder] against the running guest kernel"

"$guest" "
set -e
cd ~/lab/modules/$module_folder
make

found=0
for module in ./*.ko; do
    if [[ ! -f \"\$module\" ]]; then
        continue
    fi

    found=1
    echo
    echo \"[Info] Built platform module [\${module#./}]\"
    modinfo \"\$module\"
done

if [[ \"\$found\" -eq 0 ]]; then
    echo '[Error] Platform module build produced no [.ko] files' >&2
    exit 1
fi
"

log_info "Platform modules built from [$module_folder] inside the guest"
