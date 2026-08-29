#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Build the misc character driver against the running guest kernel.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "build-kernel-lab-module.sh"

guest="$root_dir/scripts/guest.sh"

log_info "Copying [kernel_lab] source into the guest"

# Remove previous guest build output so only the current source is compiled.
tar -C "$root_dir" -czf - \
    modules/kernel_lab/kernel_lab.c \
    modules/kernel_lab/Makefile \
    | "$guest" '
set -e
rm -rf ~/lab/modules/kernel_lab
mkdir -p ~/lab
tar -xzf - -C ~/lab
'

# Build in the guest so the module uses headers for the kernel that loads it.
log_info "Building [kernel_lab.ko] against the running guest kernel"
"$guest" '
set -e
cd ~/lab/modules/kernel_lab
make
modinfo ./kernel_lab.ko
'

log_info "Kernel module [kernel_lab.ko] built inside the guest"
