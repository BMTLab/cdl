#!/usr/bin/env bats

# Test which runs of CI rerun-lost-jobs.sh starts again, and which it leaves.
#
# A stand-in answers for gh, so no test reaches GitHub or starts a run there.

bats_require_minimum_version 1.11.0

load '../helpers/test-helper'

# region Helpers

# The jobs of a run as the API of GitHub lists them, each by its conclusion and its runner.
readonly PASSED_JOB='{"conclusion": "success", "runner_id": 1000002285}'
readonly NEUTRAL_JOB='{"conclusion": "neutral", "runner_id": 1000002285}'
readonly SKIPPED_JOB='{"conclusion": "skipped", "runner_id": null}'
readonly LOST_JOB='{"conclusion": "cancelled", "runner_id": 0}'
readonly STOPPED_JOB='{"conclusion": "cancelled", "runner_id": 1000002094}'
readonly FAILED_JOB='{"conclusion": "failure", "runner_id": 1000002048}'

#######################################
# Stand in for gh: answer for run 7 of main, and note each call.
#
# Arguments:
#   $@: The arguments of gh.
#
# Globals:
#   GH_CALLS (read): the file that gets a line for each call.
#   RUN_JSON, JOBS_JSON, NEWEST_RUN (read): what GitHub knows.
#
# Returns:
#   0 with an answer; 1 for a call that the script should not make.
#######################################
# shellcheck disable=SC2329 # The script under test calls it, through export -f.
function gh() {
  printf '%s\n' "$*" >>"${GH_CALLS}"

  case "$1 $2" in
    'api repos/{owner}/{repo}/actions/runs/7') jq -r "$4" <<<"${RUN_JSON}" ;;
    'api repos/{owner}/{repo}/actions/runs/7/jobs?per_page=100') jq -r "$4" <<<"${JOBS_JSON}" ;;
    'run list')
      # Only the newest run of the same workflow and branch counts.
      [[ "$*" == 'run list --workflow ci-main.yml --branch main --limit 1 '* ]] || return 1
      printf '%s\n' "${NEWEST_RUN}"
      ;;
    'run rerun') ;;
    *) return 1 ;;
  esac
}

#######################################
# Run rerun-lost-jobs.sh on run 7, with the stand-in of gh.
#
# Arguments:
#   1: Conclusion of the run, as JSON.
#   2: Its attempt.
#   3: Its jobs, as JSON objects with a comma between them.
#   4: The newest run of the branch, 7 by default; empty where gh finds none.
#######################################
function rerun_run_seven() {
  export GH_CALLS="${BATS_TEST_TMPDIR}/gh-calls"
  export RUN_JSON="{\"conclusion\": $1, \"run_attempt\": $2, \"head_branch\": \"main\"}"
  export JOBS_JSON="{\"jobs\": [$3]}"
  export NEWEST_RUN="${4-7}"
  export -f gh

  run --separate-stderr "${CDL_ROOT}/tools/ci/rerun-lost-jobs.sh" 7
}

# endregion Helpers

# region Choice of the runs

#######################################
# Check that a run whose jobs got no runner starts again.
#
# Arguments:
#   1: Attempt of the run.
#   2: Its jobs.
#######################################
function a_run_with_lost_jobs_starts_again() {
  # Arrange: the run is the input.

  # Act
  rerun_run_seven '"failure"' "$1" "$2"

  # Assert
  assert_success
  assert_output "run 7 starts again: 1 job(s) got no runner in attempt $1 of 5"
  assert_equal "$(tail -n 1 "${GH_CALLS}")" 'run rerun 7 --failed' 'the last call of gh'
}

bats_test_function \
  --description 'rerun-lost-jobs.sh starts a run again when one of its jobs got no runner' \
  -- a_run_with_lost_jobs_starts_again 1 "${PASSED_JOB}, ${LOST_JOB}, ${SKIPPED_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh starts a run again after its fourth attempt' \
  -- a_run_with_lost_jobs_starts_again 4 "${LOST_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh starts a run again beside a job with a neutral end' \
  -- a_run_with_lost_jobs_starts_again 1 "${NEUTRAL_JOB}, ${LOST_JOB}"

#######################################
# Check that a run stays as it is, with its reason.
#
# Arguments:
#   1: The reason.
#   $@: The arguments of rerun_run_seven.
#######################################
function a_run_stays_as_it_is() {
  # Arrange
  local -r reason="$1"
  shift

  # Act
  rerun_run_seven "$@"

  # Assert
  assert_success
  assert_output "run 7 stays as it is: ${reason}"
  run grep -c '^run rerun' "${GH_CALLS}"
  assert_output '0'
}

bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run where a job failed by itself' \
  -- a_run_stays_as_it_is '1 job(s) failed by themselves' '"failure"' 1 "${LOST_JOB}, ${FAILED_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run whose cancelled job had a runner' \
  -- a_run_stays_as_it_is '1 job(s) failed by themselves' '"failure"' 1 "${LOST_JOB}, ${STOPPED_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run that failed with no job to blame' \
  -- a_run_stays_as_it_is 'each job got a runner' '"failure"' 1 "${PASSED_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run that a newer push cancelled' \
  -- a_run_stays_as_it_is 'the run ended with cancelled' '"cancelled"' 1 "${LOST_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run that a person has started again' \
  -- a_run_stays_as_it_is 'it goes on' null 2 "${LOST_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run after its fifth attempt' \
  -- a_run_stays_as_it_is '1 job(s) got no runner in 5 attempts' '"failure"' 5 "${LOST_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh leaves a run whose branch has a newer one' \
  -- a_run_stays_as_it_is 'run 8 of main is newer' '"failure"' 1 "${LOST_JOB}" 8

# endregion Choice of the runs

# region Errors

#######################################
# Check that rerun-lost-jobs.sh refuses a wrong command line with its usage code.
#
# Arguments:
#   $@: The command line.
#######################################
function a_wrong_command_line_of_rerun_ends_with_usage() {
  # Arrange:
  # a gh that fails, so that a line which passes the check asks nobody,
  # and a locale in which [0-9] of a regular expression also matches a superscript two.
  # shellcheck disable=SC2329 # The script under test calls it, through export -f.
  function gh() { return 1; }
  export -f gh
  export LC_ALL='en_US.UTF-8'

  # Act
  run --separate-stderr "${CDL_ROOT}/tools/ci/rerun-lost-jobs.sh" "$@"

  # Assert
  assert_failure 100
  assert_stderr_contains 'give the ID of one run'
}

bats_test_function \
  --description 'rerun-lost-jobs.sh without a run ends with RERUN_ERR_USAGE' \
  -- a_wrong_command_line_of_rerun_ends_with_usage
bats_test_function \
  --description 'rerun-lost-jobs.sh with a word for a run ends with RERUN_ERR_USAGE' \
  -- a_wrong_command_line_of_rerun_ends_with_usage last
bats_test_function \
  --description 'rerun-lost-jobs.sh with a superscript two for a run ends with RERUN_ERR_USAGE' \
  -- a_wrong_command_line_of_rerun_ends_with_usage $'\xc2\xb2'
bats_test_function \
  --description 'rerun-lost-jobs.sh with two runs ends with RERUN_ERR_USAGE' \
  -- a_wrong_command_line_of_rerun_ends_with_usage 7 8

# Regression: the script ended with an exit of 130, and the loop started its next pass.
@test "Ctrl+C ends rerun-lost-jobs.sh and the loop of bash around it" {
  # Arrange: a gh during which the user presses Ctrl+C.
  # shellcheck disable=SC2329 # The script under test calls it, through export -f.
  function gh() { kill -INT 0; }
  export -f gh

  # Act:
  # the loop has a session of its own, so the signal stays away from bats,
  # which may run with SIGINT ignored, where no bash that it starts could trap it.
  # macOS has neither setsid nor the --default-signal of GNU env, so perl does both.
  run --separate-stderr \
    perl -MPOSIX -e '$SIG{INT} = "DEFAULT"; setsid() > 0 or die "no session: $!"; exec @ARGV' \
    bash -c 'for pass in 1 2; do "$1" 7; printf "after pass %s\n" "${pass}"; done' _ \
    "${CDL_ROOT}/tools/ci/rerun-lost-jobs.sh"

  # Assert
  assert_failure 130
  assert_output ''
}

@test "rerun-lost-jobs.sh ends with RERUN_ERR_GITHUB when gh fails" {
  # Arrange
  function gh() { return 1; }
  export -f gh

  # Act
  run --separate-stderr "${CDL_ROOT}/tools/ci/rerun-lost-jobs.sh" 7

  # Assert
  assert_failure 101
  assert_stderr_contains 'gh api repos/{owner}/{repo}/actions/runs/7 failed'
}

#######################################
# Check that an answer of gh without its facts ends with RERUN_ERR_GITHUB, and starts nothing.
#
# Arguments:
#   $@: The arguments of rerun_run_seven.
#######################################
function an_answer_without_facts_ends_with_github() {
  # Arrange: a locale in which [0-9] of a regular expression also matches a superscript two.
  export LC_ALL='en_US.UTF-8'

  # Act
  rerun_run_seven "$@"

  # Assert
  assert_failure 101
  assert_stderr_contains 'gh '
  run grep -c '^run rerun' "${GH_CALLS}"
  assert_output '0'
}

bats_test_function \
  --description 'rerun-lost-jobs.sh ends with RERUN_ERR_GITHUB when the attempt is missing' \
  -- an_answer_without_facts_ends_with_github '"failure"' null "${LOST_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh ends with RERUN_ERR_GITHUB when the branch has no run' \
  -- an_answer_without_facts_ends_with_github '"failure"' 1 "${LOST_JOB}" ''
bats_test_function \
  --description 'rerun-lost-jobs.sh ends with RERUN_ERR_GITHUB when the attempt is a superscript two' \
  -- an_answer_without_facts_ends_with_github '"failure"' $'"\xc2\xb2"' "${LOST_JOB}"
bats_test_function \
  --description 'rerun-lost-jobs.sh ends with RERUN_ERR_GITHUB when the newest run is a superscript two' \
  -- an_answer_without_facts_ends_with_github '"failure"' 1 "${LOST_JOB}" $'\xc2\xb2'

# endregion Errors

### End
