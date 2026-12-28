$rawInput = [Console]::In.ReadToEnd()
if (-not $rawInput) { exit 0 }

$data = $rawInput | ConvertFrom-Json -ErrorAction SilentlyContinue
$filePath = $data.tool_input.file_path

if ($filePath) {
    $normalized = $filePath -replace '\\', '/'
    if ($normalized -match '(^|/)\.env' -or $normalized -match 'secrets' -or $normalized -match '\.claude/hooks/') {
        [Console]::Error.WriteLine("Blocked: Do not modify protected files ($filePath).")
        exit 2
    }
}

exit 0
