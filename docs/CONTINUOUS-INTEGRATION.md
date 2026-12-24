# Continuous integration

How the workflows of `.github/` and the scripts of `tools/ci/` work together,
and what each of them rests on.
Read it before you change a workflow, a script of `tools/ci/` or the pin of a tool.

- The scripts of `tools/ci/`: `install-tools.sh` installs the pinned tools;
  `common.sh` holds `ci_error`, which prints a GitHub annotation and returns a code,
  and `sha256_of`;
  `report-environment.sh` writes the versions of the tools of a job into its summary;
  `release.sh` holds the steps of a release: `check`, `notes`, `assets`, `publish`, `verify`;
  `rerun-lost-jobs.sh` starts a run again whose jobs got no runner.
- The YAML is thin: a step is one line that calls a script of `tools/ci` or a target of make,
  so a step that works on a laptop works in CI, and a failure names itself.
- `ci-main.yml` is the entry point: pushes to `main`, tags of a version, pull requests,
  a weekly run that catches a drifting runner image, and manual runs.
  It calls the reusable `ci-lint`, `ci-workflow-lint`, `ci-test` and `ci-release` with `./`,
  which nektos/act understands;
  `.github/zizmor.yml` ignores the audit `self-repository` for that one file.
  `permissions` stay empty at the top of a workflow, and a job takes the least that it needs.
- `install-tools.sh` pins shellcheck, shfmt, actionlint and yq by version and SHA-256
  for both architectures of Linux, and bats-core by its tag and commit;
  a download reaches the PATH only after its digest matches.
  To move one, change the version, and take the new digests from the release page.
- A job keeps its tools and packages in a cache, keyed by the runner image, the list of packages
  and the hash of `tools/ci/install-tools.sh`,
  and uses a download of it only while it matches its digest.
  The `.deb` files install from the cache with `dpkg`, without `apt-get update`,
  which on a miss gets two minutes and three attempts,
  since it stalls at times on Ubuntu 22.04.
  The release job uses no cache.
- The matrix covers what cdl promises: Ubuntu 26.04 (the `ls` of uutils), 24.04 (that of GNU),
  22.04 (the oldest bash and zsh), and macOS 26 twice: with the BSD `ls` and `/bin/bash` 3.2,
  then with the `gls` of Homebrew.
  Lint runs on Ubuntu 26.04, whose Python ships the Unicode version of the width table,
  so `--check` really compares there.
- GitHub cancels a job that gets no runner in 15 minutes, as it has too few macOS runners at times,
  and the run fails, though no test failed.
  `ci-rerun.yml` starts such a run again, five attempts in all;
  a run where a job failed by itself stays red.
  It works from the default branch alone, so a change of it shows only after a push to `main`.
- The lint job installs rumdl through `rvben/rumdl`, at the version that `CONTRIBUTING.md` names,
  and runs `make lint-md`, so CI and a laptop judge alike.
  actionlint runs as a pinned binary, not through reviewdog,
  so it also works for a pull request from a fork.
- A release publishes through `gh`, then verifies its own build provenance.
- Run the workflows with `act` before a push that changes CI
  (`act -W .github/workflows/ci-main.yml -j lint`; names of jobs repeat across files).
  act ignores the `runs-on` of a matrix and runs every leg in a Linux container,
  where the macOS legs fail for want of zsh and mark the whole matrix failed:
  pick the Ubuntu legs, as in `-j test --matrix 'name:Ubuntu 24.04, GNU ls'`, one `--matrix` a leg.
  act cannot upload artifacts; everything else must pass.
