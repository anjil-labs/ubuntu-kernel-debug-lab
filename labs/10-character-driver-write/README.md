# Lab 10: Character driver write path

Lab 10 extends the Lab 09 misc character driver with the opposite user/kernel
data direction. User space writes data to `/dev/kernel_lab`, the VFS dispatches
the operation through `struct file_operations`, and the driver copies the data
into a bounded kernel buffer.

The source snapshot for this exercise is kept under `modules/kernel_lab10`.
Earlier module versions remain unchanged so the behaviour from Labs 08 and 09
can still be reproduced.

## Goal

Add a `.write` callback to `/dev/kernel_lab`, store user supplied data in a
bounded kernel buffer and read the stored contents back through the Lab 09 read
path.

The main concepts are:

- `file_operations.write`
- `const char __user *`
- `copy_from_user()`
- fixed-size kernel storage
- mutable driver state
- file offsets on the write path
- short writes
- partial-write retries
- `ENOSPC`
- replacement and continuation semantics
- concurrency as a known design boundary

No crash is triggered in this lab.

## Source version

The three misc-driver labs build the same logical kernel module:

```text
modules/kernel_lab08/
    |
    +-- registration, open and release

modules/kernel_lab09/
    |
    +-- registration, open, read and release

modules/kernel_lab10/
    |
    +-- registration, open, read, write and release
```

Each source snapshot still builds `kernel_lab.ko` and registers
`/dev/kernel_lab`.

Build the Lab 10 source version with:

```bash
make driver-build MODULE=kernel_lab10
```

`MODULE_DESCRIPTION` and the registration log identify the running source
version.

## 1. Build and identify Lab 10

Start the VM if required:

```bash
make vm-start
make vm-wait
```

Build and load:

```bash
make driver-build MODULE=kernel_lab10
make driver-load MODULE=kernel_lab10
```

Open a guest shell:

```bash
make vm-shell
```

Inspect:

```bash
lsmod | grep '^kernel_lab'
sudo dmesg | tail -n 20
```

The registration log should identify:

```text
[module=kernel_lab10]
```

## 2. Mutable driver state

Lab 09 returned a fixed message. Lab 10 changes that data into a bounded
mutable buffer:

```c
#define KERNEL_LAB_BUFFER_SIZE 128

static char kernel_lab_buffer[KERNEL_LAB_BUFFER_SIZE] =
    "kernel_lab: hello from kernel space\n";

static size_t kernel_lab_buffer_length =
    sizeof("kernel_lab: hello from kernel space\n") - 1;
```

The buffer stores the bytes. `kernel_lab_buffer_length` records how many bytes
belong to the current logical contents of the device.

The fixed size keeps memory ownership simple and makes the storage boundary
explicit.

## 3. Write callback

The callback has the standard character-driver form:

```c
static ssize_t kernel_lab_write(
    struct file *file,
    const char __user *buffer,
    size_t count,
    loff_t *offset)
```

The arguments are:

```text
file
    open file instance

buffer
    source data in user space

count
    number of bytes supplied by the caller

offset
    current position for this open file
```

`buffer` is marked `__user` because it points into the calling process's
address space. The `const` qualifier means the driver reads from that memory.

## 4. Copy data from user space

The transfer uses:

```c
copy_from_user(destination, buffer, bytes_to_copy)
```

The direction is:

```text
user process memory
        |
        | copy_from_user()
        v
kernel_lab_buffer
        |
        v
driver state
```

A non-zero `copy_from_user()` result means some requested bytes could not be
copied. The callback converts that failure into `-EFAULT`.

## 5. Bound the write

The caller controls `count`. The driver must not copy beyond its fixed storage.

The available space is derived from the current file offset:

```text
buffer size
    128
     |
     | minus current offset
     v
space remaining
     |
     +----+
          |
count ----+--> minimum --> bytes copied
```

This prevents user-controlled input from writing beyond the kernel buffer.

## 6. Replacement and continuation semantics

A write through a fresh open starts at offset zero and replaces the previous
logical contents.

Additional writes through the same open file continue from the current offset:

```text
open
 |
 +-- write "abc"    offset 0 -> 3
 |
 +-- write "def"    offset 3 -> 6

logical contents
    abcdef
```

The kernel buffer is shared driver state. The file offset belongs to the open
file instance.

## 7. Test a normal write and read

Inside the guest:

```bash
echo -n 'hello from user space' |
sudo tee /dev/kernel_lab >/dev/null

sudo cat /dev/kernel_lab
echo
```

Expected:

```text
hello from user space
```

The complete path is:

```text
user process
    |
    | write()
    v
VFS
    |
    v
kernel_lab_write()
    |
    | copy_from_user()
    v
kernel_lab_buffer
    |
    | copy_to_user()
    v
kernel_lab_read()
    |
    v
user process
```

## 8. Continue writes through one file descriptor

```bash
sudo sh -c '
exec 3>/dev/kernel_lab
printf "abc" >&3
printf "def" >&3
exec 3>&-
'

sudo cat /dev/kernel_lab
echo
```

Expected:

```text
abcdef
```

The second write continues at the offset left by the first.

## 9. Replace the contents through a new open

```bash
printf 'XY' | sudo tee /dev/kernel_lab >/dev/null

sudo cat /dev/kernel_lab
echo
```

Expected:

```text
XY
```

The shorter replacement must not expose bytes left from the previous contents.

## 10. Observe an oversized write

Send 200 bytes to the 128-byte buffer:

```bash
python3 - <<'PY' | sudo strace -e trace=openat,write,close -s 256 \
    tee /dev/kernel_lab >/dev/null
print("X" * 200, end="")
PY

echo "rc=[$?]"
```

The important part of the trace is:

```text
write(..., ..., 200) = 128
write(..., ..., 72)  = -1 ENOSPC (No space left on device)
```

The first call is a short write. Userspace retries the remaining bytes. The
file offset is already at the end of the driver buffer, so the continuation
fails with `ENOSPC`.

Read back the accepted data:

```bash
sudo cat /dev/kernel_lab | wc -c
```

Expected:

```text
128
```

Inspect the kernel side:

```bash
sudo dmesg | tail -n 30
```

The relevant messages include the successful 128-byte write followed by the
buffer-full warning.

## 11. Why the write offset matters

An earlier implementation bounded each individual `write()` call to 128 bytes
but always copied into the start of the kernel buffer.

For a 200-byte input, `tee` observed:

```text
write(..., 200) = 128
write(..., 72)  = 72
```

The retry was valid userspace behaviour. The driver incorrectly treated it as
a new replacement write, so the second call overwrote the first 128 bytes and
changed the logical length to 72.

The corrected path is offset aware:

```text
first write
    stores 128 bytes
    advances offset to 128

userspace retry
    sees no remaining capacity
    returns -ENOSPC

stored contents
    remain 128 bytes
```

A driver that returns a short write must account for a caller continuing the
operation.

## 12. Known concurrency limitation

Lab 10 introduces shared mutable state:

```c
static char kernel_lab_buffer[KERNEL_LAB_BUFFER_SIZE];
static size_t kernel_lab_buffer_length;
```

No lock protects that state in this version.

Concurrent readers and writers could observe the buffer while another
operation is changing it. The lab keeps this limitation visible rather than
mixing mutex handling into the same exercise as `copy_from_user()` and
write-offset semantics.

Production code with equivalent shared state would need an explicit
synchronisation design.

## 13. Unload the driver

Exit the guest and run:

```bash
make driver-unload MODULE=kernel_lab10
```

The deregistration log should identify:

```text
[module=kernel_lab10]
```

## 14. Trace the implementation back to the source

```text
write(fd, user_buffer, count)
        |
        v
VFS
        |
        v
kernel_lab_fops.write
        |
        v
kernel_lab_write()
        |
        +--> validate offset
        |
        +--> calculate remaining capacity
        |
        +--> bound the transfer
        |
        +--> copy_from_user()
        |
        +--> advance file offset
        |
        +--> update logical buffer length
        |
        +--> return byte count or error
```

The read path then exposes the current buffer contents using the mechanism from
Lab 09.

## Challenge questions

1. Why is the write buffer declared as `const char __user *`?
2. Why is `copy_from_user()` required instead of treating the user pointer as a
   normal kernel pointer?
3. Why must the driver bound `count` before copying data?
4. What is the difference between the shared driver buffer and the per-open
   file offset?
5. Why do two writes through the same file descriptor produce `abcdef`?
6. Why does a new open followed by `XY` replace the previous logical contents?
7. What does a short write tell userspace?
8. Why did `tee` retry the remaining 72 bytes after a 128-byte short write?
9. Why does the corrected retry return `ENOSPC`?
10. What would be wrong with returning 200 after storing only 128 bytes?
11. Why is the lack of locking a correctness limitation for concurrent access?
12. What additional design questions would need answering before adding
    synchronisation?

## Completion criteria

Lab 10 is complete when the following have been demonstrated:

- built `kernel_lab.ko` from `modules/kernel_lab10`
- confirmed the Lab 10 `MODULE_DESCRIPTION`
- loaded the module and confirmed the registration log identifies
  `kernel_lab10`
- written user data into `/dev/kernel_lab` and read it back
- demonstrated continuation through two writes on the same open file
- demonstrated replacement through a fresh open
- observed a 128-byte short write for a 200-byte request
- observed userspace retrying the remaining 72 bytes
- observed the retry fail with `ENOSPC`
- confirmed the stored data remains 128 bytes after the oversized attempt
- correlated `strace` output with the driver write path and kernel log
- explained the roles of `count`, `offset`, `__user` and `copy_from_user()`
- identified unsynchronised shared state as a known concurrency limitation

Lab 11 moves from the misc character-driver interface to a minimal synthetic
platform driver and introduces device/driver matching, `probe()` and
`remove()`.

## References

The Lab 10 write-path, short-write and user-memory explanations are checked
against the Linux 6.8 VFS and kernel user-access documentation. The `write(2)`
manual is used for the user-space write contract and partial-write behaviour.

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
- Linux man-pages, `write(2)`:
  https://man7.org/linux/man-pages/man2/write.2.html
