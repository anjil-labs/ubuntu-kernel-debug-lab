# Kernel modules explained

A loadable kernel module is object code that can be linked into the running kernel. On Linux it commonly has a `.ko` suffix.

Keep `panic_lab` simple. Its init function calls `panic()`, connecting:

- `insmod` as the user space action
- the module init path
- a module built outside the kernel tree in the taint information
- module names in a backtrace
- the failing source line

A kernel module is not synonymous with a device driver. Drivers can be built into the kernel or loadable as modules, while modules can implement functionality that is not a hardware driver.
