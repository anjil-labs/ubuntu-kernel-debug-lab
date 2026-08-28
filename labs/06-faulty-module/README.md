# Lab 06: Deterministic panic from a kernel module

## Goal

Move from the known Magic SysRq panic to a repeatable failure in code that we
build and load ourselves.

Keep this failure simple. The aim is to identify the responsible module from
post-mortem evidence before adding source-level module debugging in Lab 07.

## 1. Check the guest and kdump

Start with a healthy guest:

```bash
make vm-wait
make verify
```

Confirm that kdump is armed:

```bash
./scripts/guest.sh 'sudo kdump-config show | tail -n 15'
```

Look for:

```text
current state:    ready to kdump
```

Do not continue with the destructive step if kdump is not ready.

## 2. Build the module

Build `panic_lab.ko` inside the guest:

```bash
make module-build
```

Kernel modules depend on the running kernel headers and ABI. Building inside
the VM avoids accidentally compiling against the Docker or WSL host.

The current lab build can report that BTF generation was skipped because a
kernel `vmlinux` is not available inside the guest. BTF is not required for
this exercise.

## 3. Inspect the module before loading it

Open a guest shell:

```bash
make vm-shell
```

Then inspect the module:

```bash
cd ~/lab/modules/panic_lab

uname -r
file panic_lab.ko
modinfo panic_lab.ko
modinfo -F vermagic panic_lab.ko
readelf -h panic_lab.ko | grep -E 'Class:|Type:|Machine:'
nm -n panic_lab.ko | grep -E 'panic_lab|init_module|cleanup_module'
```

The useful checks are:

- `vermagic` starts with the running kernel release
- `file` reports an x86-64 relocatable ELF object with debug information
- the ELF type is `REL`
- the module contains `panic_lab_init` and the normal module init symbols

`panic_lab.ko` is relocatable at this point. An address shown by `nm` is an
offset in the module object rather than the final kernel virtual address. The
kernel assigns runtime addresses when the module is loaded.

Exit the guest shell before continuing:

```bash
exit
```

## 4. Trigger the deterministic panic

In one terminal, attach to the serial console:

```bash
make serial
```

In a second terminal, load the module:

```bash
make module-panic
```

The module calls `panic()` from its init function by design. The expected
message is:

```text
Kernel panic - not syncing: panic_lab: training panic
```

The kernel also reports taint because `panic_lab.ko` is an unsigned module
built outside the Ubuntu kernel tree. `O` identifies an out-of-tree module and
`E` identifies an unsigned module. Those taints are expected in this lab.

The SSH connection can disappear as soon as the panic occurs. Follow the
serial console through the panic, capture kernel and recovery boot.

## 5. Recover and collect the dump

After the normal kernel returns:

```bash
make vm-wait
make verify
make collect CRASH_LAB=lab06
```

Lab 06 collections are stored under:

```text
artifacts/lab06/<collection-timestamp>/
```

Find the newest collection and verify it:

```bash
latest=$(find artifacts/lab06 \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    | sort \
    | tail -n 1)

printf 'Lab 06 collection [%s]\n' "$latest"

file "$latest"/dump.*
file "$latest"/vmcore

(
    cd "$latest"
    sha256sum -c checksums.sha256
)
```

The original `dump.*` should remain a flattened kdump. `vmcore` should be the
analysis-ready kdump produced by `makedumpfile -R`.

## 6. Preserve the exact module binary

Do not rebuild the module before copying it out of the recovered guest. Keep
the exact `.ko` that caused this incident with the crash evidence:

```bash
./scripts/compose.sh exec -T lab-controller \
    ./scripts/guest.sh \
    'cat ~/lab/modules/panic_lab/panic_lab.ko' \
    > "$latest/panic_lab.ko"

file "$latest/panic_lab.ko"
sha256sum "$latest/panic_lab.ko" > "$latest/panic_lab.ko.sha256"
sha256sum -c "$latest/panic_lab.ko.sha256"
```

The saved module becomes the incident binary used in Lab 07. Do not replace it
with a later rebuild even when the source appears unchanged.

## 7. Identify the responsible module

Start with the captured kernel log:

```bash
grep -B5 -A35 -E 'panic_lab|Kernel panic' "$latest"/dmesg.*
```

The useful path is:

```text
insmod
  -> finit_module()
  -> kernel module loader
  -> module init
  -> panic_lab
  -> panic()
```

Now open the Lab 06 vmcore with the matching kernel `vmlinux` obtained in
Lab 05:

```bash
./scripts/compose.sh exec lab-controller bash
```

Inside the controller, find the newest Lab 06 collection again because shell
variables from WSL are not carried into the container shell:

```bash
collection=$(find /workspace/artifacts/lab06 \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    | sort \
    | tail -n 1)

vmlinux=/workspace/artifacts/lab05/symbols/6.8.0-124.124/vmlinux-6.8.0-124-generic
vmcore="$collection/vmcore"

crash "$vmlinux" "$vmcore"
```

At the `crash>` prompt:

```text
bt
mod | grep panic_lab
```

The evidence should agree on three points:

- the panic message names `panic_lab`
- the backtrace contains a frame belonging to `[panic_lab]`
- the module list contains `panic_lab`

`mod` can show `(not loaded) [CONFIG_KALLSYMS]`. That means the separate module
object has not been loaded into the `crash` symbol environment. It does not
mean `panic_lab` was absent from the crashed kernel.

Do not load `panic_lab.ko` into `crash` yet. Resolving the runtime module frame
to the exact function and source line is the subject of Lab 07.

## Important reasoning rule

The training module calls `panic()` by design, so the cause is known in this
exercise. In a real incident, a module appearing in a backtrace is evidence to
investigate rather than proof that the module caused the failure.

## Success criteria

You can demonstrate that:

- the module was built for the running guest kernel
- loading the module caused the expected deterministic panic
- kdump recovered the VM and produced a valid Lab 06 vmcore
- the exact `panic_lab.ko` used for the incident was preserved
- the panic message, backtrace and module list identify `panic_lab`
- source-level module symbol resolution has been left for Lab 07
