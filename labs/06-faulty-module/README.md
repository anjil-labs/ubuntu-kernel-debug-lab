# Lab 06: Panic from a kernel module

## Goal

Move from a generic SysRq panic to a failure with code that you own and can correlate with module metadata and source.

## Why build inside the guest?

Kernel modules depend on the kernel headers and ABI. Compile `panic_lab.ko` **inside the VM** so it matches the running guest kernel, not the Docker host.

## Build

```bash
make module-build
```

Inspect it before loading it:

```bash
make vm-shell
cd ~/lab/modules/panic_lab
modinfo ./panic_lab.ko
file ./panic_lab.ko
```

Follow serial evidence in a second terminal:

```bash
make serial
```

Then load it:

```bash
make module-panic
```

## Investigate

After the VM returns, find evidence for:

1. the user space operation (`insmod`) that led to the module init path
2. `panic_lab_init` in the call trace
3. the module name beside the relevant frame
4. kernel taint caused by loading an module built outside the kernel tree
5. the panic string defined in `panic_lab.c`

## Important reasoning rule

The training module calls `panic()` by design. In a real incident, do **not** assume every module in a stack trace caused the failure.

## Success criteria

You can connect source → compiled module → module load → panic trace and distinguish observed evidence from a causal conclusion.
