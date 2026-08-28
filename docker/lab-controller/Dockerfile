# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive

# QEMU provides the crash boundary. The controller contains the VM management
# and analysis tools used around the disposable guest.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        binutils \
        ca-certificates \
        cloud-image-utils \
        coreutils \
        crash \
        curl \
        file \
        jq \
        make \
        makedumpfile \
        netcat-openbsd \
        openssh-client \
        procps \
        qemu-system-x86 \
        qemu-utils \
        shellcheck \
        socat \
        ubuntu-dbgsym-keyring \
    && rm -rf /var/lib/apt/lists/*

# Debug packages are large, so only configure the repository here. make symbols
# downloads the exact package needed by the selected crash dump.
RUN printf '%s\n' \
        'Types: deb' \
        'URIs: http://ddebs.ubuntu.com' \
        'Suites: noble noble-updates' \
        'Components: main restricted universe multiverse' \
        'Signed-By: /usr/share/keyrings/ubuntu-dbgsym-keyring.gpg' \
        > /etc/apt/sources.list.d/ddebs.sources

WORKDIR /workspace
