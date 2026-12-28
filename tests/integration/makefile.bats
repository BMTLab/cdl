#!/usr/bin/env bats

# Test what the targets of the Makefile print.

bats_require_minimum_version 1.11.0

load '../helpers/test-helper'

@test "make help writes no color into a pipe" {
  # Arrange: an environment that asks neither for color nor against it,
  # without the word of an outer make on its terminal.

  # Act
  run --separate-stderr env -u NO_COLOR -u MAKE_TERMOUT -u MAKE_TERMERR make -C "${CDL_ROOT}" help

  # Assert
  assert_success
  [[ -n "${output}" && "${output}" != *$'\e'* ]]
}

# Regression: a make on a terminal handed its word on the terminal to a nested one in a pipe.
@test "a make that another make starts in a pipe writes no color" {
  # Arrange: an outer make whose variable says that it has a terminal.
  local -r outer="${BATS_TEST_TMPDIR}/outer.mk"

  printf 'include Makefile\nnested:\n\t@$(MAKE) help\n' >"${outer}"

  # Act
  run --separate-stderr env -u NO_COLOR MAKE_TERMOUT=true make -C "${CDL_ROOT}" -f "${outer}" nested

  # Assert
  assert_success
  [[ -n "${output}" && "${output}" != *$'\e'* ]]
}
