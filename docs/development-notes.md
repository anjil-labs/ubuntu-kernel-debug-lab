# Development notes

Short notes from setup and debugging work. These are kept where a finding changed a current design decision or records unfinished work.

## 26 August 2026 - first Windows 11 / WSL2 setup

- Docker Desktop was using the WSL2 backend. Ubuntu still needed enabling under **Settings -> Resources -> WSL Integration** before Docker worked inside WSL
- Kept the repository under `~/src` in the WSL Linux filesystem because QCOW2 I/O is slower under `/mnt/c`
- The Windows path booted the Ubuntu 24.04 guest successfully with QEMU TCG
- The first controller run created `artifacts/serial.log` as `root:root`. The repository is bind mounted into the controller. The controller now runs with the invoking WSL/Linux UID and GID
- Guest verification confirmed the expected kernel, Magic SysRq, build tools, `kdump-tools` and `crash` were installed

## 26 August 2026 - first controlled panic and kdump

- Magic SysRq produced the expected `sysrq triggered crash` panic inside the QEMU guest. Windows, WSL2 and Docker Desktop remained running
- `kdump` successfully transferred control to the capture kernel, saved the crashed kernel's dmesg and memory dump under `/var/crash`, then rebooted into the normal Ubuntu kernel
- The serial log contained three useful phases: the original kernel and panic, the kdump capture kernel and the normal recovery boot
- QEMU TCG can report unstable TSC/clocksource messages. These are virtualisation artefacts in this setup and should not be confused with the controlled panic

## 27 August 2026 - logging, comments and documentation

- Added missing comments across the project
- Added explainers under `docs`
- Added labs and populated them with working exercises
- Added shared lightweight logging helpers for `[Info]`, `[Warning]`, `[Error]` and `[Debug]`
- Added optional script and function entry/exit tracing through `DEBUG=1`
- Standardised runtime values inside square brackets in project log messages
- Added structured function documentation to shell helpers
- Added Doxygen documentation to the teaching kernel module
- No code flow or architecture changes

## Current follow up

- FIXME: `make collect` records the `/var/crash` file index but does not yet copy the actual crash dump out of the guest
- TODO: add matching Ubuntu debug symbols before marking the `crash` lab complete
- TODO: test KVM through Docker Desktop later. Keep TCG as the Windows path until KVM has been tested properly
