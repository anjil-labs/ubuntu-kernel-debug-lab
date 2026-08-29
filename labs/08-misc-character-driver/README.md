# Lab 08: Misc character driver

Lab 08 moves from a module whose only purpose is to panic the guest to a small
driver that exposes a real user space interface.

The first part covers device registration, `open()` and `release()`. Read and
write support comes next. Keeping the first step small makes the path through
the kernel easier to see.

## Goal

Build a small misc character driver that exposes `/dev/kernel_lab` and trace a
normal user space open and close operation through the VFS to the driver
callbacks.

The main concepts are:

- character devices
- device nodes under `/dev`
- major and minor device numbers
- `struct file_operations`
- function pointers
- `misc_register()` and `misc_deregister()`
- driver `open()` and `release()` callbacks
- module registration and cleanup

No crash is triggered in this part of the lab.

## Kernel module and kernel driver

A kernel module and a kernel driver describe different aspects of kernel code.

A **kernel module** is code that can be loaded into and removed from a running
kernel. The `.ko` file is the loadable object. `insmod` loads it and `rmmod`
removes it.

A **kernel driver** describes the job performed by kernel code. A driver
provides an interface to a hardware device or a device-like kernel facility.

Lab 06 used `panic_lab.ko` as a kernel module. It loaded code into the kernel
and triggered a controlled panic. It did not register a device.

Lab 08 uses `kernel_lab.ko` as both a kernel module and a driver:

```text
kernel_lab.ko
    |
    +-- loadable kernel module
    |
    +-- misc character driver
            |
            +-- /dev/kernel_lab
```

The module lifecycle and driver lifecycle meet during module initialisation and
cleanup:

```text
insmod kernel_lab.ko
        |
        v
kernel_lab_init()
        |
        v
misc_register()
        |
        v
/dev/kernel_lab available

rmmod kernel_lab
        |
        v
kernel_lab_exit()
        |
        v
misc_deregister()
        |
        v
/dev/kernel_lab removed
```

A **character driver** provides byte oriented operations such as open, read,
write and close through the kernel's file interface.

A **misc device** is a convenient way to register a simple character device.
The misc subsystem handles some of the device registration work, including
minor number allocation when `MISC_DYNAMIC_MINOR` is used.

Two structures connect these pieces:

```text
struct miscdevice
    |
    +-- describes the misc device
    +-- supplies its name and minor number
    +-- points to the file operations

struct file_operations
    |
    +-- maps file operations to driver callbacks
```

In this first version, the operations table contains only `open` and
`release`:

```c
static const struct file_operations kernel_lab_fops = {
    .owner = THIS_MODULE,
    .open = kernel_lab_open,
    .release = kernel_lab_release,
};
```

The same `kernel_lab.ko` file therefore demonstrates two concepts:

```text
module = how the code enters and leaves the kernel
driver = what the loaded code does
```

Not every kernel module is a device driver. A device driver can also be built
directly into the kernel rather than supplied as a loadable module.

## 1. Read the driver before building it

Open:

```text
modules/kernel_lab/kernel_lab.c
```

There are three pieces to identify before running anything.

### The callback functions

```c
static int kernel_lab_open(struct inode *inode, struct file *file)
static int kernel_lab_release(struct inode *inode, struct file *file)
```

These are ordinary C functions with signatures expected by the VFS.

The `inode` represents the filesystem object for the device node. The `file`
represents this particular open file instance.

The driver does not call either function directly.

### The function pointer table

```c
static const struct file_operations kernel_lab_fops = {
    .owner = THIS_MODULE,
    .open = kernel_lab_open,
    .release = kernel_lab_release,
};
```

`struct file_operations` is an interface between the VFS and a character
driver. Its members are function pointers.

The relationship in this first version is:

```text
user space open()
       |
       v
Linux system call and VFS
       |
       v
file_operations.open
       |
       v
kernel_lab_open()
```

Closing the file follows the corresponding release path.

`.owner = THIS_MODULE` associates the operations with the module that
implements them. This helps the kernel manage the module while its operations
may still be in use.

### The misc device

```c
static struct miscdevice kernel_lab_device = {
    .minor = MISC_DYNAMIC_MINOR,
    .name = "kernel_lab",
    .fops = &kernel_lab_fops,
};
```

A misc device is a convenient character device registration mechanism for
small drivers that do not need to manage a character device major
number.

`MISC_DYNAMIC_MINOR` selects dynamic allocation of a free minor number.

The name `kernel_lab` becomes the device name and normally results in:

```text
/dev/kernel_lab
```

The connection is:

```text
kernel_lab_device
      |
      +--> name = kernel_lab
      |
      +--> fops
             |
             +--> open
             |
             +--> release
```

## 2. Build the driver

Start the VM if it is not already running:

```bash
make vm-start
make vm-wait
```

Build the module from the controller:

```bash
./scripts/compose.sh exec -T lab-controller \
    ./scripts/build-kernel-lab-module.sh
```

The build occurs inside the guest so it uses the headers for the exact running
kernel.

The `modinfo` output should include:

```text
name
license
description
vermagic
```

`vermagic` is worth checking because the module will be loaded into the running
kernel.

## 3. Load the driver

```bash
./scripts/compose.sh exec -T lab-controller \
    ./scripts/load-kernel-lab-module.sh
```

This should return normally. Unlike `panic_lab.ko`, this module is not intended
to crash the guest.

Open a guest shell:

```bash
make vm-shell
```

## 4. Prove the module is loaded

Inside the guest:

```bash
lsmod | grep '^kernel_lab'
```

Then inspect sysfs:

```bash
ls -ld /sys/module/kernel_lab
```

These are two different views of the same loaded kernel module.

Inspect the kernel log:

```bash
sudo dmesg | tail -n 20
```

The registration message from `kernel_lab_init()` should appear in the log.

## 5. Find the device

Check the node:

```bash
ls -l /dev/kernel_lab
```

A character device starts with `c` in the first column. For example:

```text
crw------- 1 root root 10, 122 ... /dev/kernel_lab
^
character device
```

The example minor number is not fixed. The misc subsystem allocates
the minor number at registration time.

Inspect `/proc/misc`:

```bash
grep kernel_lab /proc/misc
```

Compare its minor number with the one shown by:

```bash
ls -l /dev/kernel_lab
```

Misc devices share the misc character device major number. The dynamically
allocated minor distinguishes this device from the other misc devices.

`stat` can show the device numbers directly:

```bash
stat -c 'type=[%F] major=[%t] minor=[%T]' /dev/kernel_lab
```

The `%t` and `%T` values are printed in hexadecimal.

## 6. Open and close the device

Before doing this, keep a second terminal on the serial console or plan to
inspect `dmesg` afterwards.

Open a file descriptor without reading or writing:

```bash
sudo sh -c '
exec 3<>/dev/kernel_lab
echo "file descriptor [3] is open"
exec 3>&-
echo "file descriptor [3] is closed"
'
```

Then:

```bash
sudo dmesg | tail -n 20
```

The kernel log should contain:

```text
[Info] Device [/dev/kernel_lab] opened
[Info] Device [/dev/kernel_lab] released
```

The shell performed a normal file open. The VFS followed the device's
`file_operations` table to reach the driver callback.

The path is approximately:

```text
shell
  |
  | openat()
  v
system call entry
  |
  v
VFS
  |
  v
misc device file operations
  |
  v
kernel_lab_fops.open
  |
  v
kernel_lab_open()
```

When the final reference to the open file is closed, the VFS reaches:

```text
kernel_lab_fops.release
  |
  v
kernel_lab_release()
```

## 7. Trace the user space system call

The driver log proves that the callback ran. Observe the user space side.

If `strace` is available in the guest:

```bash
sudo strace -e trace=openat,close sh -c '
exec 3<>/dev/kernel_lab
exec 3>&-
'
```

Look for the successful `openat()` of `/dev/kernel_lab` and the corresponding
`close()`.

This gives two views of the same event:

```text
user space                        kernel

openat("/dev/kernel_lab", ...) -> VFS -> kernel_lab_open()

close(fd)                     -> VFS -> kernel_lab_release()
```

This shows the boundary between a user space system call and a kernel driver
callback.

## 8. What happens when the device is read?

The read callback remains absent in phase 1.

Before running the read test, consider what should happen when this version of the driver is asked
to perform an operation that is not present in `kernel_lab_fops`.

Then try:

```bash
sudo head -c 1 /dev/kernel_lab
echo "rc=[$?]"
```

Record the result.

Registering a character device does not automatically give it useful read or
write behaviour. The driver supplies the
operations it supports through `struct file_operations`.

The next phase adds those callbacks and compares the behaviour.

## 9. Unload the driver

Exit the guest shell and run:

```bash
./scripts/compose.sh exec -T lab-controller \
    ./scripts/unload-kernel-lab-module.sh
```

Return to the guest and check:

```bash
lsmod | grep '^kernel_lab' || echo 'module [kernel_lab] is not loaded'
test ! -e /dev/kernel_lab && echo 'device node [/dev/kernel_lab] is gone'
```

Then inspect the kernel log:

```bash
sudo dmesg | tail -n 20
```

`kernel_lab_exit()` calls `misc_deregister()`. Once the device is deregistered,
new opens through `/dev/kernel_lab` are no longer possible.

## 10. Trace registration back to the source

Find these relationships in the source rather than memorising them:

```text
module_init(kernel_lab_init)
        |
        v
kernel_lab_init()
        |
        v
misc_register(&kernel_lab_device)
        |
        v
kernel_lab_device.fops
        |
        v
kernel_lab_fops
        |
        +--> kernel_lab_open()
        |
        +--> kernel_lab_release()
```

Then reverse the lifecycle:

```text
rmmod
  |
  v
module_exit(kernel_lab_exit)
  |
  v
kernel_lab_exit()
  |
  v
misc_deregister(&kernel_lab_device)
```

## Challenge questions

1. Why is `/dev/kernel_lab` not an ordinary disk file?
2. What is the difference between a module and a device driver?
3. What device number management does `MISC_DYNAMIC_MINOR` avoid?
4. Why is `kernel_lab_fops` a table of function pointers?
5. Who calls `kernel_lab_open()`?
6. Why does opening the device from a shell eventually execute C code in the
   module?
7. What are the roles of `struct inode` and `struct file` in the open callback?
8. What does `.owner = THIS_MODULE` associate with the file operations?
9. Why must the device be deregistered on module unload?
10. Why are read and write left out of this first version?

## Completion criteria

This part is complete when the following have been demonstrated:

- built and loaded `kernel_lab.ko`
- found the module in `lsmod` and `/sys/module`
- found `/dev/kernel_lab`
- matched its minor number with `/proc/misc`
- triggered and observed `kernel_lab_open()`
- triggered and observed `kernel_lab_release()`
- observed what happens when the driver has no read callback
- unloaded the module and confirmed the device node disappeared
- explained how the VFS reached the two driver callbacks

Read and write support is deferred to the next phase. The next part extends this exact module so the
change in behaviour is visible.
