#!/usr/bin/env bash

# Start again the jobs of a CI run that GitHub never gave a runner.
#
# Usage: tools/ci/rerun-lost-jobs.sh RUN_ID
#   GH_TOKEN=... tools/ci/rerun-lost-jobs.sh 49904605519
# Effects: starts a new attempt of the run, through gh, for its lost jobs alone;
#   it changes nothing where a job failed by itself, where a newer run
#   of the branch exists, or where the run had its last attempt.
#   It needs the network, and has no way to run without a change.
# Dependencies: gh.
# Settings: GH_TOKEN, which gh reads.
# Exit codes: 0 success, also where there is nothing to start again,
#   100 RERUN_ERR_USAGE: no ID of a run, or more than one argument,
#   101 RERUN_ERR_GITHUB: gh could not read the run or start it again,
#   109 RERUN_ERR_INTERNAL: a bug in this script.
# See: .github/workflows/ci-rerun.yml.
#
# How it works:
#   GitHub cancels a job that gets no runner in 15 minutes, and the run then fails,
#   though no test failed: at times, GitHub has too few macOS runners.
#   Such a job has the conclusion "cancelled" and the runner 0.
#   A job that a newer push cancels may have no runner either,
#   but its run then ends with "cancelled", never with "failure".
#   A new attempt of an old run would join its concurrency group
#   and cancel the newer run there, so only the newest run of a branch starts again.
#   A fork may have a branch of the same name: its newer run also keeps
#   the older one as it is, though neither would cancel the other.
#
# Version: 1.0.0

readonly RERUN_ERR_USAGE=100
readonly RERUN_ERR_GITHUB=101
readonly RERUN_ERR_INTERNAL=109

# Each attempt waits up to 15 minutes for a runner, so five of them cover over an hour.
readonly RERUN_MAX_ATTEMPTS=5
readonly RERUN_WORKFLOW='ci-main.yml'

# The attempt of a run, its conclusion and its branch; a branch name holds no space.
# The conclusion of a run that goes on is null, as where a person has started it again.
readonly RERUN_FACTS_FILTER='"\(.run_attempt) \(.conclusion) \(.head_branch)"'
# How many jobs of the last attempt got no runner, and how many failed otherwise.
readonly RERUN_JOBS_FILTER='
  def is_lost: .conclusion == "cancelled" and .runner_id == 0;
  def is_fine: .conclusion == "success" or .conclusion == "skipped" or .conclusion == "neutral";
  "\([.jobs[] | select(is_lost)] | length) \([.jobs[] | select((is_lost or is_fine) | not)] | length)"
'

readonly CI_SCRIPT_NAME='Rerun'
# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# region Helpers

#######################################
# End a run that failed where no code planned it: the ERR trap calls it.
# It passes on unchanged a code that main returns, the 141 of a closed pipe,
# and every code of the block of this tool, which a helper has reported.
#
# Arguments:
#   1: The status of the failed command.
#   2: Its line.
#   3: The command.
#######################################
function __internal_error() {
  # In the guard, FUNCNAME holds only this function and the top level:
  # the command that failed there is main, which returned its code.
  if ((${#FUNCNAME[@]} == 2 || $1 == 141 || $1 / 10 == RERUN_ERR_INTERNAL / 10)); then
    exit "$1"
  fi

  ci_error "internal error at line $2 (status $1): $3" "${RERUN_ERR_INTERNAL}" || exit
}

#######################################
# Ask GitHub a question through gh.
#
# Arguments:
#   $@: The arguments of gh.
#
# Outputs:
#   The answer to stdout.
#
# Returns:
#   0 with an answer; RERUN_ERR_GITHUB otherwise.
#######################################
function ask_github() {
  local answer

  if ! answer="$(gh "$@")"; then
    ci_error "gh $1 $2 failed: read its message above" "${RERUN_ERR_GITHUB}" || return
  fi

  printf '%s\n' "${answer}"
}

#######################################
# Say why a run must not start again.
#
# Arguments:
#   1: Conclusion of the run.
#   2: Its attempt, from 1.
#   3: How many of its jobs got no runner.
#   4: How many of its jobs failed otherwise.
#
# Outputs:
#   The reason to stdout; nothing where the run may start again.
#######################################
function reason_to_stop() {
  local -r conclusion="$1"
  local -ir attempt="$2"
  local -ir lost_count="$3"
  local -ir failed_count="$4"

  if [[ "${conclusion}" == 'null' ]]; then
    printf 'it goes on\n'
  elif [[ "${conclusion}" != 'failure' ]]; then
    printf 'the run ended with %s\n' "${conclusion}"
  elif ((failed_count > 0)); then
    printf '%d job(s) failed by themselves\n' "${failed_count}"
  elif ((lost_count == 0)); then
    printf 'each job got a runner\n'
  elif ((attempt >= RERUN_MAX_ATTEMPTS)); then
    printf '%d job(s) got no runner in %d attempts\n' "${lost_count}" "${attempt}"
  fi
}

# endregion Helpers

# region Entry point

#######################################
# Start the lost jobs of a run again, where that can help.
#
# Arguments:
#   1: ID of the run.
#
# Outputs:
#   What it did, or why it did nothing, to stdout.
#
# Returns:
#   0 on success; RERUN_ERR_USAGE or RERUN_ERR_GITHUB otherwise.
#######################################
function main() {
  local -r run_id="${1-}"
  local run_path
  local facts
  local job_counts
  local attempt
  local conclusion
  local branch
  local lost_count
  local failed_count
  local reason
  local newest_id

  # In en_US.UTF-8, [0-9] would also match a digit that arithmetic cannot read,
  # such as a superscript two.
  if (($# != 1)) || [[ ! "${run_id}" =~ ^[[:digit:]]+$ ]]; then
    ci_error "give the ID of one run, not '$*'" "${RERUN_ERR_USAGE}" || return
  fi

  run_path="repos/{owner}/{repo}/actions/runs/${run_id}"
  facts="$(ask_github api "${run_path}" --jq "${RERUN_FACTS_FILTER}")"
  job_counts="$(ask_github api "${run_path}/jobs?per_page=100" --jq "${RERUN_JOBS_FILTER}")"
  read -r attempt conclusion branch <<<"${facts}"
  read -r lost_count failed_count <<<"${job_counts}"

  # The numbers reach arithmetic only as plain digits.
  if [[ ! "${attempt} ${lost_count} ${failed_count}" =~ ^[[:digit:]]+\ [[:digit:]]+\ [[:digit:]]+$ ]]; then
    ci_error "gh gave no facts of run ${run_id}: '${facts}', '${job_counts}'" \
      "${RERUN_ERR_GITHUB}" || return
  fi

  reason="$(reason_to_stop "${conclusion}" "${attempt}" "${lost_count}" "${failed_count}")"

  if [[ -n "${reason}" ]]; then
    printf 'run %s stays as it is: %s\n' "${run_id}" "${reason}"

    return 0
  fi

  newest_id="$(ask_github run list --workflow "${RERUN_WORKFLOW}" --branch "${branch}" \
    --limit 1 --json databaseId --jq '.[0].databaseId')"

  if [[ ! "${newest_id}" =~ ^[[:digit:]]+$ ]]; then
    ci_error "gh found no run of ${branch}, not even ${run_id}" "${RERUN_ERR_GITHUB}" || return
  fi

  if [[ "${newest_id}" != "${run_id}" ]]; then
    printf 'run %s stays as it is: run %s of %s is newer\n' "${run_id}" "${newest_id}" "${branch}"

    return 0
  fi

  ask_github run rerun "${run_id}" --failed >/dev/null
  printf 'run %s starts again: %d job(s) got no runner in attempt %d of %d\n' \
    "${run_id}" "${lost_count}" "${attempt}" "${RERUN_MAX_ATTEMPTS}"
}

# endregion Entry point

# region Execution guard

# Tests may source this file for its functions; run as a program, it runs main.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -o errexit -o nounset -o pipefail -o errtrace
  # The bash 3.2 of macOS has no inherit_errexit.
  shopt -s inherit_errexit 2>/dev/null || true
  trap '__internal_error "$?" "${LINENO}" "${BASH_COMMAND}"' ERR
  # At Ctrl+C, the script ends by the signal itself, so that a loop of bash around it ends too:
  # after an exit with 130, that loop would start its next pass.
  trap 'trap - INT; kill -INT "$$"' INT
  trap 'exit 143' TERM

  main "$@"
fi

# endregion Execution guard

### End
