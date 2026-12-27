#!/usr/bin/env bats

# Test the cd that runs cdl, which CDL_REPLACE_CD=1 brings before sourcing.
#
# On a terminal it has the options, files and listing of cdl,
# and so it does wherever an option only cdl knows asks for it.
# Elsewhere, as in a command substitution, cd stays the shell's own,
# and so do the options cdl does not know and the two-word cd of zsh.

bats_require_minimum_version 1.11.0

load '../../helpers/test-helper'

#######################################
# Make the sandbox and a folder with a file, and let cdl replace cd.
#
# Globals:
#   CDL_REPLACE_CD, CDL_COLOR, CDL_HEADER: Exported for a cd without colors and header.
#   NOTES_DIRECTORY: Set to the folder.
#   CDL_TEST_DIRECTORY: Exported with the same folder, for the shell under test.
#######################################
function setup() {
  sandbox_setup
  require_gnu_compatible_ls

  export CDL_REPLACE_CD=1 CDL_COLOR=never CDL_HEADER=never
  NOTES_DIRECTORY="$(make_directory 'notes')"
  make_entries "${NOTES_DIRECTORY}" 'todo.txt'
  export CDL_TEST_DIRECTORY="${NOTES_DIRECTORY}"
}

#######################################
# Skip the test unless the shell under test is zsh.
#######################################
function only_in_zsh() {
  if [[ "${CDL_SHELL_KIND}" != 'zsh' ]]; then
    skip 'a form of the cd of zsh'
  fi
}

# region cd as cdl

@test "on a terminal, cd enters the directory and lists it, as cdl does" {
  # Arrange: no fixtures needed.

  # Act
  run --separate-stderr in_terminal 'cd "${CDL_TEST_DIRECTORY}" && printf "%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output "$(listing_row 0 'todo.txt')"$'\n'"${NOTES_DIRECTORY}"
}

@test "on a terminal, cd takes a file, enters its directory and marks it" {
  # Arrange: no fixtures needed.

  # Act
  run --separate-stderr in_terminal \
    'cd "${CDL_TEST_DIRECTORY}/todo.txt" && printf "%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output "$(marked_row 0 'todo.txt')"$'\n'"${NOTES_DIRECTORY}"
}

@test "an option only cdl knows takes cd to cdl, even into a pipe" {
  local cdl_version

  # Arrange
  cdl_version="$(in_shell 'cdl --version')"

  # Act
  run --separate-stderr in_shell 'cd --version | cat'

  # Assert
  assert_success
  assert_output "${cdl_version}"
}

@test "without CDL_REPLACE_CD, cd on a terminal is the shell's own and lists nothing" {
  # Arrange
  unset CDL_REPLACE_CD

  # Act
  run --separate-stderr in_terminal 'cd "${CDL_TEST_DIRECTORY}" && printf "%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output "${NOTES_DIRECTORY}"
}

@test "CDL_REPLACE_CD=0 in a running shell gives cd back to the shell" {
  # Arrange: cdl.sh replaces cd; the snippet takes it back.

  # Act
  run --separate-stderr in_terminal \
    'CDL_REPLACE_CD=0; cd "${CDL_TEST_DIRECTORY}" && printf "%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output "${NOTES_DIRECTORY}"
}

# endregion cd as cdl

# region The shell's own cd

@test "off a terminal, cd is the shell's own, so a command substitution gets the bare path" {
  # Arrange: no fixtures needed.

  # Act
  run --separate-stderr in_shell 'path="$(cd "$1" && pwd)"; printf "[%s]\n" "${path}"' \
    "${NOTES_DIRECTORY}"

  # Assert
  assert_success
  assert_output "[${NOTES_DIRECTORY}]"
}

@test "an option only the shell's cd knows goes to it, and a terminal still gets the listing" {
  local physical_directory

  # Arrange:
  # -LP is no option of cdl; bash and zsh take it, and the last letter wins,
  # so the path comes out physical.
  physical_directory="$(builtin cd -P "${NOTES_DIRECTORY}" && pwd)"

  # Act
  run --separate-stderr in_terminal 'cd -LP "${CDL_TEST_DIRECTORY}" && printf "%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output "$(listing_row 0 'todo.txt')"$'\n'"${physical_directory}"
}

@test "in zsh, cd -0 still takes a place in the directory stack, and lists it" {
  # Arrange
  only_in_zsh

  # Act:
  # the stack holds the notes, then HOME, where the shell started;
  # -0 counts from the right, so it names HOME.
  run --separate-stderr in_terminal \
    'pushd -q "${CDL_TEST_DIRECTORY}" && cd -0 && printf "pwd=%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output_contains 'notes'
  assert_output_contains "pwd=${HOME}"
}

@test "in zsh, cd old new still puts new in place of old in the path" {
  # Arrange
  only_in_zsh
  make_entries "$(make_directory 'alpha')" 'docs/'
  make_entries "$(make_directory 'beta')" 'docs/'
  export CDL_TEST_DIRECTORY="${HOME}/alpha/docs"

  # Act
  run --separate-stderr in_terminal \
    'builtin cd "${CDL_TEST_DIRECTORY}" && cd alpha beta && printf "pwd=%s\n" "${PWD}"'

  # Assert
  assert_success
  assert_output_contains "pwd=${HOME}/beta/docs"
}

# endregion The shell's own cd
