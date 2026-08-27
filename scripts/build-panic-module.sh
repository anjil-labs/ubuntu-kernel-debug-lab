#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Build the teaching kernel module against the running guest kernel.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "build-panic-module.sh"

guest="$root_dir/scripts/guest.sh"

log_info "Copying kernel module source into the guest"

# Build the module in the guest so it uses headers for the same kernel
# that will load it.
tar -C "$root_dir" -czf - modules/panic_lab \
    | "$guest" 'mkdir -p ~/lab && tar -xzf - -C ~/lab'

log_info "Building [panic_lab.ko] against the running guest kernel"
"$guest" '
set -e
cd ~/lab/modules/panic_lab
make clean >/dev/null 2>&1 || true
make
modinfo ./panic_lab.ko
'

log_info "Kernel module [panic_lab.ko] built inside the guest"
