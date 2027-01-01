# Bloodbane workspace commands. Every Blood command runs through the pinned Nix
# dev shells so Blood 0.0.29 and the vendored engines come from flake.lock.
SHELL := /bin/bash

BLOODY := nix develop ".\#bloody" --command bash -c
ORC := nix develop ".\#orc" --command bash -c
BLOODSHOT := nix develop ".\#bloodshot" --command bash -c

UNIT_TEST_PACKAGES := bloodbane demos/shared
CHECK_PACKAGES := bloodbane demos/shared demos/bloody/adapter demos/bloody/runner
LINT_PATHS := src tests demos/shared demos/bloody/adapter demos/bloody/runner

.PHONY: help fetch test check lint bloody-build bloody-e2e orcblood-e2e bloodshot-e2e test-e2e e2e

help:
	@printf '%s\n' \
		'Bloodbane immediate-mode UI workspace commands:' \
		'  make help          Show this command list' \
		'  make fetch         Refresh package.lock and fetch pinned Blood packages' \
		'  make test          Run Bloodbane + shared demo unit tests (Blood 0.0.29)' \
		'  make check         Typecheck and lint the library, adapters and demo runner' \
		'  make lint          Run blood lint over the library, tests and demo packages' \
		'  make bloody-build  Build the Bloody demo runner' \
		'  make bloody-e2e    Capture and verify the Bloody demo only' \
		'  make orcblood-e2e  Stage, capture and verify the OrcBlood demo only' \
		'  make bloodshot-e2e Stage, build, capture and verify the Bloodshot demo only' \
		'  make test-e2e      Capture all engine demos, verify them and refresh README GIFs' \
		'  make e2e           Alias for test-e2e'

fetch:
	$(BLOODY) 'blood pkg lock && blood pkg fetch'

test:
	$(BLOODY) 'blood test $(UNIT_TEST_PACKAGES)'

check:
	$(BLOODY) 'blood check --all-errors $(CHECK_PACKAGES) && blood lint $(LINT_PATHS)'

lint:
	$(BLOODY) 'blood lint $(LINT_PATHS)'

bloody-build:
	$(BLOODY) 'mkdir -p target/bloody && blood build bloodbane_bloody_demo.main -o target/bloody/bloodbane_bloody_demo'

bloody-e2e:
	$(BLOODY) 'scripts/e2e-bloody.sh'

orcblood-e2e:
	$(ORC) 'scripts/e2e-orcblood.sh'

bloodshot-e2e:
	$(BLOODSHOT) 'scripts/e2e-bloodshot.sh'

test-e2e: bloody-e2e orcblood-e2e bloodshot-e2e
	$(BLOODY) 'scripts/lib/update-readme-demos.sh'

e2e: test-e2e
