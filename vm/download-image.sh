#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Download and verify the Ubuntu cloud image used as the base.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "download-image.sh"

base_dir="$root_dir/vm/images/base"
release=${UBUNTU_RELEASE:-noble}
image=${UBUNTU_IMAGE:-noble-server-cloudimg-amd64.img}
base_url="https://cloud-images.ubuntu.com/${release}/current"
image_path="$base_dir/$image"
sums_path="$base_dir/SHA256SUMS"

log_debug "Ubuntu release [$release]"
log_debug "Ubuntu image [$image]"
log_debug "Image URL [$base_url/$image]"

mkdir -p "$base_dir"

# Reuse the image if it is already present. Fetch and check the checksum
# on every setup run so a stale or damaged file is caught.
if [[ ! -f "$image_path" ]]; then
    log_info "Downloading Ubuntu cloud image [$image]"
    curl --fail --location --retry 3 --output "$image_path.part" "$base_url/$image"
    mv "$image_path.part" "$image_path"
else
    log_info "Ubuntu cloud image already present [$image_path]"
fi

log_info "Downloading Ubuntu SHA256 checksums [$base_url/SHA256SUMS]"
curl --fail --location --retry 3 --output "$sums_path" "$base_url/SHA256SUMS"

expected=$(awk -v image="$image" '$2 == "*" image || $2 == image {print $1; exit}' "$sums_path")
# Stop if Ubuntu's checksum file does not contain this image.
if [[ -z "$expected" ]]; then
    log_error "Image [$image] was not found in Ubuntu SHA256SUMS"
    exit 1
fi

actual=$(sha256sum "$image_path" | awk '{print $1}')
# Do not use an image that fails Ubuntu's checksum.
if [[ "$actual" != "$expected" ]]; then
    log_error "SHA256 mismatch for image [$image]"
    log_error "Expected SHA256 [$expected]"
    log_error "Actual SHA256 [$actual]"
    exit 1
fi

log_info "Checksum [verified]"
qemu-img info "$image_path"
