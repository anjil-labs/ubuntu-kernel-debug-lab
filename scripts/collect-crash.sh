#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Collect supporting panic evidence from the disposable guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "collect-crash.sh"

guest="$root_dir/scripts/guest.sh"
timestamp=$(date -u +%Y%m%dT%H%M%SZ)
out="$root_dir/artifacts/$timestamp"
serial_log="$root_dir/artifacts/serial.log"

log_info "Creating crash evidence directory [$out]"
mkdir -p "$out"

# Keep the serial log outside the guest so it remains readable while SSH
# is recovering after a panic.
if [[ -f "$serial_log" ]]; then
    cp "$serial_log" "$out/serial.log"
else
    log_warning "Serial log [$serial_log] was not found"
fi

# The guest may still be rebooting and early labs may not have kdump set up.
# Still collect host evidence instead of failing the whole command.
if "$guest" 'true' >/dev/null 2>&1; then
    "$guest" 'uname -a' > "$out/uname.txt" || true
    "$guest" 'cat /proc/cmdline' > "$out/proc-cmdline.txt" || true
    "$guest" 'journalctl -b -1 -k --no-pager 2>/dev/null || true' > "$out/previous-boot-kernel.log" || true
    "$guest" 'sudo find /var/crash -maxdepth 2 -type f -printf "%p %s bytes\n" 2>/dev/null || true' > "$out/var-crash-index.txt" || true
else
    log_warning "Guest SSH is not ready. Collecting host-side serial evidence only"
fi

# FIXME: Copy the chosen dmesg and vmcore files out of /var/crash once the
# decide how to select the right dump. The file list above is not the dump.
log_info "Supporting evidence collected [$out]"
