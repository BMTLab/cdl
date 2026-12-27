#!/usr/bin/env bats

# Test the sandbox that sandbox_setup gives each test.
#
# What git starts, as a command of rebase --exec, inherits GIT_DIR,
# and a test that runs git would then write into that repository.

bats_require_minimum_version 1.11.0

load '../../helpers/test-helper'

#######################################
# Make the sandbox.
#######################################
function setup() {
  sandbox_setup
}

# Regression: a test run by rebase --exec set core.bare and added a branch in the real repository.
@test "git in a test stays in its own folder, whatever repository the caller names" {
  local caller

  # Arrange: GIT_DIR names a repository of the caller, as under rebase --exec.
  if ! command -v git >/dev/null; then
    skip 'git is not installed'
  fi

  caller="${BATS_TEST_TMPDIR}/caller"
  git init --quiet "${caller}"
  export GIT_DIR="${caller}/.git"

  # Act
  sandbox_setup
  git init --quiet "${HOME}/repository"

  # Assert
  if [[ ! -d "${HOME}/repository/.git" ]]; then
    fail_with_report 'git init left its folder for the repository of the caller'
  fi
}
