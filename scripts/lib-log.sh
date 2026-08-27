#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Small logging and trace helpers shared by the lab scripts.

# log_info
#
# Description:
#   Write a normal progress or status message.
#
# Inputs:
#   $* - Message text.
#
# Outputs:
#   Writes one line to stdout.
#
# Returns:
#   0 - Message written.
#
# Side effects:
#   None.
log_info()
{
    printf '[Info] %s\n' "$*"
}

# log_warning
#
# Description:
#   Write a warning message.
#
# Inputs:
#   $* - Message text.
#
# Outputs:
#   Writes one line to stderr.
#
# Returns:
#   0 - Message written.
#
# Side effects:
#   None.
log_warning()
{
    printf '[Warning] %s\n' "$*" >&2
}

# log_error
#
# Description:
#   Write an error message.
#
# Inputs:
#   $* - Message text.
#
# Outputs:
#   Writes one line to stderr.
#
# Returns:
#   0 - Message written.
#
# Side effects:
#   None.
log_error()
{
    printf '[Error] %s\n' "$*" >&2
}

# log_debug
#
# Description:
#   Write diagnostic output when DEBUG=1.
#
# Inputs:
#   $* - Message text.
#
# Outputs:
#   Writes one line to stderr when debug output is enabled.
#
# Returns:
#   0 - Debug output was written or disabled.
#
# Side effects:
#   None.
log_debug()
{
    # Send debug output to stderr so functions can still return data on stdout.
    if [[ "${DEBUG:-0}" == "1" ]]; then
        printf '[Debug] %s\n' "$*" >&2
    fi
}

# trace_enter
#
# Description:
#   Record entry into a script or function.
#
# Inputs:
#   $1 - Trace name, usually filename or filename.function().
#
# Outputs:
#   Optional debug trace to stderr.
#
# Returns:
#   0 - Trace handled.
#
# Side effects:
#   None.
trace_enter()
{
    local trace_name="$1"

    log_debug "[>> Entering $trace_name]"
}

# trace_exit
#
# Description:
#   Record exit from a script or function.
#
# Inputs:
#   $1 - Trace name.
#   $2 - Return or exit status.
#
# Outputs:
#   Optional debug trace to stderr.
#
# Returns:
#   0 - Trace handled.
#
# Side effects:
#   None.
trace_exit()
{
    local trace_name="$1"
    local rc="$2"

    log_debug "[<< Exiting $trace_name] [rc=$rc]"
}

# trace_handoff
#
# Description:
#   Record that a wrapper script is replacing itself with another process.
#
# Inputs:
#   $1 - Trace name.
#   $2 - Process receiving control.
#
# Outputs:
#   Optional debug trace to stderr.
#
# Returns:
#   0 - Trace handled.
#
# Side effects:
#   None.
trace_handoff()
{
    local trace_name="$1"
    local process_name="$2"

    log_debug "[<< Exiting $trace_name] [handoff=$process_name]"
}

# enable_script_trace
#
# Description:
#   Record script entry and install an EXIT trap for the final status.
#
# Inputs:
#   $1 - Script filename used in trace messages.
#
# Outputs:
#   Optional debug entry and exit traces.
#
# Returns:
#   0 - Trace installed.
#
# Side effects:
#   Replaces any existing EXIT trap in the calling script.
# Record the final script status from the EXIT trap.
_script_trace_on_exit()
{
    local rc=$?

    trace_exit "${SCRIPT_TRACE_NAME:-unknown-script}" "$rc"
}

enable_script_trace()
{
    SCRIPT_TRACE_NAME="$1"

    trace_enter "$SCRIPT_TRACE_NAME"
    trap _script_trace_on_exit EXIT
}
