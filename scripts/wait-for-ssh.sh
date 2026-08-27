#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Wait until SSH and the first cloud-init run have finished in the guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "wait-for-ssh.sh"

key="$root_dir/.state/id_ed25519"
ssh_opts=(
    -i "$key"
    -p 2222
    -o BatchMode=yes
    -o StrictHostKeyChecking=no
    -o UserKnownHostsFile=/dev/null
    -o LogLevel=ERROR
    -o ConnectTimeout=3
)

# First TCG boot may spend a long time installing packages. Allow 30 minutes
# by default and can override it with VM_READY_TIMEOUT_SECONDS.
timeout_seconds=${VM_READY_TIMEOUT_SECONDS:-1800}
interval=2
elapsed=0

log_info "Waiting for SSH and cloud-init. Timeout [${timeout_seconds}s]"

# Wait for the cloud-init marker, not just an open SSH port.
while (( elapsed < timeout_seconds )); do
    if ssh "${ssh_opts[@]}" lab@127.0.0.1 \
        'test -f /var/tmp/kernel-lab-ready' >/dev/null 2>&1; then
        log_info "VM ready after approximately [${elapsed}s]"
        exit 0
    fi

    sleep "$interval"
    elapsed=$((elapsed + interval))

    # Print progress every 30 seconds so a slow TCG boot does not look stuck.
    if (( elapsed > 0 && elapsed % 30 == 0 )); then
        log_info "Still waiting. Elapsed [${elapsed}s]"
    fi
done

log_error "VM did not become ready within [${timeout_seconds}s]"
log_error "Inspect [artifacts/serial.log] and run [make doctor]"
exit 1
