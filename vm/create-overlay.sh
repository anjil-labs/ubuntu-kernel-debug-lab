#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Create a disposable QCOW2 overlay without modifying the Ubuntu base image.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "create-overlay.sh"

base_dir="$root_dir/vm/images/base"
overlay_dir="$root_dir/vm/images/overlays"
image=${UBUNTU_IMAGE:-noble-server-cloudimg-amd64.img}
disk_gb=${VM_DISK_GB:-16}
base="$base_dir/$image"
overlay="$overlay_dir/kernel-lab.qcow2"

log_debug "Base image [$base]"
log_debug "Overlay [$overlay]"
log_debug "Virtual disk size [${disk_gb}G]"

# Do not create the overlay until the verified base image exists.
if [[ ! -f "$base" ]]; then
    log_error "Base image missing [$base]"
    log_error "Run [make setup] first"
    exit 1
fi

mkdir -p "$overlay_dir"
rm -f "$overlay"

# Panic exercises can damage this overlay. Keep the verified Ubuntu image
# unchanged underneath it so a reset does not need another download.
log_info "Creating disposable QCOW2 overlay [$overlay]"
qemu-img create \
    -f qcow2 \
    -F qcow2 \
    -b "$base" \
    "$overlay" "${disk_gb}G"

qemu-img info --backing-chain "$overlay"
log_info "Disposable overlay [created]"
