# Lab 01: Read a kernel panic before generating one

## Goal

Learn which parts of a panic are useful instead of treating the whole console dump as one block of text.

## Evidence checklist

When reading a panic, locate:

- the panic reason/message
- CPU and PID information
- the executing task/command
- kernel version
- kernel taint state
- the instruction pointer (`RIP` on x86-64)
- the call trace
- any module names shown beside stack frames

## Exercise

Read `docs/sample-panic.txt` and answer:

1. What was the immediate panic reason?
2. Which process was active?
3. Which function directly called `panic()`?
4. What does `function+offset/size` tell you?
5. What additional evidence would you want before claiming root cause?

## Engineering habit

Separate **observation** from **conclusion**. A module appearing in a trace is evidence to investigate. By itself it is not proof that the module caused the failure.
