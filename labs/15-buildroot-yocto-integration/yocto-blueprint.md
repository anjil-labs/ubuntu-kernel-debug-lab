# Yocto integration blueprint

This document explains how the Lab 15 Kas, Poky and OpenEmbedded files fit
together, what each project file changes, and how the common component reaches
the generated Yocto image.

The lab README remains the run book. This document focuses on the configuration
and BitBake build model used by the Yocto path.

## Outcome

The Yocto path adds the common Lab 15 userspace component to a minimal
`qemux86-64` image through a project layer.

```text
Kas configuration
        |
        +--> pinned Poky checkout
        +--> local meta-kernel-lab layer
        +--> machine, distro and target
        |
        v
BitBake
        |
        +--> parse metadata
        +--> resolve task graph
        +--> cross compile package
        +--> assemble image
        |
        v
bzImage + rootfs.ext4
        |
        v
QEMU runtime verification
```

The first validated Yocto build produced a `6.6.142-yocto-standard` kernel and
a root filesystem in which the common component reported `Build system
[Yocto]` at runtime.

## Kas, Poky, OpenEmbedded and BitBake

These names describe different parts of the build path.

```text
Kas
    build setup and repository orchestration
        |
        v
Poky
    reference Yocto Project distribution and metadata collection
        |
        v
OpenEmbedded metadata
    recipes, classes, configuration and layers
        |
        v
BitBake
    parses metadata, creates the task graph and executes tasks
```

Kas does not replace BitBake. In this lab it prepares the checked out sources
and build configuration, then invokes BitBake for `kernel-lab15-image`.

## Project files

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

The application source remains outside the layer so Buildroot and Yocto use the
same files:

```text
components/lab15-stack-component/app/
├── kernel_lab15ctl.c
└── kernel-lab15-init
```

## `kas/kernel-lab15.yml`

The Kas project file defines the build inputs and high level build selection.

It records:

```text
machine: qemux86-64
distro: poky
target: kernel-lab15-image
```

It also defines two repositories:

```text
kernel-lab
    local repository mounted at /repo
    provides meta-kernel-lab

poky
    upstream repository
    branch: scarthgap
    exact pinned commit
```

The branch states which release line the commit belongs to. The commit fixes
the exact Poky source used for the image.

The local project repository is mounted read only into the Kas container. Kas
adds `build-systems/yocto/meta-kernel-lab` to the configured layers without
copying the project into Poky.

### Cache environment

The Kas file also allows these container environment values through to the
BitBake environment:

```text
DL_DIR=/downloads
SSTATE_DIR=/sstate
```

Those values are supplied by `compose.yaml`. Kas passes them through rather
than replacing them with paths inside the temporary container.

The resulting relationship is:

```text
compose.yaml
    |
    +--> DL_DIR=/downloads
    +--> SSTATE_DIR=/sstate
            |
            v
           Kas
            |
            v
         BitBake
```

## `meta-kernel-lab/conf/layer.conf`

A directory containing recipes is not automatically an OpenEmbedded layer.
`layer.conf` registers the layer with BitBake and tells it where to look for the
layer's recipe files.

**Purpose:** Make `meta-kernel-lab` a valid layer.

**Effect:** BitBake can discover `kernel-lab15ctl_1.0.bb` and
`kernel-lab15-image.bb` when Kas adds the layer to the build configuration.

The layer metadata also declares its compatibility with the Scarthgap release
used by the lab.

## `kernel-lab15ctl_1.0.bb`

This recipe represents the common userspace component in OpenEmbedded.

The recipe has two source files:

```text
kernel_lab15ctl.c
kernel-lab15-init
```

They live in the shared component directory rather than beside the recipe.
`FILESEXTRAPATHS` adds that directory to BitBake's search path for `file://`
entries in `SRC_URI`.

The source flow is:

```text
shared component directory
        |
        v
FILESEXTRAPATHS
        |
        v
SRC_URI file:// entries
        |
        v
WORKDIR
```

Because the recipe contains individual local files rather than an unpacked
source repository, it uses:

```text
S = "${WORKDIR}"
```

### `do_compile`

The recipe compiles the C program with:

```text
${CC}
${CFLAGS}
${LDFLAGS}
```

These values come from the OpenEmbedded task environment and select the target
compiler and flags. They are not the builder container's ordinary host `gcc`
settings.

### `do_install`

OpenEmbedded recipes install into the package destination tree represented by
`${D}` rather than writing directly into a live root filesystem.

The Lab 15 recipe installs:

```text
${D}${bindir}/kernel_lab15ctl
${D}${base_sbindir}/kernel-lab15-init
${D}${sysconfdir}/kernel-lab15-build-system
```

The build system marker contains:

```text
Yocto
```

The files are then packaged by the normal OpenEmbedded packaging tasks.

## `kernel-lab15-image.bb`

The image recipe starts with the standard minimal image:

```text
core-image-minimal
```

and adds the project package:

```text
kernel-lab15ctl
```

The relationship is:

```text
core-image-minimal
        |
        +--> normal minimal userspace
        |
        +--> kernel-lab15ctl package
        |
        v
kernel-lab15-image
```

Using a standard minimal image keeps this phase focused on project integration
rather than creating a new distribution policy from scratch.

The configured image output includes an ext4 root filesystem, which the common
runtime harness attaches to QEMU as the guest root disk.

## BitBake task flow

A recipe is not executed as one large build script. BitBake represents work as
separate tasks with dependencies between them.

For the project application, the useful simplified path is:

```text
do_fetch
    |
    v
do_unpack
    |
    v
do_compile
    |
    v
do_install
    |
    v
package tasks
    |
    v
image dependency
    |
    v
root filesystem and image tasks
```

This task model is why a small source change does not require rebuilding every
package in the image. BitBake recalculates task signatures and reruns the
portion of the dependency graph affected by the changed input.

## Persistent directories

The Yocto builder uses four persistent Docker volumes:

```text
/work
    Kas work area and pinned Poky checkout

/build
    active BitBake build state, task stamps, tmp/work and deploy output

/downloads
    fetched source archives and repositories used through DL_DIR

/sstate
    reusable shared-state task output used through SSTATE_DIR
```

These areas solve different problems. In particular, `/build` and `/sstate`
should not be treated as the same cache.

## Incremental state and sstate are different

Lab 15 has now observed four useful build scenarios. Together they separate a
cold build, current build-state reuse, dependency invalidation and sstate
restoration.

### Cold build

The first build started without useful local sstate content and reported:

```text
Sstate summary: Wanted 1655 Local 0 Mirrors 0 Missed 1655 Current 214
Tasks Summary: Attempted 4095 tasks of which 667 didn't need to be rerun
```

This was the expensive baseline. BitBake had no local match for the 1655
wanted sstate objects and most of the task graph had to execute.

### No change with the same `/build`

A second build with no input changes reported:

```text
Sstate summary: Wanted 0 Local 0 Mirrors 0 Missed 0 Current 1869
Tasks Summary: Attempted 4095 tasks of which 4095 didn't need to be rerun
```

BitBake did not restore 4095 tasks from sstate. The existing active build state
was still valid, so the tasks were already current.

### Small component-code and metadata change

After `kernel_lab15ctl.c` and the Lab 15 recipe comments were updated, BitBake reported:

```text
Sstate summary: Wanted 11 Local 0 Mirrors 0 Missed 11 Current 1858
Tasks Summary: Attempted 4095 tasks of which 4068 didn't need to be rerun
```

Only 27 tasks executed. The changed input invalidated a small part of the task
graph instead of causing a full image rebuild.

The build also removed stale sstate objects for the affected target scopes.
This showed the relationship between changed task signatures and cached task
output.

## Controlled sstate rebuild

The target:

```bash
make yocto-rebuild
```

isolates shared-state restoration from normal incremental build reuse.

It performs this experiment:

```text
keep /work
keep /downloads
keep /sstate
clear /build
        |
        v
run the same Kas and BitBake build
```

Clearing `/build` removes the current task stamps, work directories, dependency
cache and deploy output. Keeping `/sstate` gives BitBake the opportunity to
restore compatible task output rather than compile those tasks again.

This target is intentionally destructive to the active `/build` volume. It
does not delete `/work`, `/downloads` or `/sstate`.

The observed rebuild started with no BitBake dependency cache:

```text
Loaded 0 entries from dependency cache.
Parsing of 922 .bb files complete (0 cached, 922 parsed).
```

BitBake then reported:

```text
Sstate summary: Wanted 1869 Local 1857 Mirrors 0 Missed 12 Current 0
Tasks Summary: Attempted 4095 tasks of which 4065 didn't need to be rerun
```

The fresh `/build` tree meant none of the 1869 sstate-capable requirements were
already current. BitBake found 1857 matching results in the local `/sstate`
volume and missed only 12. This is a 99.36 percent local hit rate, which BitBake
reported as a 99 percent match.

Only 30 of the 4095 tasks executed even though the active build state had been
cleared. The rebuilt image was exported and passed the same QEMU runtime check
with `rc=0`.

The four observed scenarios can be compared directly:

| Scenario | Sstate result | Final task result |
|---|---|---|
| Cold build | `Wanted 1655 Local 0 Missed 1655 Current 214` | 667 of 4095 did not rerun |
| No-change incremental build | `Wanted 0 Local 0 Missed 0 Current 1869` | 4095 of 4095 did not rerun |
| Small component-code and metadata change | `Wanted 11 Local 0 Missed 11 Current 1858` | 4068 of 4095 did not rerun |
| Fresh `/build`, retained `/sstate` | `Wanted 1869 Local 1857 Missed 12 Current 0` | 4065 of 4095 did not rerun |

The sstate summary should be interpreted together with the final task summary.
Not every BitBake task is an sstate task, so the number of sstate objects does
not equal the total number of executed tasks. The cold-build `Current` count
and final skipped-task count are also different views of the task graph and
should not be treated as the same measurement.

The same behaviours are available as repeatable scenarios:

```bash
make yocto-cold
make yocto-incremental
make yocto-code
make yocto-sstate
```

The scenario runner checks behaviour using task summaries and target runtime
output rather than fixed timings or fixed task counts. See
[Repeatable build scenarios](scenarios.md) for the exact state transitions.

## Trace kernel_lab15ctl.c through Yocto

The complete project source path is:

```text
components/lab15-stack-component/app/kernel_lab15ctl.c
        |
        v
FILESEXTRAPATHS + SRC_URI
        |
        v
WORKDIR
        |
        v
do_compile using ${CC}
        |
        v
do_install into ${D}
        |
        v
kernel-lab15ctl package
        |
        v
IMAGE_INSTALL
        |
        v
kernel-lab15-image rootfs.ext4
        |
        v
QEMU guest
        |
        v
/usr/bin/kernel_lab15ctl
```

This is the Yocto equivalent of the Buildroot package path. Both build systems
compile the same `kernel_lab15ctl.c` file, while their integration metadata and
build engines are different.

## Runtime invocation

Yocto builds and packages the component. The build itself does not execute the
program inside the target image.

The common QEMU harness supplies:

```text
init=/sbin/kernel-lab15-init
```

The Linux kernel mounts the generated ext4 root filesystem and then starts the
helper as PID 1. The helper invokes `/usr/bin/kernel_lab15ctl` and powers off
after recording the result.

The validated runtime path reported:

```text
[Info] Lab 15 component [ready]
[Info] Build system [Yocto]
[Info] Kernel release [6.6.142-yocto-standard]
[Info] Machine [x86_64]
[Info] Lab 15 runtime verification [complete] [rc=0]
```

`kernel_lab15ctl.c` has since gained a component version marker for the Buildroot
component-code invalidation experiment. The next Yocto rebuild of that recipe
should update the component line to include `[version=1.0]`. The baseline above
is retained as the actual observed output rather than rewritten after the C file
changed.

This is target-side evidence that the generated image contains and can execute
the project package.

## What this configuration proves

The validated Yocto path demonstrates that:

- Kas can reproduce the selected Poky revision and local project layer setup
- BitBake discovers the custom layer and recipes
- `kernel_lab15ctl.c` is cross compiled through the OpenEmbedded task environment
- the resulting package is included in a custom image
- BitBake avoids unrelated work after a small edit to `kernel_lab15ctl.c`
- the generated kernel and root filesystem boot together under QEMU
- the packaged project program runs in the generated target filesystem

It does not yet demonstrate a custom kernel module, Device Tree integration,
U-Boot, hash equivalence analysis, or a complete physical board boot chain.
Those are later boundaries rather than assumptions hidden inside this first
integration step.
