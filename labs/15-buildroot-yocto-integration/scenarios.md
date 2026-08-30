# Lab 15 repeatable build scenarios

The Lab 15 scenarios turn the build behaviour observed during development into
repeatable exercises. Each scenario establishes a known starting point, runs
one controlled experiment, checks the target runtime and keeps a small evidence
set under `artifacts/lab15/scenarios/`.

The scenarios use the same normal Buildroot, Kas, BitBake and QEMU paths as the
rest of the lab. The automation arranges state and checks results. It does not
replace the underlying build-system commands.

## Test identifiers and scenario evidence

Each controlled step has a stable identifier. The identifier says which build
system and scenario the step belongs to and also provides the filename prefix
for every artifact produced by that step. `00` identifiers are preparation
steps. Preparation output is labelled as preparation rather than as a test, and
machine-readable preparation fields use the `prep_` prefix. Numbered test steps
start at `01`.

| Scenario | Scenario ID | Step IDs |
|---|---|---|
| Buildroot cold build | `L15-BR-COLD` | `L15-BR-COLD-01` |
| Buildroot incremental build | `L15-BR-INC` | `L15-BR-INC-00`, `L15-BR-INC-01` |
| Buildroot component-code change | `L15-BR-CODE` | `L15-BR-CODE-01` to `L15-BR-CODE-03` |
| Buildroot compiler cache | `L15-BR-CCACHE` | `L15-BR-CCACHE-00`, `L15-BR-CCACHE-01` to `L15-BR-CCACHE-03` |
| Yocto cold build | `L15-YO-COLD` | `L15-YO-COLD-01` |
| Yocto incremental build | `L15-YO-INC` | `L15-YO-INC-00`, `L15-YO-INC-01` |
| Yocto component-code change | `L15-YO-CODE` | `L15-YO-CODE-01` to `L15-YO-CODE-03` |
| Yocto local sstate restoration | `L15-YO-SSTATE` | `L15-YO-SSTATE-00`, `L15-YO-SSTATE-01` |

The filename after the identifier stays consistent. That makes evidence from
different steps easy to sort and compare. For example:

```text
artifacts/lab15/scenarios/buildroot-code-change/
├── L15-BR-CODE-01-build.log
├── L15-BR-CODE-01-run.log
├── L15-BR-CODE-01-runtime-serial.log
├── L15-BR-CODE-01-build-info.txt
├── L15-BR-CODE-01-checksums.sha256
├── L15-BR-CODE-02-build.log
├── L15-BR-CODE-02-run.log
├── L15-BR-CODE-02-runtime-serial.log
├── L15-BR-CODE-02-build-info.txt
├── L15-BR-CODE-02-checksums.sha256
├── L15-BR-CODE-03-build.log
├── L15-BR-CODE-03-run.log
├── L15-BR-CODE-03-runtime-serial.log
├── L15-BR-CODE-cleanup-build.log
├── L15-BR-CODE-cleanup-run.log
├── L15-BR-CODE-cleanup-runtime-serial.log
└── L15-BR-CODE-result.txt
```

A build, run, reset or metadata file is present only when that step performs the
corresponding operation. The common suffix still has the same meaning wherever
it appears. For example, every `*-runtime-serial.log` contains guest serial
evidence and every `*-build.log` contains build output.

The scenario result file records the scenario ID, machine-readable observations,
per-step pass results and the final `result=pass` or `result=fail` field. Timing
fields are evidence only. They are not pass thresholds because host CPU,
storage, network and existing Docker state affect elapsed time.

## Terminology used by the scenarios

The scenario output avoids using `source` by itself because Buildroot and Yocto
use that word for several different things. The following terms are used
consistently:

- `component source code` means the project C code under
  `components/lab15-stack-component/app/`, especially `kernel_lab15ctl.c`
- `repository copy of kernel_lab15ctl.c` means the file being edited in this Git
  working tree
- `Buildroot package work state` means the copied package work directory and
  completion stamps under `/output`, not the repository C file
- `download cache` means fetched upstream archives under `/downloads`
- `Yocto recipe input` means a file or metadata item tracked by BitBake for task
  signature calculation
- `runtime version` means the version printed by the compiled program after the
  generated image boots in QEMU

`SITE_METHOD=local` describes how Buildroot obtains the package input from a
local directory. It is not used as a synonym for the C source-code file.

## Terminal output

Normal mode hides the underlying Make, Docker, Buildroot, BitBake and QEMU log
stream. Before each controlled step, however, it prints a test header that
explains enough state to understand the experiment before it runs:

```text
[Info] Test [L15-BR-CODE-02]: Edit kernel_lab15ctl.c but retain the existing Buildroot package work state
[Info] Purpose: Determine whether a normal Buildroot image build notices an edit to the repository C file used by the SITE_METHOD=local package while its copied work directory and completion stamps are still present.
[Info] Starting state: The repository copy of kernel_lab15ctl.c contains COMPONENT_VERSION 1.1. Buildroot package work state and the current target image still contain the binary previously compiled with COMPONENT_VERSION 1.0.
[Info] Action: Run the normal Buildroot image build without running kernel-lab15ctl-dirclean, then boot the generated image and read the version printed by kernel_lab15ctl.
[Info] Expected result: Buildroot treats the retained package work state as complete, so kernel_lab15ctl.c is not recopied or recompiled. The target therefore still reports runtime version 1.0.
```

After that step completes, the runner reports its identifier, observed result
and what the observation means. This keeps the terminal useful as a guided
experiment rather than a stream of unexplained build labels. The scenario ends
with one overall result and conclusion.

To stream the full underlying build output while still retaining the same log
files, run a scenario with:

```bash
SCENARIO_VERBOSE=1 make buildroot-code
```

Use verbose mode when following the build internals or diagnosing a failure.
Normal mode is better when the scenario outcome is the main concern. If a make
target fails in normal mode, the runner prints the end of that captured log and
then reports the scenario as failed with the evidence path.

## Known component version

The component C file `kernel_lab15ctl.c` contains a visible baseline marker:

```c
#define COMPONENT_VERSION "1.0"
```

Component-code scenarios temporarily change only that line to `1.1`. The script
first checks that the `1.0` marker exists exactly once and saves the complete
`kernel_lab15ctl.c` file. The original C file is restored after the experiment,
including on an interrupted run.

A successful component-code scenario also rebuilds the final image after restoring
`kernel_lab15ctl.c`. This leaves the normal Buildroot or Yocto runtime at version
`1.0` for the next exercise.

If a component-code scenario fails after building the temporary `1.1` version,
`kernel_lab15ctl.c` is still restored. The generated build output may still contain
`1.1`. The next successful scenario establishes its own baseline before taking
measurements.

## Buildroot cold build

Run:

```bash
make buildroot-cold
```

The scenario clears:

```text
/output
/downloads
/ccache
```

It preserves:

```text
/work
```

`/work` contains the pinned Buildroot source checkout. Preserving it keeps the
exercise focused on a cold Buildroot generated-output, download and compiler-cache
state rather than Git clone time.

The build must contain package compilation stages, produce the normal exported
artifacts and boot successfully with component version `1.0`.

This scenario is destructive to the Buildroot output, download cache and compiler
cache.

## Buildroot unchanged incremental build

Run:

```bash
make buildroot-incremental
```

The scenario first refreshes the project component so `/output` is known to
match the repository. It then runs the normal Buildroot image build again without cleaning or changing the package.

The measured build is expected to skip package `Building` stages while still
performing Buildroot finalisation and filesystem image generation.

The expected flow is:

```text
known /output state
        |
        v
normal Buildroot image build
        |
        +--> package stages already satisfied
        |
        +--> finalise target tree
        |
        +--> regenerate rootfs.ext2
        |
        v
QEMU runtime verification
```

The scenario fails if package compilation unexpectedly occurs during the
measured unchanged build.

## Buildroot component source-code change

Run:

```bash
make buildroot-code
```

This scenario demonstrates the package stamp boundary for the current
`SITE_METHOD=local` integration.

It performs these runtime checks in order:

```text
kernel_lab15ctl.c COMPONENT_VERSION 1.0
        |
        v
force component refresh
        |
        v
runtime reports 1.0
        |
        v
edit kernel_lab15ctl.c: COMPONENT_VERSION 1.0 -> 1.1
        |
        v
normal Buildroot image build without package cleanup
        |
        v
runtime still reports 1.0
        |
        v
component dirclean + rebuild
        |
        v
runtime reports 1.1
        |
        v
restore kernel_lab15ctl.c: COMPONENT_VERSION 1.1 -> 1.0
        |
        v
component dirclean + rebuild
        |
        v
runtime reports 1.0
```

The normal build without package cleanup is expected to keep the old binary because the package
working directory and completion stamps are already satisfied. The explicit
component rebuild runs `kernel-lab15ctl-dirclean`, which removes only that
package work directory before the current repository copy of `kernel_lab15ctl.c` is copied into a new package work directory.

The three experiment steps use `L15-BR-CODE-01` through `L15-BR-CODE-03`.
Restoring `kernel_lab15ctl.c` to version `1.0` repeats the package-refresh
mechanism already demonstrated by `L15-BR-CODE-03`, so it is recorded as
`L15-BR-CODE-cleanup` rather than being presented as a fourth test. The same
`build.log`, `run.log`, `runtime-serial.log` and metadata suffixes are used
wherever those files apply.

## Buildroot compiler cache

Run:

```bash
make buildroot-ccache
```

This scenario distinguishes Buildroot package completion state from compiler
output caching. `kernel-lab15ctl-dirclean` deliberately removes the package work
directory before each measured compilation, so Buildroot cannot satisfy the
package from its normal completion stamps. The package Makefile compiles
`kernel_lab15ctl.c` to an object file with `-c` before linking because ccache
caches the single-file compilation result, not the final link step.

The controlled sequence is:

```text
L15-BR-CCACHE-00  prepare Buildroot, then empty /ccache and zero counters
L15-BR-CCACHE-01  force compile of kernel_lab15ctl.c 1.0 -> cache miss
L15-BR-CCACHE-02  force identical compile of kernel_lab15ctl.c 1.0 -> cache hit
L15-BR-CCACHE-03  edit kernel_lab15ctl.c to 1.1 and force compile -> cache miss
cleanup             restore kernel_lab15ctl.c to 1.0 and verify runtime 1.0
```

The key comparison is:

```text
Buildroot package stamps
    package stage already complete -> compiler is not invoked

Buildroot ccache
    package compilation is forced -> compiler wrapper runs -> matching object may be reused

Yocto sstate
    matching BitBake task output may be restored without executing the task normally
```

The scenario resets the persistent `/ccache` contents at the start, so do not
run it when preserving an existing Buildroot compiler cache matters. Detailed
statistics are retained as `*-ccache-stats.log`.

Observed on the supported host:

```text
L15-BR-CCACHE-01  cacheable=1  hits=0  misses=1  runtime=1.0
L15-BR-CCACHE-02  cacheable=1  hits=1  misses=0
L15-BR-CCACHE-03  cacheable=1  hits=0  misses=1  runtime=1.1
cleanup             repository=1.0  runtime=1.0
```

The first forced compile therefore populated an empty compiler cache. The second
forced compile reused the matching object result. Editing `kernel_lab15ctl.c`
changed the compiler input and produced a miss rather than returning the earlier
version `1.0` object.

## Yocto cold build

Run:

```bash
make yocto-cold
```

The scenario clears:

```text
/build
/downloads
/sstate
```

It preserves `/work`, which contains the pinned Poky checkout. The next BitBake
build therefore has no active build state, download cache or local
sstate results.

The scenario expects a non-zero sstate miss count and zero local sstate hits.
It then boots the generated image and checks component version `1.0`.

This is the most expensive scenario and is destructive to the Yocto download
and local sstate caches.

## Yocto unchanged incremental build

Run:

```bash
make yocto-incremental
```

The scenario first completes the normal build so active BitBake state matches
the repository. It immediately runs the same build again.

The measured build must report that all attempted tasks did not need to be
rerun. It also expects no sstate objects to be wanted and a non-zero `Current`
count.

This demonstrates reuse of active BitBake build state. It does not demonstrate
restoration from sstate.

## Yocto component source-code change

Run:

```bash
make yocto-code
```

The scenario builds and verifies version `1.0`, changes `COMPONENT_VERSION` in the same `kernel_lab15ctl.c` file
from `1.0` to `1.1`, then runs the normal Yocto image build without a clean command.

BitBake is expected to invalidate part of the task graph automatically. The
scenario checks that at least one task reruns and that the target runtime now
reports version `1.1`.

`kernel_lab15ctl.c` is then restored to `COMPONENT_VERSION 1.0`, the normal
Yocto image build runs again and the runtime is checked once more. This returns the active Yocto image to the normal
baseline.

## Yocto local sstate restoration

Run:

```bash
make yocto-sstate
```

The scenario first completes a normal build so local sstate is populated. It
then uses the existing controlled rebuild target to clear only `/build` while
keeping:

```text
/work
/downloads
/sstate
```

The rebuild must report:

```text
Wanted > 0
Local > 0
Current = 0
```

These conditions distinguish sstate restoration from the unchanged incremental
case. A fresh active build tree has no current task state, yet reusable task
results can be restored from the local sstate cache.

The exact counters are recorded rather than hard coded. BitBake task counts can
change when recipes, configuration or upstream release inputs change.

## Low-level commands remain available

The scenario runner uses the existing project targets. They remain useful when
working through the mechanics manually:

```text
make buildroot-build
make buildroot-refresh
make buildroot-run
make yocto-build
make yocto-rebuild
make yocto-run
```

The cold-reset targets exist to support the automated scenarios and can also be
inspected directly:

```text
make buildroot-reset
make yocto-reset
```

The blueprints explain the build-system mechanisms behind these commands:

- [Buildroot integration blueprint](buildroot-blueprint.md)
- [Yocto integration blueprint](yocto-blueprint.md)

## What a pass means

A scenario reports `pass` only after its behaviour check and QEMU runtime check
both succeed. This avoids treating a short build time or a successful host
command as proof of the intended build-system behaviour.

The component-code scenarios use target output as the final evidence. The version
reported from the booted root filesystem shows which compiled application was
actually included in the generated image.
