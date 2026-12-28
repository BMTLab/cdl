#!/usr/bin/env bats

# Test that a release is possible from the current tree.
#
# The release steps accept the version in cdl.sh,
# refuse anything else with their documented codes,
# and find the notes of the version in the CHANGELOG.

bats_require_minimum_version 1.11.0

load '../helpers/test-helper'

#######################################
# Name the release script and the version of cdl.
#
# Globals:
#   CDL_ROOT, CDL_SCRIPT: The repository and its cdl.sh.
#   RELEASE: Set to the path of the script.
#   VERSION: Set to the version in the card of cdl.sh.
#   GITHUB_ENV: Unset, so that the script writes into no file of a CI job.
#######################################
function setup() {
  RELEASE="${CDL_ROOT}/tools/ci/release.sh"
  VERSION="$(sed -n 's/^# Version: *//p' "${CDL_SCRIPT}")"
  unset GITHUB_ENV
}

# region Tag check

@test "the release check accepts the tag of the version in cdl.sh" {
  # Arrange: the version comes from the header of cdl.sh.

  # Act
  run --separate-stderr "${RELEASE}" check "v${VERSION}"

  # Assert
  assert_success
  assert_output "${VERSION}"
}

@test "the release check refuses a tag of another version with RELEASE_ERR_VERSION" {
  # Arrange: no fixtures needed.

  # Act
  run --separate-stderr "${RELEASE}" check 'v0.0.0'

  # Assert
  assert_failure 21
  assert_stderr_contains "the tag is v0.0.0, but cdl.sh says ${VERSION}"
}

@test "the release check exports VERSION under GitHub Actions" {
  # Arrange
  export GITHUB_ENV="${BATS_TEST_TMPDIR}/github-env"
  : >"${GITHUB_ENV}"

  # Act
  run --separate-stderr "${RELEASE}" check "v${VERSION}"

  # Assert
  assert_success
  assert_equal "$(<"${GITHUB_ENV}")" "VERSION=${VERSION}" 'GITHUB_ENV'
}

# endregion Tag check

# region Notes

@test "the release notes of the version in cdl.sh come from its CHANGELOG section" {
  local -r notes="${BATS_TEST_TMPDIR}/notes.md"

  # Arrange: the CHANGELOG of the repository is the input.

  # Act
  run --separate-stderr "${RELEASE}" notes "${VERSION}" "${notes}"

  # Assert:
  # the notes hold the text of the section, without its own heading or that of the next one.
  assert_success
  [[ -n "$(head -n 1 "${notes}")" ]]
  run grep -c '^### ' "${notes}"
  assert_success
  run grep '^## ' "${notes}"
  assert_equal "${status}" 1 'status of the search for a heading of a version'
}

@test "a version without a CHANGELOG section fails with RELEASE_ERR_NOTES" {
  local -r notes="${BATS_TEST_TMPDIR}/notes.md"

  # Arrange: no section of the CHANGELOG names 0.0.0.

  # Act
  run --separate-stderr "${RELEASE}" notes '0.0.0' "${notes}"

  # Assert
  assert_failure 22
  assert_stderr_contains 'CHANGELOG.md has no notes for 0.0.0'
}

# endregion Notes

# region Usage

@test "an unknown release step fails with RELEASE_ERR_USAGE" {
  # Arrange: no fixtures needed.

  # Act
  run --separate-stderr "${RELEASE}" deploy

  # Assert
  assert_failure 20
  assert_stderr_contains "unknown step 'deploy'"
}

# endregion Usage
