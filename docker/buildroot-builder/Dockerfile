# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

FROM debian:12-slim

ARG DEBIAN_FRONTEND=noninteractive

# Keep the build host separate from the kernel debug controller. These are the
# normal host tools needed by the pinned Buildroot x86-64 configuration.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        bc \
        binutils \
        build-essential \
        bzip2 \
        ca-certificates \
        cpio \
        file \
        git \
        gzip \
        libncurses-dev \
        patch \
        passwd \
        perl \
        python3 \
        rsync \
        tar \
        unzip \
        util-linux \
        wget \
        xz-utils \
    && rm -rf /var/lib/apt/lists/*

COPY scripts/lib-log.sh /usr/local/lib/ubuntu-kernel-debug-lab/lib-log.sh
COPY docker/buildroot-builder/entrypoint.sh /usr/local/bin/buildroot-entrypoint
RUN chmod 0755 /usr/local/bin/buildroot-entrypoint

ENTRYPOINT ["/usr/local/bin/buildroot-entrypoint"]
CMD ["bash"]
