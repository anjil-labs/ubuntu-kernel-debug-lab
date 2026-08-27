# Coding Style Guide

This file describes the coding and documentation conventions used in this repository.

The aim is simple code that is easy to read, debug and maintain. Follow the normal style of the language or tool first. Use the rules here where the repository needs a consistent choice.

## 1. General principles

### Keep it simple

KISS is the main design rule.

Prefer code that is:

1. obvious
2. simple
3. easy to debug
4. easy to change

Do not add an abstraction until there is a real need for it.

Avoid adding classes, wrappers, helper layers or configuration systems just to make a small piece of code look more general.

### Use standard language conventions

Use normal language and platform idioms where they make the code easier to understand.

Examples:

- `set -euo pipefail` for normal Bash scripts
- Linux kernel style for kernel C
- `Verb-Noun` names for PowerShell functions
- normal Dockerfile and GitHub Actions structure

Repository style should not fight the language.

### Readability before compactness

Prefer clear control flow over dense one line code.

A longer function is acceptable when it performs one clear job and remains easy to follow. Split code when it improves testing, reuse, error handling or readability.

### Validate where failure has a real cost

Add checks around:

- destructive operations
- external input
- filesystem and network boundaries
- release or build state
- assumptions that have caused problems before

Do not add repeated checks around simple operations without a reason.

## 2. Formatting

The repository includes `.editorconfig`. Editors should use it where possible.

General rules:

- UTF-8 text files
- final newline at end of file
- LF line endings except where a platform file needs something else
- 4 spaces for Bash and PowerShell
- 2 spaces for YAML
- tabs for Linux kernel C indentation
- tabs for Makefile recipe lines

### Assignment alignment

Related assignments can be aligned in a small group where the language allows it and the result is easier to scan.

Example in C:

```c
const char   *module_name = "panic_lab";
unsigned int  timeout     = 30;
bool          enabled     = true;
```

Do not align assignments across large parts of a file. That creates formatting changes when names change.

Bash assignments must not contain spaces around `=`.

```bash
host_name="kernel-lab"
host_port=2222
timeout=30
```

## 3. File headers and licences

Keep source file headers short.

Existing source files use SPDX licence identifiers and the repository copyright header. Keep that format when adding similar files.

Bash example:

```bash
#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Start and manage the disposable QEMU VM.
```

Kernel C example:

```c
// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Panic the disposable training VM.
 */
```

Do not add large headers to small configuration files unless the format or licence needs one.

Do not change copyright or author information as part of an unrelated change.

## 4. Comments

Comments should explain things that are not obvious from the code.

Useful comments normally explain:

- why a choice was made
- a safety check
- a platform constraint
- a less obvious value
- behaviour that caused a previous problem
- something useful to remember when debugging

Good:

```bash
# Do not trust the SSH port for this. Check the guest identity before
# allowing the SysRq crash command.
if [[ "$guest_name" != "kernel-lab" ]]; then
    ...
fi
```

Good:

```bash
# First WSL run left files in artifacts/ owned by root. Matching the host
# UID/GID keeps files created through the bind mount editable.
```

Avoid comments that repeat the code.

```bash
# Check whether the image exists.
if [[ -f "$image" ]]; then
    ...
fi
```

The condition already says that.

### Conditional blocks

Add a short comment above a conditional when the reason for the branch is not obvious.

Comment the decision or constraint. Do not translate the condition into English.

### Variable values

Explain values that are not obvious from the assignment.

Document expected string values close to the variable when useful.

```bash
# Supported values: auto | kvm | tcg
accel_mode="${LAB_ACCEL:-auto}"
```

```bash
# Starting with TCG. Native Linux can switch to KVM after checking /dev/kvm.
accel_mode="tcg"
```

### TODO, NOTE and FIXME

Use these prefixes consistently:

```text
TODO   planned improvement
NOTE   useful behaviour or fact
FIXME  known problem that still needs fixing
```

Examples:

```bash
# TODO: Test KVM through Docker Desktop once the TCG path is stable.
```

```bash
# NOTE: The first kernel after a panic is the kdump capture kernel,
# not the normal recovery boot.
```

```bash
# FIXME: This records the /var/crash index but does not yet copy
# the vmcore out of the guest.
```

Keep these comments tied to real work. Do not use them as a general wish list.

## 5. Documentation style

Use clear technical English.

Prefer:

- short sentences
- direct explanations
- one idea per sentence where possible
- short lists for related items

Avoid:

- long sentences with several clauses
- walls of text
- abbreviations without introducing the full name
- introducing new concepts without explaining first

## 6. Logging

Command output uses these prefixes:

```text
[Info]
[Warning]
[Error]
[Debug]
```

Use them consistently.

Examples:

```bash
echo "[Info] Starting kernel lab VM"
echo "[Warning] /dev/kvm is unavailable. Using QEMU TCG"
echo "[Error] Base image [$base_image] was not found" >&2
debug "QEMU acceleration [$accel_mode]"
```

Put runtime values in square brackets where it helps show the exact value.

```text
[Info] Guest kernel [6.8.0-138-generic]
[Debug] Docker context []
[Error] Unsupported host type [unknown]
```

This is useful for paths, identifiers, configuration values and strings that may contain unexpected whitespace.

Errors should go to stderr where stdout and stderr are separate.

### Debug tracing

Debug output can show script and function flow.

Script entry:

```text
[Debug] [>> Entering start-vm.sh]
```

Script exit:

```text
[Debug] [<< Exiting start-vm.sh] [rc=0]
```

Function entry:

```text
[Debug] [>> Entering start-vm.sh.start_qemu()]
```

Function exit:

```text
[Debug] [<< Exiting start-vm.sh.start_qemu()] [rc=0]
```

Keep trace output behind `DEBUG=1` or the repository debug helper.

Do not add tracing to tiny or frequently called functions where it only adds noise.

Do not log an exit from a path that does not return. For example, a function that calls `panic()` has no normal exit path.

## 7. Bash

### Script header

Use this form for normal Bash scripts:

```bash
#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Brief description of the script.

set -euo pipefail
```

A diagnostic script can omit `set -e` when it needs to continue after a failed check. Add a short comment explaining why.

### Bash style

Use:

- `[[ ... ]]` for Bash conditions
- quoted variable expansion
- lowercase `snake_case` for local variables
- uppercase names for environment configuration
- `local` for function variables
- `$()` instead of backticks
- arrays when they solve a real quoting or argument problem
- explicit nonzero return codes for failures
- simple control flow

Prefer:

```bash
if [[ ! -f "$image" ]]; then
    echo "[Error] Ubuntu image [$image] was not found" >&2
    exit 1
fi
```

Avoid dense command chains when separate lines are easier to debug.

### Bash functions

Use functions for a clear operation, useful reuse or repeated logic.

Do not turn every few lines into a function.

Functions with non obvious behaviour should include a short header.

```bash
# wait_for_ssh
#
# Description:
#   Wait for SSH and cloud-init to finish.
#
# Inputs:
#   $1 - Maximum wait time in seconds.
#
# Outputs:
#   Progress messages while the guest starts.
#
# Returns:
#   0 - Guest is ready.
#   1 - Timeout expired or SSH never became available.
#
# Side effects:
#   None.
wait_for_ssh()
{
    ...
}
```

Use only the fields that add useful information. A small helper can use a one line comment instead.

### Bash tools

Run ShellCheck on changed shell scripts.

Review warnings before suppressing them. Add a comment when a suppression is not obvious.

## 8. Linux kernel C

Follow Linux kernel coding style for kernel code.

Use:

- kernel indentation and brace style
- kernel APIs
- `pr_info()`, `pr_warn()`, `pr_err()` and `pr_debug()` for logging
- normal kernel module structure
- kernel naming and type conventions

Example:

```c
static void panic_lab_exit(void)
{
	pr_info("[Info] panic_lab unloaded\n");
}
```

### Function documentation

Use Doxygen comments for functions where parameters, return values, errors or side effects need explanation.

```c
/**
 * @brief Validate a crash record before processing it.
 *
 * @param crash_path Path to the crash data.
 * @param expected_kernel Kernel release expected in the dump.
 *
 * @return 0 on success.
 * @return -EINVAL for an invalid argument.
 * @return -ENOENT when the crash data cannot be found.
 */
static int validate_crash(const char *crash_path,
			  const char *expected_kernel)
{
	...
}
```

Use `@warning` for destructive behaviour.

A small private helper does not need a large comment block when its purpose is obvious.

### Kernel debug tracing

Use `__func__` for the function name so trace messages stay correct after a rename.

```c
pr_debug("[Debug] [>> Entering panic_lab.%s()]\n", __func__);
```

```c
pr_debug("[Debug] [<< Exiting panic_lab.%s()] [rc=%d]\n",
	 __func__, rc);
```

Do not add debug logging to hot paths without considering the effect on behaviour and output volume.

## 9. PowerShell

Use normal PowerShell conventions.

Start scripts that should stop on errors with:

```powershell
$ErrorActionPreference = 'Stop'
```

Use normal variable names:

```powershell
$dockerVersion
$dockerOs
```

Functions use `Verb-Noun` names:

```powershell
function Test-DockerDesktop {
    ...
}
```

Use the repository log prefixes for script output.

```powershell
Write-Host "[Info] Docker OS [$dockerOs]"
```

Use PowerShell comment based help for larger public functions where it is useful. Small helpers only need enough comment text to explain anything that is not obvious.

PSScriptAnalyzer can be used for static checks.

## 10. YAML

Use 2-space indentation.

Keep mappings and lists easy to scan.

Avoid YAML anchors until repeated configuration makes them useful.

Comment decisions or platform constraints. Do not comment every key.

Quote values where YAML type conversion could change the meaning.

## 11. Dockerfiles

Use normal Dockerfile conventions.

Prefer:

- a small and clear base image choice
- grouped package installation where it remains readable
- cleanup in the same layer as package installation
- pinned versions where reproducibility needs them
- least privilege at runtime

Do not add a multi-stage build unless it reduces the final image or separates build and runtime work in a useful way.

Do not use `--privileged` for the lab controller.

## 12. Makefiles

Use Make as a command interface for the project. Do not turn it into a general programming language.

Use:

- `.PHONY` for command targets
- tabs for recipe lines
- clear target names
- short recipes that call scripts when logic becomes large

Targets should normally describe an action:

```text
preflight
setup
vm-start
vm-stop
verify
collect
module-build
```

## 13. GitHub Actions and CI

Keep workflows small and easy to follow.

Use clear job and step names.

Grant only the permissions a workflow needs.

Keep destructive VM or kernel testing away from shared hosted runners unless the environment provides a safe isolation boundary.

CI should check the same things contributors are expected to run locally where possible.

## 14. Error handling

Errors should tell the user:

1. what failed
2. the value or path involved when useful
3. what to do next when the fix is not obvious

Prefer early failure when continuing would produce misleading output or damage state.

Do not hide command failures unless the script is checking for that failure as part of normal control flow.

## 15. Security and safety

This repository contains commands that crash a guest kernel. Keep the safety boundary obvious.

Destructive operations must check that the target is the disposable lab guest before running.

Do not weaken guest identity checks to save a few lines of code.

Do not put secrets, credentials or private keys in the repository.

Keep the controller container unprivileged. Add only the device access needed for a supported feature such as KVM.

## 16. Reproducibility

Prefer builds and lab runs that can be repeated from the repository.

Record or pin important external inputs where it is practical to do so.

Examples include:

- Ubuntu image URL and checksum
- package or image version
- guest kernel version in collected crash data
- QEMU configuration used for the run

Do not silently rebuild a different artifact when the task is meant to analyse or promote an existing one.

## 17. External sources and attribution

Record sources that directly influenced an exercise, implementation or explanation in `docs/source-notes.md`.

Do not add a citation to every source used for ordinary background reading.

Copied or adapted code must keep any licence and attribution required by the source.

Do not present third party code as original project code.

## 18. Testing changes

Run the checks that match the files changed.

Typical checks include:

- `bash -n` for shell syntax
- ShellCheck for shell scripts
- YAML parsing
- Makefile dry runs
- PSScriptAnalyzer or PowerShell parsing
- kernel module build
- Docker image build
- guest boot and verification
- controlled panic and kdump recovery for changes to that path

A documentation only change does not need a full VM run unless it changes commands or expected behaviour.

When a full test cannot be run, say which check was not run and why.

## 19. Review checklist

Before submitting a change, check:

- Is the code simpler than the problem needs it to be, or about right?
- Does the change follow the normal style of the language?
- Are names clear?
- Are comments explaining useful context rather than repeating code?
- Are error messages useful and consistent?
- Are runtime values shown clearly in logs?
- Is debug tracing useful rather than noisy?
- Are destructive operations still protected?
- Are external sources and licences handled correctly?
- Are tests included or updated where needed?
- Have the relevant local checks been run?
- Is the documentation still accurate?

## 20. Final rule

When two approaches are both correct, prefer the one that is easier to read, debug and maintain.
