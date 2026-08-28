#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Start the disposable Ubuntu guest with the selected QEMU acceleration mode.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "start.sh"

state_dir="$root_dir/.state"
overlay="$root_dir/vm/images/overlays/kernel-lab.qcow2"
seed="$root_dir/vm/cloud-init/seed.img"
serial_log="$root_dir/artifacts/serial.log"
serial_socket="$state_dir/qemu-serial.sock"
pidfile="$state_dir/qemu.pid"
monitor="$state_dir/qemu-monitor.sock"
memory=${VM_MEMORY_MB:-4096}
cpus=${VM_CPUS:-2}
# Expected values: kvm | tcg. compose.sh resolves auto before this runs.
accel=${LAB_ACCEL_EFFECTIVE:-tcg}
# Expected values include windows-wsl2 and linux-native.
host_kind=${LAB_HOST_KIND:-unknown}

mkdir -p "$state_dir" "$root_dir/artifacts"

# If this PID is still alive, do not start a second QEMU on the same files.
if [[ -f "$pidfile" ]] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
    pid=$(cat "$pidfile")
    log_info "VM already running. PID [$pid]"
    exit 0
fi

# Both the disposable disk and cloud-init seed are required before starting QEMU.
for required in "$overlay" "$seed"; do
    if [[ ! -f "$required" ]]; then
        log_error "Required VM file missing [$required]"
        log_error "Run [make setup] first"
        exit 1
    fi
done

rm -f "$pidfile" "$monitor" "$serial_socket"
touch "$serial_log"

# Use the acceleration mode selected by compose.sh.
case "$accel" in
    kvm)
        # Check KVM again inside the controller after Docker maps the device.
        if [[ ! -c /dev/kvm || ! -r /dev/kvm || ! -w /dev/kvm ]]; then
            log_error "KVM selected but device [/dev/kvm] is not usable inside the controller"
            exit 1
        fi
        qemu_accel=(-accel kvm -cpu host)
        log_info "Starting QEMU with acceleration [KVM] and host mode [$host_kind]"
        ;;
    tcg)
        qemu_accel=(-accel "tcg,thread=multi" -cpu max)
        log_info "Starting QEMU with acceleration [TCG] and host mode [$host_kind]"
        if [[ "$host_kind" == "windows-wsl2" ]]; then
            log_info "Windows TCG first boot may take several minutes"
        fi
        ;;
    *)
        log_error "Unsupported QEMU acceleration mode [$accel]"
        exit 1
        ;;
esac

log_debug "Guest memory [${memory} MiB]"
log_debug "Guest CPUs [$cpus]"
log_debug "Overlay [$overlay]"
log_debug "Seed [$seed]"
log_debug "Serial log [$serial_log]"
log_debug "Serial socket [$serial_socket]"

# Let QEMU daemonize itself so startup errors are returned to make vm-start.
# A socket keeps ttyS0 interactive while the chardev logfile retains the stream.
qemu-system-x86_64 \
    "${qemu_accel[@]}" \
    -machine q35 \
    -m "$memory" \
    -smp "$cpus" \
    -drive "if=virtio,format=qcow2,file=$overlay" \
    -drive "if=virtio,format=raw,readonly=on,file=$seed" \
    -netdev user,id=net0,hostfwd=tcp:0.0.0.0:2222-:22 \
    -device virtio-net-pci,netdev=net0 \
    -display none \
    -chardev "socket,id=serial0,path=$serial_socket,server=on,wait=off,logfile=$serial_log,logappend=on" \
    -serial chardev:serial0 \
    -monitor "unix:$monitor,server=on,wait=off" \
    -pidfile "$pidfile" \
    -daemonize

if [[ ! -f "$pidfile" ]]; then
    log_error "QEMU did not create PID file [$pidfile]"
    exit 1
fi

pid=$(cat "$pidfile")
if ! kill -0 "$pid" 2>/dev/null; then
    log_error "QEMU process is not running. PID [$pid]"
    exit 1
fi

log_info "QEMU started. PID [$pid]"
