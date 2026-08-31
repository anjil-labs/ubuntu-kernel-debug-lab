#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Attach the host terminal to a running QEMU serial Unix socket.
#
# The persistent guest is started separately by embedded-vm.sh. This script does
# not start or stop QEMU. socat puts the local terminal in raw mode and forwards
# bytes in both directions. Ctrl+] closes only this client connection.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "serial-console.sh"

serial_socket=${SERIAL_SOCKET:-"$root_dir/.state/qemu-serial.sock"}

# SERIAL_SOCKET can be supplied as an absolute path or as a repository-relative
# path from the Make target. Relative overrides stay anchored to the repository.
if [[ "$serial_socket" != /* ]]; then
    serial_socket="$root_dir/$serial_socket"
fi
# The socket exists only while QEMU is running with the serial backend active.
if [[ ! -S "$serial_socket" ]]; then
    log_error "Serial console socket not found [$serial_socket]"
    log_error "No persistent embedded guest is available for serial attachment"
    log_info "Start one first, for example [make image-start PROFILE=lab16 SYSTEM=buildroot]"
    exit 1
fi

log_info "Attaching to guest serial console"
log_info "Guest output emitted before attachment remains in the console serial log"
log_info "Press [Enter] after connecting if the shell prompt was emitted before attachment"
log_info "Disconnect key [Ctrl+]]"
# socat provides the terminal side of the bidirectional QEMU serial socket.
# rawer avoids local line processing competing with the target terminal settings.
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
