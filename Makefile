# Bloodbane workspace commands. Every Blood command runs through the pinned Nix
# dev shells so Blood 0.0.29 and the vendored engines come from flake.lock.
SHELL := /bin/bash

BLOODY := nix develop ".\#bloody" --command bash -c
ORC := nix develop ".\#orc" --command bash -c
BLOODSHOT := nix develop ".\#bloodshot" --command bash -c

BLOODY_BIN := target/bloody/bloodbane_bloody_demo
DEMO_FRAMES := 72
DEMO_FPS := 12
DEMO_WIDTH := 640
DEMO_HEIGHT := 360
GATE_TIMEOUT := 240

UNIT_TEST_PACKAGES := bloodbane pkg/bloodbane_demo
CHECK_PACKAGES := bloodbane pkg/bloodbane_demo pkg/bloodbane_render pkg/bloodbane_bloody_demo
LINT_PATHS := src tests pkg/bloodbane_demo pkg/bloodbane_render pkg/bloodbane_bloody_demo
BLOODY_SOURCES := package.blood workspace.blood package.lock $(shell find src pkg/bloodbane_demo pkg/bloodbane_render pkg/bloodbane_bloody_demo -name '*.blood' | sort)

.PHONY: help fetch test check lint bloody-build bloody-e2e orcblood-e2e bloodshot-e2e test-e2e e2e

help:
	@printf '%s\n' \
		'Bloodbane immediate-mode UI workspace commands:' \
		'  make help          Show this command list' \
		'  make fetch         Refresh package.lock and fetch pinned Blood packages' \
		'  make test          Run Bloodbane + shared demo unit tests (Blood 0.0.29)' \
		'  make check         Typecheck and lint the library, adapters and demo runner' \
		'  make lint          Run blood lint over the library, tests and demo packages' \
		'  make test-e2e      Capture all engine demos, verify them and refresh README GIFs' \
		'  make bloody-e2e    Capture and verify the Bloody demo only' \
		'  make orcblood-e2e  Stage, capture and verify the OrcBlood demo only' \
		'  make bloodshot-e2e Stage, build, capture and verify the Bloodshot demo only' \
		'  make e2e           Alias for test-e2e'

fetch:
	$(BLOODY) 'blood pkg lock && blood pkg fetch'

test:
	$(BLOODY) 'blood test $(UNIT_TEST_PACKAGES)'

check:
	$(BLOODY) 'blood check --all-errors $(CHECK_PACKAGES) && blood lint $(LINT_PATHS)'

lint:
	$(BLOODY) 'blood lint $(LINT_PATHS)'

$(BLOODY_BIN): $(BLOODY_SOURCES)
	$(BLOODY) 'mkdir -p target/bloody && blood build bloodbane_bloody_demo.main -o $(BLOODY_BIN)'

bloody-build: $(BLOODY_BIN)

bloody-e2e: $(BLOODY_BIN)
	$(BLOODY) 'set -euo pipefail; \
		rm -rf target/e2e/bloody; \
		mkdir -p target/e2e/bloody; \
		timeout --kill-after=10s $(GATE_TIMEOUT)s ./$(BLOODY_BIN) target/e2e/bloody/frames --frames $(DEMO_FRAMES) --width $(DEMO_WIDTH) --height $(DEMO_HEIGHT) | tee target/e2e/bloody/run.log; \
		grep -q "checks=passed" target/e2e/bloody/run.log; \
		grep -Eq "wgpu_errors=0([^0-9]|$$)" target/e2e/bloody/run.log; \
		python3 scripts/check-frames.py target/e2e/bloody/frames $(DEMO_FRAMES) $(DEMO_WIDTH) $(DEMO_HEIGHT); \
		scripts/encode-gif.sh target/e2e/bloody/frames $(DEMO_FPS) docs/media/bloody-demo.gif'

orcblood-e2e:
	$(ORC) 'set -euo pipefail; \
		scripts/setup-orcblood.sh; \
		rm -rf target/e2e/orcblood; \
		mkdir -p target/e2e/orcblood/frames; \
		cd vendor/orcblood; \
		timeout --kill-after=10s $(GATE_TIMEOUT)s node "$$ORC_BLOOD_SRC/cli/orc.mjs" check --quick | tee ../../target/e2e/orcblood/check.log; \
		timeout --kill-after=10s $(GATE_TIMEOUT)s node "$$ORC_BLOOD_SRC/cli/orc.mjs" see --film --for 6s --size $(DEMO_WIDTH)x$(DEMO_HEIGHT) --level low --out "$$PWD/../../target/e2e/orcblood/orcblood-demo.webm" --json > ../../target/e2e/orcblood/see.json; \
		cd ../..; \
		python3 scripts/check-orcblood.py target/e2e/orcblood/see.json; \
		ffmpeg -hide_banner -loglevel error -y -i target/e2e/orcblood/orcblood-demo.webm -vf fps=$(DEMO_FPS) target/e2e/orcblood/frames/frame_%04d.png; \
		python3 scripts/check-frames.py target/e2e/orcblood/frames $(DEMO_FRAMES) $(DEMO_WIDTH) $(DEMO_HEIGHT); \
		scripts/encode-gif.sh target/e2e/orcblood/frames $(DEMO_FPS) docs/media/orcblood-demo.gif'

bloodshot-e2e:
	$(BLOODSHOT) 'set -euo pipefail; \
		scripts/setup-bloodshot.sh; \
		rm -rf target/e2e/bloodshot; \
		mkdir -p target/e2e/bloodshot/raw target/e2e/bloodshot/frames; \
		timeout --kill-after=10s 900s scripts/run-bloodshot.sh build bloodbane_demo | tee target/e2e/bloodshot/build.log; \
		AT=$$(python3 -c "print(\",\".join(f\"f{i}\" for i in range($(DEMO_FRAMES))))"); \
		(cd vendor/bloodshot && ./target/bloodbane_demo --stills "$$OLDPWD/target/e2e/bloodshot/raw" --at "$$AT" --no-audio > "$$OLDPWD/target/e2e/bloodshot/stills.log"); \
		python3 scripts/frames-from-stills.py target/e2e/bloodshot/raw target/e2e/bloodshot/frames $(DEMO_FRAMES); \
		python3 scripts/check-frames.py target/e2e/bloodshot/frames $(DEMO_FRAMES) $(DEMO_WIDTH) $(DEMO_HEIGHT); \
		scripts/encode-gif.sh target/e2e/bloodshot/frames $(DEMO_FPS) docs/media/bloodshot-demo.gif'

test-e2e: bloody-e2e orcblood-e2e bloodshot-e2e
	$(BLOODY) 'scripts/update-readme-demos.sh'

e2e: test-e2e
