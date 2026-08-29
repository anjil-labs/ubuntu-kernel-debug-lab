# Lab 05: Crash analysis with `crash`

## Goal

Use the Lab 04 crash dump as a snapshot of kernel state and reconstruct the
failure from evidence.

This lab uses the known Magic SysRq panic first. The failure is repeatable, so
the focus stays on learning the analysis workflow rather than guessing the
root cause.

## 1. Collect the dump

After the Lab 04 panic has completed and the guest has recovered:

```bash
make vm-wait
make collect
```

`make collect` finds the newest kdump under `/var/crash` and copies the original
dump and dmesg into a Lab 05 artifact directory. It also records the kernel
release, package version, kernel command line and previous boot kernel log.

New collections are stored under:

```text
artifacts/lab05/<collection-timestamp>/
├── checksums.sha256
├── dmesg.<crash-timestamp>
├── dump.<crash-timestamp>
├── dump-kernel-release.txt
├── dump-type.txt
├── kdump-source.txt
├── kernel-package.txt
├── kernel-release.txt
├── previous-boot-kernel.log
├── proc-cmdline.txt
├── serial.log
├── uname.txt
├── var-crash-index.txt
└── vmcore
```

The timestamp on the directory records when the evidence was collected. The
timestamp in `dump.*` and `dmesg.*` comes from the crash itself.

Ubuntu `kdump-tools` can save the memory image in the flattened format used by
`makedumpfile` for streaming. The controller retains that original file and
uses `makedumpfile -R` to create the separate `vmcore` used by `crash`.

Find the latest collection:

```bash
collection=$(find artifacts/lab05 \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    | sort \
    | tail -n 1)

printf 'Crash collection [%s]\n' "$collection"
```

Check the two dump representations:

```bash
file "$collection"/dump.*
file "$collection/vmcore"
```

The original should report a flattened kdump. `vmcore` should report a normal
kdump compressed dump.

Verify the exported files:

```bash
(
    cd "$collection"
    sha256sum -c checksums.sha256
)
```

## 2. Match the exact kernel build

A `vmcore` contains addresses and data structures from one exact kernel build.
A `vmlinux` from a different build can produce wrong symbols or unusable
analysis.

Check the provenance recorded during collection:

```bash
cat "$collection/dump-kernel-release.txt"
cat "$collection/kernel-package.txt"
```

The pinned lab currently uses:

```text
Kernel release:  6.8.0-124-generic
Package version: 6.8.0-124.124
```

The release name alone is not enough. The package version must also match.

## 3. Get the matching debug symbols

Run:

```bash
make symbols
```

The controller refreshes the Ubuntu debug package index, then checks that the
exact kernel package version recorded with the crash is available. It downloads
that version of:

```text
linux-image-unsigned-<kernel-release>-dbgsym
```

The large `.ddeb` is kept for provenance. Only the matching `vmlinux` is
extracted from it for analysis.

Kernel symbols are shared project artifacts because they belong to a kernel
build rather than to one crash exercise. They are stored under:

```text
artifacts/symbols/<kernel-package-version>/
├── checksums.sha256
├── debug-symbol-package.txt
├── linux-image-unsigned-...-dbgsym_..._amd64.ddeb
└── vmlinux-<kernel-release>
```

Kernel debug packages are large. The `6.8.0-124.124` package is about 1.7 GB
and its unstripped `vmlinux` is about 415 MB.

## 4. Inspect the symbol file

Open a controller shell:

```bash
./scripts/compose.sh exec lab-controller bash
```

Inside the controller:

```bash
cd /workspace

collection=$(find artifacts/lab05 \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    | sort \
    | tail -n 1)

kernel_release=$(cat "$collection/dump-kernel-release.txt")
kernel_version=$(awk '{print $2}' "$collection/kernel-package.txt")
symbols="artifacts/symbols/$kernel_version"
vmlinux="$symbols/vmlinux-$kernel_release"
```

Check the file and its debug information:

```bash
file "$vmlinux"
readelf -n "$vmlinux" | grep -m1 'Build ID'
readelf -S "$vmlinux" | grep -E '\.debug_(info|line|str)' | head
```

The file should be an unstripped x86-64 ELF file with DWARF debug sections.

Verify the symbol artifacts:

```bash
(
    cd "$symbols"
    sha256sum -c checksums.sha256
)
```

The default crash selection is `lab05`. The same artifact selector used by
`make collect` can be passed to the symbol helper:

```bash
make symbols CRASH_LAB=lab05
```

Crash evidence remains under `artifacts/<lab>/<timestamp>`. Kernel symbols
remain under the shared `artifacts/symbols/<kernel-package-version>` cache.

## 5. Start `crash`

Still inside the controller:

```bash
crash "$vmlinux" "$collection/vmcore"
```

The startup summary is evidence in its own right. Check fields such as:

```text
KERNEL
DUMPFILE
CPUS
DATE
UPTIME
NODENAME
RELEASE
MEMORY
PANIC
PID
COMMAND
CPU
STATE
```

`[PARTIAL DUMP]` is expected when `makedumpfile` has filtered memory pages that
are not needed for analysis. It does not mean the collection was cut short.

For the controlled SysRq panic, the panic text should identify a SysRq
triggered crash and the active task should be the shell that issued the write.

## 6. Reconstruct the panic path

At the `crash>` prompt:

```text
bt
```

Read the backtrace from the oldest frame at the bottom toward frame `#0` at the
top when reconstructing how execution reached its final state.

The controlled panic should show a path similar to:

```text
entry_SYSCALL_64_after_hwframe
    -> do_syscall_64
    -> __x64_sys_write
    -> ksys_write
    -> vfs_write
    -> proc_reg_write
    -> write_sysrq_trigger
    -> __handle_sysrq
    -> sysrq_handle_crash
    -> panic
    -> __crash_kexec
    -> machine_kexec
```

Do not assume that frame `#0` caused the failure. Here `machine_kexec` is part
of the kdump response after `panic()` has already happened.

## 7. Correlate the kernel log

Run:

```text
log
```

Look near the end for:

```text
sysrq: Trigger a crash
Kernel panic - not syncing: sysrq triggered crash
```

The call trace printed into the kernel log may include `dump_stack` frames that
are not present in the later `crash` backtrace. The log was printed while
`panic()` was producing diagnostics. The vmcore was captured after execution
had moved further into the kdump path. They describe different moments in the
same failure.

Symbols prefixed by `?` in the printed kernel trace are uncertain unwind
candidates. Do not treat every symbol that appears in a trace as causal.

## 8. Inspect every CPU

Run:

```text
bt -a
```

The panic CPU should show the SysRq and kdump path. The other CPU may show its
previous work below an NMI exception stack. In the current two CPU lab, the
other CPU was idle in `pv_native_safe_halt` when the crash code interrupted it.

This is useful evidence when a real failure involves more than one CPU.

## 9. Inspect task state

Use the PID reported by the startup summary:

```text
ps <pid>
ps -m
```

For the controlled panic, the shell should be runnable on the panic CPU. Its
parent should be the `sudo` process used by the trigger command.

The full command:

```text
task
```

prints a large `task_struct`. Use it when a specific field answers a question.
For this exercise the useful fields include `pid`, `comm`, `__state`, `on_cpu`,
`on_rq`, `stack`, `mm`, `parent` and `sched_class`. Reading every field does not
improve the investigation.

## 10. Inspect modules and memory

Run:

```text
mod
kmem -i
```

`mod` shows the modules that were present in the crashed kernel. The text
`(not loaded) [CONFIG_KALLSYMS]` refers to module object/debug information not
being loaded into the `crash` symbol environment. It does not mean the module
was absent from the crashed system.

`kmem -i` gives system memory context. The controlled panic should not show a
memory exhaustion story. Use the output to test a memory pressure hypothesis,
not as a reason to invent one.

## Investigation summary

The first dump should support a conclusion similar to this:

> A shell process issued a write through the syscall, VFS and procfs paths to
> `/proc/sysrq-trigger`. The SysRq dispatcher selected `sysrq_handle_crash()`,
> which entered `panic()`. Kdump was loaded, so the panic path continued through
> `__crash_kexec()` and `machine_kexec()` to the capture kernel. The other CPU
> was not involved in causing the panic.

The point is not to memorise that answer. Each statement should be traceable to
one or more pieces of evidence from the dump.

## Challenge questions

Use the evidence to answer:

- Which CPU panicked?
- Which task was executing?
- Which system call was active?
- Which kernel layers handled the request?
- Which function selected the crash operation?
- Why is `machine_kexec` above `panic` in the post-mortem backtrace?
- What was the other CPU doing?
- Does the memory summary support an out-of-memory explanation?
- Do the kernel log and the vmcore backtrace agree?

## Success criteria

Lab 05 is complete when:

- the original flattened dump and converted `vmcore` are retained
- exported crash evidence passes its checksum verification
- the debug package version exactly matches the crashed kernel package version
- the extracted `vmlinux` is unstripped and contains debug information
- `crash` opens the `vmcore` without a kernel mismatch
- the panic path can be reconstructed from `bt` and correlated with `log`
- the state of the other CPU, active task, modules and memory can be explained
