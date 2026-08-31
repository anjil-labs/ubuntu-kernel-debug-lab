#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Build and export one project Buildroot image profile from the pinned release.
#
# Inputs: BUILDROOT_DEFCONFIG selects the image definition, EMBEDDED_PROFILE
# selects the artifact namespace, and BUILDROOT_COMPONENT_REBUILD optionally
# forces one SITE_METHOD=local package to be recopied before the normal build.
# Persistent /work, /downloads, /output and /ccache volumes provide the reusable
# state explored in Lab 15. Only bootable evidence is copied to /export.

set -euo pipefail

root_dir=/workspace
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "buildroot-build.sh"

# Pin both the release name and expected commit so the fetched tag can be
# checked before any build work starts.
buildroot_version="2025.02.17"
buildroot_commit="d0820dd09916edcefc44e525355afbea30d5bee4"
buildroot_repo="https://gitlab.com/buildroot.org/buildroot.git"

# These paths are persistent or exported mounts defined by compose.yaml.
buildroot_dir=/work/buildroot
output_dir=/output
profile=${EMBEDDED_PROFILE:-lab15}
export_dir=${EMBEDDED_EXPORT_DIR:-/export/$profile/buildroot}
external_dir="$root_dir/build-systems/buildroot"
defconfig=${BUILDROOT_DEFCONFIG:-kernel_lab15_x86_64_defconfig}
component_package=${BUILDROOT_COMPONENT_PACKAGE:-kernel-lab15ctl}
component_rebuild=${BUILDROOT_COMPONENT_REBUILD:-0}

if [[ "$component_rebuild" != "0" && "$component_rebuild" != "1" ]]; then
    log_error "BUILDROOT_COMPONENT_REBUILD [$component_rebuild] is invalid. Expected [0|1]"
    exit 1
fi

log_info "Preparing Buildroot release [$buildroot_version]"

# Keep the checkout in a persistent volume. A minimal Git repository avoids a
# full clone while still allowing the pinned release tag to be verified.
if [[ ! -d "$buildroot_dir/.git" ]]; then
    rm -rf "$buildroot_dir"
    mkdir -p "$buildroot_dir"
    git -C "$buildroot_dir" init --quiet
    git -C "$buildroot_dir" remote add origin "$buildroot_repo"
fi

# Fetch only the required tag, then verify the object before building it.
git -C "$buildroot_dir" fetch --quiet --depth=1 --force origin \
    "refs/tags/$buildroot_version:refs/tags/$buildroot_version"

actual_commit=$(git -C "$buildroot_dir" rev-parse "refs/tags/$buildroot_version^{commit}")
if [[ "$actual_commit" != "$buildroot_commit" ]]; then
    log_error "Buildroot tag [$buildroot_version] resolved to unexpected commit [$actual_commit]"
    exit 1
fi

git -C "$buildroot_dir" checkout --quiet --detach --force "$buildroot_commit"

# Downloads and compiler-cache entries survive disposable builder containers.
# BR2_CCACHE_DIR overrides Buildroot's configured default cache location.
export BR2_DL_DIR=/downloads
export BR2_CCACHE_DIR=/ccache

# Keep generated Buildroot state under /output rather than changing the
# pinned upstream checkout. Project packages enter through BR2_EXTERNAL.
log_info "Configuring Buildroot external tree [$external_dir]"
make -C "$buildroot_dir" \
    O="$output_dir" \
    BR2_EXTERNAL="$external_dir" \
    "$defconfig"

# Buildroot records completed package stages with stamp files. Editing a file in
# the local package input directory does not remove the copied package files or
# completion stamps. Dirclean removes that package work directory so Buildroot
# copies the current project component files before the normal image build runs.
if [[ "$component_rebuild" == "1" ]]; then
    log_info "Clearing Buildroot component state [package=$component_package]"
    make -C "$buildroot_dir" \
        O="$output_dir" \
        BR2_EXTERNAL="$external_dir" \
        "$component_package-dirclean"
fi

log_info "Building Buildroot target [$defconfig]"
make -C "$buildroot_dir" O="$output_dir"

# The QEMU verification step needs only the kernel and ext2 root filesystem.
kernel_image="$output_dir/images/bzImage"
rootfs_image="$output_dir/images/rootfs.ext2"

if [[ ! -f "$kernel_image" || ! -f "$rootfs_image" ]]; then
    log_error "Expected Buildroot boot artifacts were not produced"
    exit 1
fi

# Export a small release-style evidence set rather than the full build tree.
mkdir -p "$export_dir"
cp "$kernel_image" "$export_dir/bzImage"
cp "$rootfs_image" "$export_dir/rootfs.ext2"

cat > "$export_dir/build-info.txt" <<INFO
build_system=Buildroot
profile=$profile
buildroot_version=$buildroot_version
buildroot_commit=$buildroot_commit
defconfig=$defconfig
ccache_enabled=yes
ccache_dir=/ccache
INFO

(
    cd "$export_dir"
    sha256sum bzImage rootfs.ext2 > checksums.sha256
)

log_info "Buildroot artifacts exported [export_dir=$export_dir]"
