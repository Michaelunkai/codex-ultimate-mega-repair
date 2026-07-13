[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$scriptPath = Join-Path $projectRoot 'Invoke-CodexUltimateMegaRepair.ps1'
$exePath = Join-Path $projectRoot 'bin\CodexUltimateMegaRepair.exe'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$parseErrors = $null
$tokens = $null
[System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$parseErrors) | Out-Null
Assert-True ($null -eq $parseErrors -or $parseErrors.Count -eq 0) 'PowerShell parser errors found'

$source = Get-Content -LiteralPath $scriptPath -Raw
foreach ($required in @('$Diagnose', '$Repair', '$RepairTarget', '$Rollback', '$SelfTest', 'Start-Transaction', 'Restore-Transaction', 'Assert-CodexPath', 'Get-InstructionBudget', 'stateTrimmerTaskPresent')) {
    Assert-True ($source.Contains($required)) "Missing safe-suite contract: $required"
}
Assert-True (-not $source.Contains('Remove-Item -Path $clawWikiDocs -Recurse')) 'Legacy destructive deletion remains'

$selfTestOutput = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $scriptPath -SelfTest 2>&1
Assert-True ($LASTEXITCODE -eq 0) "Self-test failed: $selfTestOutput"
Assert-True (($selfTestOutput -join "`n") -match 'CODEX_ULTIMATE_MEGA_REPAIR_SELFTEST_PASS') 'Self-test pass marker missing'

Assert-True (Test-Path -LiteralPath $exePath -PathType Leaf) 'Compiled executable missing'
Assert-True ((Get-Item -LiteralPath $exePath).Length -gt 0) 'Compiled executable is empty'

Write-Host 'CODEX_ULTIMATE_MEGA_REPAIR_TEST_PASS'
