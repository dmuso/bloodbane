# Bloodbane declarative view framework workspace commands. Every Blood command runs through the pinned Nix
# dev shells so Blood 0.0.29 and the vendored engines come from flake.lock.
# `check` and `lint` cover the library, the Bloody adapter, the shared demo and the Bloody runner (`lint` also
# covers tests). The Bloodshot adapter and demo are compiled by `e2e-bloodshot` staging/build; OrcBlood is non-gating.
SHELL := /bin/bash

BLOODY := nix develop ".\#bloody" --command bash -c
ORC := nix develop ".\#orc" --command bash -c
BLOODSHOT := nix develop ".\#bloodshot" --command bash -c

UNIT_TEST_PACKAGES := bloodbane demos/shared
CHECK_PACKAGES := bloodbane pkg/adapters/bloody demos/shared demos/bloody/runner
LINT_PATHS := pkg/*.blood pkg/view tests pkg/adapters/bloody demos/shared demos/bloody/runner
GATED_E2E := e2e-bloody e2e-bloodshot
ORC_REQUIRE ?= 0

.PHONY: help fetch test check lint e2e e2e-all e2e-bloody e2e-orcblood e2e-bloodshot

help:
	@printf '%s\n' 'Bloodbane declarative view framework workspace commands:'
	@printf '  make %-15s %s\n' \
		'help' 'Show this command list' \
		'fetch' 'Refresh package.lock and fetch pinned Blood packages' \
		'test' 'Run Bloodbane and shared demo unit tests (Blood 0.0.29)' \
		'check' 'Typecheck library, Bloody adapter, shared demo and Bloody runner, then lint those plus tests' \
		'lint' 'Lint library, tests, Bloody adapter, shared demo and Bloody runner' \
		'e2e' 'Capture and verify gated demos (Bloody, Bloodshot); refresh README GIFs' \
		'e2e-all' 'Capture and verify all demos, including non-gating OrcBlood' \
		'e2e-bloody' 'Capture and verify the Bloody demo' \
		'e2e-orcblood' 'Capture and verify the OrcBlood demo (non-gating; retained Blood 0.0.26 consumer)' \
		'e2e-bloodshot' 'Capture and verify the Bloodshot demo'

fetch:
	$(BLOODY) 'blood pkg lock && blood pkg fetch'

test:
	$(BLOODY) 'blood test $(UNIT_TEST_PACKAGES)'

check:
	$(BLOODY) 'blood check --all-errors $(CHECK_PACKAGES) && blood lint $(LINT_PATHS)'

lint:
	$(BLOODY) 'blood lint $(LINT_PATHS)'

e2e: $(GATED_E2E)
	$(BLOODY) 'scripts/lib/update-readme-demos.sh'

e2e-all: e2e e2e-orcblood

e2e-bloody:
	$(BLOODY) 'scripts/e2e-bloody.sh'

e2e-orcblood:
	@if $(ORC) 'scripts/e2e-orcblood.sh'; then \
		echo 'e2e-orcblood: passed'; \
	elif [ '$(ORC_REQUIRE)' = 1 ]; then \
		echo 'e2e-orcblood: failed (ORC_REQUIRE=1)' >&2; \
		exit 1; \
	else \
		echo 'e2e-orcblood: failed (expected: retained Blood 0.0.26 consumer, non-gating)' >&2; \
	fi

e2e-bloodshot:
	$(BLOODSHOT) 'scripts/e2e-bloodshot.sh'
