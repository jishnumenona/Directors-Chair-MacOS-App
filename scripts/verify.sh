#!/bin/bash
#
# verify.sh - one-command health check for DirectorsChair-Desktop.
#
# Runs exactly what CI runs: every SPM package's test suite plus the app-target
# tests through the shared scheme, then prints a pass/fail summary. Exits
# non-zero if anything fails, so it doubles as a pre-merge gate.
#
# Usage:
#   ./scripts/verify.sh          # fast: uses incremental build caches
#   ./scripts/verify.sh --clean  # trustworthy: clears .build first (what CI sees)
#
set -o pipefail
cd "$(dirname "$0")/.." || exit 1

CLEAN=0
if [ "$1" = "--clean" ]; then CLEAN=1; fi

PACKAGES="DirectorsChairCore DirectorsChairServices DirectorsChairProduction DirectorsChairViews DirectorsChairExports"
FAIL=0
SUMMARY=""

# Secret scan (fast) — mirrors the CI `secret-scan` job so a committed secret is
# caught before it ever reaches a PR. Skips with a warning if gitleaks isn't
# installed locally; CI remains the authoritative gate. Install: brew install gitleaks
if command -v gitleaks >/dev/null 2>&1; then
  echo "==> Secret scan (gitleaks)..."
  if gitleaks detect --source . --redact --config .gitleaks.toml >/tmp/dc-gitleaks.log 2>&1; then
    SUMMARY="$SUMMARY\nok    secret-scan  (gitleaks: no leaks)"
  else
    FAIL=1
    SUMMARY="$SUMMARY\nFAIL  secret-scan  (gitleaks flagged a potential secret -- see /tmp/dc-gitleaks.log)"
  fi
else
  echo "==> Secret scan skipped (gitleaks not installed; CI still enforces it)"
fi

if [ "$CLEAN" = "1" ]; then
  echo "==> Clearing build caches (clean mode)..."
  for p in $PACKAGES; do rm -rf "$p/.build"; done
fi

# Serial `swift test` prints a clean "Executed N tests, with M failures" summary
# (parallel mode suppresses it). CI runs the parallel variant to also catch
# test-isolation bugs; this local check favours a readable count.
for p in $PACKAGES; do
  echo "==> Testing $p..."
  out=$(cd "$p" && swift test 2>&1)
  # Reliable signals: per-failure "error: -[" markers, per-build-error markers,
  # and the grand-total test count (max of all "Executed N tests" lines).
  # Build errors = ANY compiler "error:" line that is not an XCTest failure
  # marker ("error: -["). The old keyword allowlist missed messages like
  # "error: type 'X' has no member 'y'" and reported a false green.
  # Not build errors: what a system framework logs while the tests run.
  # On macOS 27 the media frameworks ask the Contacts service for something
  # a test runner may not have, and Core Data logs each refusal as
  # "CoreData: error: ..." (14 lines a time, hundreds in a run). The tests
  # run and pass; counting those lines reported "build errors: 154 -- suite
  # did not run" for a suite that ran 848 tests with no failure.
  builderr=$(echo "$out" | grep -E " error: |^error: |Compilation failed" | grep -v "^CoreData: " | grep -cv "error: -\[")
  testfail=$(echo "$out" | grep -c "error: -\[")
  tests=$(echo "$out" | grep -oE "Executed [0-9]+ tests" | grep -oE "[0-9]+" | sort -rn | head -1)
  # Completeness: serial XCTest always closes with "Test Suite 'All tests'".
  # A runner that crashes mid-suite (signal, stack overflow) can exit with
  # NO failure markers and a truncated count — that once reported a green
  # "46 tests" while 719 never ran. Absence of the closing line = FAIL.
  complete=$(echo "$out" | grep -c "Test Suite 'All tests'")
  if [ "$builderr" -gt 0 ]; then
    SUMMARY="$SUMMARY\nFAIL  $p  (build errors: $builderr -- suite did not run)"
    FAIL=1
  elif [ "$testfail" -gt 0 ]; then
    SUMMARY="$SUMMARY\nFAIL  $p  ($testfail tests failing of ${tests:-?})"
    FAIL=1
  elif [ "$complete" -eq 0 ]; then
    SUMMARY="$SUMMARY\nFAIL  $p  (suite did not complete -- runner crashed after ${tests:-0} tests)"
    FAIL=1
  else
    SUMMARY="$SUMMARY\nok    $p  (${tests:-?} tests)"
  fi
done

echo "==> Building & testing the app target (shared scheme)..."
# DC_DERIVED_DATA=<folder> builds the app somewhere of its own. Use it while
# the app is open and in use: without it this build rewrites the very bundle
# the running app was launched from (scripts/run.sh launches from the
# default DerivedData).
# DC_SOURCE_PACKAGES=<folder> names the package checkouts to use with it
# (the default DerivedData's SourcePackages), so nothing is fetched again.
DERIVED=()
if [ -n "${DC_DERIVED_DATA:-}" ]; then
  mkdir -p "$DC_DERIVED_DATA"
  DERIVED=(-derivedDataPath "$DC_DERIVED_DATA")
  if [ -n "${DC_SOURCE_PACKAGES:-}" ]; then
    DERIVED+=(-clonedSourcePackagesDirPath "$DC_SOURCE_PACKAGES")
  fi
  echo "    (building into $DC_DERIVED_DATA)"
fi
appout=$(xcodebuild test -scheme DirectorsChair-Desktop -destination 'platform=macOS' \
  ${DERIVED[@]+"${DERIVED[@]}"} \
  -only-testing:DirectorsChair-DesktopTests CODE_SIGNING_ALLOWED=NO 2>&1)
if echo "$appout" | grep -q "TEST SUCCEEDED"; then
  tests=$(echo "$appout" | grep -oE "Executed [0-9]+ tests" | grep -oE "[0-9]+" | sort -rn | head -1)
  SUMMARY="$SUMMARY\nok    DirectorsChair-Desktop (app)  ($tests tests)"
else
  n=$(echo "$appout" | grep -cE "error: -\[")
  SUMMARY="$SUMMARY\nFAIL  DirectorsChair-Desktop (app)  (failures: $n)"
  FAIL=1
fi

echo ""
echo "======================== VERIFY SUMMARY ========================"
printf "%b\n" "$SUMMARY"
echo "---------------------------------------------------------------"
if [ "$FAIL" = "0" ]; then echo "ALL GREEN"; else echo "FAILURES PRESENT (see per-package output above)"; fi
exit $FAIL
