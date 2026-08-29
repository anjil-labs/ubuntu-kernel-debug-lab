#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Download and verify the Ubuntu debug symbols matching the selected crash dump.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "get-debug-symbols.sh"

crash_lab="${CRASH_LAB:-lab05}"
expected_kernel=${LAB_KERNEL_RELEASE:-6.8.0-124-generic}
artifacts_dir="$root_dir/artifacts"
crash_lab_dir="$artifacts_dir/$crash_lab"
symbols_root="$artifacts_dir/symbols"

if [[ ! "$crash_lab" =~ ^lab[0-9]{2}$ ]]; then
    log_error "Invalid crash artifact lab [$crash_lab]"
    exit 1
fi

if [[ ! -d "$crash_lab_dir" ]]; then
    log_error "Crash artifacts were not found [$crash_lab_dir]"
    log_error "Run [make collect CRASH_LAB=$crash_lab] after a completed kdump first"
    exit 1
fi

# Collection directories use UTC timestamps.
collection=$(find "$crash_lab_dir" \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    -printf '%p\n' \
    | sort \
    | tail -n 1)

if [[ -z "$collection" ]]; then
    log_error "No crash collection was found [$crash_lab_dir]"
    exit 1
fi

kernel_release_file="$collection/dump-kernel-release.txt"
kernel_package_file="$collection/kernel-package.txt"

if [[ ! -f "$kernel_release_file" || ! -f "$kernel_package_file" ]]; then
    log_error "Crash collection is missing kernel provenance [$collection]"
    exit 1
fi

kernel_release=$(<"$kernel_release_file")
read -r kernel_package package_version < "$kernel_package_file"
expected_package="linux-image-$kernel_release"

log_info "Crash artifact lab [$crash_lab]"
log_info "Crash collection [${collection#"$root_dir"/}]"
log_info "Dump kernel [$kernel_release]"
log_info "Kernel package [$kernel_package]"
log_info "Kernel package version [$package_version]"

if [[ "$kernel_release" != "$expected_kernel" ]]; then
    log_error "Dump kernel [$kernel_release] does not match expected kernel [$expected_kernel]"
    exit 1
fi

if [[ "$kernel_package" != "$expected_package" || -z "$package_version" ]]; then
    log_error "Kernel package provenance is not valid [$kernel_package $package_version]"
    exit 1
fi

symbol_package="linux-image-unsigned-${kernel_release}-dbgsym"
madison=$(apt-cache madison "$symbol_package")
available_version=$(awk -v expected="$package_version" '$3 == expected { print $3; exit }' <<< "$madison")

log_info "Debug symbol package [$symbol_package]"
if [[ "$available_version" != "$package_version" ]]; then
    log_error "Matching debug symbols are not available [$package_version]"
    exit 1
fi
log_info "Debug symbol version [$available_version] [PASS]"

architecture=$(dpkg --print-architecture)
symbols_dir="$symbols_root/$package_version"
ddeb_name="${symbol_package}_${package_version}_${architecture}.ddeb"
ddeb="$symbols_dir/$ddeb_name"
vmlinux_name="vmlinux-$kernel_release"
vmlinux="$symbols_dir/$vmlinux_name"

mkdir -p "$symbols_dir"

if [[ -f "$ddeb" ]]; then
    log_info "Using existing debug package [${ddeb#"$root_dir"/}]"
else
    log_info "Downloading debug package [$symbol_package=$package_version]"
    (
        cd "$symbols_dir"
        apt-get download "$symbol_package=$package_version"
    )
fi

if [[ ! -f "$ddeb" ]]; then
    log_error "Downloaded debug package was not found [$ddeb]"
    exit 1
fi

actual_package=$(dpkg-deb -f "$ddeb" Package)
actual_version=$(dpkg-deb -f "$ddeb" Version)
actual_architecture=$(dpkg-deb -f "$ddeb" Architecture)

if [[ "$actual_package" != "$symbol_package" \
    || "$actual_version" != "$package_version" \
    || "$actual_architecture" != "$architecture" ]]; then
    log_error "Downloaded debug package metadata does not match the crash dump"
    exit 1
fi

if [[ -f "$vmlinux" ]]; then
    log_info "Using existing vmlinux [${vmlinux#"$root_dir"/}]"
else
    log_info "Extracting vmlinux [$vmlinux_name]"
    temp_vmlinux="$vmlinux.tmp"
    rm -f "$temp_vmlinux"

    if ! dpkg-deb --fsys-tarfile "$ddeb" \
        | tar -xOf - "./usr/lib/debug/boot/$vmlinux_name" \
        > "$temp_vmlinux"; then
        rm -f "$temp_vmlinux"
        log_error "Could not extract vmlinux from debug package [$ddeb_name]"
        exit 1
    fi

    mv "$temp_vmlinux" "$vmlinux"
fi

vmlinux_type=$(file -b "$vmlinux")
if [[ "$vmlinux_type" != *"ELF 64-bit"* || "$vmlinux_type" != *"not stripped"* ]]; then
    log_error "Extracted vmlinux is not an unstripped 64-bit ELF file [$vmlinux_type]"
    exit 1
fi

sections=$(readelf -S "$vmlinux")
if [[ "$sections" != *".debug_info"* || "$sections" != *".debug_line"* ]]; then
    log_error "Extracted vmlinux does not contain the expected DWARF sections"
    exit 1
fi

notes=$(readelf -n "$vmlinux")
build_id=$(awk '/Build ID:/ { print $3; exit }' <<< "$notes")
if [[ -z "$build_id" ]]; then
    log_error "Could not read the vmlinux build ID"
    exit 1
fi

{
    printf 'Package: %s\n' "$actual_package"
    printf 'Version: %s\n' "$actual_version"
    printf 'Architecture: %s\n' "$actual_architecture"
    printf 'Kernel release: %s\n' "$kernel_release"
    printf 'Build ID: %s\n' "$build_id"
    printf 'Source collection: %s\n' "${collection#"$root_dir"/}"
} > "$symbols_dir/debug-symbol-package.txt"

(
    cd "$symbols_dir"
    sha256sum "$ddeb_name" "$vmlinux_name"
) > "$symbols_dir/checksums.sha256"

log_info "vmlinux build ID [$build_id]"
log_info "Matching vmlinux [${vmlinux#"$root_dir"/}] [PASS]"
