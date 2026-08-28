#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Configure the guest to reserve memory and capture kernel crash dumps.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "configure-kdump.sh"

guest="$root_dir/scripts/guest.sh"

log_info "Configuring crashkernel memory and kdump in the guest"

"$guest" 'sudo bash -s' <<'GUEST_SCRIPT'
set -euo pipefail

# Keep kdump boot arguments separate from the file that selects the lab kernel.
cat >/etc/default/grub.d/99-kernel-debug-lab-kdump.cfg <<'EOF_GRUB'
# Keep the serial console during a crash and reserve memory for kdump.
GRUB_CMDLINE_LINUX_DEFAULT="crashkernel=512M console=ttyS0,115200n8 sysrq_always_enabled=1"
EOF_GRUB

# Ubuntu may already have USE_KDUMP in this file. Update it if present
# and add it if it does not.
if [[ -f /etc/default/kdump-tools ]]; then
    if grep -q '^USE_KDUMP=' /etc/default/kdump-tools; then
        sed -i 's/^USE_KDUMP=.*/USE_KDUMP=1/' /etc/default/kdump-tools
    else
        echo 'USE_KDUMP=1' >> /etc/default/kdump-tools
    fi
fi

update-grub

printf '[Info] kdump configuration written\n'
printf '[Info] A reboot is required before crashkernel memory is reserved\n'
GUEST_SCRIPT

log_info "Guest kdump configuration completed"
