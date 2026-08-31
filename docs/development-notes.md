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

## 28 August 2026 - Lab 06 deterministic module panic

- Built `panic_lab.ko` inside the guest against `6.8.0-124-generic` and verified the module is an unstripped ELF64 relocatable object with debug information
- Verified module `vermagic` starts with the running kernel release and kdump reports `ready to kdump`
- Added a `CRASH_LAB` selector so module crash evidence is collected under `artifacts/lab06/<collection-timestamp>` without changing the Lab 05 default
- Loading the unsigned out-of-tree module produced the expected `panic_lab: training panic` and the expected `O` and `E` kernel taints
- kdump recovered the guest and `make collect CRASH_LAB=lab06` preserved the flattened source dump, converted vmcore and supporting evidence
- Preserved the exact incident `panic_lab.ko` with Build ID `167693cb98ec7387d48724807d690334b599ea99` and verified its checksum
- `crash` identified PID `1242` (`insmod`) on CPU 0, the `panic_lab` module frame and the module in the loaded-module list without loading the separate module object into the symbol environment
- Lab 06 stops at responsible-component identification. Exact module symbol and source correlation continues in Lab 07

## 29 August 2026 - Lab 07 module source correlation

- Recreated the Lab 06 panic from a clean crash directory and a fresh module build to rule out stale dump or module selection errors
- Recorded the incident module SHA256 and Build ID before the panic, then preserved the same module binary with the new vmcore
- Reproduced `crash 8.0.4` behaviour where `mod -s` loads the exact `panic_lab.ko` object and the module init frame then disappears from formatted `bt` output
- Kept the analysis independent of that presentation by correlating the vmcore address with the exact relocatable module ELF
- Verified `panic_lab_init` and `init_module` share `.init.text+0x10`, then used `objdump` to identify the relocated `call panic` instruction at `.init.text+0x2e`
- Confirmed the backtrace value at `.init.text+0x33` is the saved return address after the five-byte x86-64 call, which explains the reported `panic_lab_init+0x23` offset
- Used `addr2line` with the `.init.text` section to map the call instruction to `panic_lab.c:30`, containing `panic("panic_lab: training panic")`
- The guest build path recorded in DWARF differs from the controller source path, so source interleaving is not required for the main workflow
- `readelf --debug-dump=decodedline` printed `Warning: Corrupt file name list` while still decoding useful line entries. The warning is recorded rather than treated as a source-correlation failure

## 29 August 2026 - Lab 08 misc character driver

- Added `kernel_lab.ko` as a small misc character driver exposing `/dev/kernel_lab`
- Kept Lab 08 limited to device registration, `open()` and `release()` so the unsupported read behaviour remains a reproducible baseline
- Built the module inside the guest against the running `6.8.0-124-generic` kernel. The module vermagic matched the running kernel
- Loaded the module and confirmed it through `lsmod` and `/sys/module/kernel_lab`
- Confirmed `/dev/kernel_lab` was created as a character device and its dynamically allocated minor matched the entry in `/proc/misc`
- Used a shell file descriptor and `strace` to correlate a user space `openat()` and `close()` with the driver's `open()` and `release()` callbacks
- Tested a read without a `.read` callback. `read()` returned `EINVAL`, providing the baseline for the separate Lab 09 read exercise
- Unloaded the module and confirmed the module, device node and `/proc/misc` registration were removed
- Recreated the Docker controller after an OCI mount namespace error. The existing QEMU guest and pinned kernel remained valid, so a full lab rebuild was not required

## 29 August 2026 - Lab 05 clean-controller regression

- Recreated the controller and verified the pinned `6.8.0-124-generic` guest and analysis tooling
- Collected a new crash under `artifacts/lab05/<timestamp>` and confirmed the flattened dump, reconstructed `vmcore` and crash metadata were retained
- Removed the existing symbol cache and ran `make symbols` from a clean symbol state
- Downloaded the exact `linux-image-unsigned-6.8.0-124-generic-dbgsym=6.8.0-124.124` package and extracted the matching `vmlinux`
- Verified the extracted `vmlinux` Build ID and matching-kernel check
- Moved the kernel symbol cache to `artifacts/symbols/<kernel-package-version>` so crash evidence remains lab specific while symbols remain shared by kernel build
- Updated `make symbols` to accept the same `CRASH_LAB` selector as `make collect`

## 29 August 2026 - versioned misc driver source

- Preserved the Lab 08 misc driver source under `modules/kernel_lab08` so later labs do not change an earlier exercise
- Kept the loaded module and device identities as `kernel_lab` and `/dev/kernel_lab` because later labs evolve the same driver
- Added `MODULE=kernel_lab08` source selection for the shared misc driver build/load helpers without coupling it to `CRASH_LAB` artifact selection
- Added `MODULE_DESCRIPTION` and registration/deregistration log identity so the source version can be distinguished during inspection
- Changed an already loaded `kernel_lab` from warning/success to an error before loading another source version
- Kept Lab 08 complete as the registration/open/release baseline. Lab 09 uses a separate module source directory for the read path

## 29 August 2026 - Lab 09 character driver read path

- Created `modules/kernel_lab09` as a separate source snapshot so Lab 08 remains reproducible
- Kept the loaded module name as `kernel_lab` while using `MODULE_DESCRIPTION` and registration logging to identify the Lab 09 source version
- Built and loaded `MODULE=kernel_lab09` and confirmed the Lab 09 identity in module metadata and the registration log
- Added `.read` to `struct file_operations` and used `copy_to_user()` to transfer a fixed message from kernel memory to user space
- Bounded each read by the caller's requested byte count and the number of bytes remaining
- Advanced the file offset after successful reads and returned zero at end of file
- Verified normal reads with `cat`, bounded reads with `head` and repeated small reads with `dd`
- Used `strace` to correlate user space `read()` calls with the driver callback and the final zero-length read at EOF
- Kept `.write` out of Lab 09 so `copy_from_user()`, bounded mutable state and the resulting concurrency considerations can be introduced separately in Lab 10

## 29 August 2026 - Lab 10 character driver write path

- Created `modules/kernel_lab10` as a separate source snapshot so Labs 08 and 09 remain reproducible
- Kept the loaded module and device identities as `kernel_lab` and `/dev/kernel_lab` while using `MODULE_DESCRIPTION` and registration logging to identify the Lab 10 source version
- Added `.write` to `struct file_operations` and used `copy_from_user()` to transfer bytes from user space into a fixed 128-byte kernel buffer
- Changed the Lab 09 fixed read message into bounded mutable driver state while preserving the existing read path
- Defined writes through a fresh open as replacement of the current logical contents
- Defined subsequent writes through the same open file as continuation from the current file offset
- Verified normal write/read behaviour and confirmed two writes through one file descriptor produced the combined value `abcdef`
- Verified a fresh open followed by a write of `XY` replaced the previous logical contents rather than leaving trailing bytes
- An initial oversized-write implementation returned a 128-byte short write but treated the 72-byte userspace retry as a new replacement write, leaving only 72 bytes in the driver buffer
- Used `strace` to show `tee` correctly retried the remaining 72 bytes after the short write
- Made the write path offset aware so a 200-byte request stores 128 bytes, advances the file offset to the end of the buffer and returns `-ENOSPC` when userspace retries the remaining 72 bytes
- Verified the corrected oversized path with `strace`, a non-zero `tee` exit status, a 128-byte read-back and the kernel log warning that the driver buffer was full
- Kept the shared mutable buffer unsynchronised in this lab. Concurrent read/write correctness remains a documented limitation rather than introducing locking into the user/kernel copy exercise

## 29 August 2026 - Lab 11 platform device and driver binding

- Added separate synthetic platform-device and platform-driver modules under `modules/platform_lab11`
- Built both modules against the pinned `6.8.0-124-generic` guest kernel and checked their metadata with `modinfo`
- Corrected a Lab 12 typo in the device module description after `modinfo` exposed the provenance error
- Registered the platform device without its driver and confirmed `platform:kernel_lab_platform` in sysfs while the device remained unbound
- Registered the matching driver and observed `probe()` run before `platform_driver_register()` returned
- Confirmed the binding from both sysfs directions through the device `driver` link and the driver's device link
- Unregistered the driver and observed the driver's remove callback while the platform device remained registered and became unbound
- Reloaded the driver and observed the existing device bind and run `probe()` again
- Reversed the order by registering the driver first. No `probe()` ran until the device was registered
- Registered the device with the driver already present and observed `probe()` run before device registration returned
- Unregistered the device while leaving the driver registered and observed the same remove callback for the binding teardown
- Confirmed that device lifetime, driver lifetime and binding lifetime are independent and that binding does not depend on module load order
- Kept the synthetic device free of MMIO, IRQ, DMA and Device Tree concerns so the lab remains focused on enumeration, matching, `probe()` and `remove()`
- Added `make platform-build MODULE=platform_lab11` for the proven build workflow while keeping module load order manual because it is part of the exercise
- Checked the platform driver lifecycle against Linux 6.8 driver model documentation and the v6.8 `platform_device.h` definition used for the transitional `remove_new` callback
- Added Linux 6.8 source coverage for the misc device, VFS, user access, module lifecycle and platform driver APIs used across Labs 08 to 11
- Updated the repository licensing note so all kernel module C source under `modules/` is identified as GPL-2.0-only while scripts, documentation and supporting build files remain MIT

## 30 August 2026 - Lab 15 Buildroot and Yocto baseline

- Added a common MIT licensed C userspace component for both embedded Linux build paths
- Added a Buildroot `BR2_EXTERNAL` tree with a project package and qemu x86-64 defconfig
- Pinned Buildroot to the maintained 2025.02.17 LTS release and verified the expected upstream tag commit in the build script
- Added a Scarthgap `meta-kernel-lab` layer with a BitBake application recipe and minimal image recipe
- Pinned the Yocto path to the official Poky commit for Scarthgap 5.0.19
- Added the official Kas 5.4 Debian 12 container as the Yocto build environment
- Kept Buildroot and Yocto work trees, downloads and caches in Docker volumes rather than the repository filesystem
- Exported only the kernel, root filesystem, checksums and build identity metadata under `artifacts/lab15`
- Reused the existing `lab-controller` QEMU binary for runtime verification of both generated images
- Kept Lab 15 focused on userspace build-system integration and build reuse. Kernel module integration moves to Lab 16 and controlled failure scenarios move to Lab 18
- First Yocto/Kas run reached the official Kas 5.4 container but failed while creating `/build/CACHEDIR.TAG` because the Docker named volume was owned by root and the Kas entrypoint had switched to the mapped non-root build user
- Added a small root-only volume preparation step that changes only the four Yocto volume roots to the mapped host UID/GID before the normal Kas entrypoint runs. Existing build content remains owned by the build user and is not recursively changed on each build
- Completed the cold Yocto build with 4095 tasks and verified the exported `bzImage` and `rootfs.ext4` under QEMU. The target reported `Build system [Yocto]`, kernel `6.6.142-yocto-standard` and runtime result `rc=0`
- Repeated the unchanged Yocto build with the same `/build` volume. BitBake reported all 4095 tasks current and did not need to rerun any task
- Changed the common application source and Lab 15 metadata during the coding-style update. BitBake reran 27 of 4095 tasks while 4068 remained current, which showed bounded dependency invalidation rather than a full rebuild
- Added a controlled sstate rebuild target that clears only `/build` while preserving `/work`, `/downloads` and `/sstate`. This separates shared-state restoration from normal reuse of the active BitBake build tree
- Ran the controlled sstate rebuild with a fresh `/build`. BitBake reparsed all 922 recipes from an empty dependency cache, then reported `Wanted 1869 Local 1857 Mirrors 0 Missed 12 Current 0` for a 99 percent sstate match. Only 30 of 4095 tasks reran, and the rebuilt image passed the QEMU runtime check with `rc=0`
- Added Buildroot and Yocto blueprint documents that trace each custom configuration file from project source through image generation and runtime verification
- Completed the Buildroot 2025.02.17 baseline and exported `bzImage` plus `rootfs.ext2`. QEMU mounted the ext2 root filesystem, started the Lab 15 helper as PID 1 and the target reported Buildroot, kernel `6.12.27`, x86-64 and `rc=0`
- Repeated the unchanged Buildroot build with the same `/output` volume. Package compilation was skipped while target finalization and `rootfs.ext2` generation still ran, and the complete command finished in 12.234 seconds
- Added a Buildroot component rebuild path for local source development. The package uses `SITE_METHOD=local`, so the target runs `kernel-lab15ctl-dirclean` to remove only that package work directory and stamps before the normal image build copies the current source again
- Added a visible component version to the common application so the Buildroot source invalidation experiment can be verified from the target runtime log
- Ran the Buildroot local-source invalidation experiment. An ordinary build after the repository source change completed in 11.781 seconds and still booted the previously built component, which confirmed that the satisfied package stamps did not follow the changed local file automatically
- Ran `kernel-lab15ctl-dirclean` through the component rebuild path. The refresh completed in 15.492 seconds and the target then reported `[version=1.0]`, which confirmed that the current local source had been copied and compiled again
- Added repeatable Lab 15 scenario targets for Buildroot cold, unchanged and component-code-change builds plus Yocto cold, unchanged, component-code-change and local-sstate builds. Each scenario checks its expected runtime or build-state behaviour and retains evidence under `artifacts/lab15/scenarios`
- Added controlled cold reset helpers. Buildroot cold state clears `/output` and `/downloads` while preserving the pinned `/work` checkout. Yocto cold state clears `/build`, `/downloads` and `/sstate` while preserving the pinned Poky checkout under `/work`
- Added a shared component-code-change fixture that temporarily changes the component version from `1.0` to `1.1`, restores the exact source file on exit and restores the final generated image to version `1.0` after a successful scenario
- Enabled Buildroot's integrated ccache and placed `/ccache` in a persistent Docker volume separate from `/output` and `/downloads`
- Split the Lab 15 Buildroot package compile and link commands so the `kernel_lab15ctl.c` compilation uses ccache's single-source `-c` path while the final link remains a normal compiler-driver invocation
- Added a repeatable Buildroot compiler-cache scenario that clears ccache, measures an initial miss, forces the identical package compilation to demonstrate a hit, then edits `kernel_lab15ctl.c` and expects a miss before restoring the version `1.0` baseline
- Use ccache `--print-stats` counters for automated assertions. The normal `ccache-stats` output is retained for people to inspect but is not treated as a stable parsing interface
- Existing Lab 15 `/output` trees may contain a target toolchain wrapper built before `BR2_CCACHE` was enabled. The ccache scenario now detects that transition and uses Buildroot `host-gcc-final-rebuild` only when needed to regenerate the wrapper with ccache support before measurements start
- Completed the Buildroot compiler-cache scenario on the supported host. The empty-cache compile recorded 1 cacheable call, 0 hits and 1 miss. Repeating the identical forced compile recorded 1 hit and 0 misses. Editing `kernel_lab15ctl.c` from version `1.0` to `1.1` recorded 0 hits and 1 miss, and the QEMU target reported runtime version `1.1`. Cleanup restored both the repository file and runtime image to version `1.0`
- Lab 15 is complete at the build-system and cache boundary. Loadable out-of-tree kernel module integration moves to Lab 16. Device Tree, built-in driver integration, fault injection and crash scenarios are separated into Labs 17 through 20
- Moved the embedded build helpers from `scripts/lab15/` into the shared `scripts/` directory and shortened their Make entry points to reusable two-word names such as `buildroot-build`, `buildroot-code`, `yocto-build` and `yocto-sstate`

## Current follow up
- TODO: Test KVM through Docker Desktop later. Keep TCG as the Windows path until KVM has been tested properly

## 30 August 2026 - Lab 16 custom system composition started

- Renamed the Buildroot external tree identity from `KERNEL_LAB15` to `KERNEL_LAB` so Lab 16 can reuse the same external tree without carrying a Lab 15 path name
- Added a reusable `kernel_lab` misc character driver under `components/kernel-lab-driver` rather than tying the external module source to one build system
- Added a small userspace verifier that writes to `/dev/kernel_lab`, reopens the device, reads the data back and checks the complete userspace to kernel round trip
- Added a Lab 16 PID 1 helper that checks module vermagic against the running kernel, loads the module with `modprobe`, runs the userspace verification and unloads the module before shutdown
- Added a Buildroot package using the `kernel-module` infrastructure so the module is built against the exact Buildroot kernel and installed into its generated root filesystem
- Added a Yocto recipe using `module.bbclass`, which supplies the staged kernel build information required by the same external-module Makefile
- Added separate Lab 16 Buildroot and Yocto image definitions while retaining the Lab 15 build caches and shared builder environments
- Added `PROFILE=lab16` to the existing short embedded Make targets so later labs can reuse the same build and QEMU entry points without adding lab-specific target names
- Generalised exported embedded artifact paths to `artifacts/<profile>/<build-system>` while keeping the existing Docker work, download and cache volumes intact
- Lab 16 keeps custom kernel components loadable and outside `vmlinux`. Device Tree is reserved for Lab 17 and Kconfig/Kbuild integration into the kernel image is reserved for Lab 18
## 30 August 2026 - Lab 16 component composition and serial console

- Expanded the Lab 16 image from one external driver to the distinct runtime components already developed by the project: the reusable `kernel_lab` misc driver, the Lab 11 synthetic platform device and driver, and the Lab 06 panic module
- Kept the Lab 08-10 misc drivers as historical development stages rather than installing colliding `kernel_lab.ko` variants into the same module tree
- Added Buildroot and Yocto packages for the platform and panic modules so both generated systems contain the same project component set
- Extended runtime verification to check each module against the running kernel, exercise the misc driver, prove platform bus binding, and confirm the panic module is present without loading it
- Added a persistent embedded QEMU mode with a Unix-socket serial console and retained serial logfile for interactive kernel and module inspection

## 31 August 2026 - Lab 16 validation and closeout

- Completed the expanded Buildroot composition on kernel `6.12.27`. The image contains `kernel_lab.ko`, the Lab 11 platform device and driver modules, `panic_lab.ko`, userspace verification tools, init glue and the serial-console helper
- Completed the equivalent Yocto composition on kernel `6.6.142-yocto-standard` using the same project component sources
- Verified module release matching on both generated kernels before loading any safe component
- Verified the `kernel_lab` misc driver on both images through a 33-byte userspace write, close, reopen and read round trip on `/dev/kernel_lab`
- Verified the synthetic platform driver/device lifecycle on both images: driver registration, device registration, platform-bus match, `probe()`, sysfs binding, device removal, `remove()` and driver unload
- Verified `panic_lab.ko` is present and kernel-compatible on both images while deliberately skipping module load in Lab 16
- Updated the older platform and panic module Makefiles to honour the `KERNEL_SRC` value supplied by the Yocto module build environment. This prevents external modules from accidentally deriving the target kernel from the WSL host `uname -r` value
- Added a controlling-TTY helper for the persistent serial shell. The helper creates a session, acquires `ttyS0` with `TIOCSCTTY`, configures the terminal and starts the interactive shell while PID 1 remains alive
- Verified persistent serial-console access on both Buildroot and Yocto. Interactive commands, local echo and module inspection work, `Ctrl+]` disconnects only the serial client, and the guest remains running until `make image-stop`
