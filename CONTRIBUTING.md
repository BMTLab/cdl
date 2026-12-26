# Contributing to cdl

Thank you for helping. Bug reports, fixes and ideas are all welcome.

## Reporting a bug

Open an [issue](https://github.com/BMTLab/cdl/issues/new/choose)
with the bug report form. The most useful reports name:

- the version of cdl (`cdl --version`);
- the shell and its version (`bash --version`, `zsh --version`);
- the `ls` in use (`ls --version`, or "BSD ls" on macOS) and the `awk`;
- the smallest sequence of commands that shows the problem.

Report security issues privately, as [SECURITY.md](./SECURITY.md) explains.

## Setting up

You need bash, zsh, [bats-core](https://github.com/bats-core/bats-core) 1.11+,
[ShellCheck](https://www.shellcheck.net), [shfmt](https://github.com/mvdan/sh),
[rumdl](https://rumdl.dev) 0.4.4
(`uv tool install rumdl==0.4.4`),
[yq](https://github.com/mikefarah/yq) 4,
which reads `.pre-commit-config.yaml` for a style test,
and [jq](https://jqlang.org),
which answers for gh in the tests of `tools/ci/rerun-lost-jobs.sh`;
perl, which macOS and most distributions bring, runs a test of Ctrl+C;
Python 3 runs the generator of the width table and its tests;
the hooks of [commit-checks](https://github.com/BMTLab/commit-checks)
need Python 3.10 or newer.
With [GNU parallel](https://www.gnu.org/software/parallel/) installed,
`make test` runs the test files at the same time.
[pre-commit](https://pre-commit.com) runs the git hooks
(`pipx install pre-commit` or `uv tool install pre-commit`).
`make demo` records the GIF of the README
with [vhs](https://github.com/charmbracelet/vhs),
which also needs ttyd and ffmpeg.

```bash
make deps     # shows what is installed and what is missing
make hooks    # installs the git hooks, once per clone
make check    # lint, Markdown lint, format check and every test, as CI runs it
```

Before each commit, the hooks check what the commit adds:
no large file, no two names that differ in case alone,
no conflict marker, no private key, no temporary file,
and no reference left to a path that the commit renames or deletes;
they also list the untracked files that the commit leaves out.
Then they check the commit message.
`make check` stays the full gate.

## How cdl is built

`cdl.sh` is one file, sourced into bash or zsh,
and its `# region` blocks read top to bottom:

1. **Version and error codes** and the **shell check**:
   POSIX code, so `sh` stops cleanly.
2. **Session state**, **Messages** and **Settings**:
   what the probes learned, the help and the errors,
   and the `CDL_*` variables, read and checked on every call.
3. **Input**, **Paths** and **Navigation**: pick the target
   (operand, piped path, `$HOME`), read a `file://` URI or a leading `~`,
   and enter it with `builtin cd`, or the directory of a file.
4. **Terminal**, **Header** and **Tool detection**:
   width, height and colors, the directory and git branch for the header,
   and which `ls` and `awk` to run, probed once per shell session.
5. **Listing**: run `ls -l` with a pinned time style in the C locale.
6. **Formatter**: an awk program that parses each line,
   makes names safe for the terminal, measures them in screen cells,
   writes the header and the hyperlinks,
   and lays the entries out in as many columns as fit.
7. **Public API**, **Completion** and **Replacing cd**:
   `cdl`, `cdl_list`, their Tab completion in bash and zsh,
   and the `cd` of `CDL_REPLACE_CD`, then the **execution guard**.

The width table at the end of the formatter is generated:
edit `tools/gen-width-table.py`, never the table,
and run `make widths` to rewrite it from Python's Unicode database.

## Tests

The suite lives in `tests/`:

| Directory           | What it covers                                                      |
| ------------------- | ------------------------------------------------------------------- |
| `tests/unit`        | The formatter, fed with canned `ls -l` lines.                       |
| `tests/integration` | cdl end to end: navigation, pipes, listing, `ls` flavors, rc files. |
| `tests/style`       | The code style rules and the facts several files share.             |
| `tests/helpers`     | Helpers loaded by every test (see `test-helper.bash`).              |

In each directory of a kind, a test of a file lies at the path of that file,
as `tests/unit/cdl.bats` for `cdl.sh`,
and several test files of one file lie in a directory of its name, as `tests/integration/cdl`.

Every unit and integration test runs once per shell in `TEST_SHELLS`:
`make test TEST_SHELLS='bash zsh /bin/bash'`.
Each test starts from a sandbox (its own `HOME`, `PATH`, locale and terminal),
where fakes stand in for BSD `ls`, `gls` and other awks
(see `tests/helpers/fakes.bash`).

A good test states one rule in its name
(`a second operand fails with CDL_ERR_USAGE instead of being ignored`)
and follows the Arrange, Act and Assert sections.
Prefer one parameterized test over copies:
see `bats_test_function` in `tests/unit/cdl.bats`.

A few quick tests, one or two for each main path of cdl,
carry the tag `# bats test_tags=smoke`.
`make smoke` runs only them, in every shell of `TEST_SHELLS`.

## Commit messages

The commit-msg hook holds every message to the same form,
the rules of `committed.toml` and of the message hooks
in `.pre-commit-config.yaml`:

- a subject of at most 72 characters, capitalized, without a full stop,
  starting with a verb in the imperative mood:
  "Fix", never "Fixed", "Fixes" or "Fixing";
- a blank line, then a body wrapped at 72 columns
  that says what changed and why;
  a longer URL ends its line, since only a last word may run over;
- no line that ends with an article or a possessive, such as "the" or "its",
  since a line breaks where a reader would pause;
- trailers, such as `Co-authored-by:`, in the form that git parses:
  a key of one word, a long value indented, no blank line between them;
- no WIP or `fixup!` commits, no en or em dash, and no curly quote or guillemet.

Before these checks, the hook breaks the lines of each trailer again at pauses,
where a line runs past 72 characters or ends with an article or a possessive,
so a trailer may stand on one line.
Where a session of Claude Code commits, it also adds a `Session:` trailer
with the UUID of that session.

```text
Fix the width of Hangul names in the listing

The width table missed the Hangul Jamo Extended-B block,
so names with those letters pushed the next column to the right.
```

## Code style

These are the house rules, for people and coding agents alike:

- English for code, comments and messages; no em-dash anywhere.
- Single quotes unless a string expands something.
- Every script opens with a card: what it does, its usage, effects,
  dependencies, settings and exit codes, and its version.
- `function name() { ... }` declarations, each with a documentation header.
- The `local` declarations open each function and each test;
  `local -r`, `local -i` and friends wherever they fit,
  and a `$(...)` value is assigned on a line of its own.
- Errors go through `__cdl_error` with a named `CDL_ERR_*` code.
- The return codes of cdl go by tens: the tens digit names what failed,
  and the units digit why.
  Every tool of the repository owns a block of ten exit codes that no other tool uses.
  The README lists the codes of cdl,
  and the section "Exit codes of the tools" below lists the blocks of the tools.
- Long files fold into `# region Name` and `# endregion Name` blocks.
- Comments explain why, and break lines between phrases, never inside one.

`make format` applies `.editorconfig` through shfmt,
`make lint` applies `.shellcheckrc` through ShellCheck,
and `make lint-md` applies `.rumdl.toml` through rumdl.
The style tests check the rest.

### The code of cdl.sh

- It runs in bash 3.2 and zsh 5.0, so it uses no `[[ -v NAME ]]`, `local -n`, `local -A`,
  `declare -A`, `mapfile`, `${var,,}`, `${var^}`, `${var@Q}`, `|&`, `;;&`,
  negative index of an array or `EPOCHREALTIME`.
- It works under whatever options the user's shell has, and never sets one, such as `set -e`:
  under zsh, an entry point starts with `emulate -L zsh`, and nothing else sets options.
- External commands run through `command`, and `cd` through `builtin cd`,
  so the aliases and functions of the user cannot replace them.
- A result travels in `REPLY`, and the caller declares `local REPLY`,
  since `$(...)` costs a fork.
- Sourcing it runs no external command and is safe to repeat:
  the `readonly` codes are guarded, and the probes start fresh.
- A listing runs `ls` once and `awk` once, and `tput` only without `COLUMNS`;
  the probes of `ls` and `awk` run once per shell session.
- Its awk program is POSIX awk, since it runs under gawk, mawk, BSD awk
  and busybox awk (1.34 and later, as the parser of 1.30 loses functions):
  no `gensub`, `strftime`, `length(array)`, `\x` escape
  or interval of a regex, such as `{n}`.
  It runs under `LC_ALL=C` and decodes UTF-8 by hand.
- Its return codes are a public API:
  `CDL_ERR_CHDIR` (30) says that a directory cannot be entered,
  and `CDL_ERR_NOT_FOUND` (31) that this is because it does not exist.
  A new reason takes the next free code in the ten of its category,
  and a new category the next free ten, below 126;
  a code keeps its value within a major version.
  The card, `cdl --help` and the README document every code, and a style test holds the scheme.

The scripts of `tools/` keep to bash 3.2 too,
since macOS runs `install-tools.sh` before Homebrew brings a newer bash.
The Python code keeps to Python 3.10 and the standard library.

### Exit codes of the tools

Every script of the repository but `cdl.sh` is a tool:
the scripts of `tools/`, the programs of `tests/helpers` and the Makefile.
A tool owns a block of ten exit codes, so a code in a CI log names its script and its reason.
It names its codes after itself, as `RELEASE_ERR_VERSION`,
gives the first of its block to a wrong command line when it has one,
gives the last to a bug, and documents each code in its header.

|   Codes | File                             | Names                      |
| ------: | -------------------------------- | -------------------------- |
|   10-19 | `tools/ci/install-tools.sh`      | `INSTALL_ERR_*`            |
|   20-29 | `tools/ci/release.sh`            | `RELEASE_ERR_*`            |
|   30-39 | `tools/release-notes.sh`         | `NOTES_ERR_*`              |
|   40-49 | `tools/bench.sh`                 | `BENCH_ERR_*`              |
|   50-59 | `tools/gen-width-table.py`       | `EXIT_*`                   |
|   60-69 | `tests/helpers/zsh-completions`  | `ZSH_COMPLETIONS_ERR_*`    |
|   70-79 | `Makefile`                       | `MAKE_ERR_*`               |
|   80-89 | `tests/helpers/screen-cells`     | `SCREEN_CELLS_ERR_*`       |
|   90-99 | `tools/ci/report-environment.sh` | `REPORT_ENVIRONMENT_ERR_*` |
| 100-109 | `tools/ci/rerun-lost-jobs.sh`    | `RERUN_ERR_*`              |

A new tool takes the next free block, 110-119, and a line in this table.
Codes stay below 126, where the shell's own codes begin.
make itself exits with 2 whenever a recipe fails,
and names the code of the recipe in its error line, as `Error 71`.

## Pull requests

1. Fork the repository and branch from `main`.
2. Add a test for every fixed bug and every new behavior.
3. Update the README and the `Unreleased` section of `CHANGELOG.md`.
4. Run `make check`, and commit with the hooks installed.
5. Open the pull request; the template lists what reviewers look for.

By contributing, you agree that your work is licensed
under the [MIT License](./LICENSE).
