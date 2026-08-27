# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive

# QEMU is the crash boundary. This image only contains the tools needed to
# need to build, start and inspect the disposable guest.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        bash \
        ca-certificates \
        cloud-image-utils \
        coreutils \
        curl \
        file \
        jq \
        make \
        netcat-openbsd \
        openssh-client \
        procps \
        qemu-system-x86 \
        qemu-utils \
        shellcheck \
        socat \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /workspace
