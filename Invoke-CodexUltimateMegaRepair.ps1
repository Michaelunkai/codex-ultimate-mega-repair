[CmdletBinding(DefaultParameterSetName = 'Diagnose')]
param(
    [Parameter(ParameterSetName = 'Diagnose')][switch]$Diagnose,
    [Parameter(ParameterSetName = 'Diagnose')][switch]$IncludeDoctor,
    [Parameter(Mandatory = $true, ParameterSetName = 'Repair')][switch]$Repair,
    [Parameter(Mandatory = $true, ParameterSetName = 'Repair')][ValidateNotNullOrEmpty()][string[]]$RepairTarget,
    [Parameter(ParameterSetName = 'Repair')][switch]$WhatIf,
    [Parameter(Mandatory = $true, ParameterSetName = 'Rollback')][ValidateNotNullOrEmpty()][string]$Rollback,
    [Parameter(Mandatory = $true, ParameterSetName = 'SelfTest')][switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
$validTargets = @('Hooks', 'Config', 'CompactPrompt', 'CacheQuarantine')
$codexHome = Join-Path $env:USERPROFILE '.codex'
$logsDir = Join-Path $codexHome 'logs'
$backupRoot = Join-Path $codexHome 'repair-backups'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$script:transaction = $null

function Write-RepairLog {
    param([string]$Message, [string]$Level = 'INFO')
    $line = '[{0:O}] [{1}] {2}' -f (Get-Date), $Level, $Message
    Write-Host $line
    if (Test-Path -LiteralPath $logsDir) { Add-Content -LiteralPath (Join-Path $logsDir "codex-ultimate-mega-repair-$stamp.log") -Value $line -Encoding UTF8 }
}

function Assert-CodexPath {
    param([Parameter(Mandatory = $true)][string]$Path)
    $root = [IO.Path]::GetFullPath($codexHome).TrimEnd('\') + '\'
    $full = [IO.Path]::GetFullPath($Path)
    if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { throw "Refusing path outside .codex: $full" }
    return $full
}

function Get-CurrentNodeRuntime {
    $base = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\runtimes\cua_node'
    if (-not (Test-Path -LiteralPath $base -PathType Container)) { return $null }
    $candidate = Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'bin\node.exe') -PathType Leaf } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($candidate) { return $candidate.Name }
    return $null
}

function Get-FileProbe {
    param([string]$Path, [long]$WarningBytes = 102400)
    $result = [ordered]@{ path = $Path; exists = $false; bytes = $null; warning = $null }
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        $result.exists = $true
        $result.bytes = (Get-Item -LiteralPath $Path).Length
        if ($result.bytes -gt $WarningBytes) { $result.warning = "larger than $WarningBytes bytes; review before changing" }
    }
    return [pscustomobject]$result
}

function Test-JsonFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return [pscustomobject]@{ exists = $false; valid = $null; error = $null } }
    try { $null = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json; return [pscustomobject]@{ exists = $true; valid = $true; error = $null } }
    catch { return [pscustomobject]@{ exists = $true; valid = $false; error = $_.Exception.Message } }
}

function Get-InstructionBudget {
    $excluded = @('cache', '.tmp', 'workspace', 'sessions', 'archived_sessions', 'backups', 'tools', 'logs', 'state', 'visualizations', 'work', 'repair-backups')
    $bytes = 0L
    if (Test-Path -LiteralPath $codexHome -PathType Container) {
        Get-ChildItem -LiteralPath $codexHome -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $file = $_; $skip = $false
            foreach ($dir in $excluded) { if ($file.FullName -match ('\\' + [regex]::Escape($dir) + '\\')) { $skip = $true; break } }
            if (-not $skip -and $file.Extension -in @('.md', '.json', '.toml')) { $bytes += $file.Length }
        }
    }
    return [pscustomobject]@{ bytes = $bytes; limitBytes = 1048576; overLimit = ($bytes -gt 1048576); headroomBytes = (1048576 - $bytes) }
}

function Get-Diagnosis {
    $hooksPath = Join-Path $codexHome 'hooks.json'
    $configPath = Join-Path $codexHome 'config.toml'
    $statePath = Join-Path $codexHome '.codex-global-state.json'
    $runtimeHash = Get-CurrentNodeRuntime
    $hooks = Test-JsonFile $hooksPath
    $hookHashMatches = $null
    if ($hooks.valid -and $runtimeHash) {
        $content = Get-Content -LiteralPath $hooksPath -Raw -Encoding UTF8
        $hookHashes = [regex]::Matches($content, 'cua_node\\([a-f0-9]{16})\\') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
        $hookHashMatches = (@($hookHashes | Where-Object { $_ -ne $runtimeHash }).Count -eq 0)
    }
    $configHookEnabled = $null
    if (Test-Path -LiteralPath $configPath -PathType Leaf) {
        $configHookEnabled = (Get-Content -LiteralPath $configPath -Raw -Encoding UTF8) -match '(?m)^hooks\s*=\s*true\s*$'
    }
    return [ordered]@{
        timestamp = (Get-Date).ToString('o'); codexHome = $codexHome; codexHomeExists = (Test-Path -LiteralPath $codexHome)
        runtimeHash = $runtimeHash; hooks = $hooks; hookRuntimeMatches = $hookHashMatches; configHooksEnabled = $configHookEnabled
        files = @((Get-FileProbe $configPath 20480), (Get-FileProbe $hooksPath 20480), (Get-FileProbe $statePath 10240))
        instructionBudget = Get-InstructionBudget
        stateTrimmerTaskPresent = [bool](Get-ScheduledTask -TaskName 'CodexStateTrimmer' -ErrorAction SilentlyContinue)
        repairTargets = $validTargets; safety = 'Default mode is read-only. Repair requires -Repair and explicit -RepairTarget.'
    }
}

function Start-Transaction {
    $id = "$stamp-$([guid]::NewGuid().ToString('N'))"
    $dir = Join-Path $backupRoot $id
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $script:transaction = [ordered]@{ id = $id; directory = $dir; created = (Get-Date).ToString('o'); changes = @() }
    return $script:transaction
}

function Save-Transaction {
    if ($script:transaction) { $script:transaction | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $script:transaction.directory 'manifest.json') -Encoding UTF8 }
}

function Backup-Original {
    param([Parameter(Mandatory = $true)][string]$Path)
    $full = Assert-CodexPath $Path
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return $null }
    $name = '{0}-{1}' -f ([guid]::NewGuid().ToString('N')), (Split-Path $full -Leaf)
    $backup = Join-Path $script:transaction.directory $name
    Copy-Item -LiteralPath $full -Destination $backup -Force
    return $backup
}

function Replace-TextFile {
    param([string]$Path, [string]$Content, [string]$Action)
    $full = Assert-CodexPath $Path
    $backup = Backup-Original $full
    $temp = "$full.$([guid]::NewGuid().ToString('N')).tmp"
    Set-Content -LiteralPath $temp -Value $Content -Encoding UTF8 -NoNewline
    Move-Item -LiteralPath $temp -Destination $full -Force
    $script:transaction.changes += [ordered]@{ action = $Action; path = $full; backup = $backup; created = ($null -eq $backup) }
}

function Repair-Hooks {
    $path = Join-Path $codexHome 'hooks.json'; $json = Test-JsonFile $path; $hash = Get-CurrentNodeRuntime
    if (-not $json.exists) { Write-RepairLog 'Hooks target skipped: hooks.json is absent.' 'WARN'; return }
    if (-not $json.valid) { throw 'Hooks target refused: hooks.json is invalid JSON.' }
    if (-not $hash) { throw 'Hooks target refused: no current bundled Node runtime was found.' }
    $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $updated = [regex]::Replace($text, '(?<=cua_node\\)[a-f0-9]{16}(?=\\)', $hash)
    if ($updated -ne $text) { Replace-TextFile $path $updated 'Update hooks bundled Node runtime hash' } else { Write-RepairLog 'Hooks target already current.' }
}

function Repair-Config {
    $path = Join-Path $codexHome 'config.toml'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Write-RepairLog 'Config target skipped: config.toml is absent.' 'WARN'; return }
    $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    if ($text -match '(?m)^hooks\s*=\s*false\s*$') { Replace-TextFile $path ([regex]::Replace($text, '(?m)^hooks\s*=\s*false\s*$', 'hooks = true')) 'Enable Codex hooks' }
    elseif ($text -notmatch '(?m)^hooks\s*=') { Replace-TextFile $path ($text.TrimEnd() + "`r`n`r`nhooks = true`r`n") 'Add Codex hooks setting' }
    else { Write-RepairLog 'Config target already enables hooks.' }
}

function Repair-CompactPrompt {
    $path = Join-Path $codexHome 'prompts\compact-invariants.md'
    if (Test-Path -LiteralPath $path -PathType Leaf) { Write-RepairLog 'CompactPrompt target already exists.'; return }
    $dir = Split-Path $path -Parent; Assert-CodexPath $dir | Out-Null; New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $content = "# Compact Invariants`r`n- Never expose secrets or API keys.`r`n- Preserve user intent and context.`r`n"
    Replace-TextFile $path $content 'Create compact invariants prompt'
}

function Repair-CacheQuarantine {
    $cache = Join-Path $codexHome 'cache\remote_plugin_catalog'
    if (-not (Test-Path -LiteralPath $cache -PathType Container)) { Write-RepairLog 'CacheQuarantine target skipped: catalog cache is absent.' 'WARN'; return }
    $quarantine = Join-Path $script:transaction.directory 'quarantine'; New-Item -ItemType Directory -Path $quarantine -Force | Out-Null
    Get-ChildItem -LiteralPath $cache -Filter '*.json' -File | ForEach-Object {
        $source = Assert-CodexPath $_.FullName; $target = Join-Path $quarantine $_.Name
        Move-Item -LiteralPath $source -Destination $target -Force
        $script:transaction.changes += [ordered]@{ action = 'Quarantine regenerable cache file'; path = $source; backup = $target; created = $false; quarantined = $true }
    }
}

function Restore-Transaction {
    param([string]$Id)
    if ($Id -match '[\\/]') { throw 'Rollback ID may not contain path separators.' }
    $manifestPath = Join-Path (Join-Path $backupRoot $Id) 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw "Rollback manifest not found: $Id" }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($change in @($manifest.changes)) {
        $path = Assert-CodexPath $change.path
        if ($change.created) { if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force } }
        elseif ($change.backup -and (Test-Path -LiteralPath $change.backup -PathType Leaf)) { Copy-Item -LiteralPath $change.backup -Destination $path -Force }
    }
    Write-RepairLog "Rollback complete: $Id"
}

function Invoke-SelfTest {
    $errors = $null; $tokens = $null
    [Management.Automation.Language.Parser]::ParseFile($PSCommandPath, [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors -and $errors.Count) { throw $errors[0].Message }
    foreach ($name in 'Assert-CodexPath','Start-Transaction','Restore-Transaction','Get-Diagnosis') { if (-not (Get-Command $name -ErrorAction SilentlyContinue)) { throw "Missing function: $name" } }
    if ($PSBoundParameters.ContainsKey('Repair') -or $PSBoundParameters.ContainsKey('Rollback')) { throw 'SelfTest may not execute a repair or rollback.' }
    Write-Host 'CODEX_ULTIMATE_MEGA_REPAIR_SELFTEST_PASS'
}

if ($SelfTest) { Invoke-SelfTest; exit 0 }
if (-not (Test-Path -LiteralPath $codexHome -PathType Container)) { throw "Codex directory not found: $codexHome" }
New-Item -ItemType Directory -Path $logsDir -Force | Out-Null

if ($Rollback) { Restore-Transaction $Rollback; exit 0 }
if ($Repair) {
    $unknown = @($RepairTarget | Where-Object { $_ -notin $validTargets }); if ($unknown.Count) { throw "Unknown repair target: $($unknown -join ', ')" }
    if ($WhatIf) { Write-Host "WHATIF: would create a transaction for $($RepairTarget -join ', ')"; exit 0 }
    Start-Transaction | Out-Null
    foreach ($target in $RepairTarget | Select-Object -Unique) { & "Repair-$target" }
    Save-Transaction
    Write-Host "CODEX_ULTIMATE_MEGA_REPAIR_REPAIR_COMPLETE TRANSACTION=$($script:transaction.id)"
    exit 0
}

$diagnosis = Get-Diagnosis
if ($IncludeDoctor -and (Get-Command codex -ErrorAction SilentlyContinue)) { $diagnosis.doctor = @(& codex doctor 2>&1 | Select-Object -Last 50) }
$reportPath = Join-Path $logsDir 'codex-ultimate-mega-repair-last.json'
$diagnosis | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $reportPath -Encoding UTF8
Write-Host 'CODEX_ULTIMATE_MEGA_REPAIR_DIAGNOSIS_COMPLETE'
Write-Host "REPORT=$reportPath"
