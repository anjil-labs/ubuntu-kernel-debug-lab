#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Prepare persistent Yocto Docker volumes for the non-root Kas/BitBake user.
#
# Compose creates named-volume roots as root. Kas then drops to the mapped host
# UID/GID. This helper runs before that privilege drop and changes only the four
# volume roots, avoiding a recursive ownership walk over large caches.

set -euo pipefail

root_dir=/repo
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "yocto-volumes.sh"

user_id=${USER_ID:-1000}
group_id=${GROUP_ID:-1000}

# This command bypasses the Kas entrypoint so it must retain root privileges
# long enough to change the ownership of newly created Docker volume roots.
if [[ "$(id -u)" != "0" ]]; then
    log_error "Yocto volume preparation must run as root"
    exit 1
fi

# BitBake should run as the mapped host user rather than root.
if [[ "$user_id" == "0" ]]; then
    log_error "Yocto builder requires a non-root host user"
    exit 1
fi

# Change only the volume roots. Files created after this point already use
# the mapped build user, which avoids recursive chown of large Yocto caches.
for directory in /work /build /downloads /sstate; do
    if [[ ! -d "$directory" ]]; then
        log_error "Yocto build volume is missing [$directory]"
        exit 1
    fi

    chown "$user_id:$group_id" "$directory"
    log_debug "Prepared Yocto build volume [$directory] [uid=$user_id] [gid=$group_id]"
done

log_info "Yocto build volumes prepared [uid=$user_id] [gid=$group_id]"
