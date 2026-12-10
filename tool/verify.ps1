$ErrorActionPreference = 'Stop'
function Run-Dart { & dart @args; if ($LASTEXITCODE -ne 0) { throw "Dart command failed: $args (exit $LASTEXITCODE)" } }
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    Run-Dart pub get
    Run-Dart analyze
    Run-Dart test
    Push-Location example/consumer
    try {
        Run-Dart pub get
        Run-Dart run refino --no-open
        Run-Dart run refino --architecture --structure --naming --no-open
        Run-Dart run refino --structure --fix-preview --no-open
        if (-not (Test-Path Refino/reports/fix_preview__structure/recommendations.json)) { throw 'Expected preview recommendations' }
        if (-not (Test-Path Refino/reports/full_audit/recommendations.json)) { throw 'Expected full recommendations' }
        $report = Get-Content Refino/reports/full_audit/findings.json -Raw | ConvertFrom-Json
        if ($report.schemaVersion -ne 2 -or $report.reportView.sections.Count -ne 32) { throw 'Expected Alpha 4 shared report view' }
        if ($report.coverage.selected -ne 124) { throw 'Expected 124 catalog statuses' }
        if (-not ($report.findings.ruleId -contains 'D09-01')) { throw 'Expected naming finding' }
        if (-not (Test-Path Refino/reports/full_audit/full_audit.pdf)) { throw 'Expected PDF report' }
    } finally { Pop-Location }
} finally { Pop-Location }
Write-Host 'Refino verification script completed.'
