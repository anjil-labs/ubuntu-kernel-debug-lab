#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Stop QEMU even if the guest is hung or panicking.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "stop.sh"

pidfile="$root_dir/.state/qemu.pid"
monitor="$root_dir/.state/qemu-monitor.sock"
serial_socket="$root_dir/.state/qemu-serial.sock"

# The guest may be panicking, so ask QEMU itself to quit instead of relying
# on a shutdown command inside the guest.
if [[ -S "$monitor" ]]; then
    log_debug "QEMU monitor [$monitor]"
    printf 'quit\n' | socat - UNIX-CONNECT:"$monitor" >/dev/null 2>&1 || true
fi

# Give QEMU a short time to quit through the monitor before using SIGTERM.
if [[ -f "$pidfile" ]]; then
    pid=$(cat "$pidfile")
    log_debug "QEMU PID [$pid]"

    for _ in {1..20}; do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.25
    done

    # Use SIGTERM only if QEMU is still running.
    if kill -0 "$pid" 2>/dev/null; then
        log_warning "QEMU PID [$pid] did not exit through the monitor. Sending SIGTERM"
        kill "$pid" 2>/dev/null || true
    fi
fi

rm -f "$pidfile" "$monitor" "$serial_socket"
log_info "VM [stopped]"
