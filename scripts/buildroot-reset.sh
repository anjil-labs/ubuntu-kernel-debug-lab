#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Clear selected persistent Buildroot build state.

set -euo pipefail

root_dir=/workspace
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "buildroot-reset.sh"

# Supported values: output | cold
reset_mode=${BUILDROOT_RESET_MODE:-output}
output_dir=/output
download_dir=/downloads
ccache_dir=/ccache

case "$reset_mode" in
    output)
        reset_dirs=("$output_dir")
        ;;
    cold)
        reset_dirs=("$output_dir" "$download_dir" "$ccache_dir")
        ;;
    *)
        log_error "BUILDROOT_RESET_MODE [$reset_mode] is invalid. Expected [output|cold]"
        exit 1
        ;;
esac

for directory in "${reset_dirs[@]}"; do
    if [[ ! -d "$directory" ]]; then
        log_error "Buildroot state directory is missing [$directory]"
        exit 1
    fi

    # Delete generated contents while keeping the Docker volume root mounted.
    find "$directory" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +

    remaining_path=$(find "$directory" -mindepth 1 -print -quit)
    if [[ -n "$remaining_path" ]]; then
        log_error "Buildroot state reset left files behind [$remaining_path]"
        exit 1
    fi

done

if [[ "$reset_mode" == "cold" ]]; then
    log_info "Buildroot cold state cleared [output=/output] [downloads=/downloads] [ccache=/ccache]"
    log_info "Buildroot source checkout preserved [work=/work]"
else
    log_info "Buildroot active output state cleared [output=/output]"
    log_info "Buildroot reusable state preserved [work=/work] [downloads=/downloads] [ccache=/ccache]"
fi
