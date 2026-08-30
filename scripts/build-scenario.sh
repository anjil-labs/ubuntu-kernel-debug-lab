#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas
#
# Run a repeatable build-system scenario and retain its evidence.

set -euo pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=scripts/lib-log.sh
source "$root_dir/scripts/lib-log.sh"

scenario=${1:-}
scenario_id=""
scenario_dir=""
result_file=""
scenario_result=fail
component_code_file="$root_dir/components/lab15-stack-component/app/kernel_lab15ctl.c"
component_code_backup=""
component_code_changed=0
temporary_build_state=0
last_elapsed_seconds=0
sstate_wanted=0
sstate_local=0
sstate_mirrors=0
sstate_missed=0
sstate_current=0
tasks_attempted=0
tasks_not_rerun=0
ccache_cacheable=0
ccache_hits=0
ccache_misses=0
scenario_verbose=${SCENARIO_VERBOSE:-0}
last_make_target=""
last_make_log=""

trace_enter "build-scenario.sh"

# scenario_on_exit
#
# Description:
#   Restore a temporary component-code edit and record the final scenario result.
#
# Inputs:
#   None.
#
# Outputs:
#   Writes the final result field when the evidence directory exists.
#
# Returns:
#   Preserves the script exit status.
#
# Side effects:
#   May restore kernel_lab15ctl.c from a temporary backup.
scenario_on_exit()
{
    local rc=$?

    if [[ "$component_code_changed" == "1" && -n "$component_code_backup" && -f "$component_code_backup" ]]; then
        cp "$component_code_backup" "$component_code_file"
        component_code_changed=0
        log_warning "Restored kernel_lab15ctl.c after interrupted scenario"
    fi

    if [[ "$temporary_build_state" == "1" ]]; then
        log_warning "Build output may still contain the temporary scenario version"
    fi

    if [[ -n "$component_code_backup" ]]; then
        rm -f "$component_code_backup"
    fi

    if [[ -n "$result_file" && -f "$result_file" ]]; then
        if [[ "$rc" -eq 0 && "$scenario_result" == "pass" ]]; then
            printf 'result=pass\n' >> "$result_file"
        else
            printf 'result=fail\n' >> "$result_file"
        fi
    fi

    if [[ "$rc" -ne 0 || "$scenario_result" != "pass" ]]; then
        printf '\n'
        log_error "Lab 15 scenario result [FAIL] [scenario=$scenario]"
        if [[ -n "$last_make_target" ]]; then
            log_error "Last make target [$last_make_target]"
        fi
        if [[ -n "$last_make_log" ]]; then
            log_error "Last captured log [$last_make_log]"
        fi
        if [[ -n "$scenario_dir" ]]; then
            log_error "Scenario evidence [$scenario_dir]"
        fi
    fi

    trace_exit "build-scenario.sh" "$rc"
}

trap scenario_on_exit EXIT

if [[ "$scenario_verbose" != "0" && "$scenario_verbose" != "1" ]]; then
    log_error "SCENARIO_VERBOSE [$scenario_verbose] is invalid. Expected [0|1]"
    exit 1
fi

# prepare_scenario
#
# Description:
#   Create a clean evidence directory and assign a stable scenario identifier.
#
# Inputs:
#   $1 - Scenario name used by the Make target.
#   $2 - Stable, short scenario identifier used for evidence filenames.
#
# Outputs:
#   Scenario identity and evidence path.
#
# Returns:
#   0 - Evidence directory prepared.
#
# Side effects:
#   Replaces evidence from an earlier run of the same scenario.
prepare_scenario()
{
    local scenario_name="$1"
    local id="$2"

    scenario_id="$id"
    scenario_dir="$root_dir/artifacts/lab15/scenarios/$scenario_name"
    result_file="$scenario_dir/${scenario_id}-result.txt"

    rm -rf "$scenario_dir"
    mkdir -p "$scenario_dir"

    {
        printf 'scenario_id=%s\n' "$scenario_id"
        printf 'scenario=%s\n' "$scenario_name"
    } > "$result_file"

    log_info "Lab 15 scenario [$scenario_id] [$scenario_name]"
    log_info "Evidence [artifacts/lab15/scenarios/$scenario_name]"
}

# Return one evidence path using a stable test or cleanup prefix.
step_file()
{
    local evidence_prefix="$1"
    local filename="$2"

    printf '%s/%s-%s\n' "$scenario_dir" "$evidence_prefix" "$filename"
}

# Print enough context before a test for the state transition to be understood.
print_test_header()
{
    local test_id="$1"
    local title="$2"
    local purpose="$3"
    local starting_state="$4"
    local action="$5"
    local expected="$6"

    local step_label="Test"

    if [[ "$test_id" == *-00 ]]; then
        step_label="Preparation"
    fi

    printf '\n'
    printf '%s\n' '-------------------------------------------------------------------------------'
    log_info "$step_label [$test_id]: $title"
    log_info "Purpose: $purpose"
    log_info "Starting state: $starting_state"
    log_info "Action: $action"
    log_info "Expected result: $expected"
    printf '%s\n' '-------------------------------------------------------------------------------'
}

# Print and record the evidence that caused one test step to pass.
print_test_pass()
{
    local test_id="$1"
    local observed="$2"
    local meaning="${3:-}"

    record_test_result "$test_id" "result" "pass"
    if [[ "$test_id" == *-00 ]]; then
        log_info "Preparation [$test_id] complete"
    else
        log_info "Test [$test_id] result [PASS]"
    fi
    log_info "Observed: $observed"
    if [[ -n "$meaning" ]]; then
        log_info "Meaning: $meaning"
    fi
}

# Append one machine-readable observation to the scenario result.
record_result()
{
    local key="$1"
    local value="$2"

    printf '%s=%s\n' "$key" "$value" >> "$result_file"
}

# Record one observation under a stable test or preparation identifier.
record_test_result()
{
    local test_id="$1"
    local key="$2"
    local value="$3"
    local result_prefix=${test_id//-/_}

    if [[ "$test_id" == *-00 ]]; then
        record_result "prep_${result_prefix}_${key}" "$value"
    else
        record_result "test_${result_prefix}_${key}" "$value"
    fi
}

# run_make_capture
#
# Description:
#   Run one existing Make target while retaining its combined output.
#
# Inputs:
#   $1 - Log file.
#   $2 - Make target.
#
# Outputs:
#   Progress messages. Full command output is retained in the log file and is
#   streamed to the terminal only when verbose mode is enabled.
#
# Returns:
#   The Make target status.
#
# Side effects:
#   Runs the requested project workflow and updates last_elapsed_seconds.
run_make_capture()
{
    local log_file="$1"
    local make_target="$2"
    local start_seconds=$SECONDS
    local display_log

    last_make_target="$make_target"
    last_make_log="$log_file"

    display_log=${log_file#"$root_dir/"}

    if [[ "$scenario_verbose" == "1" ]]; then
        log_info "Running make target [$make_target] [log=$display_log]"
    fi

    # Keep normal scenario output focused on the experiment. Full underlying
    # build output remains in the evidence log and can be streamed on request.
    if [[ "$scenario_verbose" == "1" ]]; then
        # Do not pass a parent make jobserver through this shell-script boundary.
        if ! env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL \
            make --no-print-directory "$make_target" 2>&1 | tee "$log_file"; then
            log_error "Make target failed [$make_target] [log=$display_log]"
            return 1
        fi
    else
        if ! env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL \
            make --no-print-directory "$make_target" > "$log_file" 2>&1; then
            log_error "Make target failed [$make_target] [log=$display_log]"
            tail -n 80 "$log_file" >&2
            return 1
        fi
    fi

    last_elapsed_seconds=$((SECONDS - start_seconds))
    if [[ "$scenario_verbose" == "1" ]]; then
        log_info "Make target completed [$make_target] [seconds=$last_elapsed_seconds]"
    fi
}


# print_scenario_summary
#
# Description:
#   Print the overall verified scenario outcome after the individual tests.
#
# Inputs:
#   None. Reads observations already written to the scenario result file.
#
# Outputs:
#   One concise scenario result and conclusion.
#
# Returns:
#   0 - Summary printed.
#
# Side effects:
#   None.
print_scenario_summary()
{
    printf '\n'
    log_info "Scenario [$scenario_id] result [PASS]"

    case "$scenario" in
        buildroot-cold)
            log_info "Conclusion: With Buildroot output and downloads cleared, the build recreated the required packages and produced a bootable image."
            ;;
        buildroot-incremental)
            log_info "Conclusion: With unchanged component source code and a current Buildroot output tree, package compilation was skipped while image finalisation still ran."
            ;;
        buildroot-code-change)
            log_info "Conclusion: The retained Buildroot package state did not notice the edit to kernel_lab15ctl.c. Removing that package state caused Buildroot to copy and compile the current component source code."
            ;;
        buildroot-ccache)
            log_info "Conclusion: Buildroot package state can skip compilation entirely. When package compilation is forced, ccache reuses an identical compilation result and misses when kernel_lab15ctl.c changes."
            ;;
        yocto-cold)
            log_info "Conclusion: With active build state, downloads and local sstate cleared, BitBake performed the required cold-build work and produced a verified image."
            ;;
        yocto-incremental)
            log_info "Conclusion: With unchanged inputs and the active BitBake build tree retained, the existing task state already satisfied the repeated build."
            ;;
        yocto-code-change)
            log_info "Conclusion: BitBake detected the edit to kernel_lab15ctl.c and rebuilt affected work without requiring an explicit recipe clean."
            ;;
        yocto-sstate)
            log_info "Conclusion: After removing the active build tree, BitBake restored reusable task output from retained local sstate and produced a verified image."
            ;;
    esac

    log_info "Evidence [artifacts/lab15/scenarios/$scenario]"
    log_info "Machine-readable result [artifacts/lab15/scenarios/$scenario/${scenario_id}-result.txt]"
}

# snapshot_runtime
#
# Description:
#   Preserve build metadata and serial evidence before another stage overwrites it.
#
# Inputs:
#   $1 - buildroot or yocto.
#   $2 - Stable test identifier used as the evidence filename prefix.
#
# Outputs:
#   None.
#
# Returns:
#   0 - Required evidence copied.
#   1 - Expected runtime log is missing.
#
# Side effects:
#   Copies small evidence files into the scenario directory.
snapshot_runtime()
{
    local build_system="$1"
    local test_id="$2"
    local artifact_dir="$root_dir/artifacts/lab15/$build_system"
    local serial_log="$artifact_dir/runtime-serial.log"

    if [[ ! -f "$serial_log" ]]; then
        log_error "Runtime serial log is missing [$serial_log]"
        return 1
    fi

    cp "$serial_log" "$(step_file "$test_id" runtime-serial.log)"

    if [[ -f "$artifact_dir/build-info.txt" ]]; then
        cp "$artifact_dir/build-info.txt" "$(step_file "$test_id" build-info.txt)"
    fi

    if [[ -f "$artifact_dir/checksums.sha256" ]]; then
        cp "$artifact_dir/checksums.sha256" "$(step_file "$test_id" checksums.sha256)"
    fi
}

# assert_component_version
#
# Description:
#   Verify the target runtime reported the expected component version.
#
# Inputs:
#   $1 - Serial log path.
#   $2 - Expected version.
#
# Outputs:
#   Error context when the version does not match.
#
# Returns:
#   0 - Expected version found.
#   1 - Expected version missing.
#
# Side effects:
#   None.
assert_component_version()
{
    local serial_log="$1"
    local expected_version="$2"
    local expected_line="[Info] Lab 15 component [ready] [version=$expected_version]"

    # The guest writes through a TTY-backed serial console, which can translate
    # newline characters to CRLF. Strip carriage returns before exact matching.
    if ! grep -Fqx "$expected_line" < <(tr -d '\r' < "$serial_log"); then
        log_error "Runtime component version did not match [expected=$expected_version] [log=$serial_log]"
        tail -n 40 "$serial_log" >&2
        return 1
    fi
}

# ensure_component_code_version
#
# Description:
#   Check that kernel_lab15ctl.c contains the expected component version marker.
#
# Inputs:
#   $1 - Expected COMPONENT_VERSION value.
#
# Outputs:
#   Error message when the baseline marker is not present exactly once.
#
# Returns:
#   0 - Expected marker found exactly once.
#   1 - The component C file is not in the expected form.
#
# Side effects:
#   None.
ensure_component_code_version()
{
    local expected_version="$1"
    local expected_line="#define COMPONENT_VERSION \"$expected_version\""
    local match_count

    match_count=$(grep -Fxc "$expected_line" "$component_code_file" || true)
    if [[ "$match_count" != "1" ]]; then
        log_error "Lab 15 component version marker is unexpected [expected=$expected_version] [matches=$match_count]"
        return 1
    fi
}

# change_component_code_version
#
# Description:
#   Change only COMPONENT_VERSION in kernel_lab15ctl.c from 1.0 to 1.1.
#
# Inputs:
#   None.
#
# Outputs:
#   Progress message for the temporary component-code version.
#
# Returns:
#   0 - Component C file changed and verified.
#   1 - Baseline component C file was not suitable for the experiment.
#
# Side effects:
#   Modifies kernel_lab15ctl.c until restore_component_code_version runs or the EXIT trap fires.
change_component_code_version()
{
    ensure_component_code_version "1.0"

    component_code_backup=$(mktemp)
    cp "$component_code_file" "$component_code_backup"
    component_code_changed=1
    temporary_build_state=1

    sed -i 's/^#define COMPONENT_VERSION "1\.0"$/#define COMPONENT_VERSION "1.1"/' "$component_code_file"
    ensure_component_code_version "1.1"

    if [[ "$scenario_verbose" == "1" ]]; then
        log_info "Changed kernel_lab15ctl.c temporarily [version=1.1]"
    fi
}

# restore_component_code_version
#
# Description:
#   Restore the exact kernel_lab15ctl.c file saved before the controlled edit.
#
# Inputs:
#   None.
#
# Outputs:
#   Progress message after restoration.
#
# Returns:
#   0 - Component C file restored and baseline marker verified.
#
# Side effects:
#   Replaces kernel_lab15ctl.c with its saved copy.
restore_component_code_version()
{
    if [[ "$component_code_changed" != "1" || -z "$component_code_backup" || ! -f "$component_code_backup" ]]; then
        log_error "Lab 15 kernel_lab15ctl.c backup is not available for restoration"
        return 1
    fi

    cp "$component_code_backup" "$component_code_file"
    component_code_changed=0
    ensure_component_code_version "1.0"
    if [[ "$scenario_verbose" == "1" ]]; then
        log_info "Restored kernel_lab15ctl.c [component_version=1.0]"
    fi
}

# parse_sstate_summary
#
# Description:
#   Extract the final BitBake sstate counters from a build log.
#
# Inputs:
#   $1 - Yocto build log.
#
# Outputs:
#   None.
#
# Returns:
#   0 - Summary parsed.
#   1 - Summary missing or unrecognised.
#
# Side effects:
#   Updates the global sstate counter variables.
parse_sstate_summary()
{
    local build_log="$1"
    local summary_line

    summary_line=$(grep -F 'Sstate summary:' "$build_log" | tail -n 1 || true)
    if [[ "$summary_line" =~ Wanted[[:space:]]+([0-9]+)[[:space:]]+Local[[:space:]]+([0-9]+)[[:space:]]+Mirrors[[:space:]]+([0-9]+)[[:space:]]+Missed[[:space:]]+([0-9]+)[[:space:]]+Current[[:space:]]+([0-9]+) ]]; then
        sstate_wanted=${BASH_REMATCH[1]}
        sstate_local=${BASH_REMATCH[2]}
        sstate_mirrors=${BASH_REMATCH[3]}
        sstate_missed=${BASH_REMATCH[4]}
        sstate_current=${BASH_REMATCH[5]}
        return 0
    fi

    log_error "BitBake sstate summary could not be parsed [log=$build_log]"
    return 1
}

# parse_task_summary
#
# Description:
#   Extract BitBake attempted and not-rerun task counts from a build log.
#
# Inputs:
#   $1 - Yocto build log.
#
# Outputs:
#   None.
#
# Returns:
#   0 - Summary parsed.
#   1 - Summary missing or unrecognised.
#
# Side effects:
#   Updates the global task counter variables.
parse_task_summary()
{
    local build_log="$1"
    local summary_line

    summary_line=$(grep -F 'Tasks Summary: Attempted' "$build_log" | tail -n 1 || true)
    if [[ "$summary_line" =~ Attempted[[:space:]]+([0-9]+)[[:space:]]+tasks[[:space:]]+of[[:space:]]+which[[:space:]]+([0-9]+)[[:space:]]+didn.t[[:space:]]+need[[:space:]]+to[[:space:]]+be[[:space:]]+rerun ]]; then
        tasks_attempted=${BASH_REMATCH[1]}
        tasks_not_rerun=${BASH_REMATCH[2]}
        return 0
    fi

    log_error "BitBake task summary could not be parsed [log=$build_log]"
    return 1
}

# record_yocto_summary
#
# Description:
#   Record parsed BitBake cache and task counters with a stage prefix.
#
# Inputs:
#   $1 - Stable test identifier.
#   $2 - Yocto build log.
#
# Outputs:
#   None.
#
# Returns:
#   0 - Both summaries parsed and recorded.
#
# Side effects:
#   Appends fields to the scenario result file.
record_yocto_summary()
{
    local test_id="$1"
    local build_log="$2"

    parse_sstate_summary "$build_log"
    parse_task_summary "$build_log"

    record_test_result "$test_id" "sstate_wanted" "$sstate_wanted"
    record_test_result "$test_id" "sstate_local" "$sstate_local"
    record_test_result "$test_id" "sstate_mirrors" "$sstate_mirrors"
    record_test_result "$test_id" "sstate_missed" "$sstate_missed"
    record_test_result "$test_id" "sstate_current" "$sstate_current"
    record_test_result "$test_id" "tasks_attempted" "$tasks_attempted"
    record_test_result "$test_id" "tasks_not_rerun" "$tasks_not_rerun"
}

# Count Buildroot package compilation stage markers in one build log.
buildroot_build_stage_count()
{
    local build_log="$1"

    grep -Ec '^>>> .* Building$' "$build_log" || true
}

# Parse ccache's machine-readable tab-separated counters.
#
# ccache explicitly provides --print-stats for scripting. Avoid parsing the
# human-readable --show-stats output because its spacing and presentation are
# not an interface contract.
parse_ccache_summary()
{
    local stats_log="$1"
    local key
    local value
    local direct_hits=""
    local preprocessed_hits=""
    local misses=""

    while IFS=$'\t' read -r key value; do
        case "$key" in
            direct_cache_hit)
                direct_hits="$value"
                ;;
            preprocessed_cache_hit)
                preprocessed_hits="$value"
                ;;
            cache_miss)
                misses="$value"
                ;;
        esac
    done < "$stats_log"

    if [[ ! "$direct_hits" =~ ^[0-9]+$ ]]; then
        log_error "Buildroot ccache direct-hit count could not be parsed [log=$stats_log]"
        return 1
    fi

    if [[ ! "$preprocessed_hits" =~ ^[0-9]+$ ]]; then
        log_error "Buildroot ccache preprocessed-hit count could not be parsed [log=$stats_log]"
        return 1
    fi

    if [[ ! "$misses" =~ ^[0-9]+$ ]]; then
        log_error "Buildroot ccache miss count could not be parsed [log=$stats_log]"
        return 1
    fi

    ccache_hits=$((direct_hits + preprocessed_hits))
    ccache_misses=$misses
    ccache_cacheable=$((ccache_hits + ccache_misses))
}

record_ccache_summary()
{
    local test_id="$1"
    local stats_log="$2"

    parse_ccache_summary "$stats_log"
    record_test_result "$test_id" "ccache_cacheable_calls" "$ccache_cacheable"
    record_test_result "$test_id" "ccache_hits" "$ccache_hits"
    record_test_result "$test_id" "ccache_misses" "$ccache_misses"
}

# Cold Buildroot scenario: clear output/download/ccache state, rebuild and boot.
run_buildroot_cold()
{
    local test_id="L15-BR-COLD-01"
    local reset_log
    local build_log
    local run_log
    local runtime_log
    local build_stage_count

    reset_log=$(step_file "$test_id" reset.log)
    build_log=$(step_file "$test_id" build.log)
    run_log=$(step_file "$test_id" run.log)
    runtime_log=$(step_file "$test_id" runtime-serial.log)

    print_test_header \
        "$test_id" \
        "Buildroot cold build without generated output, downloads or compiler-cache entries" \
        "Determine whether Buildroot can recreate the target when its previous generated output, download cache and ccache entries are removed." \
        "The pinned Buildroot checkout in /work is retained. /output, /downloads and /ccache will be emptied before the build starts." \
        "Clear those three state locations, run the normal Buildroot image build, then boot the exported kernel and root filesystem in QEMU." \
        "Buildroot must execute package Building stages, recreate its required inputs and produce a bootable target reporting component version 1.0."

    ensure_component_code_version "1.0"
    run_make_capture "$reset_log" buildroot-reset
    run_make_capture "$build_log" buildroot-build
    record_test_result "$test_id" "build_seconds" "$last_elapsed_seconds"

    build_stage_count=$(buildroot_build_stage_count "$build_log")
    record_test_result "$test_id" "package_build_stage_count" "$build_stage_count"
    if (( build_stage_count == 0 )); then
        log_error "Buildroot cold scenario did not compile any package stages"
        return 1
    fi

    run_make_capture "$run_log" buildroot-run
    snapshot_runtime buildroot "$test_id"
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$test_id" "component_code_version" "1.0"
    record_test_result "$test_id" "runtime_version" "1.0"

    print_test_pass \
        "$test_id" \
        "Buildroot executed $build_stage_count package Building stages and the booted target reported component version 1.0." \
        "The target was recreated without relying on the previous Buildroot output or download state."
}

# Incremental Buildroot scenario: establish current state, then measure no-change work.
run_buildroot_incremental()
{
    local setup_id="L15-BR-INC-00"
    local test_id="L15-BR-INC-01"
    local setup_build_log
    local build_log
    local run_log
    local runtime_log
    local build_stage_count

    setup_build_log=$(step_file "$setup_id" build.log)
    build_log=$(step_file "$test_id" build.log)
    run_log=$(step_file "$test_id" run.log)
    runtime_log=$(step_file "$test_id" runtime-serial.log)

    print_test_header \
        "$setup_id" \
        "Prepare a known current Buildroot package state" \
        "Create a controlled starting point before measuring an unchanged rebuild." \
        "The repository copy of kernel_lab15ctl.c is expected to contain COMPONENT_VERSION 1.0. The retained /output tree may come from an earlier exercise." \
        "Remove only the kernel-lab15ctl package work state and rebuild it so /output definitely contains a binary compiled from the current repository copy of kernel_lab15ctl.c." \
        "The setup build must complete successfully and leave the Buildroot package state current."

    ensure_component_code_version "1.0"
    run_make_capture "$setup_build_log" buildroot-refresh
    record_test_result "$setup_id" "component_code_version" "1.0"
    print_test_pass \
        "$setup_id" \
        "The kernel-lab15ctl package was explicitly refreshed from kernel_lab15ctl.c with COMPONENT_VERSION 1.0." \
        "The next test starts from known Buildroot package state rather than unknown state left by an earlier run."

    print_test_header \
        "$test_id" \
        "Repeat an unchanged Buildroot image build" \
        "What Buildroot does when the component source code, configuration and retained output tree are unchanged after a successful package build." \
        "The kernel-lab15ctl package has already been built from version 1.0 and its Buildroot completion stamps remain present in /output." \
        "Run the normal Buildroot image build again without cleaning or changing anything, then boot the resulting image in QEMU." \
        "No package Building stages should run. Buildroot may still finalise the target and regenerate rootfs.ext2. Runtime must remain version 1.0."

    run_make_capture "$build_log" buildroot-build
    record_test_result "$test_id" "build_seconds" "$last_elapsed_seconds"

    build_stage_count=$(buildroot_build_stage_count "$build_log")
    record_test_result "$test_id" "package_build_stage_count" "$build_stage_count"
    if (( build_stage_count != 0 )); then
        log_error "Buildroot unchanged scenario unexpectedly compiled package stages [count=$build_stage_count]"
        return 1
    fi

    run_make_capture "$run_log" buildroot-run
    snapshot_runtime buildroot "$test_id"
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$test_id" "component_code_version" "1.0"
    record_test_result "$test_id" "runtime_version" "1.0"

    print_test_pass \
        "$test_id" \
        "The repeated build ran 0 package Building stages and the booted target still reported component version 1.0." \
        "Buildroot reused its completed package state instead of compiling packages again."
}

# Buildroot component-code scenario: compare retained stamps with explicit dirclean.
run_buildroot_source_change()
{
    local baseline_id="L15-BR-CODE-01"
    local retained_id="L15-BR-CODE-02"
    local refresh_id="L15-BR-CODE-03"
    local cleanup_prefix="L15-BR-CODE-cleanup"
    local baseline_build_log
    local baseline_run_log
    local retained_build_log
    local retained_run_log
    local refresh_build_log
    local refresh_run_log
    local restore_build_log
    local restore_run_log
    local runtime_log

    baseline_build_log=$(step_file "$baseline_id" build.log)
    baseline_run_log=$(step_file "$baseline_id" run.log)
    retained_build_log=$(step_file "$retained_id" build.log)
    retained_run_log=$(step_file "$retained_id" run.log)
    refresh_build_log=$(step_file "$refresh_id" build.log)
    refresh_run_log=$(step_file "$refresh_id" run.log)
    restore_build_log=$(step_file "$cleanup_prefix" build.log)
    restore_run_log=$(step_file "$cleanup_prefix" run.log)

    print_test_header \
        "$baseline_id" \
        "Establish the Buildroot component-code and runtime baseline" \
        "Prove that kernel_lab15ctl.c contains COMPONENT_VERSION 1.0 and that the generated target runs a binary reporting version 1.0 before the code-change experiment begins." \
        "The repository copy of kernel_lab15ctl.c must contain COMPONENT_VERSION 1.0. Existing Buildroot package state may have been produced by an earlier scenario." \
        "Explicitly refresh the kernel-lab15ctl package, rebuild the image, boot it in QEMU and read the version reported by the target program." \
        "kernel_lab15ctl.c must contain COMPONENT_VERSION 1.0 and the booted target program must report runtime version 1.0."

    ensure_component_code_version "1.0"
    run_make_capture "$baseline_build_log" buildroot-refresh
    run_make_capture "$baseline_run_log" buildroot-run
    snapshot_runtime buildroot "$baseline_id"
    runtime_log=$(step_file "$baseline_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$baseline_id" "component_code_version" "1.0"
    record_test_result "$baseline_id" "runtime_version" "1.0"
    print_test_pass \
        "$baseline_id" \
        "kernel_lab15ctl.c with COMPONENT_VERSION 1.0 was explicitly rebuilt and the QEMU target reported runtime version 1.0." \
        "The code-change comparison starts from a known state where the repository C file, compiled package output and target runtime all represent version 1.0."

    change_component_code_version

    print_test_header \
        "$retained_id" \
        "Edit kernel_lab15ctl.c but retain the existing Buildroot package work state" \
        "Determine whether the normal Buildroot image build notices an edit to the repository C file used by the SITE_METHOD=local package while its copied work directory and completion stamps are still present." \
        "The repository copy of kernel_lab15ctl.c now contains COMPONENT_VERSION 1.1. The retained Buildroot package work state and target image still contain the binary previously compiled with COMPONENT_VERSION 1.0." \
        "Run the normal Buildroot image build without cleaning kernel-lab15ctl, then boot the generated image and read the component version." \
        "Buildroot should consider the retained package work state complete and should not recopy or recompile kernel_lab15ctl.c. The booted target should therefore still report runtime version 1.0 even though the repository C file now contains COMPONENT_VERSION 1.1."

    run_make_capture "$retained_build_log" buildroot-build
    record_test_result "$retained_id" "build_seconds" "$last_elapsed_seconds"
    run_make_capture "$retained_run_log" buildroot-run
    snapshot_runtime buildroot "$retained_id"
    runtime_log=$(step_file "$retained_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$retained_id" "component_code_version" "1.1"
    record_test_result "$retained_id" "runtime_version" "1.0"
    print_test_pass \
        "$retained_id" \
        "kernel_lab15ctl.c contained COMPONENT_VERSION 1.1, but after a normal Buildroot image build the QEMU target still reported runtime version 1.0." \
        "The existing package work state satisfied Buildroot, so the edited repository C file was not recopied into the package work directory or recompiled automatically."

    print_test_header \
        "$refresh_id" \
        "Clear the package work state and rebuild the edited kernel_lab15ctl.c" \
        "Determine whether clearing only kernel-lab15ctl package work state causes Buildroot to copy the current repository C file into its package work directory and compile COMPONENT_VERSION 1.1." \
        "The repository copy of kernel_lab15ctl.c still contains COMPONENT_VERSION 1.1, while the current target image still contains the version 1.0 binary from the previous test." \
        "Run kernel-lab15ctl-dirclean through the component rebuild target, rebuild the image, boot it in QEMU and read the component version." \
        "Buildroot should recopy kernel_lab15ctl.c into the package work directory and compile it. The booted target must report runtime version 1.1."

    run_make_capture "$refresh_build_log" buildroot-refresh
    record_test_result "$refresh_id" "build_seconds" "$last_elapsed_seconds"
    run_make_capture "$refresh_run_log" buildroot-run
    snapshot_runtime buildroot "$refresh_id"
    runtime_log=$(step_file "$refresh_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.1"
    record_test_result "$refresh_id" "component_code_version" "1.1"
    record_test_result "$refresh_id" "runtime_version" "1.1"
    print_test_pass \
        "$refresh_id" \
        "After kernel-lab15ctl package state was removed, the QEMU target reported runtime version 1.1." \
        "Explicit package refresh caused Buildroot to recopy the edited kernel_lab15ctl.c and compile the version 1.1 binary."

    printf '\n'
    log_info "Cleanup: Restore kernel_lab15ctl.c to COMPONENT_VERSION 1.0, refresh the kernel-lab15ctl package, rebuild the image and verify that QEMU runtime returns to version 1.0."

    restore_component_code_version
    run_make_capture "$restore_build_log" buildroot-refresh
    run_make_capture "$restore_run_log" buildroot-run
    snapshot_runtime buildroot "$cleanup_prefix"
    runtime_log=$(step_file "$cleanup_prefix" runtime-serial.log)
    assert_component_version "$runtime_log" "1.0"
    record_result "cleanup_component_code_version" "1.0"
    record_result "cleanup_runtime_version" "1.0"
    record_result "cleanup_result" "pass"
    temporary_build_state=0
    log_info "Cleanup complete [kernel_lab15ctl.c version=1.0] [runtime version=1.0]"
}

# Buildroot ccache scenario: force the same package compilation with controlled cache state.
run_buildroot_ccache()
{
    local setup_id="L15-BR-CCACHE-00"
    local first_id="L15-BR-CCACHE-01"
    local repeat_id="L15-BR-CCACHE-02"
    local changed_id="L15-BR-CCACHE-03"
    local cleanup_prefix="L15-BR-CCACHE-cleanup"
    local setup_wrapper_log
    local setup_build_log
    local reset_log
    local first_build_log
    local first_stats_log
    local repeat_zero_log
    local repeat_build_log
    local repeat_stats_log
    local changed_zero_log
    local changed_build_log
    local changed_stats_log
    local changed_run_log
    local cleanup_build_log
    local cleanup_run_log
    local runtime_log

    setup_wrapper_log=$(step_file "$setup_id" toolchain-wrapper.log)
    setup_build_log=$(step_file "$setup_id" build.log)
    reset_log=$(step_file "$setup_id" ccache-reset.log)
    first_build_log=$(step_file "$first_id" build.log)
    first_stats_log=$(step_file "$first_id" ccache-stats.log)
    repeat_zero_log=$(step_file "$repeat_id" ccache-zero-stats.log)
    repeat_build_log=$(step_file "$repeat_id" build.log)
    repeat_stats_log=$(step_file "$repeat_id" ccache-stats.log)
    changed_zero_log=$(step_file "$changed_id" ccache-zero-stats.log)
    changed_build_log=$(step_file "$changed_id" build.log)
    changed_stats_log=$(step_file "$changed_id" ccache-stats.log)
    changed_run_log=$(step_file "$changed_id" run.log)
    cleanup_build_log=$(step_file "$cleanup_prefix" build.log)
    cleanup_run_log=$(step_file "$cleanup_prefix" run.log)

    print_test_header \
        "$setup_id" \
        "Prepare Buildroot and empty the compiler cache" \
        "Create a known Buildroot package state with ccache available, then remove existing cached compiler results before measuring them." \
        "The repository copy of kernel_lab15ctl.c must contain COMPONENT_VERSION 1.0. Existing /output may include a target compiler wrapper built before BR2_CCACHE was enabled, and /ccache may contain results from earlier exercises." \
        "Verify that Buildroot's target compiler wrapper is ccache-aware, refresh only host-gcc-final if an older wrapper is detected, rebuild kernel-lab15ctl once, then clear /ccache and zero its statistics." \
        "The package build environment and ccache-aware target compiler wrapper must be ready, with no reusable compiler-cache results or previous counters."

    ensure_component_code_version "1.0"
    run_make_capture "$setup_wrapper_log" ccache-prepare
    run_make_capture "$setup_build_log" buildroot-refresh
    run_make_capture "$reset_log" ccache-reset
    record_test_result "$setup_id" "component_code_version" "1.0"
    print_test_pass \
        "$setup_id" \
        "Buildroot verified a ccache-aware target compiler wrapper, completed a package refresh and then cleared the persistent compiler cache with its statistics reset." \
        "The first measured compilation starts with package compilation forced, a known ccache-enabled compiler path and no reusable compiler-cache entry."

    print_test_header \
        "$first_id" \
        "Compile kernel_lab15ctl.c with an empty Buildroot compiler cache" \
        "Establish the cache-miss side of the comparison while forcing Buildroot to invoke the compiler for kernel_lab15ctl.c." \
        "kernel_lab15ctl.c contains COMPONENT_VERSION 1.0. The ccache is empty, but the rest of the Buildroot output tree is retained." \
        "Run kernel-lab15ctl-dirclean through the component rebuild target so the package is recopied and compiled, then read Buildroot's ccache statistics." \
        "At least one cacheable compiler call must be recorded, with zero hits and one or more misses because no matching compiler result exists yet."

    run_make_capture "$first_build_log" buildroot-refresh
    record_test_result "$first_id" "build_seconds" "$last_elapsed_seconds"
    run_make_capture "$first_stats_log" ccache-print
    record_ccache_summary "$first_id" "$first_stats_log"
    if (( ccache_cacheable == 0 || ccache_hits != 0 || ccache_misses == 0 )); then
        log_error "First Buildroot ccache compilation did not produce the expected miss [cacheable=$ccache_cacheable] [hits=$ccache_hits] [misses=$ccache_misses]"
        return 1
    fi
    record_test_result "$first_id" "component_code_version" "1.0"
    print_test_pass \
        "$first_id" \
        "ccache recorded $ccache_cacheable cacheable call(s), $ccache_hits hit(s) and $ccache_misses miss(es) while compiling kernel_lab15ctl.c version 1.0." \
        "The compiler had to produce and store a new result because the persistent compiler cache was empty."

    print_test_header \
        "$repeat_id" \
        "Force the identical kernel_lab15ctl.c compilation with the ccache entry retained" \
        "Determine whether Buildroot's compiler wrapper can reuse the result of the same C compilation even though package state is deliberately removed again." \
        "kernel_lab15ctl.c is unchanged at COMPONENT_VERSION 1.0. The package work directory will be cleared again, while the compiler result created by the previous test remains in /ccache." \
        "Zero only the ccache counters, run the same component dirclean and rebuild, then inspect the new ccache statistics." \
        "The forced compilation must be cacheable and produce at least one ccache hit with zero misses for the unchanged kernel_lab15ctl.c compilation."

    run_make_capture "$repeat_zero_log" ccache-zero
    run_make_capture "$repeat_build_log" buildroot-refresh
    record_test_result "$repeat_id" "build_seconds" "$last_elapsed_seconds"
    run_make_capture "$repeat_stats_log" ccache-print
    record_ccache_summary "$repeat_id" "$repeat_stats_log"
    if (( ccache_cacheable == 0 || ccache_hits == 0 || ccache_misses != 0 )); then
        log_error "Repeated Buildroot ccache compilation did not produce the expected hit [cacheable=$ccache_cacheable] [hits=$ccache_hits] [misses=$ccache_misses]"
        return 1
    fi
    record_test_result "$repeat_id" "component_code_version" "1.0"
    print_test_pass \
        "$repeat_id" \
        "ccache recorded $ccache_cacheable cacheable call(s), $ccache_hits hit(s) and $ccache_misses miss(es) while Buildroot forced the same package compilation again." \
        "Buildroot package state no longer satisfied the package, so the compiler path ran, but ccache reused the matching compiler output."

    change_component_code_version

    print_test_header \
        "$changed_id" \
        "Compile an edited kernel_lab15ctl.c with the earlier compiler result retained" \
        "Show that ccache validates compiler inputs rather than returning the previous object merely because the compiler command and output path are similar." \
        "The repository copy of kernel_lab15ctl.c now contains COMPONENT_VERSION 1.1. The /ccache volume still contains the compiler result for the version 1.0 file." \
        "Zero only the counters, explicitly refresh and compile kernel-lab15ctl, inspect ccache statistics, then boot the generated image in QEMU." \
        "The edited C file must cause a ccache miss and the booted target must report runtime version 1.1."

    run_make_capture "$changed_zero_log" ccache-zero
    run_make_capture "$changed_build_log" buildroot-refresh
    record_test_result "$changed_id" "build_seconds" "$last_elapsed_seconds"
    run_make_capture "$changed_stats_log" ccache-print
    record_ccache_summary "$changed_id" "$changed_stats_log"
    if (( ccache_cacheable == 0 || ccache_hits != 0 || ccache_misses == 0 )); then
        log_error "Edited Buildroot ccache compilation did not produce the expected miss [cacheable=$ccache_cacheable] [hits=$ccache_hits] [misses=$ccache_misses]"
        return 1
    fi
    run_make_capture "$changed_run_log" buildroot-run
    snapshot_runtime buildroot "$changed_id"
    runtime_log=$(step_file "$changed_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.1"
    record_test_result "$changed_id" "component_code_version" "1.1"
    record_test_result "$changed_id" "runtime_version" "1.1"
    print_test_pass \
        "$changed_id" \
        "ccache recorded $ccache_hits hit(s) and $ccache_misses miss(es) after kernel_lab15ctl.c changed to version 1.1, and QEMU reported runtime version 1.1." \
        "The changed C input invalidated the earlier compiler-cache entry, so the compiler produced a new result instead of reusing the version 1.0 object."

    printf '\n'
    log_info "Cleanup: Restore kernel_lab15ctl.c to COMPONENT_VERSION 1.0, refresh the package and verify that QEMU runtime returns to version 1.0. The persistent ccache is retained for later builds."

    restore_component_code_version
    run_make_capture "$cleanup_build_log" buildroot-refresh
    run_make_capture "$cleanup_run_log" buildroot-run
    snapshot_runtime buildroot "$cleanup_prefix"
    runtime_log=$(step_file "$cleanup_prefix" runtime-serial.log)
    assert_component_version "$runtime_log" "1.0"
    record_result "cleanup_component_code_version" "1.0"
    record_result "cleanup_runtime_version" "1.0"
    record_result "cleanup_result" "pass"
    temporary_build_state=0
    log_info "Cleanup complete [kernel_lab15ctl.c version=1.0] [runtime version=1.0] [ccache retained=/ccache]"
}

# Cold Yocto scenario: clear build/download/sstate data, then rebuild and boot.
run_yocto_cold()
{
    local test_id="L15-YO-COLD-01"
    local reset_log
    local build_log
    local run_log
    local runtime_log
    local executed

    reset_log=$(step_file "$test_id" reset.log)
    build_log=$(step_file "$test_id" build.log)
    run_log=$(step_file "$test_id" run.log)
    runtime_log=$(step_file "$test_id" runtime-serial.log)

    print_test_header \
        "$test_id" \
        "Yocto cold build without active build state or local sstate" \
        "What BitBake must do when the active build tree, download cache and local shared-state cache are all cleared." \
        "The pinned Poky checkout in /work is retained. /build, /downloads and /sstate will be emptied before BitBake starts." \
        "Clear those three state locations, run the normal Kas and BitBake image build, then boot the exported image in QEMU." \
        "Local sstate hits must be zero, sstate misses must be non-zero, build tasks must execute and runtime must report component version 1.0."

    ensure_component_code_version "1.0"
    run_make_capture "$reset_log" yocto-reset
    run_make_capture "$build_log" yocto-build
    record_test_result "$test_id" "build_seconds" "$last_elapsed_seconds"
    record_yocto_summary "$test_id" "$build_log"

    if (( sstate_local != 0 || sstate_missed == 0 )); then
        log_error "Yocto cold scenario did not show an empty local sstate cache [local=$sstate_local] [missed=$sstate_missed]"
        return 1
    fi

    run_make_capture "$run_log" yocto-run
    snapshot_runtime yocto "$test_id"
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$test_id" "component_code_version" "1.0"
    record_test_result "$test_id" "runtime_version" "1.0"
    executed=$((tasks_attempted - tasks_not_rerun))

    print_test_pass \
        "$test_id" \
        "BitBake reported local sstate hits $sstate_local, sstate misses $sstate_missed and $executed executed tasks. Runtime reported version 1.0." \
        "The image was rebuilt without reusable active build state or local sstate output."
}

# Incremental Yocto scenario: establish current state, then repeat the same build.
run_yocto_incremental()
{
    local setup_id="L15-YO-INC-00"
    local test_id="L15-YO-INC-01"
    local setup_build_log
    local build_log
    local run_log
    local runtime_log
    local executed

    setup_build_log=$(step_file "$setup_id" build.log)
    build_log=$(step_file "$test_id" build.log)
    run_log=$(step_file "$test_id" run.log)
    runtime_log=$(step_file "$test_id" runtime-serial.log)

    print_test_header \
        "$setup_id" \
        "Prepare current BitBake build state" \
        "Create a controlled active build tree before measuring an identical second build." \
        "The repository copy of kernel_lab15ctl.c contains COMPONENT_VERSION 1.0. Existing /build and /sstate contents may come from earlier Lab 15 exercises." \
        "Run the normal Yocto image build once so BitBake evaluates the current metadata and component source-code inputs and leaves /build current." \
        "The setup build must complete successfully and leave active task state matching the current repository."

    ensure_component_code_version "1.0"
    run_make_capture "$setup_build_log" yocto-build
    record_test_result "$setup_id" "component_code_version" "1.0"
    print_test_pass \
        "$setup_id" \
        "The normal Yocto image build completed with kernel_lab15ctl.c at COMPONENT_VERSION 1.0." \
        "The next test measures reuse from the active BitBake build tree rather than unknown state."

    print_test_header \
        "$test_id" \
        "Repeat an identical Yocto build with the active build tree retained" \
        "Determine whether BitBake can satisfy an unchanged build from current task state without rerunning work or restoring outputs from local sstate." \
        "The previous build completed successfully. Source, metadata and configuration are unchanged, and the same /build tree remains present." \
        "Run the same Yocto image build again, inspect the BitBake task and sstate summaries, then boot the image in QEMU." \
        "All attempted tasks should already be current, Wanted should be 0, Current should be non-zero and runtime must remain version 1.0."

    run_make_capture "$build_log" yocto-build
    record_test_result "$test_id" "build_seconds" "$last_elapsed_seconds"
    record_yocto_summary "$test_id" "$build_log"

    if (( tasks_attempted != tasks_not_rerun || sstate_wanted != 0 || sstate_current == 0 )); then
        log_error "Yocto unchanged scenario did not remain fully current"
        return 1
    fi

    run_make_capture "$run_log" yocto-run
    snapshot_runtime yocto "$test_id"
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$test_id" "component_code_version" "1.0"
    record_test_result "$test_id" "runtime_version" "1.0"
    executed=$((tasks_attempted - tasks_not_rerun))

    print_test_pass \
        "$test_id" \
        "BitBake executed $executed tasks, reported Wanted $sstate_wanted and Current $sstate_current, and runtime remained version 1.0." \
        "The retained active build state already satisfied the unchanged build. This is different from restoring output from sstate."
}

# Yocto component-code scenario: edit one recipe input and verify automatic invalidation.
run_yocto_source_change()
{
    local baseline_id="L15-YO-CODE-01"
    local changed_id="L15-YO-CODE-02"
    local restore_id="L15-YO-CODE-03"
    local baseline_build_log
    local baseline_run_log
    local changed_build_log
    local changed_run_log
    local restore_build_log
    local restore_run_log
    local runtime_log
    local executed

    baseline_build_log=$(step_file "$baseline_id" build.log)
    baseline_run_log=$(step_file "$baseline_id" run.log)
    changed_build_log=$(step_file "$changed_id" build.log)
    changed_run_log=$(step_file "$changed_id" run.log)
    restore_build_log=$(step_file "$restore_id" build.log)
    restore_run_log=$(step_file "$restore_id" run.log)

    print_test_header \
        "$baseline_id" \
        "Establish the Yocto component-code and runtime baseline" \
        "Prove that the current BitBake image contains a component built from kernel_lab15ctl.c with COMPONENT_VERSION 1.0 before editing that C file." \
        "The repository copy of kernel_lab15ctl.c must contain COMPONENT_VERSION 1.0. The active Yocto build tree may contain reusable state from earlier exercises." \
        "Run the normal Yocto image build, boot it in QEMU and read the version reported by the target program." \
        "kernel_lab15ctl.c must contain COMPONENT_VERSION 1.0 and the booted target program must report runtime version 1.0."

    ensure_component_code_version "1.0"
    run_make_capture "$baseline_build_log" yocto-build
    run_make_capture "$baseline_run_log" yocto-run
    snapshot_runtime yocto "$baseline_id"
    runtime_log=$(step_file "$baseline_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$baseline_id" "component_code_version" "1.0"
    record_test_result "$baseline_id" "runtime_version" "1.0"
    print_test_pass \
        "$baseline_id" \
        "The normal Yocto build completed and the QEMU target reported component version 1.0." \
        "The code-change test starts from a known state where kernel_lab15ctl.c and the target runtime both represent version 1.0."

    change_component_code_version

    print_test_header \
        "$changed_id" \
        "Edit kernel_lab15ctl.c and rebuild without cleaning the Yocto recipe" \
        "Determine whether BitBake detects the edit to kernel_lab15ctl.c as a changed recipe input and automatically invalidates the affected task work." \
        "The repository copy of kernel_lab15ctl.c now contains COMPONENT_VERSION 1.1. The active build tree was previously current for the version 1.0 file and has not been cleaned." \
        "Run the normal Yocto image build without a clean command, inspect which tasks rerun, boot the image and read the component version." \
        "At least one task must rerun and the booted target must report runtime version 1.1, showing that the edit to kernel_lab15ctl.c invalidated affected work."

    run_make_capture "$changed_build_log" yocto-build
    record_test_result "$changed_id" "build_seconds" "$last_elapsed_seconds"
    record_yocto_summary "$changed_id" "$changed_build_log"
    if (( tasks_attempted == tasks_not_rerun )); then
        log_error "Yocto component-code scenario did not invalidate any tasks"
        return 1
    fi

    run_make_capture "$changed_run_log" yocto-run
    snapshot_runtime yocto "$changed_id"
    runtime_log=$(step_file "$changed_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.1"
    record_test_result "$changed_id" "component_code_version" "1.1"
    record_test_result "$changed_id" "runtime_version" "1.1"
    executed=$((tasks_attempted - tasks_not_rerun))
    print_test_pass \
        "$changed_id" \
        "BitBake executed $executed tasks after kernel_lab15ctl.c was edited, and the QEMU target reported runtime version 1.1." \
        "BitBake's input signatures detected the edit to kernel_lab15ctl.c and invalidated affected work without an explicit recipe clean."

    print_test_header \
        "$restore_id" \
        "Restore kernel_lab15ctl.c to COMPONENT_VERSION 1.0 and verify BitBake follows the reverse edit" \
        "Return the repository C file and generated image to the documented baseline while confirming that restoring kernel_lab15ctl.c is also treated as a changed recipe input." \
        "The active Yocto image contains the version 1.1 binary. The saved backup of kernel_lab15ctl.c contains the original COMPONENT_VERSION 1.0 line." \
        "Restore the exact saved copy of kernel_lab15ctl.c, run the normal Yocto build again, boot the image and read the component version." \
        "The target must return to runtime version 1.0 and kernel_lab15ctl.c must remain restored for later exercises."

    restore_component_code_version
    run_make_capture "$restore_build_log" yocto-build
    run_make_capture "$restore_run_log" yocto-run
    snapshot_runtime yocto "$restore_id"
    runtime_log=$(step_file "$restore_id" runtime-serial.log)
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$restore_id" "component_code_version" "1.0"
    record_test_result "$restore_id" "runtime_version" "1.0"
    temporary_build_state=0
    print_test_pass \
        "$restore_id" \
        "kernel_lab15ctl.c contains COMPONENT_VERSION 1.0 again and the QEMU target reports runtime version 1.0." \
        "The scenario leaves the active Yocto image and kernel_lab15ctl.c at the normal version 1.0 baseline."
}

# Yocto sstate scenario: drop active /build and verify local cache restoration.
run_yocto_sstate()
{
    local setup_id="L15-YO-SSTATE-00"
    local test_id="L15-YO-SSTATE-01"
    local setup_build_log
    local rebuild_log
    local run_log
    local runtime_log
    local executed

    setup_build_log=$(step_file "$setup_id" build.log)
    rebuild_log=$(step_file "$test_id" build.log)
    run_log=$(step_file "$test_id" run.log)
    runtime_log=$(step_file "$test_id" runtime-serial.log)

    print_test_header \
        "$setup_id" \
        "Populate current Yocto build state and local sstate" \
        "Ensure the shared-state cache contains reusable task output before the active build tree is removed." \
        "The repository copy of kernel_lab15ctl.c contains COMPONENT_VERSION 1.0. Existing cache contents may come from previous runs and are allowed to be reused while establishing the setup state." \
        "Run the normal Yocto image build once and retain /downloads and /sstate." \
        "The build must complete successfully so matching task output is available for the restoration test."

    ensure_component_code_version "1.0"
    run_make_capture "$setup_build_log" yocto-build
    record_test_result "$setup_id" "component_code_version" "1.0"
    print_test_pass \
        "$setup_id" \
        "The normal Yocto image build completed and local sstate was retained." \
        "The next test can remove only active /build state while preserving reusable shared-state output."

    print_test_header \
        "$test_id" \
        "Rebuild with a fresh active build tree and retained local sstate" \
        "Determine whether BitBake can restore reusable task output from /sstate after the active /build tree has been removed." \
        "A successful image build has populated local sstate. The test will clear only /build while retaining /work, /downloads and /sstate." \
        "Clear the active build tree, rebuild the same image, inspect Wanted, Local and Current counters, then boot the image in QEMU." \
        "Wanted and Local must be non-zero, Current must be 0, and the rebuilt image must boot with component version 1.0."

    run_make_capture "$rebuild_log" yocto-rebuild
    record_test_result "$test_id" "build_seconds" "$last_elapsed_seconds"
    record_yocto_summary "$test_id" "$rebuild_log"

    if (( sstate_wanted == 0 || sstate_local == 0 || sstate_current != 0 )); then
        log_error "Yocto sstate scenario did not isolate local sstate restoration [wanted=$sstate_wanted] [local=$sstate_local] [current=$sstate_current]"
        return 1
    fi

    run_make_capture "$run_log" yocto-run
    snapshot_runtime yocto "$test_id"
    assert_component_version "$runtime_log" "1.0"
    record_test_result "$test_id" "component_code_version" "1.0"
    record_test_result "$test_id" "runtime_version" "1.0"
    executed=$((tasks_attempted - tasks_not_rerun))

    print_test_pass \
        "$test_id" \
        "BitBake reported Wanted $sstate_wanted, Local $sstate_local, Missed $sstate_missed, Current $sstate_current and $executed executed tasks. Runtime reported version 1.0." \
        "The fresh active build tree restored reusable outputs from local sstate rather than relying on Current task state."
}

case "$scenario" in
    buildroot-cold)
        prepare_scenario "$scenario" "L15-BR-COLD"
        run_buildroot_cold
        ;;
    buildroot-incremental)
        prepare_scenario "$scenario" "L15-BR-INC"
        run_buildroot_incremental
        ;;
    buildroot-code-change)
        prepare_scenario "$scenario" "L15-BR-CODE"
        run_buildroot_source_change
        ;;
    buildroot-ccache)
        prepare_scenario "$scenario" "L15-BR-CCACHE"
        run_buildroot_ccache
        ;;
    yocto-cold)
        prepare_scenario "$scenario" "L15-YO-COLD"
        run_yocto_cold
        ;;
    yocto-incremental)
        prepare_scenario "$scenario" "L15-YO-INC"
        run_yocto_incremental
        ;;
    yocto-code-change)
        prepare_scenario "$scenario" "L15-YO-CODE"
        run_yocto_source_change
        ;;
    yocto-sstate)
        prepare_scenario "$scenario" "L15-YO-SSTATE"
        run_yocto_sstate
        ;;
    *)
        log_error "Scenario [$scenario] is invalid"
        log_error "Expected [buildroot-cold|buildroot-incremental|buildroot-code-change|buildroot-ccache|yocto-cold|yocto-incremental|yocto-code-change|yocto-sstate]"
        exit 1
        ;;
esac

scenario_result=pass
print_scenario_summary
