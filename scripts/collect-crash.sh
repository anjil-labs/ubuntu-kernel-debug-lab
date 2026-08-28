#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Collect panic evidence and prepare the newest kdump for crash analysis.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "collect-crash.sh"

guest="$root_dir/scripts/guest.sh"
timestamp=$(date -u +%Y%m%dT%H%M%SZ)
crash_lab="${CRASH_LAB:-lab05}"

# Keep the lab name predictable before using it in an artifact path.
if [[ ! "$crash_lab" =~ ^lab[0-9]{2}$ ]]; then
    log_error "Invalid crash lab [$crash_lab]. Expected [labNN]"
    exit 1
fi

out="$root_dir/artifacts/$crash_lab/$timestamp"
serial_log="$root_dir/artifacts/serial.log"
expected_kernel="${LAB_KERNEL_RELEASE:-6.8.0-124-generic}"

log_info "Crash artifact lab [$crash_lab]"
log_info "Creating crash evidence directory [$out]"
mkdir -p "$out"

# Keep the serial log outside the guest so it remains readable while SSH
# is recovering after a panic.
if [[ -f "$serial_log" ]]; then
    cp "$serial_log" "$out/serial.log"
else
    log_warning "Serial log [$serial_log] was not found"
fi

# Keep the host serial evidence when the guest has not recovered yet.
if ! "$guest" 'true' >/dev/null 2>&1; then
    log_warning "Guest SSH is not ready. Collected host serial evidence only"
    log_info "Crash evidence collected [$out]"
    exit 0
fi

running_kernel=$("$guest" 'uname -r')
log_info "Expected kernel [$expected_kernel]"
log_info "Running kernel [$running_kernel]"

if [[ "$running_kernel" != "$expected_kernel" ]]; then
    log_error "Running kernel [$running_kernel] does not match expected kernel [$expected_kernel]"
    exit 1
fi

printf '%s\n' "$running_kernel" > "$out/kernel-release.txt"
"$guest" 'uname -a' > "$out/uname.txt"
# Resolve uname in the guest when building the kernel package name.
# shellcheck disable=SC2016
"$guest" 'dpkg-query -W "linux-image-$(uname -r)"' > "$out/kernel-package.txt"
"$guest" 'cat /proc/cmdline' > "$out/proc-cmdline.txt"
"$guest" 'journalctl -b -1 -k --no-pager 2>/dev/null || true' > "$out/previous-boot-kernel.log"
"$guest" 'sudo find /var/crash -maxdepth 2 -type f -printf "%p %s bytes\n" 2>/dev/null || true' > "$out/var-crash-index.txt"

# Ubuntu stores each completed local kdump in a timestamped directory. Select
# the newest directory containing a dump rather than assuming one fixed path.
dump_path=$("$guest" 'sudo find /var/crash -mindepth 2 -maxdepth 2 -type f -name "dump.*" -printf "%p\n" 2>/dev/null | sort | tail -n 1')

if [[ -z "$dump_path" ]]; then
    log_warning "No kdump memory dump was found under [/var/crash]"
    log_info "Supporting crash evidence collected [$out]"
    exit 0
fi

crash_dir=${dump_path%/*}
dmesg_path=$("$guest" "sudo find '$crash_dir' -maxdepth 1 -type f -name 'dmesg.*' -printf '%p\\n' 2>/dev/null | sort | tail -n 1")
dump_name=$(basename "$dump_path")

log_info "Crash directory [$crash_dir]"
log_info "Dump source [$dump_path]"

{
    printf 'Crash directory [%s]\n' "$crash_dir"
    printf 'Dump source [%s]\n' "$dump_path"
    if [[ -n "$dmesg_path" ]]; then
        printf 'Dmesg source [%s]\n' "$dmesg_path"
    fi
} > "$out/kdump-source.txt"

# Stream the original files without changing /var/crash. guest.sh keeps its
# diagnostic messages on stderr so redirected stdout remains binary safe.
"$guest" "sudo cat '$dump_path'" > "$out/$dump_name"

if [[ -n "$dmesg_path" ]]; then
    dmesg_name=$(basename "$dmesg_path")
    "$guest" "sudo cat '$dmesg_path'" > "$out/$dmesg_name"
else
    log_warning "No dmesg file was found in crash directory [$crash_dir]"
fi

original_type=$(file -b "$out/$dump_name")
printf 'Original dump: %s\n' "$original_type" > "$out/dump-type.txt"

dump_kernel=$(printf '%s\n' "$original_type" | sed -n 's/.* release \([^,]*\),.*/\1/p')
if [[ -z "$dump_kernel" ]]; then
    log_error "Could not determine the kernel release stored in dump [$dump_name]"
    exit 1
fi

log_info "Dump kernel [$dump_kernel]"
printf '%s\n' "$dump_kernel" > "$out/dump-kernel-release.txt"
printf 'Dump kernel [%s]\n' "$dump_kernel" >> "$out/kdump-source.txt"

if [[ "$dump_kernel" != "$expected_kernel" ]]; then
    log_error "Dump kernel [$dump_kernel] does not match expected kernel [$expected_kernel]"
    exit 1
fi
log_info "Dump kernel [PASS]"

if [[ "$original_type" == Flattened\ kdump\ compressed\ dump* ]]; then
    log_info "Rearranging flattened dump as analysis file [vmcore]"
    makedumpfile -R "$out/vmcore" < "$out/$dump_name"
    printf 'Analysis dump: %s\n' "$(file -b "$out/vmcore")" >> "$out/dump-type.txt"
else
    log_warning "Dump [$dump_name] is not flattened. No vmcore conversion was performed"
fi

if [[ -f "$out/vmcore" ]]; then
    checksum_files=("$out/$dump_name" "$out/vmcore")
    if [[ -n "${dmesg_name:-}" ]]; then
        checksum_files+=("$out/$dmesg_name")
    fi

    checksum_names=()
    for checksum_file in "${checksum_files[@]}"; do
        checksum_names+=("$(basename "$checksum_file")")
    done

    (cd "$out" && sha256sum "${checksum_names[@]}") > "$out/checksums.sha256"
fi

log_info "Crash evidence collected [$out]"
