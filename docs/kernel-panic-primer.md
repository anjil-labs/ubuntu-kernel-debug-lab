# Kernel panic primer

A kernel panic means the kernel cannot safely continue. The useful skill is not memorising panic strings. It is working from the evidence to a cause you can test.

## Initial evidence

For a panic or Oops, capture:

- failure/panic text
- kernel release/build
- CPU and current task
- taint state
- instruction pointer
- call trace
- implicated module names, if any
- messages immediately preceding the failure

## Observation is not root cause

A stack frame shows where execution passed. A module name in a call trace is a useful lead. It does not prove that the module caused the failure. Check the trace against logs, system state, source, module details, reproduction steps and a crash dump when one is available.

## Panic versus Oops

An Oops reports a serious kernel error and may allow execution to continue. A panic stops normal execution. In a test system, `kernel.panic_on_oops` can turn an Oops into a panic.
