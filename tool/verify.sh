#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dart pub get
dart analyze
dart test
cd example/consumer
dart pub get
dart run refino --no-open
dart run refino --architecture --structure --naming --no-open
dart run refino --structure --fix-preview --no-open
test -s Refino/reports/fix_preview__structure/recommendations.json
test -s Refino/reports/full_audit/recommendations.json
test -s Refino/reports/full_audit/findings.json
test -s Refino/reports/full_audit/full_audit.pdf
grep -q '"schemaVersion": 2' Refino/reports/full_audit/findings.json
grep -q 'id="coverage"' Refino/reports/full_audit/index.html
printf '%s\n' 'Refino verification script completed.'
