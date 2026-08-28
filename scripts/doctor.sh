#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Print host and Docker details that are useful when the lab will not start.

# Do not use set -e here. Doctor is most useful when one of these
# checks is already failing.
set -u

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-host.sh
source "$root_dir/scripts/lib-host.sh"

enable_script_trace "doctor.sh"

host_kind=$(lab_host_kind)
kernel=$(uname -r 2>/dev/null || echo unavailable)
architecture=$(uname -m 2>/dev/null || echo unavailable)
repository=$(pwd -P)

log_info "Lab host kind  [$host_kind]"
log_info "Kernel         [$kernel]"
log_info "Architecture   [$architecture]"
log_info "Repository     [$repository]"

# WSL_DISTRO_NAME is only set inside WSL.
if [[ -n ${WSL_DISTRO_NAME:-} ]]; then
    log_info "WSL distribution [$WSL_DISTRO_NAME]"
fi

# Keep going if Docker is broken so doctor can still show the other checks.
if command -v docker >/dev/null 2>&1; then
    docker_client=$(docker version --format '{{.Client.Version}}' 2>/dev/null || echo unavailable)
    docker_server=$(docker version --format '{{.Server.Version}}' 2>/dev/null || echo unavailable)
    docker_context=$(docker context show 2>/dev/null || echo unavailable)
    docker_os=$(docker info --format '{{.OSType}}' 2>/dev/null || echo unavailable)
    compose_version=$(docker compose version --short 2>/dev/null || echo unavailable)

    log_info "Docker client  [$docker_client]"
    log_info "Docker server  [$docker_server]"
    log_info "Docker context [$docker_context]"
    log_info "Docker OS type [$docker_os]"
    log_info "Compose        [$compose_version]"
else
    log_warning "Docker [not found]"
fi

# /dev/kvm may appear in WSL. Keep TCG on the supported Windows path.
if [[ -c /dev/kvm ]]; then
    log_info "/dev/kvm [present]"
else
    log_info "/dev/kvm [not present]"
fi

# Show the Windows acceleration and filesystem choices together.
if [[ "$host_kind" == windows-wsl2 ]]; then
    log_info "Windows acceleration path [TCG]"
    if lab_repo_is_windows_mount; then
        log_warning "WSL filesystem [Windows-mounted path]"
    else
        log_info "WSL filesystem [Linux filesystem]"
    fi
fi

# Include memory and free space because low resources can slow setup and dumps.
if command -v free >/dev/null 2>&1; then
    linux_memory=$(free -h | awk '/^Mem:/ {print $2 " total, " $7 " available"}')
    log_info "Linux memory [$linux_memory]"
fi

filesystem_free=$(df -h . | awk 'NR==2 {print $4 " available"}')
log_info "Filesystem free [$filesystem_free]"
