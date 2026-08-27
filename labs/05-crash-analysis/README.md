# Lab 05: Crash analysis with `crash`

## Goal

Use the crash dump as a snapshot of kernel state and answer engineering questions from evidence.

## Planned workflow

1. locate the generated `vmcore`/kdump output
2. obtain matching debug symbols for the exact kernel build
3. launch the `crash` utility with the matching `vmlinux` and dump
4. inspect the crashing task, log buffer, tasks, memory and modules
5. correlate the failing instruction with source/symbol information

## Core commands to learn

```text
bt
bt -a
log
ps
kmem -i
vm <pid>
mod
irq
```

## Challenge questions

Do not treat the command as the answer. Use command output to determine:

- what panicked
- where execution stopped
- what task was active
- which modules were loaded
- what happened immediately before the panic
- what evidence supports or contradicts your suspected root cause

> Next step: add exact matching Ubuntu debug symbols. Keep this step visible instead of hiding it behind automation.
