#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Load the teaching module that panics the disposable guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "load-panic-module.sh"

guest="$root_dir/scripts/guest.sh"

# Do not trust the forwarded SSH port for a destructive command. Check
# the guest name and the cloud-init marker first.
identity=$("$guest" '
hostname
test -f /var/tmp/kernel-lab-ready && echo READY
')
if ! grep -q '^kernel-lab$' <<<"$identity" || ! grep -q '^READY$' <<<"$identity"; then
    log_error "Target identity [$identity] does not match the disposable kernel-lab VM"
    exit 1
fi

log_warning "Loading [panic_lab.ko] will panic the disposable QEMU guest"
log_warning "The SSH disconnect is expected"

# Expect insmod to lose SSH when panic() stops the guest kernel.
set +e
"$guest" 'cd ~/lab/modules/panic_lab && sudo insmod ./panic_lab.ko'
rc=$?
set -e

log_info "SSH exit status [$rc]. A disconnect is expected after module insertion"
