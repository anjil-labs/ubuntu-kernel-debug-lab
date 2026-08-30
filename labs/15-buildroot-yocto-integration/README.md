# Lab 15: Buildroot and Yocto integration

**Status: complete**

Lab 15 builds the same small C component into two independently generated
embedded Linux images. One image is produced with Buildroot and the other with
the Yocto Project/OpenEmbedded build system.

The component is integrated, compiled for the target and installed into each
root filesystem. QEMU starts the generated Linux kernel directly. After the
kernel mounts the root filesystem, it starts the Lab 15 verification helper as
PID 1 and that helper invokes the component. The lab then compares incremental
build state, Buildroot ccache and Yocto shared-state reuse before moving kernel
module integration into Lab 16.

## Goal

Demonstrate the same integration task through the native mechanisms of both
build systems:

```text
common C component
      |
      +--------------------+
      |                    |
      v                    v
Buildroot              Yocto / OE
BR2_EXTERNAL           custom layer + Kas
      |                    |
      v                    v
kernel + rootfs        kernel + rootfs
      |                    |
      +---------+----------+
                |
                v
          QEMU x86-64
                |
                v
       runtime verification
```

The shared Lab 15 component files are:

```text
components/lab15-stack-component/app/
├── LICENSE
├── kernel-lab15-init
└── kernel_lab15ctl.c
```

The application reads a build system marker from the target image and reports
its runtime identity with `uname()`.

For the configuration flow behind each build system, see:

- [Buildroot integration blueprint](buildroot-blueprint.md)
- [Yocto integration blueprint](yocto-blueprint.md)
- [Repeatable build scenarios](scenarios.md)

## Pinned build inputs

The initial implementation uses maintained release lines rather than moving
branches:

| Component | Pinned input |
|---|---|
| Buildroot | `2025.02.17` LTS, commit `d0820dd09916edcefc44e525355afbea30d5bee4` |
| Yocto Project | Scarthgap `5.0.19` LTS |
| Poky | commit `bb98354685781296e3b3737e7762412100f359c2` |
| Kas container | `ghcr.io/siemens/kas/kas:5.4-debian-bookworm` |
| Target machine | `qemux86-64` |

Buildroot 2025.02 is an LTS series. Scarthgap is the Yocto Project 5.0 LTS
series. The exact Buildroot tag commit and Poky release commit are checked or
pinned by the build configuration.

## Build environment separation

The existing `lab-controller` remains focused on QEMU, guest management and
kernel crash analysis.

Buildroot uses a separate Debian build container. Yocto uses the official
Kas container. Build output, downloads and shared state are kept in Docker
volumes so large build trees are not written into the repository checkout.
Only the boot artifacts and small metadata files are copied to `artifacts/`.

The orchestration helpers live directly under `scripts/` rather than in a
Lab 15 subdirectory. Targets such as `buildroot-build`, `yocto-build` and
`buildroot-run` therefore form a shared embedded-build interface that later
labs can extend without creating another lab-numbered script tree.

This is particularly useful on the Windows/WSL2 path because large embedded
build trees should not depend on a repository filesystem mounted from Windows.

## Buildroot path

The Buildroot integration is kept outside the upstream Buildroot source tree:

```text
build-systems/buildroot/
├── Config.in
├── external.desc
├── external.mk
├── configs/
│   └── kernel_lab15_x86_64_defconfig
└── package/
    └── kernel-lab15ctl/
        ├── Config.in
        └── kernel-lab15ctl.mk
```

`BR2_EXTERNAL` points Buildroot at this tree. The custom package uses the
Buildroot generic package infrastructure and the target compiler selected by
Buildroot. The package installs:

```text
/usr/bin/kernel_lab15ctl
/sbin/kernel-lab15-init
/etc/kernel-lab15-build-system
```

Build:

```bash
make buildroot-build
```

The first build downloads and compiles the full Buildroot target. Later builds
reuse the Docker download and output volumes. Buildroot keeps package stage
stamps in the output tree, so an unchanged rebuild can skip package compilation
while still finalizing the target tree and regenerating the root filesystem.

After intentionally editing the shared component C code, force that package
to be recopied and rebuilt before the image is regenerated:

```bash
make buildroot-refresh
```

The package currently uses Buildroot's local site method. The explicit rebuild
target removes only the `kernel-lab15ctl` package work directory and stamps. It
does not clean the toolchain, kernel or unrelated packages.

Buildroot's integrated compiler cache is enabled with `BR2_CCACHE=y`. The cache
is stored separately in the persistent `/ccache` Docker volume, so clearing the
normal `/output` build tree does not implicitly remove compiler results. A
controlled scenario forces the package compilation repeatedly to distinguish
ccache hits and misses from Buildroot simply skipping an already completed
package stage:

```bash
make buildroot-ccache
```

The scenario clears `/ccache` before measuring it, so it deliberately replaces
any compiler-cache contents left by earlier Buildroot runs.

Exported files:

```text
artifacts/lab15/buildroot/
├── build-info.txt
├── bzImage
├── checksums.sha256
└── rootfs.ext2
```


### Observed Buildroot compiler-cache results

The controlled compiler-cache scenario completed successfully on the supported
host. The measured results were:

| Test | `kernel_lab15ctl.c` | Cacheable calls | Hits | Misses | Runtime |
|---|---:|---:|---:|---:|---:|
| `L15-BR-CCACHE-01` | `1.0` | 1 | 0 | 1 | `1.0` |
| `L15-BR-CCACHE-02` | `1.0` | 1 | 1 | 0 | not required |
| `L15-BR-CCACHE-03` | `1.1` | 1 | 0 | 1 | `1.1` |

The cleanup step restored both the repository copy of `kernel_lab15ctl.c` and
the generated runtime image to version `1.0`.

These results separate three different kinds of reuse demonstrated by Lab 15:

```text
Buildroot package state
    completed package stage -> compiler is not invoked

Buildroot ccache
    compilation forced -> compiler wrapper is invoked
                       -> identical compiler input can reuse object output

Yocto sstate
    matching BitBake task signature -> reusable task output can be restored
```

## Yocto path

The Yocto integration uses a project layer rather than changing Poky:

```text
build-systems/yocto/
├── kas/
│   └── kernel-lab15.yml
└── meta-kernel-lab/
    ├── conf/
    │   └── layer.conf
    ├── recipes-apps/
    │   └── kernel-lab15ctl/
    │       └── kernel-lab15ctl_1.0.bb
    └── recipes-core/
        └── images/
            └── kernel-lab15-image.bb
```

Kas records the machine, image target, local layer and exact Poky commit. The
recipe compiles the same `kernel_lab15ctl.c` file used by the Buildroot package. The image
recipe extends `core-image-minimal` and adds the component to the target root
filesystem.

Build:

```bash
make yocto-build
```

The Yocto build keeps these areas separate:

```text
Kas work/checkouts
BitBake build output
source downloads
shared state cache
```

The directories are Docker volumes so they survive the temporary Kas
container used for each command. Docker creates new named-volume roots as
`root`. Before Kas starts, the Make target changes those four volume roots to
the mapped host UID and GID. The Kas container can then drop to its normal
non-root build user and write the work, build, download and sstate data.

Exported files:

```text
artifacts/lab15/yocto/
├── build-info.txt
├── bzImage
├── checksums.sha256
└── rootfs.ext4
```

### Yocto build-state experiments

The normal `yocto-build` target keeps `/build`, `/downloads` and
`/sstate`. An unchanged rebuild can therefore show that tasks are already
current without needing to restore them from sstate.

To isolate sstate reuse, run:

```bash
make yocto-rebuild
```

This target clears only the active `/build` volume before starting the same
Kas and BitBake build. It keeps `/work`, `/downloads` and `/sstate`. The build
therefore starts without the previous task stamps and work directories while
retaining reusable sstate output.

This is a destructive operation for the active BitBake `/build` tree. It does
not remove the source checkout, download cache or sstate cache. See the
[Yocto integration blueprint](yocto-blueprint.md) for the difference between
incremental task state and sstate restoration.

## Runtime verification

Both images use the QEMU binary already provided by `lab-controller`. The test
boots the generated kernel and root filesystem with a temporary `init=` target.
That init script runs the common component, records its result and powers off
the guest.

Run the Buildroot image:

```bash
make buildroot-run
```

Run the Yocto image:

```bash
make yocto-run
```

A successful Buildroot boot contains messages similar to:

```text
[Info] Lab 15 runtime verification [start]
[Info] Lab 15 component [ready] [version=1.0]
[Info] Build system [Buildroot]
[Info] Kernel release [...]
[Info] Machine [x86_64]
[Info] Lab 15 runtime verification [complete] [rc=0]
```

The Yocto image reports `Build system [Yocto]` through the same executable.
Exact kernel versions are build output and are not hard-coded into the runtime
check.

Serial output is retained under the corresponding artifact directory as
`runtime-serial.log`.

## Repeatable build scenarios

The manual development observations are also available as self-checking
scenarios. Each scenario establishes the state it needs, runs the normal build
and QEMU paths, checks the expected behaviour and stores evidence under
`artifacts/lab15/scenarios/`.

Common non-destructive scenarios are:

```bash
make buildroot-incremental
make buildroot-code
make yocto-incremental
make yocto-code
make yocto-sstate
```

Scenarios that deliberately reset reusable cache state are:

```bash
make buildroot-ccache
make buildroot-cold
make yocto-cold
```

The Buildroot ccache scenario clears only `/ccache` after preparing Buildroot.
The Buildroot cold scenario clears `/output`, `/downloads` and `/ccache`. The
Yocto cold scenario clears `/build`, `/downloads` and `/sstate`.

The component-code scenarios make the same temporary edit to
`kernel_lab15ctl.c` for both build systems, changing `COMPONENT_VERSION` from
`1.0` to `1.1`. They restore the C file and final image to version `1.0` before
a successful run finishes.

Each controlled step has a stable identifier such as `L15-BR-CODE-02` or
`L15-YO-SSTATE-01`. Normal terminal output explains the starting state, action and
expected result before that step runs. Retained files use the identifier as a
prefix, for example `L15-BR-CODE-02-build.log` and
`L15-BR-CODE-02-runtime-serial.log`, so the same evidence type can be sorted and
compared across tests.

See [Repeatable build scenarios](scenarios.md) for the identifier scheme, state
changed by each scenario, pass conditions and retained evidence.

## What Lab 15 demonstrates

The same `kernel_lab15ctl.c` component code has now crossed two different embedded Linux build models:

| Area | Buildroot | Yocto / OpenEmbedded |
|---|---|---|
| Project extension | `BR2_EXTERNAL` | custom layer |
| Component metadata | `Config.in` + package `.mk` | BitBake recipe |
| Target compiler | `TARGET_CC` | `${CC}` from the recipe task environment |
| Root filesystem integration | target package install | `IMAGE_INSTALL` |
| Build orchestration | Make/Kconfig | BitBake through Kas |
| Incremental completed state | package work directories and stamps | active BitBake task state |
| Reusable cache demonstrated | ccache compiler output | sstate task output |
| Reproducible upstream input | pinned release tag and commit check | pinned Poky commit |
| Runtime target | QEMU x86-64 | QEMU x86-64 |

The important evidence is not that each tool can build its default example. A
project component is represented in each build system, included in the
resulting root filesystem and executed on the generated target image.

## Design decisions

### Keep one component implementation

The Buildroot package and Yocto recipe compile the same C file. Differences in
behaviour can therefore be traced to build metadata and image composition
rather than two unrelated example programs.

### Keep build trees outside the repository

Buildroot and Yocto can create large output trees. Docker volumes keep those
files away from the Git checkout and make cache reuse visible without adding
build output to source control.

### Keep QEMU execution in the existing controller

A second QEMU environment is unnecessary. Exporting the kernel and root
filesystem lets both build paths use the same runtime boundary and the same
host behaviour already established by the project.

### Pin upstream build inputs

Buildroot and Poky are fixed to known release commits. Lab 15 therefore avoids
floating branch heads for the image build. A broader dependency-locking exercise
is outside this lab because the build-system and cache objectives are already
covered by the pinned inputs and repeatable scenarios.

## Known boundaries

- Both Buildroot and Yocto baselines have completed full builds and QEMU runtime
  verification on the supported host.
- An unchanged Buildroot rebuild reused the persistent output state, skipped the
  package compilation stages and completed in about 12 seconds while still
  regenerating `rootfs.ext2`.
- The Yocto baseline has also completed an unchanged incremental rebuild, a
  small source-change rebuild and a controlled sstate restoration rebuild.
- Named scenario targets now reproduce cold, incremental, component-code-change,
  Buildroot ccache and Yocto sstate behaviours without ad hoc manual edits.
- The first cold Buildroot and Yocto builds require substantial downloads and
  can take significantly longer than the kernel-debug labs.
- Lab 15 contains a userspace component only. Out-of-tree kernel module
  integration moves to Lab 16.
- Build failure diagnosis is reserved for Lab 18. Deeper Yocto signature and
  hash-equivalence analysis is outside the minimum Lab 15 completion scope.
- The Kas image is pinned by version tag in this phase. Pinning the container by
  registry digest can be added after the supported host architecture has been
  confirmed.

## Completion criteria

Lab 15 is complete when all of these have been observed on the supported
host:

- Buildroot builder image builds successfully
- Buildroot resolves `BR2_EXTERNAL` and selects `BR2_PACKAGE_KERNEL_LAB15CTL`
- Buildroot produces `bzImage` and `rootfs.ext2`
- Yocto/Kas checks out the pinned Poky revision
- BitBake finds `meta-kernel-lab` and builds `kernel-lab15-image`
- Yocto produces a qemux86-64 kernel and ext4 root filesystem
- both exported image sets have SHA256 checksums and build identity metadata
- both images boot under the existing controller QEMU
- the same `kernel_lab15ctl.c` implementation runs successfully in both images
- each runtime log reports the expected build system marker
- the repeatable scenario runner can verify build-state behaviour and retain its
  result under `artifacts/lab15/scenarios/`
- the Buildroot compiler-cache scenario demonstrates a first-compilation miss,
  an identical recompilation hit and a miss after editing `kernel_lab15ctl.c`

## Lab 15 handoff

The compiler-cache scenario has now completed successfully on the supported
host. Lab 15 is closed at the build-system boundary. Kernel module integration
moves to Lab 16 rather than extending this lab further.

## References

- Buildroot manual, `BR2_EXTERNAL` and adding packages:
  https://buildroot.org/downloads/manual/manual.html
- Buildroot 2025.02.17 tag:
  https://gitlab.com/buildroot.org/buildroot/-/tags/2025.02.17
- Yocto Project Scarthgap documentation:
  https://docs.yoctoproject.org/scarthgap/
- Yocto Project 5.0.19 release notes:
  https://docs.yoctoproject.org/scarthgap/migration-guides/release-notes-5.0.19.html
- Kas project configuration:
  https://kas.readthedocs.io/en/5.4/userguide/project-configuration.html
- Kas container usage:
  https://kas.readthedocs.io/en/5.4/userguide/kas-container.html
