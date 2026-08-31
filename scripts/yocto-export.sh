#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Export the selected kernel/rootfs pair from a completed Yocto build.
#
# This script runs inside `kas shell`, after BitBake has finished. YOCTO_IMAGE,
# YOCTO_MACHINE and EMBEDDED_PROFILE identify the deploy artifacts to copy.
# It dereferences Yocto deploy symlinks so artifacts/<profile>/yocto remains
# usable without access to the persistent BitBake build volume.

set -euo pipefail

repo_dir=/repo
# shellcheck source=scripts/lib-log.sh
source "$repo_dir/scripts/lib-log.sh"

enable_script_trace "yocto-export.sh"

# Kas and Compose place the build tree, Poky checkout and exported artifacts
# at these fixed container paths.
machine=${YOCTO_MACHINE:-qemux86-64}
image=${YOCTO_IMAGE:-kernel-lab15-image}
profile=${EMBEDDED_PROFILE:-lab15}
deploy_dir="/build/tmp/deploy/images/$machine"
export_dir=${EMBEDDED_EXPORT_DIR:-/export/$profile/yocto}
poky_dir=/work/poky
kernel_image=${YOCTO_KERNEL_IMAGE:-"$deploy_dir/bzImage-$machine.bin"}
rootfs_image=${YOCTO_ROOTFS_IMAGE:-"$deploy_dir/$image-$machine.rootfs.ext4"}

if [[ ! -e "$kernel_image" ]]; then
    log_error "Yocto kernel image was not found [$kernel_image]"
    exit 1
fi

if [[ ! -e "$rootfs_image" ]]; then
    log_error "Yocto root filesystem image was not found [$rootfs_image]"
    exit 1
fi

# Record the actual checkout used by Kas so exported artifacts remain tied
# to the source revision that produced them.
poky_commit=$(git -C "$poky_dir" rev-parse HEAD)

# Yocto deploy artifacts are commonly symlinks. Dereference them so the
# exported evidence remains usable outside the build volume.
mkdir -p "$export_dir"
cp -L "$kernel_image" "$export_dir/bzImage"
cp -L "$rootfs_image" "$export_dir/rootfs.ext4"

cat > "$export_dir/build-info.txt" <<INFO
build_system=Yocto Project
profile=$profile
release=scarthgap-5.0.19
poky_commit=$poky_commit
machine=$machine
image=$image
INFO

(
    cd "$export_dir"
    sha256sum bzImage rootfs.ext4 > checksums.sha256
)

log_info "Yocto artifacts exported [export_dir=$export_dir]"
