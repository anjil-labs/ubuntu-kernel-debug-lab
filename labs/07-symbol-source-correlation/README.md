# Lab 07: Module symbols and source correlation

## Goal

Take the deterministic `panic_lab` failure from Lab 06 and trace one runtime
stack address back through the exact module object to the source statement that
called `panic()`.

Lab 06 answered which component caused the failure. This lab answers which
function and source location caused it.

## 1. Use the exact Lab 06 evidence

Start the controller shell:

```bash
./scripts/compose.sh exec lab-controller bash
```

Inside the controller, find the newest Lab 06 collection:

```bash
collection=$(find /workspace/artifacts/lab06 \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    | sort \
    | tail -n 1)

module="$collection/panic_lab.ko"
vmcore="$collection/vmcore"
vmlinux=/workspace/artifacts/lab05/symbols/6.8.0-124.124/vmlinux-6.8.0-124-generic

printf 'Collection [%s]\n' "$collection"
file "$module" "$vmcore" "$vmlinux"
```

Use the `panic_lab.ko` saved with the crash evidence. Do not rebuild the module
for this analysis. A later build can have different code layout even when the
source looks unchanged.

## 2. Establish the baseline in `crash`

Open the dump:

```bash
crash "$vmlinux" "$vmcore"
```

At the `crash>` prompt:

```text
bt
mod | grep panic_lab
```

Before the separate module object is loaded, the validated run showed a frame
similar to:

```text
_MODULE_INIT_TEXT_START_panic_lab at ffffffffc0b33033 [panic_lab]
```

The exact runtime address changes between module loads. The useful facts are:

- the frame belongs to `panic_lab`
- the frame is inside the module init text
- `mod` reports the module as present in the crashed kernel
- `(not loaded) [CONFIG_KALLSYMS]` means the separate module object is not
  loaded into the `crash` symbol environment

The panic log from Lab 06 provides another useful view:

```bash
shell /bin/grep -E 'panic_lab_init|Kernel panic' "$collection"/dmesg.*
```

The validated run reported `panic_lab_init+0x23` before entering `panic()`.

## 3. Load the exact module object

Still inside `crash`:

```text
mod -s panic_lab <collection-path>/panic_lab.ko
mod | grep panic_lab
bt
```

Replace `<collection-path>` with the path printed at the start of the lab.

On the validated Ubuntu 24.04 controller using `crash 8.0.4`, `mod -s` loaded the
object file successfully and the module init frame then disappeared from the
formatted `bt` output. Repeating the exercise with a fresh module build, fresh
panic, fresh vmcore and fresh `crash` process produced the same result.

Do not interpret that presentation change as evidence that the frame vanished
from the dump. Remove the separately loaded module object to return to the
baseline view:

```text
mod -d panic_lab
bt
```

The rest of this lab resolves the address from the exact ELF object and its
DWARF information instead of depending on `mod -s` to format the init frame.

## 4. Inspect the module ELF sections

Open another controller shell if the `crash` session is still running. Set the
same module path:

```bash
collection=$(find /workspace/artifacts/lab06 \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name '20??????T??????Z' \
    | sort \
    | tail -n 1)

module="$collection/panic_lab.ko"
```

Inspect the executable sections:

```bash
readelf -WS "$module" | grep -E '\.text|\.init\.text|\.exit\.text'
```

`panic_lab_init()` is stored in `.init.text`. The normal `.text`, `.init.text`
and `.exit.text` sections are separate parts of the relocatable module. They do
not have to receive one contiguous set of runtime addresses.

This is why adding an `nm` offset directly to the `TEXT_BASE` shown by `crash
mod` is not a reliable way to locate an init function.

## 5. Inspect the module symbols

```bash
nm -n "$module" | grep -E 'panic_lab_init|init_module'
```

The current module reports:

```text
0000000000000010 T init_module
0000000000000010 t panic_lab_init
```

These are section relative values in an `ET_REL` object. They are not final
kernel virtual addresses.

`module_init(panic_lab_init)` exposes the same module entry point through the
conventional `init_module` symbol, so both names refer to the same location in
`.init.text`.

## 6. Inspect the generated code and relocations

```bash
objdump -drS --section=.init.text "$module"
```

The validated module contained this important sequence:

```text
0000000000000010 <init_module>:
...
2e: e8 00 00 00 00    call ...
    R_X86_64_PLT32     panic-0x4
33: ...                next instruction
```

The `.ko` is relocatable, so the final address of the running kernel's
`panic()` function is not known when the module file is built. The relocation
record tells the kernel module loader to resolve `panic` and fix the call when
the module is inserted.

The five byte x86-64 `call` begins at `.init.text+0x2e`. A call saves the
address of the next instruction as its return address, so the caller's saved
return address is `.init.text+0x33`.

That explains the Lab 06 stack offset:

```text
panic_lab_init starts       .init.text+0x10
saved return address        .init.text+0x33
function relative offset                0x23
```

The kernel log therefore reports `panic_lab_init+0x23` even though the actual
`call panic` instruction begins five bytes earlier at `.init.text+0x2e`.

## 7. Map the machine instruction to source

Ask DWARF about the call instruction, its final byte and the saved return
address:

```bash
addr2line \
    -e "$module" \
    -j .init.text \
    -f \
    -C \
    0x2e 0x32 0x33
```

The validated result was:

```text
panic_lab_init
/home/lab/lab/modules/panic_lab/panic_lab.c:30
panic_lab_init
/home/lab/lab/modules/panic_lab/panic_lab.c:30
panic_lab_init
/home/lab/lab/modules/panic_lab/panic_lab.c:26
```

The first two addresses belong to the `call panic` instruction and map to line
30. Address `0x33` is the saved return address after the call, so it maps to the
following compiler line table state instead of the call site.

Inspect the current source with line numbers:

```bash
nl -ba /workspace/modules/panic_lab/panic_lab.c
```

Line 30 in the validated module is:

```c
panic("panic_lab: training panic");
```

This closes the source correlation chain without treating a saved return
address as the exact calling instruction.

## 8. Optional: inspect the DWARF line table

```bash
readelf --debug-dump=decodedline "$module" \
    | grep -A30 -B5 'panic_lab.c'
```

The module was compiled inside the guest, so DWARF records the build path:

```text
/home/lab/lab/modules/panic_lab/panic_lab.c
```

The controller sees the repository at:

```text
/workspace/modules/panic_lab/panic_lab.c
```

That path difference can prevent `objdump -S` from interleaving source text
even when the module contains valid line information. `addr2line` still
provides the recorded file and line, and the source can be inspected from the
repository path separately.

The validated `readelf` run also printed `Warning: Corrupt file name list`
while continuing to decode useful line entries. Record the warning if it
appears. Do not treat the warning alone as proof that all DWARF information is
unusable.

## 9. Reconstruct the evidence chain

For the validated run, the evidence connected like this:

```text
vmcore backtrace
ffffffffc0b33033
        |
        v
panic_lab init text
.init.text+0x33
        |
        v
saved return address
panic_lab_init+0x23
        |
        v
preceding call instruction
.init.text+0x2e
        |
        v
ELF relocation
R_X86_64_PLT32 panic
        |
        v
DWARF line information
panic_lab.c:30
        |
        v
source
panic("panic_lab: training panic")
```

The runtime address can change on another load. The section offsets and source
relationship stay tied to the exact module binary used for that incident.

## Challenge questions

Use the evidence rather than the expected answer:

- Why is `panic_lab.ko` an `ET_REL` object rather than a normal executable?
- Why can `.text` and `.init.text` have different runtime bases?
- Why do `init_module` and `panic_lab_init` have the same object file address?
- What does the relocation against `panic` tell the module loader to do?
- Why does the backtrace preserve `.init.text+0x33` instead of the call instruction at `+0x2e`?
- Why would running `addr2line` only on `0x33` give a misleading source line for the call site?
- Which evidence proves that line 30 is the source statement that invoked `panic()`?

## Completion criteria

Lab 07 is complete when you can explain the full path from a runtime stack
address to the exact module section, function, instruction, relocation and
source line without relying on one tool to provide the whole answer.

The next lab introduces a miscellaneous character driver and moves from
postmortem analysis into the Linux driver interface.
