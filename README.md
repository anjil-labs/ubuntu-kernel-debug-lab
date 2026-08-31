# Ubuntu Kernel Debug Lab

A Docker + QEMU lab for learning how to diagnose Ubuntu kernel panics, save failure evidence and work through kernel crash analysis.

**Author:** Anjil Alyas
**Coding style:** [`CODING_STYLE.md`](CODING_STYLE.md)
**Development notes:** [`docs/development-notes.md`](docs/development-notes.md)

> **Safety boundary:** the exercises crash a **disposable QEMU virtual machine**. Docker is not used as the panic boundary because containers normally share their host's kernel.

## What the lab covers

The curriculum starts with the diagnostic workflow described in OneUptime's *How to Debug Kernel Panics on Ubuntu* and turns it into practical exercises:

- read the panic reason, CPU/PID/task, taint state, instruction pointer and call trace
- save serial console evidence when the normal system path fails
- trigger a controlled panic with Magic SysRq
- inspect previous boot kernel logs
- configure `kdump` and understand `crashkernel`/`kexec`
- progress to `vmcore`, matching symbols and the `crash` utility
- match a faulty kernel module to a backtrace and source code
- build and boot minimal embedded Linux images with Buildroot and Yocto
- compare Buildroot package state and ccache with BitBake task state and sstate
- compose the same project-owned kernel modules and userspace tools into Buildroot and Yocto images
- keep either generated image running and inspect it through a persistent interactive serial console

See [`docs/source-notes.md`](docs/source-notes.md) for source attribution and scope.

## Primary v0.1 host: Windows 11

First platform tested: **Windows 11 x86-64 with Docker Desktop and an Ubuntu WSL2 development shell**.

```text
Windows 11
│
├── Ubuntu WSL2 shell        ← run make/docker commands here
│
└── Docker Desktop (WSL2 backend)
    └── lab-controller container
        ├── QEMU / qemu-img
        ├── cloud-init tooling
        └── Ubuntu 24.04 QEMU VM
            └── disposable guest kernel  ← panics happen here
```

On Windows, QEMU uses **TCG software emulation by default**. Nested KVM through Docker Desktop is not required. TCG is slower than native Linux/KVM. It keeps the Windows setup predictable and the crash inside the QEMU guest.

Native Linux x86-64 is also supported and automatically uses KVM when `/dev/kvm` is available.

## v0.1 support matrix

| Host | Control shell | Docker | QEMU acceleration | Status |
|---|---|---|---|---|
| Windows 11 x86-64 | Ubuntu WSL2 | Docker Desktop, WSL2 backend | TCG | **Primary, validated through panic + kdump recovery** |
| Linux x86-64 | Bash | Docker Engine | KVM when available, otherwise TCG | Supported |
| PowerShell/CMD directly | PowerShell/CMD | Docker Desktop | Not applicable | Not the lab command interface |
| macOS | Not applicable | Docker Desktop | Not applicable | Not yet supported |
| Windows on Arm | Not applicable | Docker Desktop | Not applicable | Not yet supported |

## Windows 11 prerequisites

1. Hardware virtualization enabled in BIOS/UEFI
2. WSL2 installed and up to date
3. An Ubuntu distribution running as WSL version 2
4. Docker Desktop using Linux containers and its WSL2 backend
5. Docker Desktop WSL integration enabled for the Ubuntu distribution
6. `git` and `make` installed inside Ubuntu WSL
7. Approximately 8–12 GB free disk space for the lab and preferably enough host memory to give the Linux/Docker environment comfortable headroom

Microsoft currently documents `wsl --install` as the normal Windows 11 installation route. Docker recommends current WSL, the WSL2 backend and developing from the Linux distribution filesystem.

See [`docs/windows-11-host.md`](docs/windows-11-host.md) for the full setup and troubleshooting guide.
The runtime test is [`docs/windows-acceptance-test.md`](docs/windows-acceptance-test.md).

## Windows host preparation

From **PowerShell** you can inspect the Windows side:

```powershell
wsl --update
wsl -l -v
docker version
docker info --format '{{.OSType}}'
```

The Docker OS type must be `linux`, and the Ubuntu distribution must show WSL version `2`.

An optional Windows helper is included:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows-preflight.ps1
```

The actual lab commands are then run from **Ubuntu WSL2**, not PowerShell.

## Keep the repository inside WSL

For the first Windows acceptance run, use the WSL Linux filesystem:

```bash
mkdir -p ~/src
cd ~/src
```

Prefer:

```text
/home/<user>/src/ubuntu-kernel-debug-lab
```

over:

```text
/mnt/c/Users/<user>/...
```

The latter crosses the Windows/WSL filesystem boundary and can make QEMU disk I/O substantially slower. `make preflight` warns when the repository is being run from a Windows mounted path.

## Install the small set of WSL tools

Inside Ubuntu WSL2:

```bash
sudo apt update
sudo apt install -y git make
```

Do **not** install a second Docker Engine inside the Ubuntu WSL distribution when using Docker Desktop integration. The `docker` CLI should connect to Docker Desktop.

Verify:

```bash
docker version
docker compose version
```

## Quick start

Once the repository exists under `~/src`:

```bash
cd ~/src/ubuntu-kernel-debug-lab
cp .env.example .env
make preflight
make doctor
make setup
make vm-start
make vm-wait
make verify
```

`make setup` downloads the Ubuntu cloud image and verifies its checksum, builds the controller container and creates the disposable QCOW2 guest disk.

## Diagnostic output and code flow tracing

Project messages use `[Info]`, `[Warning]`, `[Error]` and `[Debug]` prefixes. Runtime values are shown inside square brackets so empty values and unexpected whitespace are easier to spot.

Normal runs keep function and script tracing quiet. Enable it when you want to follow the execution path:

```bash
DEBUG=1 make preflight
DEBUG=1 make vm-start
```

A debug run includes entries such as:

```text
[Debug] [>> Entering compose.sh]
[Debug] Effective acceleration [tcg]
[Debug] [>> Entering start.sh]
[Debug] [<< Exiting start.sh] [handoff=qemu-system-x86_64]
```

Keeping the tracing simple shows the code flow without adding a logging framework or tracking call depth.

The first Windows/TCG boot is expected to be the slowest because cloud-init updates package metadata and installs the debugging toolchain. The default readiness timeout is 30 minutes so a slow first boot is not mistaken for an immediate failure.

Open a guest shell:

```bash
make vm-shell
```

Attach to the interactive serial console from another WSL terminal:

```bash
make serial
```

Press `Ctrl+]` to disconnect from the serial console without stopping the VM.
QEMU also keeps the serial traffic in `artifacts/serial.log`. Follow that file
without attaching interactively with:

```bash
make serial-log
```

## First destructive exercise

Read the lab first:

```text
labs/03-controlled-panic/README.md
```

Then:

```bash
make panic
```

The SSH connection to the guest will disappear. The **Windows host, WSL distribution and Docker controller should remain alive**. The guest is configured to reboot after a short delay.

After it returns:

```bash
make vm-wait
make collect
```

Inspect:

```text
artifacts/serial.log
artifacts/lab05/<collection-timestamp>/
```

## kdump milestone

Configure kdump and reserve memory for the crash kernel:

```bash
make kdump-configure
make vm-reboot
make vm-wait
```

Then validate inside the guest:

```bash
make vm-shell
cat /proc/cmdline
kdump-config show
systemctl status kdump-tools --no-pager
```

A configuration file or a service that looks active is not enough. The running kernel must have a suitable `crashkernel=` reservation.

## Resetting the environment

```bash
make vm-reset
make vm-start
make vm-wait
```

`vm-reset` deletes the disposable overlay and creates a new one from the verified Ubuntu base image.

## Lab sequence

| Lab | Topic | State |
|---|---|---|
| 00 | Environment and isolation boundaries | implemented |
| 01 | Panic anatomy | implemented |
| 02 | Interactive serial console and retained evidence | implemented |
| 03 | Controlled Magic SysRq panic | implemented |
| 04 | kdump architecture and configuration | validated on Windows/WSL2 |
| 05 | First `crash` analysis with exact matching symbols | manual workflow validated on Windows/WSL2 |
| 06 | Deterministic panic module | implemented |
| 07 | Module symbols and source correlation | implemented |
| 08 | Misc character driver registration and file lifecycle | implemented |
| 09 | Misc character driver read path | implemented |
| 10 | Misc character driver write path | implemented |
| 11 | Synthetic platform device and driver binding | implemented |
| 15 | Buildroot and Yocto embedded Linux integration and caching | implemented |
| 16 | Custom system composition with loadable modules and root filesystem components | implemented |
| 17 | Device Tree platform integration | planned |
| 18 | Built-in Device Tree-backed driver integration | planned |
| 19 | Reusable fault-injection engine | planned |
| 20 | Controlled crash and failure scenarios | planned |

## Useful targets

```text
make help
make preflight
make doctor
make setup
make vm-start
make vm-wait
make vm-shell
make serial
make serial-log
make verify
make panic
make collect
make symbols
make kdump-configure
make module-build
make module-panic
make driver-build    MODULE=[module folder] e.g.kernel_lab08
make driver-load     MODULE=[module folder] e.g.kernel_lab08
make driver-unload   MODULE=[module folder] e.g.kernel_lab08
make platform-build  MODULE=[module folder] e.g.platform_lab11
make buildroot-build
make buildroot-refresh
make buildroot-run
make yocto-build
make yocto-rebuild
make yocto-run
make buildroot-build PROFILE=lab16
make buildroot-run   PROFILE=lab16
make yocto-build     PROFILE=lab16
make yocto-run       PROFILE=lab16

# Keep either generated image running and attach ttyS0 from another terminal.
make image-start     PROFILE=lab16 SYSTEM=buildroot
make image-status
make image-serial
make image-stop
make lint
```

Lab 15 build-state and cache experiments have their own concise scenario
commands and evidence layout. See
[`labs/15-buildroot-yocto-integration/scenarios.md`](labs/15-buildroot-yocto-integration/scenarios.md)
rather than duplicating the test catalogue here.

Lab 16 reuses the same embedded build targets with `PROFILE=lab16`. Both
validated images contain the reusable misc driver, the Lab 11 platform device
and driver, the Lab 06 panic module, userspace verification tools and a
persistent interactive serial-console path. See
[`labs/16-custom-system-composition/README.md`](labs/16-custom-system-composition/README.md)
for the component inventory, safe runtime checks and interactive serial-console
workflow.

## Design decisions

### Windows is a host platform, WSL is the command environment

Primary development workstation: Windows 11. WSL2 provides the Linux command environment, matching the Bash/Make tooling and Docker Desktop integration. No second PowerShell version of every lab command is needed.

### Docker outside, QEMU inside

Docker provides the user space tools. QEMU provides the kernel crash boundary, giving the training VM its own kernel and memory.

### TCG on Windows, KVM on native Linux

Keeping the Windows path on QEMU TCG avoids a dependency on nested KVM. TCG is slower and needs no special device access. Native Linux adds `/dev/kvm` when it is usable.

### No `--privileged`

The controller runs without broad host privileges. Native Linux passes only `/dev/kvm` when using hardware acceleration. QEMU user mode networking also avoids TAP/bridge setup.

### Immutable base + disposable overlay

Checksum the Ubuntu image and keep it unchanged. Crash exercises only change the QCOW2 overlay. A reset then starts from the same verified base image.

### Destructive scripts have a fixed target

The panic script does not accept a hostname. It only connects to the QEMU guest inside the controller and checks the VM hostname and readiness marker before sending SysRq. The command still needs care. It is harder to point at the wrong machine.

### Embedded Linux builders stay separate from the crash controller

The embedded Linux labs use dedicated Buildroot and Yocto/Kas build environments. Large build
trees, downloads and caches stay in Docker volumes. Shared orchestration helpers
live directly under `scripts/` and use short build-system targets such as
`buildroot-build` and `yocto-build`, so later labs can reuse the same entry points.
Generated embedded kernels and root filesystems are exported under
`artifacts/<profile>/` and booted with the existing `lab-controller` QEMU
tooling. This keeps embedded build dependencies out of the kernel
crash-analysis container.

### Hosted CI does not run panic tests

Normal GitHub Actions check the shell scripts, Compose file, Windows helper and controller image. Keep the full boot/panic test manual and restrict it to a labelled self-hosted Linux/KVM runner. Run the Windows acceptance test manually on the development workstation.

## Current risks and limitations

- Windows uses TCG, so first boot and package installation are much slower than native Linux/KVM
- A repository stored under `/mnt/c` or another Windows mounted filesystem may suffer additional I/O overhead. The supported Windows test path is the WSL Linux filesystem
- Cloud images and Ubuntu package repositories are external dependencies. The base image itself is verified by checksum. Guest package installation is not pinned to a package snapshot yet
- `kdump` behaviour depends on the exact Ubuntu kernel and available memory. Check readiness instead of assuming it
- Ubuntu debug packages are an external dependency and are large. Matching packages are verified by exact kernel package version and kept in the shared `artifacts/symbols` cache
- Windows/WSL2 is the primary target. Host preflight, Docker controller build, Ubuntu image verification, QEMU/TCG guest boot, cloud-init readiness, SSH management, controlled panic, kdump capture, recovery boot and the manual Lab 05 crash-analysis workflow have all been exercised successfully on Windows 11
- The Lab 05 collection and `make symbols` workflows have been regression tested after recreating the controller and clearing the symbol cache
- The Lab 10 training driver uses a shared mutable buffer without locking. Concurrent readers and writers are outside the lab's current correctness boundary

## Windows v0.1 acceptance path

The first Windows 11 run has proved the host, provisioning, guest boot, controlled panic, kdump capture and recovery portions of this chain. The collection and clean reset checks remain useful regression gates:

```text
make preflight        PASS
make doctor           host identified as Windows 11 + WSL2
make setup            controller/image/overlay created
make vm-start         QEMU starts with TCG
make vm-wait          Ubuntu cloud-init completes
make verify           guest tooling checks pass
make serial           interactive ttyS0 console is available
make serial-log       persistent serial evidence is available
make panic            only the guest panics
                      Windows + WSL + Docker remain healthy
kdump capture kernel  saves panic dmesg + memory dump
guest reboots
make vm-wait          guest becomes reachable again
make collect          original dump + analysis vmcore are retained
make symbols          exact matching vmlinux is prepared
```

If a step fails, capture:

```bash
make doctor
make vm-status
tail -n 200 artifacts/serial.log
```

If a later run fails, capture the evidence first. The commands above help separate host, Docker, QEMU and guest failures.

## Roadmap

1. Lab 16 custom system composition is complete on Buildroot and Yocto
2. Introduce Device Tree platform integration in Lab 17, preferably with ARM64 QEMU `virt` if practical
3. Move the same Device Tree-backed driver into the kernel with Kconfig and Kbuild in Lab 18
4. Introduce the reusable fault-injection engine in Lab 19 with faults disabled by default
5. Exercise deterministic, reproducible random and integration failures in Lab 20
6. Investigate optional Windows acceleration only after the TCG path remains stable

## References

Detailed source notes and per-lab kernel references are kept in
[`docs/source-notes.md`](docs/source-notes.md).

- OneUptime, *How to Debug Kernel Panics on Ubuntu*, 2 March 2026: https://oneuptime.com/blog/post/2026-03-02-how-to-debug-kernel-panics-on-ubuntu/view
- Docker Desktop WSL2 backend: https://docs.docker.com/desktop/features/wsl/
- Docker WSL2 development guidance: https://docs.docker.com/desktop/features/wsl/use-wsl/
- Microsoft WSL installation: https://learn.microsoft.com/windows/wsl/install
- Ubuntu Server documentation: https://documentation.ubuntu.com/server/
- Linux kernel documentation: https://docs.kernel.org/
- QEMU documentation: https://www.qemu.org/documentation/

## Licence

MIT for the repository's scripts, documentation and supporting build files. Linux kernel module C source under `modules/` is GPL-2.0-only, as declared by each source file's SPDX identifier. See [`LICENSE`](LICENSE) for the repository licensing note.
