#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Run Buildroot with the host user's UID/GID while keeping caches in volumes.

set -euo pipefail

# shellcheck source=scripts/lib-log.sh
source /usr/local/lib/ubuntu-kernel-debug-lab/lib-log.sh

enable_script_trace "buildroot-builder/entrypoint.sh"

user_id=${USER_ID:-1000}
group_id=${GROUP_ID:-1000}

if [[ "$user_id" == "0" ]]; then
    log_error "Buildroot builder requires a non-root host user"
    exit 1
fi

# Reuse an existing numeric group when the base image already has one.
# Otherwise create the mapped host group used for generated files.
if group_name=$(getent group "$group_id" | cut -d: -f1); then
    :
else
    group_name="labbuild"
    groupadd --gid "$group_id" "$group_name"
fi

# Resolve the same way for the user so arbitrary host UIDs remain usable.
if user_name=$(getent passwd "$user_id" | cut -d: -f1); then
    :
else
    user_name="labbuild"
    useradd --uid "$user_id" --gid "$group_id" --create-home "$user_name"
fi

# Named volumes start with root ownership. Only the volume roots need changing
# because later build output is created directly by the mapped host user.
for directory in /work /output /downloads /ccache; do
    chown "$user_id:$group_id" "$directory"
done

# Root is needed only for identity and volume setup. Run the build itself as
# the mapped user so output and caches are not owned by root.
trace_handoff "buildroot-builder/entrypoint.sh" "$1"
exec runuser -u "$user_name" -g "$group_name" -- "$@"
