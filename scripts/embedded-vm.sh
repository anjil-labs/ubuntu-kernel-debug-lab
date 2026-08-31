#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Manage the persistent embedded QEMU guest used for interactive serial work.
#
# Inputs: EMBEDDED_VM_ACTION, BUILD_SYSTEM and EMBEDDED_PROFILE.
# State: .state/embedded-* records the one managed guest, serial socket, monitor
# socket and profile context. The exported kernel/rootfs files are never modified.
# Behaviour: QEMU is daemonised so the guest survives serial client disconnects.
# Use serial-console.sh to attach and image-stop to end the guest explicitly.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

enable_script_trace "embedded-vm.sh"

action=${EMBEDDED_VM_ACTION:-}
build_system=${BUILD_SYSTEM:-buildroot}
profile=${EMBEDDED_PROFILE:-lab16}
artifact_root=${EMBEDDED_ARTIFACT_ROOT:-"$root_dir/artifacts/$profile"}
console_init=${EMBEDDED_CONSOLE_INIT:-"/sbin/kernel-$profile-console"}
state_dir="$root_dir/.state"

# One fixed set of state files intentionally permits only one persistent embedded
# guest. Later fault labs can then operate on an unambiguous VM/socket pair.
pidfile="$state_dir/embedded-qemu.pid"
serial_socket="$state_dir/embedded-serial.sock"
# Keep QEMU control separate from ttyS0 so host automation never has to send
# monitor commands through the guest console stream.
monitor_socket="$state_dir/embedded-monitor.sock"
context_file="$state_dir/embedded-context"

# resolve_images()
# Description:
#   Map BUILD_SYSTEM to the exported rootfs format and serial-log location.
# Outputs:
#   Sets artifact_dir, rootfs_image, rootfs_type, kernel_image and serial_log.
# Error states:
#   Exits when BUILD_SYSTEM is not one of the supported embedded build paths.
resolve_images()
{
    case "$build_system" in
        buildroot)
            artifact_dir="$artifact_root/buildroot"
            rootfs_image="$artifact_dir/rootfs.ext2"
            rootfs_type="ext2"
            ;;
        yocto)
            artifact_dir="$artifact_root/yocto"
            rootfs_image="$artifact_dir/rootfs.ext4"
            rootfs_type="ext4"
            ;;
        *)
            log_error "BUILD_SYSTEM [$build_system] is invalid. Expected [buildroot|yocto]"
            exit 1
            ;;
    esac

    kernel_image="$artifact_dir/bzImage"
    serial_log="$artifact_dir/console-serial.log"
}

# start_guest()
# Description:
#   Start one daemonised QEMU guest using the selected exported image. The serial
#   UART is backed by both a Unix socket for interactive clients and a logfile so
#   output produced before attachment is not lost.
# Error states:
#   Refuses to replace an already-running persistent guest or boot missing images.
start_guest()
{
    local pid

    resolve_images
    mkdir -p "$state_dir" "$artifact_dir"

    if [[ -f "$pidfile" ]] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        log_error "Embedded QEMU guest is already running [pid=$(cat "$pidfile")]"
        log_error "Stop it with [make image-stop] before starting another image"
        exit 1
    fi

    if [[ ! -f "$kernel_image" || ! -f "$rootfs_image" ]]; then
        log_error "Embedded boot artifacts are incomplete [$artifact_dir]"
        exit 1
    fi

    rm -f "$pidfile" "$serial_socket" "$monitor_socket"
    touch "$serial_log"

    kernel_command_line="rootwait root=/dev/vda rootfstype=$rootfs_type"
    kernel_command_line+=" console=ttyS0 init=$console_init"

    log_info "Starting embedded QEMU guest [profile=$profile] [build_system=$build_system]"
    log_info "Serial log [$serial_log]"

    # The socket allows a second terminal to attach without tying QEMU lifetime
    # to that terminal. The logfile retains output emitted before attachment.
    qemu-system-x86_64 \
        -M pc \
        -m 512 \
        -smp 2 \
        -kernel "$kernel_image" \
        -drive "file=$rootfs_image,if=virtio,format=raw" \
        -append "$kernel_command_line" \
        -display none \
        -chardev "socket,id=serial0,path=$serial_socket,server=on,wait=off,logfile=$serial_log,logappend=on" \
        -serial chardev:serial0 \
        -monitor "unix:$monitor_socket,server=on,wait=off" \
        -net none \
        -no-reboot \
        -pidfile "$pidfile" \
        -daemonize

    if [[ ! -f "$pidfile" ]]; then
        log_error "Embedded QEMU guest did not create PID file [$pidfile]"
        exit 1
    fi

    pid=$(cat "$pidfile")
    if ! kill -0 "$pid" 2>/dev/null; then
        log_error "Embedded QEMU guest is not running [pid=$pid]"
        exit 1
    fi

    # Persist enough context for image-status to identify which exported image
    # owns the shared PID and serial socket without inspecting QEMU arguments.
    printf 'profile=%s\nbuild_system=%s\nserial_log=%s\n' \
        "$profile" "$build_system" "$serial_log" > "$context_file"

    log_info "Embedded QEMU guest started [pid=$pid]"
    log_info "Attach from another terminal with [make image-serial]"
}

# stop_guest()
# Description:
#   Stop the managed QEMU process and remove only its transient state files.
#   SIGTERM is given a short grace period before SIGKILL is used as a fallback.
stop_guest()
{
    local pid

    if [[ ! -f "$pidfile" ]]; then
        log_info "Embedded QEMU guest [not running]"
        rm -f "$serial_socket" "$monitor_socket" "$context_file"
        return 0
    fi

    pid=$(cat "$pidfile")
    if kill -0 "$pid" 2>/dev/null; then
        log_info "Stopping embedded QEMU guest [pid=$pid]"
        kill "$pid"

        for _ in {1..50}; do
            if ! kill -0 "$pid" 2>/dev/null; then
                break
            fi
            sleep 0.1
        done

        if kill -0 "$pid" 2>/dev/null; then
            log_warning "Embedded QEMU guest did not stop after SIGTERM [pid=$pid]"
            kill -KILL "$pid"
        fi
    fi

    rm -f "$pidfile" "$serial_socket" "$monitor_socket" "$context_file"
    log_info "Embedded QEMU guest stopped"
}

# show_status()
# Description:
#   Report whether the managed QEMU PID is alive and, when available, print the
#   profile/build-system context written at start time.
show_status()
{
    if [[ -f "$pidfile" ]] && kill -0 "$(cat "$pidfile")" 2>/dev/null; then
        log_info "Embedded QEMU guest [running] [pid=$(cat "$pidfile")]"
        if [[ -f "$context_file" ]]; then
            while IFS= read -r line; do
                log_info "Embedded context [$line]"
            done < "$context_file"
        fi
        return 0
    fi

    log_info "Embedded QEMU guest [not running]"
}

case "$action" in
    start)
        start_guest
        ;;
    stop)
        stop_guest
        ;;
    status)
        show_status
        ;;
    *)
        log_error "EMBEDDED_VM_ACTION [$action] is invalid. Expected [start|stop|status]"
        exit 1
        ;;
esac
