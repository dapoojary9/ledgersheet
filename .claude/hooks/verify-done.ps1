$ErrorActionPreference = "Stop"

# Read JSON payload from Claude Code stdin
$rawInput = [Console]::In.ReadToEnd()
$claudeMode = "full"  # default: full enforcement

if ($rawInput) {
    $data = $rawInput | ConvertFrom-Json -ErrorAction SilentlyContinue
    # Prevent infinite retry loops
    if ($data.stop_hook_active -eq $true) {
        exit 0
    }
    # Check for mode flag: --dev or CLAUDE_DEV_MODE=1
    if ($data.tool_input -match "--dev|-d") { $claudeMode = "dev" }
    if ($env:CLAUDE_DEV_MODE -eq "1") { $claudeMode = "dev" }
    if ($env:CLAUDE_MODE -eq "dev") { $claudeMode = "dev" }
}

$projectDir = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { (Get-Location).Path }
Set-Location $projectDir

# Output mode info
Write-Output "Verification mode: $claudeMode ($if ($env:CLAUDE_DEV_MODE) { 'dev' } else { 'not set' })"

# Helper to run a check and block Claude on failure
# In dev mode, only lint+build will run; tests can be skipped with SKIP_TESTS=1
function Run-Gate {
    param(
        [string]$Label,
        [string]$Command,
        [string]$Mode = "full"
    )

    # In dev mode, simplify some checks
    if ($claudeMode -eq "dev" -and ($Label -eq "Tests" -or $Label -match "Typecheck")) {
        Write-Output "Skipping [$Label] in dev mode - use --dev=false or remove flag for full enforcement"
        exit 0
    }

    $output = Invoke-Expression "$Command 2>&1" | Out-String
    if ($LASTEXITCODE -ne 0) {
        [Console]::Error.WriteLine("Verification failed at [$Label]. Fix these errors before claiming done:")
        $lines = $output -split "`r?`n"
        $tail = ($lines | Select-Object -Last 35) -join "`n"
        [Console]::Error.WriteLine($tail)
        exit 2
    }
}

# 1. Git diff check (ensure files actually changed in working tree or untracked)
# Skip in dev mode for speed - but still prevent no-op claims
if ($claudeMode -ne "dev" -or ($env:CLAUDE_ENFORCE_GIT -eq "1")) {
    if (Test-Path ".git") {
        $gitChanges = git status --porcelain 2>&1
        if ($LASTEXITCODE -eq 0 -and [string]::IsNullOrWhiteSpace($gitChanges)) {
            [Console]::Error.WriteLine("Verification failed: No files were modified or created (git status is clean). Do not claim work is done without making actual changes.")
            exit 2
        }
    } else {
        Write-Output "Git repository not found - skipping git status check"
    }
} else {
    Write-Output "Git status check skipped (dev mode) - ensure changes are intentional"
}

# 2. Linter / formatter (adjust to your project: npm run lint, ruff check ., etc.)
if ($claudeMode -eq "dev") {
    # In dev mode, run lint only (skip build for speed)
    Run-Gate -Label "Linter (dev)" -Command "npm run lint" -Mode $claudeMode
} else {
    Run-Gate -Label "Linter" -Command "npm run lint"
}

# 3. Typecheck / build (adjust to your project: npx tsc --noEmit, npm run build, etc.)
if ($claudeMode -eq "dev") {
    # In dev mode: run quick typecheck only
    Run-Gate -Label "Typecheck (dev)" -Command "npm run lint" -Mode $claudeMode
    # NOTE: Full build skipped in dev - use production build separately
} else {
    Run-Gate -Label "Typecheck & Build" -Command "npm run build"
}

# 4. Unit / integration tests (adjust to your project: npm test, pytest, etc.)
# Skip if no test script defined
if ($claudeMode -eq "dev" -and ($env:SKIP_TESTS -eq "1" -or $env:SKIP_TESTS -eq "true")) {
    Write-Output "Skipping tests: SKIP_TESTS=1 in dev mode"
    exit 0
}

$testResult = Invoke-Expression "npm test 2>&1" | Out-String
if ($LASTEXITCODE -eq 0) {
    # Tests passed or ran successfully
} elseif ($testResult -match "Missing script:") {
    Write-Output "Skipping tests: no test script defined in package.json"
} else {
    [Console]::Error.WriteLine("Verification failed at [Tests]. Fix these errors before claiming done:")
    $lines = $testResult -split "`r?`n"
    $tail = ($lines | Select-Object -Last 35) -join "`n"
    [Console]::Error.WriteLine($tail)
    exit 2
}

exit 0
