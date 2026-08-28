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

## 28 August 2026 - pinned kernel and serial console

- Pinned the guest to `6.8.0-124-generic` so crash dumps can be matched to one known kernel package build
- Kept the newer cloud image kernel installed and used GRUB to select the pinned lab kernel instead of removing distribution packages
- Replaced the one way serial log viewer with a bidirectional QEMU serial socket while retaining `artifacts/serial.log`
- Added a serial getty to the disposable guest so the console can be used when SSH is unavailable
- Kept Windows on QEMU TCG and native Linux on KVM only when `/dev/kvm` is usable

## 28 August 2026 - kdump configuration and collection

- Made the tutorial debug boot arguments visible in GRUB instead of relying on cloud image defaults
- Kept kernel selection and debug command line settings in separate GRUB files so later kdump changes do not overwrite the pinned kernel
- Set `crashkernel=512M` as the reproducible tutorial value and verified the reservation through `/proc/cmdline`, `/proc/iomem` and `kdump-config show`
- `make collect` now exports the newest completed kdump without modifying `/var/crash`
- Ubuntu produced a flattened kdump stream. The controller preserves that original file and uses `makedumpfile -R` to create the analysis `vmcore`
- Crash collections now belong under `artifacts/lab05/<collection-timestamp>` while `artifacts/serial.log` remains the current live serial log

## 28 August 2026 - first Lab 05 post-mortem analysis

- Matched `6.8.0-124-generic` package version `6.8.0-124.124` to the exact Ubuntu debug package version
- Extracted `vmlinux-6.8.0-124-generic` from the matching `.ddeb` and verified that it is unstripped and contains DWARF debug sections
- `crash` opened the converted vmcore and identified the expected `sysrq triggered crash` panic
- `bt` reconstructed the userspace write, procfs, SysRq, panic and kdump path
- `log` confirmed the panic chronology. `bt -a` showed the second CPU was idle before the crash NMI path took control
- `ps`, `task`, `mod` and `kmem -i` provided task, module and memory context without changing the known root cause
- Analysis tools now belong in the controller. Guest verification covers the running kernel, build tools, SysRq and kdump while the controller verifies `makedumpfile`, `crash` and binutils
- Added `make symbols` after the manual workflow was proven. It checks the exact package version before downloading or reusing debug symbols

## Current follow up

- TODO: Run a clean-controller regression of the new Lab 05 artifact path and `make symbols` helper
- TODO: Continue with the deterministic `panic_lab.ko` workflow in Lab 06
- TODO: Test KVM through Docker Desktop later. Keep TCG as the Windows path until KVM has been tested properly
