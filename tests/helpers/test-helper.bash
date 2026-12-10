#!/usr/bin/env bash

# Load what every test needs: the paths, the shell under test, the helpers.
#
# Every test file loads it, from as many folders up as the test lies below tests/:
#   load '../../helpers/test-helper'
# It resolves the project paths and the shell under test,
# then loads the focused helper modules:
#   - sandbox.bash:     a hermetic environment for each test;
#   - shells.bash:      run cdl inside the shell under test;
#   - assertions.bash:  assertions that explain their failures;
#   - fixtures.bash:    directory trees and canned `ls -l` lines;
#   - screen.bash:      strip escapes, count screen cells, find columns;
#   - fakes.bash:       stand-in ls, gls and awk binaries on PATH.
# The shell under test comes from CDL_TEST_SHELL:
# 'bash' (the default), 'zsh',
# or a path such as /bin/bash to test the bash 3.2 of macOS.

__CDL_HELPERS_DIRECTORY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

# The root lies two folders above this file, whatever the depth of the test that loads it,
# which BATS_TEST_DIRNAME would follow.
# shellcheck disable=SC2034 # used by the modules and the tests
CDL_ROOT="$(cd "${__CDL_HELPERS_DIRECTORY}/../.." && pwd -P)"
CDL_SCRIPT="${CDL_ROOT}/cdl.sh"
export CDL_SCRIPT

CDL_SHELL_PATH="$(command -v "${CDL_TEST_SHELL:-bash}")" || {
  printf 'Shell under test not found: %s\n' "${CDL_TEST_SHELL:-bash}" >&2

  exit 1
}
case "${CDL_SHELL_PATH##*/}" in
  zsh*) CDL_SHELL_KIND='zsh' ;;
  *) CDL_SHELL_KIND='bash' ;;
esac

# shellcheck source=sandbox.bash
source "${__CDL_HELPERS_DIRECTORY}/sandbox.bash"
# shellcheck source=shells.bash
source "${__CDL_HELPERS_DIRECTORY}/shells.bash"
# shellcheck source=assertions.bash
source "${__CDL_HELPERS_DIRECTORY}/assertions.bash"
# shellcheck source=fixtures.bash
source "${__CDL_HELPERS_DIRECTORY}/fixtures.bash"
# shellcheck source=screen.bash
source "${__CDL_HELPERS_DIRECTORY}/screen.bash"
# shellcheck source=fakes.bash
source "${__CDL_HELPERS_DIRECTORY}/fakes.bash"

### End
