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
test -s Refino/reports/full_audit/improvement_plan.md
test -s Refino/reports/full_audit/intelligence.json
test -s Refino/reports/full_audit/resolutions.json
test -s Refino/reports/full_audit/application_dna.json
test -s Refino/reports/full_audit/coverage.json
grep -q '"schemaVersion": 2' Refino/reports/full_audit/findings.json
grep -q 'id="audit-data"' Refino/reports/full_audit/index.html
grep -q 'id="resolution-data"' Refino/reports/full_audit/index.html
grep -q "connect-src 'none'" Refino/reports/full_audit/index.html
printf '%s\n' 'Refino verification script completed.'
