# Windows 11 host setup

## Purpose

This document defines the first supported Windows execution path for the Ubuntu Kernel Debug Lab.

The lab runs on a Windows 11 desktop. Linux project commands run from an Ubuntu WSL2 distribution. Docker Desktop supplies the Linux container engine and QEMU runs the disposable Ubuntu teaching VM inside the controller container.

```text
Windows 11
│
├── Ubuntu WSL2
│   └── bash / make / docker CLI
│
└── Docker Desktop using WSL2
    └── lab-controller
        └── QEMU TCG
            └── Ubuntu 24.04 guest
                └── kernel panic exercises
```

The Ubuntu WSL kernel is **not** the kernel being debugged. The QEMU guest is the destructive target.

## 1. Confirm hardware virtualization

WSL2 requires hardware virtualization. Confirm virtualization is enabled in system firmware/BIOS if WSL2 or Docker Desktop reports that virtualization support is unavailable.

## 2. Install or update WSL

From an elevated PowerShell terminal, if WSL is not already installed:

```powershell
wsl --install
```

For an existing installation:

```powershell
wsl --update
wsl --version
wsl -l -v
```

The Ubuntu distribution used for the lab must show version `2`.

## 3. Configure Docker Desktop

The supported path uses Docker Desktop with Linux containers and its WSL2 backend.

Check Docker Desktop settings:

1. Start Docker Desktop
2. Use the WSL2 engine
3. Open **Settings → Resources → WSL Integration**
4. Enable integration for the Ubuntu distribution used for the lab
5. Ensure Docker is using Linux containers

From Ubuntu WSL, this must work:

```bash
docker version
docker compose version
docker info --format '{{.OSType}}'
```

Expected Docker OS type:

```text
linux
```

Do not install a second Docker Engine inside Ubuntu WSL when Docker Desktop integration is being used. Keeping one engine avoids context/socket ambiguity.

## 4. Install WSL development tools

Inside Ubuntu WSL:

```bash
sudo apt update
sudo apt install -y git make
```

Keep QEMU, cloud-init, SSH and the kernel debug tools in the controller or guest. They do not need to be installed on the WSL host.

## 5. Keep the repository in the Linux filesystem

Preferred:

```bash
mkdir -p ~/src
cd ~/src
```

Repository path example:

```text
/home/anjil/src/ubuntu-kernel-debug-lab
```

Avoid using `/mnt/c/...` for the first acceptance run. Docker recommends working from the Linux distribution filesystem for WSL development, and this lab performs sustained I/O against QCOW2 VM disk files.

Windows applications can still access the WSL filesystem through `\\wsl$` and editors such as VS Code can work directly in the WSL distribution.

## 6. Preserve Linux line endings

The repository includes `.gitattributes` rules that force LF endings for Bash scripts, Makefiles and Linux configuration files. This protects the lab from Windows Git settings that would otherwise turn executable shell scripts into CRLF files.

If a script ever fails with an error containing `^M`, check the checkout's line endings before debugging the lab itself.

## 7. Run host checks

From PowerShell, when the project is accessible there:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\windows-preflight.ps1
```

From Ubuntu WSL:

```bash
make preflight
make doctor
```

`make doctor` prints a small set of diagnostics that do not contain secrets that can be attached to an issue.

## 8. QEMU acceleration policy

Windows v0.1 uses QEMU TCG software emulation.

Why:

- the lab does not depend on nested KVM being exposed through Docker Desktop
- no privileged container is needed
- the same guest kernel/debugging behavior remains available
- the first goal is a reliable lab on Windows, not maximum VM performance

Native Linux may use KVM automatically. Windows does not.

This can be overridden only on the native Linux path:

```bash
LAB_ACCEL=tcg make vm-start
LAB_ACCEL=kvm make vm-start
```

`LAB_ACCEL=kvm` is rejected on WSL2 so an accidental nested virtualization assumption cannot silently enter the Windows setup.

## 9. First Windows acceptance run

Inside Ubuntu WSL:

```bash
cp .env.example .env
make preflight
make doctor
make setup
make vm-start
make vm-wait
make verify
```

Open a second WSL terminal and attach to the guest serial console:

```bash
cd ~/src/ubuntu-kernel-debug-lab
make serial
```

The serial terminal is interactive once the guest reaches the serial getty.
Press `Ctrl+]` to disconnect without stopping the VM.

Use this when only the retained output is needed:

```bash
make serial-log
```

Then, only after reading Lab 03:

```bash
make panic
```

Expected result:

1. guest SSH disconnects
2. the serial log records the panic
3. Windows remains responsive
4. WSL remains responsive
5. Docker Desktop remains healthy
6. the QEMU guest automatically reboots
7. `make vm-wait` succeeds again
8. `make collect` preserves the evidence

## 10. Troubleshooting

### `docker: command not found` inside WSL

Enable Docker Desktop WSL integration for the Ubuntu distribution. Do not immediately install Docker Engine in the distro, because that creates a second Docker installation and can obscure the real problem.

### Docker reports Windows containers

Switch Docker Desktop back to Linux containers. The controller image and all guest tooling are Linux based.

### The repository is under `/mnt/c`

Move it into the WSL filesystem before diagnosing QEMU performance:

```bash
mkdir -p ~/src
cp -a /mnt/c/path/to/ubuntu-kernel-debug-lab ~/src/
cd ~/src/ubuntu-kernel-debug-lab
```

A fresh `git clone` inside `~/src` is preferable once the repository is published.

### `make vm-wait` is slow

The first TCG boot installs packages through cloud-init. Allow up to 30 minutes by default.

Check progress:

```bash
make vm-status
make serial-log
```

`make serial-log` can be stopped with `Ctrl+C`. If QEMU is booting and cloud-init
is still moving, let it finish before resetting the VM.

### Port 2222 is already in use on Windows

Change `SSH_HOST_PORT` in `.env`. Internal lab automation still uses the controller's private port 2222. Only the host port published by Docker changes.

### Need a diagnostic snapshot

Run:

```bash
make doctor
```

Then collect the final serial output:

```bash
tail -n 200 artifacts/serial.log
```

## References

- Docker Desktop WSL2 backend: https://docs.docker.com/desktop/features/wsl/
- Docker WSL development guidance: https://docs.docker.com/desktop/features/wsl/use-wsl/
- Docker WSL best practices: https://docs.docker.com/desktop/features/wsl/best-practices/
- Microsoft WSL installation: https://learn.microsoft.com/windows/wsl/install

## Runtime file ownership

Run the controller with the same numeric UID/GID as the WSL user. Files written through the bind mount stay owned by that user and should not need `sudo` to inspect, reset or remove.

If you used an earlier development snapshot that ran the controller as root, repair its generated runtime files once before continuing:

```bash
sudo chown -R "$(id -u):$(id -g)" .state artifacts vm/images vm/cloud-init
```

A clean checkout of the current version should not require this command.
