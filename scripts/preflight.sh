#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Check the supported Windows/WSL2 or native Linux host prerequisites.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-host.sh
source "$root_dir/scripts/lib-host.sh"

enable_script_trace "preflight.sh"

fail=0
# Expected values: windows-wsl2 | windows-wsl-unknown | linux-native | unsupported.
host_kind=$(lab_host_kind)

# Run lab commands from Linux. On Windows, use Ubuntu WSL2.
if [[ $(uname -s) != Linux ]]; then
    log_error "Run the lab from Ubuntu under WSL2 or from a native Linux shell"
    log_error "Direct PowerShell or CMD execution is not an acceptance path"
    fail=1
fi

# The current guest image is x86-64, so reject other host architectures here.
case $(uname -m) in
    x86_64|amd64)
        ;;
    *)
        log_error "The current lab guest is x86-64. Host architecture [$(uname -m)]"
        fail=1
        ;;
esac

# Report the detected host path and stop unsupported WSL setups here.
case "$host_kind" in
    windows-wsl2)
        log_info "Host mode [Windows 11 + WSL2]"
        ;;
    windows-wsl-unknown)
        log_error "WSL was detected. The kernel does not identify itself as WSL2"
        log_error "Run [wsl.exe -l -v] from Windows and check this distribution uses version [2]"
        fail=1
        ;;
    linux-native)
        log_info "Host mode [Native Linux]"
        ;;
    *)
        log_error "Unsupported host environment [$host_kind]"
        fail=1
        ;;
esac

# Docker Desktop WSL integration is separate from the WSL2 backend. Check
# both the CLI and daemon connection.
if ! command -v docker >/dev/null 2>&1; then
    log_error "Docker is not available in this shell"
    if [[ "$host_kind" == windows-* ]]; then
        log_error "Enable Docker Desktop WSL integration for this Ubuntu distribution"
    fi
    fail=1
elif ! docker info >/dev/null 2>&1; then
    log_error "The Docker daemon is not reachable from this shell"
    if [[ "$host_kind" == windows-* ]]; then
        log_error "Start Docker Desktop and verify WSL2 Linux-container integration"
    fi
    fail=1
fi

# The controller needs Docker Compose and Linux containers.
if command -v docker >/dev/null 2>&1; then
    if ! docker compose version >/dev/null 2>&1; then
        log_error "Docker Compose v2 [docker compose] is required"
        fail=1
    fi

    docker_os=$(docker info --format '{{.OSType}}' 2>/dev/null || true)
    if [[ -n "$docker_os" && "$docker_os" != "linux" ]]; then
        log_error "Docker OS type [$docker_os]. This lab requires [linux] containers"
        fail=1
    fi
fi

# QCOW2 I/O is slower under /mnt/c. Warn about that layout without blocking it.
if [[ "$host_kind" == windows-wsl2 ]] && lab_repo_is_windows_mount; then
    log_warning "Repository path [$(pwd -P)] is on a Windows-mounted WSL filesystem"
    log_warning "Prefer a Linux path such as [~/src/ubuntu-kernel-debug-lab]"
fi

# Stop here if any required check failed.
if [[ $fail -ne 0 ]]; then
    exit 1
fi

kernel=$(uname -r)
architecture=$(uname -m)
docker_version=$(docker --version)
compose_version=$(docker compose version --short)
docker_os=$(docker info --format '{{.OSType}}')

log_info "Kernel [$kernel]"
log_info "Architecture [$architecture]"
log_info "Docker [$docker_version]"
log_info "Compose [$compose_version]"
log_info "Docker OS [$docker_os]"

# Use TCG on Windows. On native Linux, use KVM only when /dev/kvm is usable.
if [[ "$host_kind" == windows-wsl2 ]]; then
    log_info "QEMU acceleration [TCG]"
elif [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then
    log_info "QEMU acceleration [KVM]"
else
    log_info "QEMU acceleration [TCG fallback]"
fi

# Low memory is not fatal. It can make the first TCG boot very slow.
if command -v free >/dev/null 2>&1; then
    mem_mb=$(free -m | awk '/^Mem:/ {print $2}')
    if [[ -n ${mem_mb:-} && $mem_mb -lt 6144 ]]; then
        log_warning "Linux memory [${mem_mb} MiB]. Recommended minimum [6144 MiB]"
    fi
fi

avail_kb=$(df -Pk . | awk 'NR==2 {print $4}')
# Warn when free space is low because images and crash dumps can be large.
if [[ -n ${avail_kb:-} && $avail_kb -lt 8388608 ]]; then
    log_warning "Filesystem free space is below the recommended minimum [8 GiB]"
fi

log_info "Preflight [PASS]"
