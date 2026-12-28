# cdl: Makefile
#
# Development tasks: lint, format, test, install, benchmark, demo.
# `make` alone lists them.
#
# Needs GNU make 3.81 or newer; the one macOS ships is fine.
# Lint and format rules live in .shellcheckrc and .editorconfig,
# so editors, these targets and CI apply the very same rules.

# ─── Project ────────────────────────────────────────────────────────────

SCRIPT  := cdl.sh
PLUGIN  := cdl.plugin.zsh

# Exit codes of the recipes, the block 70-79 of this repository
# (see "Exit codes of the tools" in CONTRIBUTING.md).
MAKE_ERR_TESTS        := 70
MAKE_ERR_INSTALL_MODE := 71
MAKE_ERR_SMOKE        := 72
VERSION := $(shell sed -n 's/^\# Version: *//p' $(SCRIPT))

SHELL_FILES := $(SCRIPT) \
               $(wildcard tools/*.sh tools/ci/*.sh) \
               $(wildcard tests/helpers/*) \
               $(wildcard docs/demo/*.bash)
# The tests at any depth below tests/: they lie in a folder for each kind,
# then at the path of the file that each one tests, and bats reads no subfolder of a folder.
# git lists the files that it tracks or would add, and the * of its pathspec matches a / too;
# make cannot hold a NUL, so the list keeps to names that git prints as they are.
# The recursive = runs git only for a target that reads the list, so make install needs no git.
BATS_FILES   = $(sort $(shell git ls-files --cached --others --exclude-standard -- 'tests/*.bats'))

# ─── Tools (override on the command line) ───────────────────────────────

SHELL        := bash
BATS         ?= bats
SHELLCHECK   ?= shellcheck
SHFMT        ?= shfmt
RUMDL        ?= rumdl
PYTHON       ?= python3
VHS          ?= vhs

# The test files that hold a test tagged smoke, the ones `make smoke` runs.
SMOKE_FILES = $(shell grep -l '^\# bats test_tags=.*smoke' $(filter tests/unit/% tests/integration/%,$(BATS_FILES)))

# Shells the suite runs cdl in, one full pass each.
# On macOS: make test TEST_SHELLS='/bin/bash zsh' covers bash 3.2.
TEST_SHELLS ?= bash zsh

# bats runs the test files at the same time where GNU parallel is,
# since each test keeps its files in BATS_TEST_TMPDIR.
# With 16 CPUs or more, it runs the tests of each file at the same time too;
# with fewer, bats would wait a whole second for each free slot,
# and the suite would end later than one by one.
# BATS_JOBS='--jobs 1' on the command line runs the tests one by one.
# getconf counts the CPUs on macOS too, which has no nproc.
BATS_CPUS := $(shell getconf _NPROCESSORS_ONLN)
BATS_JOBS := $(if $(shell command -v parallel),--jobs $(BATS_CPUS) \
  $(shell (( $(BATS_CPUS) < 16 )) && printf '%s' --no-parallelize-within-files))

# Extra bats options, e.g. BATS_FLAGS='--filter header'.
BATS_FLAGS ?=

# Where test-shells writes JUnit reports, one directory per shell;
# empty means no reports. CI sets it.
BATS_REPORT_DIR ?=

# ─── Installation ───────────────────────────────────────────────────────

# cdl.sh is sourced, not run: it goes where an rc file can source it.
INSTALL_PATH ?= $(HOME)/.cdl.sh
# symlink keeps the installed file in step with this checkout;
# copy makes a standalone file.
INSTALL_MODE ?= symlink

# ─── Output ─────────────────────────────────────────────────────────────

# Colors go to a terminal alone, and never under NO_COLOR: a script and an agent read plain text.
# make sets MAKE_TERMOUT where its stdout is a terminal, and hands it to each make that it starts,
# also to one whose output goes into a pipe. So no recipe gets it, and each make looks for itself.
unexport MAKE_TERMOUT
ifneq ($(if $(strip $(NO_COLOR)),,$(MAKE_TERMOUT)),)
  BOLD  := \033[1m
  DIM   := \033[2m
  GREEN := \033[32m
  CYAN  := \033[36m
  RESET := \033[0m
endif

# $(call step,what): announce a step.
step = @printf -- '$(CYAN)->$(RESET) %s\n' $(1)

.DEFAULT_GOAL := help
MAKEFLAGS     += --no-print-directory

.PHONY: help version deps \
        lint lint-md format format-check \
        test test-shells test-style smoke check \
        install uninstall bench widths demo

# ─── Help ───────────────────────────────────────────────────────────────

help: ## Show this help
	@printf '\n  $(BOLD)cdl$(RESET) $(DIM)%s$(RESET): cd and a compact ls in one step\n\n' '$(VERSION)'
	@printf '  Usage: make $(CYAN)<target>$(RESET) [VARIABLE=value ...]\n\n'
	@awk 'BEGIN { FS = ":.*## " } \
	      /^[a-z-]+:.*## / { printf "    $(CYAN)%-14s$(RESET) %s\n", $$1, $$2 }' \
	  $(MAKEFILE_LIST)
	@printf '\n  Variables:\n'
	@printf '    TEST_SHELLS    shells to test cdl in (now: %s)\n' '$(TEST_SHELLS)'
	@printf '    BATS_JOBS      bats --jobs, where GNU parallel is (now: %s)\n' '$(or $(BATS_JOBS),none)'
	@printf '    BATS_FLAGS     extra bats options, e.g. --filter header\n'
	@printf '    BATS_REPORT_DIR  JUnit reports, one directory per shell\n'
	@printf '    INSTALL_PATH   where install puts cdl.sh (now: %s)\n' '$(INSTALL_PATH)'
	@printf '    INSTALL_MODE   symlink or copy (now: %s)\n' '$(INSTALL_MODE)'
	@printf '    NO_COLOR       set to turn colors off\n\n'

version: ## Print the version of cdl.sh
	@printf '%s\n' '$(VERSION)'

deps: ## Check the tools that the targets need
	@for tool in awk bash zsh $(BATS) parallel $(SHELLCHECK) $(SHFMT) $(RUMDL) $(PYTHON) jq perl $(VHS); do \
	  if command -v "$$tool" >/dev/null 2>&1; then \
	    printf '  $(GREEN)✓$(RESET) %s\n' "$$tool"; \
	  else \
	    printf '  $(DIM)·$(RESET) %s (missing)\n' "$$tool"; \
	  fi; \
	done

# ─── Quality ────────────────────────────────────────────────────────────

lint: ## Run ShellCheck on every shell file, and zsh -n on the files zsh sources
	$(call step,'shellcheck')
	@$(SHELLCHECK) $(SHELL_FILES) $(BATS_FILES)
	$(call step,'zsh -n $(SCRIPT) $(PLUGIN)')
	@zsh -n $(SCRIPT) $(PLUGIN)

lint-md: ## Run rumdl on every Markdown file, as .rumdl.toml says
	$(call step,'rumdl check')
	@$(RUMDL) check .

format: ## Format every shell file in place with shfmt
	$(call step,'shfmt -w')
	@$(SHFMT) -w $(SHELL_FILES) $(BATS_FILES)

format-check: ## Fail if shfmt would change any shell file
	$(call step,'shfmt -d')
	@$(SHFMT) -d $(SHELL_FILES) $(BATS_FILES)

# ─── Tests ──────────────────────────────────────────────────────────────

test: test-shells test-style ## Run the whole suite in every shell of TEST_SHELLS

test-shells: ## Run the unit and integration tests in every shell of TEST_SHELLS
	@for shell in $(TEST_SHELLS); do \
	  printf -- '$(CYAN)->$(RESET) bats: cdl running in %s\n' "$$shell"; \
	  report=(); \
	  if [[ -n '$(BATS_REPORT_DIR)' ]]; then \
	    report_directory='$(BATS_REPORT_DIR)'/"$${shell//\//_}"; \
	    mkdir -p "$$report_directory"; \
	    report=(--report-formatter junit --output "$$report_directory"); \
	  fi; \
	  CDL_TEST_SHELL="$$shell" $(BATS) $(BATS_JOBS) $(BATS_FLAGS) "$${report[@]}" \
	    $(filter tests/unit/% tests/integration/%,$(BATS_FILES)) || exit $(MAKE_ERR_TESTS); \
	done

test-style: ## Check the code style rules and the facts files share
	$(call step,'bats: style rules')
	@$(BATS) $(BATS_JOBS) $(BATS_FLAGS) $(filter tests/style/%,$(BATS_FILES))

smoke: ## Run the tests tagged smoke, a quick part of the suite, in every shell of TEST_SHELLS
	@for shell in $(TEST_SHELLS); do \
	  printf -- '$(CYAN)->$(RESET) bats smoke: cdl running in %s\n' "$$shell"; \
	  CDL_TEST_SHELL="$$shell" $(BATS) $(BATS_JOBS) $(BATS_FLAGS) --filter-tags smoke \
	    $(SMOKE_FILES) || exit $(MAKE_ERR_SMOKE); \
	done

check: lint lint-md format-check test ## Run everything CI runs
	@printf '\n$(GREEN)✓ all checks passed$(RESET)\n'

# ─── Installation ───────────────────────────────────────────────────────

install: ## Install cdl.sh as INSTALL_PATH and show the line for your rc file
	@case '$(INSTALL_MODE)' in \
	  symlink) ln -sfn '$(CURDIR)/$(SCRIPT)' '$(INSTALL_PATH)' ;; \
	  copy) install -m 0644 '$(SCRIPT)' '$(INSTALL_PATH)' ;; \
	  *) printf 'INSTALL_MODE must be symlink or copy\n' >&2; exit $(MAKE_ERR_INSTALL_MODE) ;; \
	esac
	@printf '$(GREEN)✓$(RESET) %s installed as %s (%s)\n\n' '$(SCRIPT)' '$(INSTALL_PATH)' '$(INSTALL_MODE)'
	@printf '  Add this line to ~/.bashrc or ~/.zshrc:\n\n'
	@printf '    [[ -f %s ]] && source %s\n\n' '$(INSTALL_PATH)' '$(INSTALL_PATH)'

uninstall: ## Remove INSTALL_PATH
	@rm -f '$(INSTALL_PATH)'
	@printf '$(GREEN)✓$(RESET) removed %s; drop its line from your rc file too\n' '$(INSTALL_PATH)'

# ─── Maintenance ────────────────────────────────────────────────────────

bench: ## Time cdl against a plain cd and ls, in bash and zsh
	@tools/bench.sh

widths: ## Regenerate the width table in cdl.sh from Unicode data
	$(call step,'width table')
	@$(PYTHON) tools/gen-width-table.py --write $(SCRIPT)

demo: ## Record docs/demo/demo.gif for the README with vhs
	$(call step,'vhs docs/demo/demo.tape')
	@$(VHS) docs/demo/demo.tape
