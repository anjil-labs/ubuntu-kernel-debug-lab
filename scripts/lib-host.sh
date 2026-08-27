#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Host checks used by scripts that run outside the controller.

lib_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/lib-log.sh
source "$lib_dir/lib-log.sh"

# Keep this file dependent only on lib-log.sh because preflight runs before
# the controller exists, including on a basic Ubuntu WSL install.

# lab_host_kind
#
# Description:
#   Identify the supported host environment from the running kernel.
#
# Inputs:
#   None.
#
# Outputs:
#   Writes one host kind to stdout.
#   Expected values are windows-wsl2, windows-wsl-unknown, linux-native,
#   or unsupported.
#
# Returns:
#   0 - Host kind was determined.
#
# Side effects:
#   None.
lab_host_kind()
{
    local os
    local release
    local host_kind

    trace_enter "lib-host.sh.lab_host_kind()"

    os=$(uname -s 2>/dev/null || printf 'unknown')
    release=$(uname -r 2>/dev/null || printf 'unknown')
    host_kind="unsupported"

    # Linux shells only. On Windows, run through Ubuntu WSL2,
    # where uname still reports Linux.
    if [[ "$os" == "Linux" ]]; then
        # Use the Microsoft kernel string to tell WSL from native Linux.
        if grep -qi 'microsoft.*WSL2' <<<"$release"; then
            host_kind="windows-wsl2"
        elif grep -qi 'microsoft' <<<"$release"; then
            host_kind="windows-wsl-unknown"
        else
            host_kind="linux-native"
        fi
    fi

    printf '%s\n' "$host_kind"
    trace_exit "lib-host.sh.lab_host_kind()" 0
}

# lab_repo_is_windows_mount
#
# Description:
#   Check whether the repository is under a Windows mount in WSL.
#
# Inputs:
#   None.
#
# Outputs:
#   None.
#
# Returns:
#   0 - Repository path is under /mnt/<drive>/.
#   1 - Repository path is in the Linux filesystem.
#
# Side effects:
#   None.
lab_repo_is_windows_mount()
{
    local path
    local rc

    trace_enter "lib-host.sh.lab_repo_is_windows_mount()"

    path=$(pwd -P)
    rc=1

    # WSL mounts Windows drives under /mnt/<drive>. Keep QCOW2 files on the
    # Linux filesystem because crossing that boundary is slower.
    if [[ "$path" =~ ^/mnt/[A-Za-z]/ ]]; then
        rc=0
    fi

    trace_exit "lib-host.sh.lab_repo_is_windows_mount()" "$rc"
    return "$rc"
}
