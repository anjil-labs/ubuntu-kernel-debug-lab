#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Inspect, prepare or reset the project Buildroot compiler cache.

set -euo pipefail

root_dir=/workspace
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "buildroot-ccache.sh"

action=${BUILDROOT_CCACHE_ACTION:-stats}
buildroot_dir=/work/buildroot
output_dir=/output
external_dir="$root_dir/build-systems/buildroot"

export BR2_CCACHE_DIR=/ccache

if [[ ! -f "$buildroot_dir/Makefile" || ! -f "$output_dir/.config" ]]; then
    log_error "Buildroot must be configured before compiler-cache management"
    exit 1
fi

run_ccache_options()
{
    local options="$1"

    make -C "$buildroot_dir" \
        O="$output_dir" \
        BR2_EXTERNAL="$external_dir" \
        CCACHE_OPTIONS="$options" \
        ccache-options
}

# The cross-compiler executable is Buildroot's toolchain wrapper. BR2_CCACHE
# changes how that wrapper is compiled, so an output tree created before
# ccache was enabled can contain a valid but non-ccache-aware wrapper.
find_target_compiler()
{
    find "$output_dir/host/bin" \
        -maxdepth 1 \
        -type l \
        -name '*-buildroot-linux-gnu-gcc' \
        -print \
        -quit
}

wrapper_uses_ccache()
{
    local compiler="$1"
    local wrapper_trace

    wrapper_trace=$(
        BR2_DEBUG_WRAPPER=1 \
        BR2_USE_CCACHE=1 \
        BR_CACHE_DIR=/ccache \
        "$compiler" -dumpmachine 2>&1
    )

    grep -Fq '/bin/ccache' <<< "$wrapper_trace"
}

prepare_ccache_toolchain()
{
    local compiler

    if ! grep -qx 'BR2_CCACHE=y' "$output_dir/.config"; then
        log_error "Buildroot configuration does not have BR2_CCACHE enabled"
        return 1
    fi

    # Ensure the Buildroot-hosted ccache binary exists before probing the
    # target compiler wrapper. This is normally already satisfied by the build.
    make -C "$buildroot_dir" \
        O="$output_dir" \
        BR2_EXTERNAL="$external_dir" \
        host-ccache

    compiler=$(find_target_compiler)
    if [[ -z "$compiler" ]]; then
        log_error "Buildroot target compiler wrapper could not be located [host=$output_dir/host/bin]"
        return 1
    fi

    if wrapper_uses_ccache "$compiler"; then
        log_info "Buildroot target compiler wrapper already uses ccache [compiler=$compiler]"
        return 0
    fi

    # BR2_CCACHE was added after some existing output trees had already built
    # host-gcc-final. Re-run that package's build/install steps so Buildroot
    # regenerates its own wrapper with -DBR_CCACHE. The cross compiler and
    # sysroot do not need a destructive /output reset for this transition.
    log_info "Refreshing Buildroot target compiler wrapper [reason=ccache support missing]"
    make -C "$buildroot_dir" \
        O="$output_dir" \
        BR2_EXTERNAL="$external_dir" \
        host-gcc-final-rebuild

    compiler=$(find_target_compiler)
    if [[ -z "$compiler" ]] || ! wrapper_uses_ccache "$compiler"; then
        log_error "Buildroot target compiler wrapper still does not use ccache after refresh"
        return 1
    fi

    log_info "Buildroot target compiler wrapper refreshed with ccache support [compiler=$compiler]"
}

case "$action" in
    prepare)
        prepare_ccache_toolchain
        ;;
    reset)
        # Clear cached compiler results and statistics while leaving Buildroot
        # package work state untouched. The next forced compilation is a miss.
        run_ccache_options --clear
        run_ccache_options --zero-stats
        log_info "Buildroot compiler cache reset [ccache=/ccache]"
        ;;
    zero-stats)
        # Keep cached compiler results but restart counters so the next build
        # can be measured independently from earlier compiler activity.
        run_ccache_options --zero-stats
        log_info "Buildroot compiler-cache statistics reset"
        ;;
    stats)
        # Keep the normal Buildroot target for interactive inspection. Its
        # formatting is intended for people rather than scripts.
        make -C "$buildroot_dir" \
            O="$output_dir" \
            BR2_EXTERNAL="$external_dir" \
            ccache-stats
        ;;
    print-stats)
        # ccache documents --print-stats as the machine-readable interface.
        # Use it for scenario assertions so ccache display formatting changes
        # cannot break the evidence parser.
        run_ccache_options --print-stats
        ;;
    *)
        log_error "BUILDROOT_CCACHE_ACTION [$action] is invalid. Expected [prepare|reset|zero-stats|stats|print-stats]"
        exit 1
        ;;
esac
