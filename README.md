# cdl

`cd` and a compact, colored `ls` in one step, for bash and zsh.

[![CI][ci-badge]][ci]
[![Release][release-badge]][releases]
[![License: MIT][license-badge]](./LICENSE)

![cdl in a terminal: a project in columns under a header with its git branch,
a file marked in its folder, Tab completion, a long folder cut around
a marked photo, and an error with its code][demo]

## Features

- `cdl DIR` enters `DIR` and lists it in one step:
  size, date and name, directories first, in as many columns as fit.
- A header line names the folder, its git branch and what it holds:
  `~/projects/app · main · 3 dirs, 12 files, 1.4M`.
- A file works too: `cdl notes/todo.md` enters `notes` and marks `todo.md`.
- A long folder stays on screen: the listing is cut at the window height,
  around the file you asked for, and `cdl -a` shows it whole.
- Widths are counted in screen cells,
  so Cyrillic, CJK and emoji names stay in their columns.
- Pasted paths work: a `file://` URI, or a `~` that no shell expanded.
- cdl can replace `cd`, options and Tab completion included:
  see [Replacing `cd`](#replacing-cd).
- Tab completion works in bash and zsh,
  and names are clickable in terminals that show hyperlinks.
- A path from a pipe works: `echo /var/log | cdl`.
- Errors are clear, and each has a return code of its own.
- It is fast: a call starts one `ls` and one `awk`, and reads the branch without `git`.
  It takes about 5 ms in a small folder, and about 25 ms in one with 3000 entries.

## Install

Download cdl, and load it from the startup file of your shell:

```bash
curl -fsSLo ~/.cdl.sh https://github.com/BMTLab/cdl/releases/latest/download/cdl.sh
echo '[[ -f ~/.cdl.sh ]] && source ~/.cdl.sh' >>~/.bashrc   # or ~/.zshrc
```

Then open a new terminal and try `cdl ~`.
On macOS, bash reads `~/.bash_profile` in place of `~/.bashrc`.

To check the file, run `gh attestation verify ~/.cdl.sh -R BMTLab/cdl`.

cdl needs bash 3.2+ or zsh 5.0+, and any POSIX awk (busybox from 1.34).
The compact listing needs GNU `ls`, uutils `ls` or Homebrew's `gls`.
With another `ls`, as on macOS or Alpine, cdl still changes the folder and takes files,
but it prints a plain `ls -Alh`:
no header, no columns, no mark, no cut and no links, and `-a` and `-1` do nothing.
On macOS, `brew install coreutils` brings `gls`, and cdl finds it by itself.

<details>
<summary><b>From a clone, or with a zsh plugin manager</b></summary>

From a clone, `make install` links `~/.cdl.sh` to it,
so a `git pull` updates cdl:

```bash
git clone https://github.com/BMTLab/cdl.git
cd cdl
make install
```

Then add the line that `make install` prints to `~/.bashrc` or `~/.zshrc`.
Keep the clone, since the link points into it.
To copy the file instead, run `make install INSTALL_MODE=copy` in place of `make install`.

A zsh plugin manager loads `cdl.plugin.zsh`, which sources `cdl.sh`:

```bash
zinit light BMTLab/cdl                    # zinit
echo 'BMTLab/cdl' >>~/.zsh_plugins.txt    # antidote
# oh-my-zsh: clone into its custom plugins, then add cdl to plugins=(...)
git clone https://github.com/BMTLab/cdl.git "${ZSH_CUSTOM:-${HOME}/.oh-my-zsh/custom}/plugins/cdl"
```

</details>

### Update or remove

To update, run the `curl` line again, or `git pull` in your clone, and open a new terminal.
A plugin manager updates cdl with its own command.
`cdl --version` shows what you have.

To remove cdl, delete `~/.cdl.sh`, as `make uninstall` does in a clone,
and take its line out of `~/.bashrc` or `~/.zshrc`.

### Replacing `cd`

cdl can take the place of `cd`:
`cd` then lists every folder, takes files,
and offers the options of cdl on <kbd>Tab</kbd>.

Open `~/.bashrc` or `~/.zshrc`,
find the line that loads cdl (`source ~/.cdl.sh`),
and add this line just above it:

```bash
export CDL_REPLACE_CD=1
```

With a plugin manager, put it above the line that loads your plugins.
Then open a new terminal.
Where `cd` writes to no terminal, as in `$(cd dir && pwd)`,
it stays the shell's own, so scripts and other tools keep working.

To keep a `cd` of your own, call `cdl_list` in it.
`cdl_list` lists the current folder and moves nowhere, and takes `-a` and `-1` too:

```bash
function cd() { builtin cd "$@" && cdl_list; }
```

## Usage

```text
cdl [-h] [-V] [-a] [-1] [-L | -P] [--] [DIRECTORY | FILE]
```

`cdl DIR` enters `DIR` and lists it.
`cdl FILE` enters the folder of `FILE` and marks the file.
Without an argument, cdl goes home, and `cdl -` goes back, as `cd` does.
`-a` shows a long listing whole, without the cut, `-1` puts one entry in a row,
and `-L` and `-P` treat symlinks as `cd` does.
Options go before the folder, each as a word of its own: `cdl -a -1 DIR`, not `cdl -a1 DIR`.
`cdl -V` prints the version, and `cdl -h` the full help.

cdl also reads the path from a pipe, from its first line that is not blank.
In zsh your shell moves there; in bash it stays where it was, and you only see the listing.

Folders come first, then names in byte order, so capital letters come before small ones.
Hidden files show by default; `CDL_HIDDEN=0` leaves them out, also with `-a`.
The colors are those of `ls`, so `LS_COLORS` changes them.
In zsh, <kbd>Tab</kbd> offers the options once your `~/.zshrc` runs `compinit`.

### Ways to use it

```bash
cdl ~/Downloads/report.pdf                  # land next to a file, marked
cdl /usr/bin/zsh                            # thousands of files, cut around zsh
cdl "$(command -v git)"                     # where a command lives
cdl "$(git rev-parse --show-toplevel)"      # the root of this repository
cdl "$(fzf)"                                # pick any file with fzf, land next to it
cdl "$(wl-paste)"                           # a path or a file:// URI from the clipboard
echo /var/log | cdl                         # a path from a pipe
CDL_COLOR=always cdl /usr/bin | less -R     # page through a big folder, in color
```

`wl-paste` reads the clipboard of Wayland:
on X11 use `xclip -selection clipboard -o`, and on macOS `pbpaste`.

<details>
<summary><b>Settings</b></summary>

cdl reads these environment variables.
An empty value counts as unset,
and an invalid one fails with `CDL_ERR_SETTING` before cdl moves.
`CDL_REPLACE_CD` acts when cdl is loaded,
so it goes above the line that loads it.
While `NO_COLOR` holds a value, cdl writes no color, whatever `CDL_COLOR` says;
`NO_COLOR= CDL_COLOR=always cdl` colors one listing all the same.

| Variable          | Values                    | Default | Effect                                         |
| ----------------- | ------------------------- | ------- | ---------------------------------------------- |
| `CDL_COLOR`       | `auto`, `always`, `never` | `auto`  | Colors; `auto` colors a terminal               |
| `CDL_HIDDEN`      | `1`, `0`                  | `1`     | `0` leaves hidden entries out                  |
| `CDL_WIDTH`       | a positive number         | empty   | Width to fill; empty: that of the terminal     |
| `CDL_MAX_ROWS`    | a number                  | empty   | Rows before the cut, in a pipe too; `0`: none  |
| `CDL_MAX_COLUMNS` | a number                  | empty   | Most columns; `0` or empty: as many as fit     |
| `CDL_HEADER`      | `auto`, `always`, `never` | `auto`  | The header line; `auto` shows it on a terminal |
| `CDL_GIT`         | `1`, `0`                  | `1`     | `0` leaves the git branch out of the header    |
| `CDL_LINKS`       | `auto`, `always`, `never` | `auto`  | Clickable names; `auto`: where cdl colors them |
| `CDL_REPLACE_CD`  | `1`, `0`                  | `0`     | `cd` runs cdl, with its options and completion |

An empty `CDL_MAX_ROWS` cuts at the height of the window, and never in a pipe or a file.
`cdl -h` tells more about most of them.

</details>

<details>
<summary><b>Return codes</b></summary>

cdl returns these codes, which are also read-only shell variables.
The tens digit names what failed, and the units digit why,
so `(( $? / 10 == 3 ))` holds whenever a directory could not be entered.

| Code | Name                    | When                                                   |
| ---- | ----------------------- | ------------------------------------------------------ |
| `0`  |                         | Success                                                |
| `10` | `CDL_ERR_USAGE`         | An unknown option, an empty name, or a second name     |
| `20` | `CDL_ERR_SETTING`       | A `CDL_*` setting with an invalid value                |
| `30` | `CDL_ERR_CHDIR`         | The directory could not be entered, for another reason |
| `31` | `CDL_ERR_NOT_FOUND`     | No such directory, or no previous one for `cdl -`      |
| `32` | `CDL_ERR_DENIED`        | No permission to enter it, or a directory on the way   |
| `33` | `CDL_ERR_NOT_DIRECTORY` | A file where the path needs a directory                |
| `40` | `CDL_ERR_LIST`          | Entered, but `ls` could not list it in full            |
| `50` | `CDL_ERR_NOT_SOURCED`   | `cdl.sh` was not sourced into bash or zsh              |

</details>

## License

cdl is free software under the [MIT License](./LICENSE).
Bug reports and pull requests are welcome:
see [CONTRIBUTING.md](./CONTRIBUTING.md).

> [!WARNING]
> cdl comes with no warranty of any kind, and you use it at your own risk.
> The author takes no responsibility for any damage or loss it may cause.
> See the [LICENSE](./LICENSE) for the full terms.

[ci]: https://github.com/BMTLab/cdl/actions/workflows/ci-main.yml
[ci-badge]: https://github.com/BMTLab/cdl/actions/workflows/ci-main.yml/badge.svg
[releases]: https://github.com/BMTLab/cdl/releases
[release-badge]: https://img.shields.io/github/v/release/BMTLab/cdl?sort=semver
[license-badge]: https://img.shields.io/badge/License-MIT-blue.svg
[demo]: docs/demo/demo.gif
