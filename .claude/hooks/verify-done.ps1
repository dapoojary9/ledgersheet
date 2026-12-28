$ErrorActionPreference = "Stop"

# Read JSON payload from Claude Code stdin
$rawInput = [Console]::In.ReadToEnd()
if ($rawInput) {
    $data = $rawInput | ConvertFrom-Json -ErrorAction SilentlyContinue
    # Prevent infinite retry loops
    if ($data.stop_hook_active -eq $true) {
        exit 0
    }
}

$projectDir = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { (Get-Location).Path }
Set-Location $projectDir

# Helper to run a check and block Claude on failure
function Run-Gate {
    param(
        [string]$Label,
        [string]$Command
    )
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
if (Test-Path ".git") {
    $gitChanges = git status --porcelain 2>&1
    if ($LASTEXITCODE -eq 0 -and [string]::IsNullOrWhiteSpace($gitChanges)) {
        [Console]::Error.WriteLine("Verification failed: No files were modified or created (git status is clean). Do not claim work is done without making actual changes.")
        exit 2
    }
} else {
    Write-Output "Git repository not found - skipping git status check"
}

# 2. Linter / formatter (adjust to your project: npm run lint, ruff check ., etc.)
Run-Gate -Label "Linter" -Command "npm run lint"

# 3. Typecheck / build (adjust to your project: npx tsc --noEmit, npm run build, etc.)
Run-Gate -Label "Typecheck & Build" -Command "npm run build"

# 4. Unit / integration tests (adjust to your project: npm test, pytest, etc.)
# Skip if no test script defined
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
