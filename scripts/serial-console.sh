#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Attach to the QEMU guest serial console.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "serial-console.sh"

serial_socket="$root_dir/.state/qemu-serial.sock"
# The socket exists only while QEMU is running with the serial backend active.
if [[ ! -S "$serial_socket" ]]; then
    log_error "Serial console socket not found [$serial_socket]"
    log_error "Start the VM with [make vm-start] first"
    exit 1
fi

log_info "Attaching to guest serial console"
log_info "Disconnect key [Ctrl+]]"
# socat provides the terminal side of the bidirectional QEMU serial socket.
# The escape key disconnects this client without stopping the guest.
if socat STDIO,rawer,escape=0x1d UNIX-CONNECT:"$serial_socket"; then
    printf '\n'
    log_info "Serial console disconnected"
else
    rc=$?
    printf '\n'
    log_error "Serial console disconnected with status [$rc]"
    exit "$rc"
fi
