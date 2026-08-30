#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Clear selected persistent Yocto build state.

set -euo pipefail

root_dir=/repo
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "yocto-reset.sh"

# Supported values: build | cold
reset_mode=${YOCTO_RESET_MODE:-build}
build_dir=/build
download_dir=/downloads
sstate_dir=/sstate

# This script bypasses the Kas entrypoint and removes generated state. Require
# root so stale files from an interrupted build cannot block cleanup.
if [[ "$(id -u)" != "0" ]]; then
    log_error "Yocto build state reset must run as root"
    exit 1
fi

case "$reset_mode" in
    build)
        reset_dirs=("$build_dir")
        ;;
    cold)
        reset_dirs=("$build_dir" "$download_dir" "$sstate_dir")
        ;;
    *)
        log_error "YOCTO_RESET_MODE [$reset_mode] is invalid. Expected [build|cold]"
        exit 1
        ;;
esac

for directory in "${reset_dirs[@]}"; do
    if [[ ! -d "$directory" ]]; then
        log_error "Yocto state directory is missing [$directory]"
        exit 1
    fi

    # Delete generated contents while keeping the Docker volume root mounted.
    find "$directory" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +

    remaining_path=$(find "$directory" -mindepth 1 -print -quit)
    if [[ -n "$remaining_path" ]]; then
        log_error "Yocto state reset left files behind [$remaining_path]"
        exit 1
    fi

done

if [[ "$reset_mode" == "cold" ]]; then
    log_info "Yocto cold state cleared [build=/build] [downloads=/downloads] [sstate=/sstate]"
    log_info "Yocto source checkout preserved [work=/work]"
else
    log_info "Yocto active build state cleared [build_dir=/build]"
    log_info "Yocto reusable state preserved [work=/work] [downloads=/downloads] [sstate=/sstate]"
fi
