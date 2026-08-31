# Buildroot integration blueprint

This document explains how the Lab 15 Buildroot files fit together, what each
file changes, and how the common project component reaches the generated target
image.

The lab README remains the run book. This document focuses on the Buildroot
configuration and build flow.

## Outcome

The Buildroot path takes the common source under
`components/lab15-stack-component/app/` and adds it to an otherwise standard
Buildroot QEMU x86-64 image.

```text
common project source
        |
        v
BR2_EXTERNAL tree
        |
        +--> package definition
        +--> target configuration
        |
        v
Buildroot
        |
        +--> target compiler
        +--> Linux kernel
        +--> root filesystem
        |
        v
bzImage + rootfs.ext2
        |
        v
QEMU runtime verification
```

The project integration is kept outside the upstream Buildroot checkout. This
keeps the pinned Buildroot source clean and makes the project additions easy to
identify.

## Inputs and outputs

The project supplies these inputs:

```text
components/lab15-stack-component/app/
├── kernel_lab15ctl.c
└── kernel-lab15-init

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

A successful build exports:

```text
artifacts/lab15/buildroot/
├── build-info.txt
├── bzImage
├── checksums.sha256
└── rootfs.ext2
```

The complete Buildroot output tree remains in the Docker volume mounted at
`/output`. Only the files needed by the runtime lab are exported to the
repository artifact directory.

## Where `BR2_EXTERNAL` fits

Buildroot supports external project trees through `BR2_EXTERNAL`. Lab 15 uses
that mechanism instead of copying project packages into the upstream Buildroot
source tree.

The build script runs Buildroot with:

```text
BR2_EXTERNAL=/workspace/build-systems/buildroot
```

Buildroot then derives the external tree variable:

```text
BR2_EXTERNAL_KERNEL_LAB_PATH
```

The `KERNEL_LAB` part comes from the shared external-tree name in `external.desc`.

The resulting relationship is:

```text
pinned Buildroot source
        |
        +-------------------------------+
        |                               |
        v                               v
standard Buildroot metadata      BR2_EXTERNAL
                                        |
                           build-systems/buildroot
                                        |
                     +------------------+------------------+
                     |                  |                  |
                     v                  v                  v
                  Config.in        external.mk          configs/
                     |                  |                  |
                     v                  v                  v
               package option     package makefile     defconfig
```

## File by file

### `external.desc`

```text
name: KERNEL_LAB
desc: Ubuntu Kernel Debug Lab Buildroot integration
```

**Purpose:** Give the external tree a stable Buildroot name.

**Effect:** Buildroot creates `BR2_EXTERNAL_KERNEL_LAB_PATH`, which project metadata in
Lab 15 and later embedded labs can use to refer back to this external tree.

**Used by:** Buildroot while it registers the `BR2_EXTERNAL` tree.

### `Config.in`

This is the top level Kconfig entry for the external tree.

It sources:

```text
package/kernel-lab15ctl/Config.in
```

**Purpose:** Add the Lab 15 package option to Buildroot's configuration tree.

**Effect:** `BR2_PACKAGE_KERNEL_LAB15CTL` becomes a selectable Buildroot
configuration option.

### `external.mk`

This includes the makefiles under the external tree's `package/` directory.

**Purpose:** Make the package build rules visible to Buildroot.

**Effect:** Once the package is selected, Buildroot knows where to find the
commands that compile and install it.

### `package/kernel-lab15ctl/Config.in`

This defines:

```text
BR2_PACKAGE_KERNEL_LAB15CTL
```

**Purpose:** Represent the project component as a Buildroot package selection.

**Effect:** The defconfig can include the component through the same Kconfig
model used by normal Buildroot packages.

### `package/kernel-lab15ctl/kernel-lab15ctl.mk`

This is the package implementation.

It performs four jobs:

1. Points Buildroot at the common project source directory
2. Compiles `kernel_lab15ctl.c` with Buildroot's target toolchain
3. Installs the executable and init helper into the target filesystem
4. Creates the Buildroot identity marker used by the runtime program

The important compiler variables are:

```text
TARGET_CC
TARGET_CFLAGS
TARGET_LDFLAGS
```

These come from Buildroot's selected target toolchain. The package therefore
builds for the target architecture rather than for the builder container.

The install step writes into `TARGET_DIR`:

```text
TARGET_DIR/
├── etc/kernel-lab15-build-system
├── sbin/kernel-lab15-init
└── usr/bin/kernel_lab15ctl
```

`TARGET_DIR` is Buildroot's staging area for the target root filesystem. Those
files are therefore present when Buildroot creates `rootfs.ext2`.

### `configs/kernel_lab15_x86_64_defconfig`

This starts from Buildroot's QEMU x86-64 defconfig for the pinned release and
adds the Lab 15 package selection.

**Purpose:** Define a known target configuration for the experiment.

**Effect:** The build produces an x86-64 Linux kernel and ext2 root filesystem
with `BR2_PACKAGE_KERNEL_LAB15CTL` enabled.

The file is derived from an upstream Buildroot configuration. The source
relationship is recorded in `docs/source-notes.md` rather than claiming the
whole configuration as original project authorship.

## Build orchestration

The user starts the path with:

```bash
make buildroot-build
```

The Make target starts the dedicated Buildroot builder. The build script then
performs the Buildroot specific work.

```text
make buildroot-build
        |
        v
Buildroot builder container
        |
        v
scripts/buildroot-build.sh
        |
        +--> fetch pinned Buildroot tag
        +--> verify expected commit
        +--> configure BR2_EXTERNAL
        +--> load project defconfig
        +--> run Buildroot
        |
        v
/output
        |
        +--> build state
        +--> target filesystem tree
        +--> images/
        |
        v
/export
        |
        v
artifacts/lab15/buildroot/
```

The exact Buildroot release is not taken from a moving branch. The script
fetches the pinned release tag and checks that it resolves to the expected
commit before the build continues.

## Build directories and persistent state

Lab 15 keeps the large Buildroot areas outside the Git checkout:

```text
/work
    pinned Buildroot source checkout

/output
    Buildroot configuration, package work and generated images

/downloads
    downloaded package source archives
```

These are Docker named volumes. Recreating the temporary builder container does
not discard them.

`BR2_DL_DIR=/downloads` separates downloaded package source archives from the active build tree.
`O=/output` keeps generated Buildroot state outside the pinned upstream source
checkout.

This separation supports later cache and clean-build experiments without
putting generated files into the repository.

## Observed baseline and incremental behaviour

The Buildroot baseline completed on the supported WSL2 and Docker path with the
pinned 2025.02.17 release. The generated image booted under QEMU and reported:

```text
[Info] Build system [Buildroot]
[Info] Kernel release [6.12.27]
[Info] Machine [x86_64]
[Info] Lab 15 runtime verification [complete] [rc=0]
```

A second build with no source or configuration change completed in 12.234
seconds. Buildroot did not recompile the toolchain, kernel, BusyBox or the Lab
15 package. It reused the package state under `/output` and then reran the final
target and image stages.

The visible work included:

```text
Finalizing host directory
Finalizing target directory
Sanitizing RPATH in target tree
Generating filesystem image rootfs.ext2
Executing post-image script
```

This shows an important Buildroot boundary. Package build state can remain
satisfied while final root filesystem assembly still runs. The second build
created a new `rootfs.ext2` from the prepared target tree without recompiling
the software stack.

The same output also exposes the selected cross toolchain:

```text
/output/host/bin/x86_64-buildroot-linux-gnu-gcc
/output/host/bin/x86_64-buildroot-linux-gnu-strip
/output/host/x86_64-buildroot-linux-gnu/sysroot
```

`TARGET_CC` in the Lab 15 package resolves through this Buildroot-managed target
toolchain rather than the native compiler in the builder container.

## Source changes and package stamps

Buildroot uses stamp files in each package build directory to record completed
stages such as extraction, configuration, compilation and installation. This is
a simpler model than BitBake task signatures. Once a package stage is complete,
a normal Buildroot invocation does not automatically infer that the repository
copy of `kernel_lab15ctl.c` has changed.

The Lab 15 package currently uses:

```text
KERNEL_LAB15CTL_SITE_METHOD = local
```

Buildroot copies the component files from the configured local site directory
into the package work directory during extraction. Running only
`kernel-lab15ctl-rebuild` would restart compilation from that already copied
work directory. It would not force the current repository copy of
`kernel_lab15ctl.c` to be copied again.

Lab 15 therefore provides:

```bash
make buildroot-refresh
```

The target asks Buildroot to run `kernel-lab15ctl-dirclean` first. That removes
only the Lab 15 package work directory and its stamps. The following normal
build then recopies the current component files from the repository, rebuilds and installs the package,
and regenerates the root filesystem. The kernel, toolchain and unrelated package
state remain intact.

The common application reports a visible component version:

```text
[Info] Lab 15 component [ready] [version=1.0]
```

The component-code invalidation experiment added `COMPONENT_VERSION "1.0"` to
the repository copy of `kernel_lab15ctl.c` while the existing Buildroot package
work state still contained the older binary without that marker. An ordinary Buildroot build completed in 11.781 seconds and the booted
image still reported the old component output without the version marker.

The explicit component refresh then completed in 15.492 seconds. After
`kernel-lab15ctl-dirclean` caused the repository component files to be recopied
into a new package work directory and `kernel_lab15ctl.c` to be compiled again, the booted image reported:

```text
[Info] Lab 15 component [ready] [version=1.0]
```

This demonstrates that an ordinary Buildroot invocation does not automatically
invalidate the retained local-package work state when `kernel_lab15ctl.c` is
edited in the repository. The
package-specific refresh is required for this `SITE_METHOD=local` workflow.

The repeatable form of this experiment uses a temporary `1.0` to `1.1` change
and checks both runtime results automatically:

```bash
make buildroot-code
```

See [Repeatable build scenarios](scenarios.md) for the state setup and retained
evidence.

For frequent component development, Buildroot also provides an
`<pkg>_OVERRIDE_SRCDIR` workflow intended to be paired with package `-rebuild`
targets. The current lab keeps the baseline package definition simple and uses
the explicit `dirclean` path so the package extraction boundary remains visible.

## Compiler-cache path

The Buildroot defconfig enables `BR2_CCACHE=y`. `buildroot-build.sh` sets
`BR2_CCACHE_DIR=/ccache`, which stores cached compiler results in a Docker
volume separate from `/output`. Buildroot therefore decides whether a package
stage needs to run, while ccache separately decides whether an invoked
compilation already has a matching compiler result.

The scenario records ccache counters through `ccache --print-stats`, which is
the machine-readable statistics interface. `make ccache-stats` remains useful
for interactive inspection, but its human-readable layout is not parsed by the
automated scenario.

Buildroot compiles ccache support into its target toolchain wrapper when
`BR2_CCACHE=y`. A retained `/output` tree created before that option was enabled
can therefore contain an older wrapper that invokes the real cross compiler
directly even though host ccache is now present. Scenario preparation checks the
wrapper behaviour and runs `host-gcc-final-rebuild` only when that stale-wrapper
transition is detected. This refreshes Buildroot's wrapper without requiring a
destructive cold rebuild of the complete output tree.

The Lab 15 package separates compilation from linking:

```text
kernel_lab15ctl.c
        |
        | TARGET_CC ... -c
        v
kernel_lab15ctl.o   <- cacheable compiler result
        |
        | TARGET_CC ... link
        v
kernel_lab15ctl
```

This matters because ccache caches a single-source compilation, not the final
link operation. The `L15-BR-CCACHE` scenario removes the `kernel-lab15ctl`
package work state before every measured compile so a satisfied Buildroot stamp
cannot hide ccache behaviour. It then demonstrates an empty-cache miss, an
identical-compilation hit and a miss after editing `kernel_lab15ctl.c`.

The mechanisms are deliberately kept distinct:

```text
package stamp satisfied -> compiler not called
package rebuild + ccache hit -> compiler path called, object result reused
package rebuild + ccache miss -> real compilation performed
```

The persistent `/ccache` volume also means an output-tree reset does not
automatically discard compiler results. The explicit cold-build scenario clears
`/ccache` when a cache-free Buildroot build is required.


The completed scenario produced the expected cache sequence on the supported
host:

```text
L15-BR-CCACHE-01  one cacheable call, zero hits, one miss
L15-BR-CCACHE-02  one cacheable call, one hit, zero misses
L15-BR-CCACHE-03  one cacheable call, zero hits, one miss
```

`L15-BR-CCACHE-03` also booted the generated image and reported component
version `1.1`. Cleanup restored the repository file and runtime image to version
`1.0`. This confirms that ccache reused an identical compilation result but did
not return the old object after the C input changed.

## Trace kernel_lab15ctl.c through Buildroot

The complete path for the common userspace program is:

```text
components/lab15-stack-component/app/kernel_lab15ctl.c
        |
        v
kernel-lab15ctl.mk local-site package definition
        |
        v
Buildroot package work directory
        |
        v
$(TARGET_CC)
        |
        v
kernel_lab15ctl executable
        |
        v
$(TARGET_DIR)/usr/bin/kernel_lab15ctl
        |
        v
rootfs.ext2
        |
        v
QEMU guest
        |
        v
/usr/bin/kernel_lab15ctl
```

The same `kernel_lab15ctl.c` file follows a different metadata and task path in Yocto. That
is the main comparison Lab 15 is designed to expose.

## Runtime invocation

Buildroot only builds and installs the project component. It does not cause the
program to run during image creation.

The common Lab 15 QEMU harness supplies:

```text
init=/sbin/kernel-lab15-init
```

After the Linux kernel has mounted `rootfs.ext2`, it starts that helper as PID
1 instead of the image's normal init system. The helper runs:

```text
/usr/bin/kernel_lab15ctl
```

The program first reports its component version, then reads:

```text
/etc/kernel-lab15-build-system
```

and reports `Buildroot` together with the running kernel release and machine.

This runtime boundary proves that the generated kernel and root filesystem can
boot together and that the project component is present and executable inside
the target image.

## What this configuration proves

Once runtime validation has completed, the Buildroot path demonstrates that:

- a project can remain outside the upstream Buildroot source through
  `BR2_EXTERNAL`
- a custom package can participate in Buildroot's normal Kconfig and package
  infrastructure
- the package is cross compiled with the target toolchain
- package install commands populate the generated target root filesystem
- the generated kernel and root filesystem can be tested through the same QEMU
  boundary used for the Yocto image

It does not yet demonstrate a custom kernel module, Device Tree integration,
bootloader integration, or a complete physical board boot chain. Those are
separate steps so each new boundary can be tested independently.
