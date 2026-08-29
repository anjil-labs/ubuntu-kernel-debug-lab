# Lab 09: Character driver read path

Lab 09 extends the misc character driver from Lab 08 with a read path. The
module remains `kernel_lab.ko`, while the source snapshot for this exercise is
kept separately under `modules/kernel_lab09`.

The lab focuses on one direction across the user/kernel boundary. User space
requests data with `read()`, the VFS dispatches the operation through
`struct file_operations`, and the driver copies data from kernel memory into
the caller's buffer.

Write support is deferred to Lab 10 so the read path can be inspected without
introducing mutable driver state at the same time.

## Goal

Add a `.read` callback to `/dev/kernel_lab` and trace data from the driver into
user space.

The main concepts are:

- versioned module source snapshots
- `file_operations.read`
- `char __user *`
- `copy_to_user()`
- requested byte counts
- file offsets
- partial reads
- end of file

No crash is triggered in this lab.

## Source version

Lab 08 and Lab 09 build the same logical kernel module:

```text
kernel_lab.ko
```

The source is kept separately so each lab remains reproducible:

```text
modules/kernel_lab08/
    |
    +-- registration, open and release

modules/kernel_lab09/
    |
    +-- registration, open, read and release
```

Both versions register:

```text
/dev/kernel_lab
```

The source folder selects the version to build:

```bash
make driver-build MODULE=kernel_lab09
```

`MODULE_DESCRIPTION` and the registration log identify the selected version at
runtime.

## 1. Compare Lab 08 and Lab 09

Inspect:

```text
modules/kernel_lab08/kernel_lab.c
modules/kernel_lab09/kernel_lab.c
```

Lab 08 intentionally has no `.read` callback. A read request therefore provides
the baseline behaviour for an unsupported operation.

Lab 09 adds:

```c
.read = kernel_lab_read,
```

to `kernel_lab_fops`.

The path becomes:

```text
user space read()
       |
       v
Linux system call and VFS
       |
       v
file_operations.read
       |
       v
kernel_lab_read()
       |
       v
copy_to_user()
       |
       v
user space buffer
```

## 2. Build the Lab 09 module

Start the VM if required:

```bash
make vm-start
make vm-wait
```

Build the Lab 09 source snapshot:

```bash
make driver-build MODULE=kernel_lab09
```

Check the `modinfo` output. The description should identify Lab 09.

The build still produces:

```text
kernel_lab.ko
```

The stable module name represents the same driver evolving across the labs.
The source folder and module metadata provide version provenance.

## 3. Load the Lab 09 module

```bash
make driver-load MODULE=kernel_lab09
```

Open a guest shell:

```bash
make vm-shell
```

Check the loaded module:

```bash
lsmod | grep '^kernel_lab'
```

Then inspect the kernel log:

```bash
sudo dmesg | tail -n 20
```

The registration message should identify:

```text
[module=kernel_lab09]
```

This confirms that the Lab 09 source version is running.

## 4. Read the callback

The read callback has the standard character-driver form:

```c
static ssize_t kernel_lab_read(
    struct file *file,
    char __user *buffer,
    size_t count,
    loff_t *offset)
```

The parameters have different roles:

```text
file
    open file instance

buffer
    destination in user space

count
    maximum number of bytes requested by the caller

offset
    current position for this open file
```

`buffer` is marked `__user` because it points into the address space of the
calling process rather than normal kernel memory.

Kernel code should not treat that pointer as an ordinary kernel pointer.

## 5. Copy data to user space

The driver contains a fixed message in kernel memory.

The transfer is performed with:

```c
copy_to_user(buffer, source, bytes_to_copy)
```

The direction is:

```text
kernel memory
     |
     | copy_to_user()
     v
user process memory
```

`copy_to_user()` returns zero when all requested bytes were copied. A non-zero
return means some bytes could not be copied.

The driver converts a failed transfer into:

```c
-EFAULT
```

for the file operation.

## 6. Bound each read

The caller controls `count`, so a read request may be smaller or larger than
the remaining driver data.

The callback calculates:

```text
bytes remaining in the message
            |
            +----+
                 |
requested count  |
        |        |
        +--- min()
             |
             v
      bytes copied
```

This prevents the callback from returning more data than either the caller
requested or the driver has available.

## 7. File offsets and EOF

The file offset records how much data has already been returned through this
open file.

For example:

```text
read 4 bytes    offset 0  -> 4
read 4 bytes    offset 4  -> 8
read remainder  offset 8  -> end
read again                  -> 0
```

Returning zero from a read callback represents end of file.

Without offset handling, a program such as:

```bash
sudo cat /dev/kernel_lab
```

could receive the same message repeatedly instead of reaching EOF.

A new open starts with a new file position, so another `cat` can read the
message again.

## 8. Read the device

Inside the guest:

```bash
sudo cat /dev/kernel_lab
```

The fixed driver message should be returned once and the command should exit at
EOF.

Try a smaller request:

```bash
sudo head -c 6 /dev/kernel_lab
echo
```

This demonstrates that the driver honours the requested byte count.

## 9. Force partial reads

Use a small block size:

```bash
sudo dd if=/dev/kernel_lab bs=4 status=none
```

The complete message is assembled from several small reads.

Conceptually:

```text
read 4
read 4
read 4
...
read remaining bytes
read 0
```

The repeated calls make the role of `count` and `offset` visible.

## 10. Trace the system calls

Trace the user space side:

```bash
sudo strace -e trace=openat,read,close     cat /dev/kernel_lab
```

The relevant sequence is approximately:

```text
openat(... "/dev/kernel_lab" ...) = fd
read(fd, ..., ...)                = positive byte count
read(fd, ..., ...)                = 0
close(fd)
```

The final `read() = 0` corresponds to EOF returned by `kernel_lab_read()`.

Inspect the kernel side:

```bash
sudo dmesg | tail -n 30
```

The open, read and release messages correlate the VFS callbacks with the user
space system calls.

## 11. Unload the driver

Exit the guest and run:

```bash
make driver-unload MODULE=kernel_lab09
```

The deregistration message should also identify:

```text
[module=kernel_lab09]
```

## 12. Trace the implementation back to the source

Follow the relationships in `modules/kernel_lab09/kernel_lab.c`:

```text
kernel_lab_device
      |
      v
kernel_lab_fops
      |
      +--> open
      |
      +--> read
      |
      +--> release
```

Then follow one read:

```text
read(fd, user_buffer, count)
        |
        v
VFS
        |
        v
kernel_lab_read()
        |
        +--> calculate bytes remaining
        |
        +--> bound transfer by count
        |
        +--> copy_to_user()
        |
        +--> advance file offset
        |
        +--> return byte count or EOF
```

## Challenge questions

1. Why is `buffer` declared as `char __user *`?
2. Why should kernel code use `copy_to_user()` rather than copying directly to
   the user pointer?
3. What does the `count` argument represent?
4. Why can a successful read return fewer bytes than the caller requested?
5. What does the file offset represent?
6. Why does the callback return zero after all data has been read?
7. What could happen if the offset were never advanced?
8. Why does a new `cat /dev/kernel_lab` read the message from the beginning?
9. Why are Lab 08 and Lab 09 kept as separate source folders even though both
   build `kernel_lab.ko`?
10. What runtime evidence distinguishes the Lab 09 module from the Lab 08
    version?

## Completion criteria

Lab 09 is complete when the following have been demonstrated:

- built `kernel_lab.ko` from `modules/kernel_lab09`
- confirmed the Lab 09 `MODULE_DESCRIPTION`
- loaded the module and confirmed the registration log identifies
  `kernel_lab09`
- read the fixed message from `/dev/kernel_lab`
- observed a bounded partial read
- observed multiple reads with a small `dd` block size
- observed EOF as a zero-length read
- correlated `strace` output with the driver's read callback
- unloaded the module and confirmed Lab 09 deregistration
- explained the roles of `count`, `offset`, `__user` and `copy_to_user()`

Lab 10 extends the same driver with the opposite data direction using a new
source snapshot. It adds `.write`, `copy_from_user()` and bounded mutable driver
state.

## References

The Lab 09 read-path and user-memory explanations are checked against the
Linux 6.8 VFS and kernel user-access documentation.

- Linux 6.8, Overview of the Linux Virtual File System:
  https://docs.kernel.org/6.8/filesystems/vfs.html
- Linux 6.8, kernel hacking guide, `copy_to_user()` and `copy_from_user()`:
  https://docs.kernel.org/6.8/kernel-hacking/hacking.html
- Linux v6.8, user-access API declarations:
  https://github.com/torvalds/linux/blob/v6.8/include/linux/uaccess.h
- Linux v6.8, `__user` address-space annotation:
  https://github.com/torvalds/linux/blob/v6.8/include/linux/compiler_types.h
- Linux v6.8, `struct file_operations` declarations:
  https://github.com/torvalds/linux/blob/v6.8/include/linux/fs.h
