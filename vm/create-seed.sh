#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Create the cloud-init seed and SSH key used only by the guest.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "create-seed.sh"

state_dir="$root_dir/.state"
cloud_dir="$root_dir/vm/cloud-init"
key="$state_dir/id_ed25519"
seed="$cloud_dir/seed.img"
kernel_release=${LAB_KERNEL_RELEASE:-6.8.0-124-generic}

if [[ ! "$kernel_release" =~ ^[0-9A-Za-z.+_~-]+$ ]]; then
    log_error "Kernel release contains unsupported characters [$kernel_release]"
    exit 1
fi

mkdir -p "$state_dir"

# Reuse the lab SSH key so VM resets keep the same SSH identity.
if [[ ! -f "$key" ]]; then
    log_info "Generating isolated SSH key [$key]"
    ssh-keygen -q -t ed25519 -N '' -C 'ubuntu-kernel-debug-lab' -f "$key"
else
    log_info "Using existing isolated SSH key [$key]"
fi

public_key=$(cat "$key.pub")
sed \
    -e "s|__SSH_PUBLIC_KEY__|$public_key|" \
    -e "s|__LAB_KERNEL_RELEASE__|$kernel_release|g" \
    "$cloud_dir/user-data" > "$cloud_dir/user-data.generated"

cloud-localds \
    "$seed" \
    "$cloud_dir/user-data.generated" \
    "$cloud_dir/meta-data"

log_info "Pinned guest kernel [$kernel_release]"
log_info "Cloud-init seed created [$seed]"
