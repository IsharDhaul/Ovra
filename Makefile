# One place for every check. CLAUDE.md, skills, goals and CI all call these targets.
SIM        ?= iPhone 17
IOS_PROJ   := ios/Ovra.xcodeproj
SCHEME     := Ovra
CORE       := ios/OvraCore
DEST       := platform=iOS Simulator,name=$(SIM)

.PHONY: test-core test-ios test-ios-ui lint-ios test-backend test-backend-all lint-backend \
        test-scripts test-fast pr-tier

## iOS
test-core:          ## OvraCore logic tests: seconds, no simulator
	swift test --package-path $(CORE)

test-ios:           ## full app test plan on the simulator
	xcodebuild test -project $(IOS_PROJ) -scheme $(SCHEME) -destination '$(DEST)' -quiet

test-ios-ui:        ## only the XCUITest flows
	xcodebuild test -project $(IOS_PROJ) -scheme $(SCHEME) -destination '$(DEST)' -only-testing:OvraUITests -quiet

lint-ios:
	swift format lint --recursive --strict ios

## Backend
test-backend:       ## fast suite: no database, no network
	cd backend && uv run pytest -m "not slow"

test-backend-all:   ## everything, including tests marked slow (needs local Supabase)
	cd backend && uv run pytest

lint-backend:
	cd backend && uv run ruff check . ../scripts && uv run ruff format --check . ../scripts

## Repo tooling
test-scripts:
	cd backend && uv run pytest ../scripts/tests

test-fast: test-backend test-scripts  ## what CI runs; add test-core once ios/OvraCore exists

pr-tier:            ## this branch's PR tier and why
	python3 scripts/pr_tier.py
