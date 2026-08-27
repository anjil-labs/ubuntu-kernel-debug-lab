#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Select the Compose configuration and QEMU acceleration for this host.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-host.sh
source "$root_dir/scripts/lib-host.sh"

enable_script_trace "compose.sh"
cd "$root_dir"

# Expected values: windows-wsl2 | windows-wsl-unknown | linux-native | unsupported.
host_kind=$(lab_host_kind)
# Expected values: auto | tcg | kvm.
requested_accel=${LAB_ACCEL:-auto}
# Starting with TCG. Native Linux can switch to KVM below.
effective_accel="tcg"
compose_files=(-f compose.yaml)

# Keeping Windows on TCG for now. /dev/kvm may appear in WSL. The basic
# Windows path should not depend on nested KVM through Docker Desktop.
case "$requested_accel" in
    auto)
        if [[ "$host_kind" == "linux-native" && -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then
            effective_accel="kvm"
            compose_files+=(-f compose.kvm.yaml)
        fi
        ;;
    tcg)
        effective_accel="tcg"
        ;;
    kvm)
        # Allow an explicit KVM request only on native Linux.
        if [[ "$host_kind" != "linux-native" ]]; then
            log_error "LAB_ACCEL [kvm] is supported only on the native Linux host path"
            exit 1
        fi

        # Stop here if /dev/kvm is not usable instead of starting a broken setup.
        if [[ ! -c /dev/kvm || ! -r /dev/kvm || ! -w /dev/kvm ]]; then
            log_error "LAB_ACCEL [kvm] was requested but device [/dev/kvm] is not usable"
            exit 1
        fi

        effective_accel="kvm"
        compose_files+=(-f compose.kvm.yaml)
        ;;
    *)
        log_error "LAB_ACCEL [$requested_accel] is invalid. Expected [auto|tcg|kvm]"
        exit 1
        ;;
esac

export LAB_HOST_KIND="$host_kind"
export LAB_ACCEL_EFFECTIVE="$effective_accel"

# First WSL run left files in artifacts/ owned by root. Running the controller
# with the host UID/GID keeps bind mounted files editable.
LAB_UID="$(id -u)"
LAB_GID="$(id -g)"

export LAB_UID
export LAB_GID

# On native Linux, add the KVM device group to the container running as the host user.
if [[ "$effective_accel" == "kvm" ]]; then
    LAB_KVM_GID="$(stat -c '%g' /dev/kvm)"
    export LAB_KVM_GID
fi

log_debug "Host kind [$host_kind]"
log_debug "Requested acceleration [$requested_accel]"
log_debug "Effective acceleration [$effective_accel]"
log_debug "Host UID [$LAB_UID]"
log_debug "Host GID [$LAB_GID]"

# This wrapper only picks the Compose files and acceleration mode. Replacing
# it with Compose keeps Docker signal handling normal.
trace_handoff "compose.sh" "docker compose"
trap - EXIT
exec docker compose "${compose_files[@]}" "$@"
