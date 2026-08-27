#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Trigger a Magic SysRq panic in the disposable guest only.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "trigger-panic.sh"

guest="$root_dir/scripts/guest.sh"

log_warning "This command will panic the disposable QEMU guest"
log_warning "Target [127.0.0.1:2222]"
log_warning "The SSH disconnect is expected"

# Do not trust the forwarded SSH port for this. Check the hostname and
# cloud-init marker before sending SysRq.
identity=$("$guest" '
hostname
test -f /var/tmp/kernel-lab-ready && echo READY
')
if ! grep -q '^kernel-lab$' <<<"$identity" || ! grep -q '^READY$' <<<"$identity"; then
    log_error "Target identity [$identity] does not match the disposable kernel-lab VM"
    exit 1
fi

log_debug "Guest identity [$identity]"
log_info "Triggering controlled Magic SysRq panic"

# Expect SSH to return a nonzero status when the guest kernel stops responding.
set +e
"$guest" "sudo sh -c '
sync
echo c > /proc/sysrq-trigger
'"
rc=$?
set -e

log_info "SSH exit status [$rc]. A disconnect is expected after the panic"
log_info "Serial evidence [artifacts/serial.log]"
