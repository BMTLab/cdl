# cdl

cdl changes into a directory and lists it: `cd` and a compact `ls` in one step.
It is one shell file, `cdl.sh`, sourced into bash 3.2+ or zsh 5.0+,
with an awk program inside it, a bats suite around it,
the tools of the repository in `tools/`, and a thin CI in `.github/`.
`CONTRIBUTING.md` holds what a contributor needs.

Published: yes, on `github.com/BMTLab/cdl`.
No tracked file names a private repository, a path, a host or a program
that only the machine of the maintainer has.

## Map

- `cdl.sh`: the helper, in `# region` blocks.
  The awk program inside it has regions of its own.
- `cdl.plugin.zsh`: the file that plugin managers of zsh load, one line that sources `cdl.sh`.
- `tests/`
  - `unit`: the formatter, fed with canned `ls -l` lines of `fixtures.bash`, in `cdl.bats`.
  - `integration/cdl`: cdl end to end, once per shell in `TEST_SHELLS`:
    a test makes a real directory with `make_entries` under the sandbox `HOME`,
    and runs cdl through `in_shell`; `budget.bats` counts the commands of a call.
  - `style`: the rules a machine can check, the facts that several files share,
    the release steps (`release.bats`), the command lines and the guard of the tools (`tools.bats`),
    which runs of CI start again (`rerun-lost-jobs.bats`),
    and the order of the hooks of the message (`pre-commit-config.bats`).
  - `helpers`: the helpers that every test loads through `test-helper.bash`,
    the width oracle `screen-cells` and the driver of the zsh completion `zsh-completions`.
- `tools/`
  - `gen-width-table.py`: generates the width table in `cdl.sh` from the Unicode data of Python.
  - `bench.sh`: times one cdl call against a plain `cd` and `ls`.
  - `release-notes.sh`: prints the section of a version in the CHANGELOG,
    the body of its GitHub release.
  - `ci/`: the scripts that the jobs of CI run, which `docs/CONTINUOUS-INTEGRATION.md` names.
- `docs/demo`: the GIF of the README, which `make demo` records from `demo.tape`;
  `setup.bash` builds what it shows.
- `Makefile`: every task; `make help` lists them.

## Before and after a change

- Run `make check`: it must be green before you start and after you finish.
  On macOS add the system shell, which is bash 3.2: `make test TEST_SHELLS='/bin/bash zsh'`.
  `make test-shells BATS_FLAGS='--filter NAME'` runs the unit and integration tests
  whose names match the regex NAME, with a `.` for each space.
- The width table between `# region Width table` and `# endregion Width table` is generated,
  and the region holds nothing else:
  change `tools/gen-width-table.py` and run `make widths`, and never edit the table.
- `cdl` runs on every change of the directory, so it has a budget of external commands,
  which "The code of cdl.sh" in `CONTRIBUTING.md` gives.
  Measure with `make bench` when you touch the listing path.
- The GIF of the README shows real listings:
  when the listing looks different, record it again with `make demo`.
- The card of `cdl.sh`, `cdl --help`, the README and the CHANGELOG agree with the code,
  and a new behavior gets its test before the README mentions it.
- A work branch exists only to open a pull request, and goes after the merge.

## Code of cdl.sh

"The code of cdl.sh" in `CONTRIBUTING.md` holds the rules of `cdl.sh`,
and two more hold in its awk program:

- The locals of a function come after four spaces in its parameter list:
  `function widest(first, last,    i, max)`.
- A comment line above a function says what it does, and names each global that it sets.

## Tools

- Every script of the repository but `cdl.sh` is a tool: those of `tools/`,
  the programs of `tests/helpers`, which have no extension, and the Makefile.
- A tool owns a block of ten exit codes, which no other tool uses,
  so a code in a log of CI names its script and its reason at once:
  the table "Exit codes of the tools" in `CONTRIBUTING.md` lists the blocks,
  a new tool takes the next free one and a line there, and a style test holds the rule.
  The first code of a block is a wrong command line, and the last a bug.
- The bash 3.2 of macOS runs `tools/ci/install-tools.sh` before Homebrew brings a newer bash,
  so the guards turn on `inherit_errexit` only where it exists,
  and the scripts keep to bash 3.2: `printf -v ... '%q'`, never `${x@Q}`.
- The code strings that tests and tools hand to a shell quote and brace
  each variable too: ShellCheck does not see inside them.
- A tool in Python runs on Python 3.10 and later, on the standard library alone.

## Tests

- A test opens with its locals, above `# Arrange`, as a function does.
- The width oracle `tests/helpers/screen-cells` stays independent of the width table of `cdl.sh`:
  extend both when the samples gain a script.
- The suite runs on macOS too, where act cannot take it:
  BSD `chmod` reads a `--` after the mode as the name of a file,
  BSD `script` echoes the `^D` that ends its input, the file system ignores case,
  `/bin/bash` is 3.2, and `sh` is that bash in POSIX mode.
  A test that reads the compact listing calls `require_gnu_compatible_ls`.
- `# bats test_tags=smoke` marks the quick tests of the main paths, which `make smoke` runs.
  Tag a test only when it is fast and covers a path that no tagged test does,
  and prefer a file that already holds one:
  every file adds to the run, and `make smoke` stays within a few seconds.

## Release

- The version stands in the `# Version:` line of the card of `cdl.sh`,
  and `CHANGELOG.md` has a section for it, dated on the day of the release:
  a style test checks both.
  The tag `vX.Y.Z` sits on the commit that bumps it.

## When you

| When you                                            | Read                                           |
| --------------------------------------------------- | ---------------------------------------------- |
| change `cdl.sh`                                     | "The code of cdl.sh" in `CONTRIBUTING.md`      |
| add a tool, or an exit code of one                  | "Exit codes of the tools" in `CONTRIBUTING.md` |
| change a workflow, `tools/ci/` or the pin of a tool | `docs/CONTINUOUS-INTEGRATION.md`               |
