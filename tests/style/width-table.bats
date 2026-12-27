#!/usr/bin/env bats

# Test the width table inside cdl.sh against its generator.
#
# tools/gen-width-table.py makes the table from the Unicode data of Python,
# so it must match the generator and keep the order
# that the binary search of the formatter relies on.

bats_require_minimum_version 1.11.0

load '../helpers/test-helper'

# EXIT_UNICODE_MISMATCH of tools/gen-width-table.py:
# the file was generated from another Unicode version than this Python ships.
readonly UNICODE_MISMATCH=52

# The value is that of EXIT_FAILURE in tools/gen-width-table.py.
readonly GENERATOR_FAILURE=51

#######################################
# Generate the width table once per file.
# Without python3, it skips the tests.
#
# Globals:
#   CDL_ROOT: The repository.
#   GENERATOR: Exported with the path of the generator.
#   GENERATED_BLOCK: Exported with the path of the generated table.
#######################################
function setup_file() {
  if ! command -v python3 >/dev/null; then
    skip 'python3 is not installed'
  fi

  # The generator scans all of Unicode, so it runs once per file.
  export GENERATOR="${CDL_ROOT}/tools/gen-width-table.py"
  export GENERATED_BLOCK="${BATS_FILE_TMPDIR}/width-table"
  python3 "${GENERATOR}" >"${GENERATED_BLOCK}"
}

# region Helpers

#######################################
# Print the ranges of the generated table, one per line.
#
# Outputs:
#   "FIRST LAST CELLS" with decimal code points, in table order.
#######################################
function generated_ranges() {
  awk '
    # Return the value of a hexadecimal number in uppercase digits.
    function hex(digits,    value, i) {
      value = 0
      for (i = 1; i <= length(digits); i++)
        value = value * 16 + index("0123456789ABCDEF", substr(digits, i, 1)) - 1
      return value
    }
    /t = t "/ {
      sub(/^[^"]*"/, "")
      sub(/"$/, "")
      count = split($0, tokens, " ")
      for (i = 1; i <= count; i++) {
        split(tokens[i], parts, ":")
        if (split(parts[1], bounds, "-") == 1) bounds[2] = bounds[1]
        print hex(bounds[1]), hex(bounds[2]), parts[2]
      }
    }
  ' "${GENERATED_BLOCK}"
}

#######################################
# Print the cells the generated table gives a code point.
#
# Arguments:
#   1: Code point in hex, e.g. 4E00.
#######################################
function generated_cells() {
  local code

  code="$((16#$1))"

  generated_ranges | awk -v code="${code}" '
    $1 <= code && code <= $2 { print $3; found = 1; exit }
    END { if (!found) print 1 }
  '
}

# endregion Helpers

# region Agreement

@test "the width table in cdl.sh is what the generator produces" {
  # Arrange: the generator compares its block with the file.

  # Act
  run --separate-stderr python3 "${GENERATOR}" --check "${CDL_SCRIPT}"

  # Assert:
  # another Unicode version than this Python ships makes no verdict.
  if ((status == UNICODE_MISMATCH)); then
    skip "${stderr}"
  fi

  assert_success
}

# endregion Agreement

# region Content

@test "the generated ranges ascend without overlapping" {
  local disorder

  # Arrange: the binary search in cdl.sh needs this order.

  # Act
  run generated_ranges

  # Assert
  assert_success
  disorder="$(awk '
    $1 > $2 || $1 <= last { print "range " NR ": " $0 }
    { last = $2 }
  ' <<<"${output}")"
  assert_equal "${disorder}" '' 'ranges out of order'
}

#######################################
# Check the cells the generated table gives one character.
#
# Arguments:
#   1: Code point in hex.
#   2: Expected cells.
#######################################
function character_takes_cells() {
  local -r code="$1"
  local -r expected="$2"

  # Arrange: the generated table is the input.

  # Act
  run generated_cells "${code}"

  # Assert
  assert_success
  assert_output "${expected}"
}

# Samples: "code point|cells|description".
__CELL_SAMPLES=(
  '0041|1|a Latin letter'
  '0416|1|a Cyrillic letter'
  '0301|0|a combining acute accent'
  '05B4|0|a Hebrew point'
  '0E31|0|a Thai vowel sign'
  '00AD|1|the soft hyphen'
  '200D|0|the zero-width joiner'
  '1160|0|a Hangul medial vowel'
  '4E00|2|a CJK ideograph'
  'AC00|2|a Hangul syllable'
  'FF21|2|a fullwidth letter'
  'FF71|1|a halfwidth katakana'
  '1F389|2|an emoji'
)

for __sample in "${__CELL_SAMPLES[@]}"; do
  IFS='|' read -r __code __cells __description <<<"${__sample}"
  bats_test_function \
    --description "${__description} (U+${__code}) takes ${__cells} cell(s)" \
    -- character_takes_cells "${__code}" "${__cells}"
done

# endregion Content

# region Error model

#######################################
# Check that a mode refuses a file that is not UTF-8, and leaves it as it is.
# Regression: such a file ended the generator with a traceback and status 1.
#
# Arguments:
#   1: The mode, --check or --write.
#######################################
function mode_refuses_a_file_that_is_not_utf8() {
  local -r mode="$1"
  local -r target="${BATS_TEST_TMPDIR}/latin1.sh"

  # Arrange
  printf '# caf\xe9\n' >"${target}"
  cp -- "${target}" "${target}.before"

  # Act
  run --separate-stderr python3 "${GENERATOR}" "${mode}" "${target}"

  # Assert
  assert_failure "${GENERATOR_FAILURE}"
  assert_stderr_contains "${target}: "
  assert_stderr_contains "can't decode byte"
  cmp -- "${target}" "${target}.before"
}

for __mode in --check --write; do
  bats_test_function \
    --description "${__mode} refuses a file that is not UTF-8 with EXIT_FAILURE" \
    -- mode_refuses_a_file_that_is_not_utf8 "${__mode}"
done

# endregion Error model
