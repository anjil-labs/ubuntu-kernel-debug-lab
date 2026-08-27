# Windows v0.1 acceptance test

## Objective

Use this checklist to repeat the Windows 11 test. The first Windows run already proved host setup, VM provisioning, boot, the SysRq panic, kdump capture and recovery. Recheck evidence collection and a clean reset.

The phases stay separate so a later failure has a clear boundary.

## Test environment record

Before changing anything on a new host or after a platform change, capture:

```powershell
wsl --version
wsl -l -v
docker version
docker info --format '{{.OSType}}'
```

Then from Ubuntu WSL:

```bash
make doctor
```

Keep the output with the first test result.


## Current validation record

The first Windows 11 / WSL2 run demonstrated:

- Docker Desktop access from Ubuntu WSL2
- QEMU TCG guest boot
- cloud-init and SSH readiness
- Magic SysRq panic in the QEMU guest only
- successful transition into the kdump capture kernel
- crash dmesg and memory dump creation under `/var/crash`
- automatic reboot into the normal Ubuntu kernel

See [`development-notes.md`](development-notes.md) for the short setup record.

## Phase 1: Host readiness

From Ubuntu WSL, with the repository in `~/src/ubuntu-kernel-debug-lab`:

```bash
cp .env.example .env
make preflight
```

### Success criteria

- host mode is detected as Windows 11 + WSL2
- architecture is x86-64
- Docker is reachable
- Docker OS type is Linux
- Docker Compose v2 is available
- QEMU acceleration reports TCG
- no blocking error is reported

## Phase 2: Controller and VM provisioning

```bash
make setup
```

### Success criteria

- controller image builds
- Ubuntu cloud image downloads successfully
- published SHA256 is found and verified
- cloud-init seed is created
- QCOW2 overlay is created from the immutable base image

Do not continue if checksum verification fails.

## Phase 3: Boot and guest validation

```bash
make vm-start
make vm-wait
make verify
```

### Success criteria

- QEMU starts with TCG
- guest completes cloud-init within the configured timeout
- guest hostname is `kernel-lab`
- Magic SysRq is enabled
- compiler/build tools are available
- `kdump` tooling is installed
- `crash` is installed

Capture:

```bash
make doctor
make vm-status
tail -n 100 artifacts/serial.log
```

## Phase 4: Interactive boundary check

```bash
make vm-shell
```

Inside the QEMU guest:

```bash
hostname
uname -a
cat /proc/cmdline
cat /proc/sys/kernel/sysrq
lspci
exit
```

### Success criteria

The learner can distinguish:

1. Windows host
2. Ubuntu WSL2 control environment
3. Docker controller
4. Ubuntu QEMU teaching guest

Only item 4 is the panic target.

## Phase 5: Serial evidence path

In a second Ubuntu WSL terminal:

```bash
cd ~/src/ubuntu-kernel-debug-lab
make serial
```

### Success criteria

Guest boot/kernel output is visible through `artifacts/serial.log`.

## Phase 6: Controlled panic

Read `labs/03-controlled-panic/README.md` before continuing.

From the first WSL terminal:

```bash
make panic
```

### Expected behavior

- SSH disconnects
- serial output records SysRq/panic evidence
- Windows remains responsive
- WSL remains responsive
- Docker Desktop remains responsive
- only the QEMU guest reboots

## Phase 7: Recovery and evidence preservation

```bash
make vm-wait
make collect
```

Then inspect:

```bash
grep -Ei 'panic|sysrq|call trace' artifacts/serial.log | tail -n 50
find artifacts -maxdepth 2 -type f -print
```

### Success criteria

- guest becomes reachable after the panic/reboot cycle
- persistent serial log contains the panic
- a timestamped evidence directory is created
- previous boot evidence is collected where available

## Phase 8: Reset test

```bash
make vm-reset
make vm-start
make vm-wait
make verify
```

### Success criteria

The disposable overlay can be recreated and the lab returns to a clean, working guest without redownloading or modifying the verified base image.

## Failure capture

If any phase fails, do not immediately change multiple variables. Capture the failing boundary first:

```bash
make doctor
make vm-status
tail -n 200 artifacts/serial.log
```

Record:

- command that failed
- exit status/error text
- phase number
- whether Docker/controller/QEMU were still running
- final serial log lines
- any change made from repository defaults

This gives a useful failure record instead of changing things at random.
