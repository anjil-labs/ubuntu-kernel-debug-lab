#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Open the fixed SSH path from the controller to the disposable guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "guest.sh"

key="$root_dir/.state/id_ed25519"

log_debug "SSH key [$key]"
log_debug "SSH target [lab@127.0.0.1:2222]"

ssh \
    -i "$key" \
    -p 2222 \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o LogLevel=ERROR \
    lab@127.0.0.1 "$@"
