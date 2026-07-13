# Codex Safe Repair Suite Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (inline execution selected). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a non-destructive Codex diagnostic and repair executable that safely incorporates the useful capabilities of `fix-codex.ps1`.

**Architecture:** The C# executable remains a small relative-path launcher. The PowerShell companion owns discovery, diagnosis, transactions, targeted repairs, rollback, and self-test. A test script evaluates command safety without invoking repair mode.

**Tech Stack:** C# compiler (`csc.exe`), Windows PowerShell 5.1, JSON manifests, Git.

---

### Task 1: Replace hard-coded orchestration with a safe command surface

**Files:**
- Modify: `Invoke-CodexUltimateMegaRepair.ps1`
- Create: `tests/Test-CodexUltimateMegaRepair.ps1`

- [x] **Step 1: Write a parser/self-test harness**

```powershell
$result = & $exe -SelfTest
if ($LASTEXITCODE -ne 0 -or $result -notmatch 'SELFTEST_PASS') { throw 'self-test failed' }
```

- [x] **Step 2: Verify it fails against the legacy script because it lacks safe-mode guarantees**

```powershell
powershell.exe -NoProfile -File .\tests\Test-CodexUltimateMegaRepair.ps1
```

Expected: failure until the script reports `DEFAULT_MODE=Diagnose` and supports `-RepairTarget`.

- [x] **Step 3: Implement parameters and read-only diagnosis**

```powershell
param([switch]$Diagnose,[switch]$Repair,[string[]]$RepairTarget,[string]$Rollback,[switch]$SelfTest,[switch]$WhatIf)
if (-not $Repair -and -not $Rollback -and -not $SelfTest) { $Diagnose = $true }
```

- [x] **Step 4: Run the parser and self-test**

```powershell
powershell.exe -NoProfile -File .\Invoke-CodexUltimateMegaRepair.ps1 -SelfTest
```

Expected: `CODEX_ULTIMATE_MEGA_REPAIR_SELFTEST_PASS`.

### Task 2: Add transactional, restricted repairs and rollback

**Files:**
- Modify: `Invoke-CodexUltimateMegaRepair.ps1`
- Modify: `tests/Test-CodexUltimateMegaRepair.ps1`

- [x] **Step 1: Add test assertions for target validation and path containment**

```powershell
& $script -Repair -RepairTarget NotARealTarget -WhatIf
if ($LASTEXITCODE -eq 0) { throw 'unknown target accepted' }
```

- [x] **Step 2: Implement backup manifest, atomic replacement, and rollback**

```powershell
function Assert-CodexPath([string]$Path) { if (-not $Path.StartsWith($CodexHome,[StringComparison]::OrdinalIgnoreCase)) { throw 'outside .codex' } }
function Backup-Original([string]$Path) { Copy-Item -LiteralPath $Path -Destination $backup -Force }
```

- [x] **Step 3: Implement opt-in Hooks, Config, CompactPrompt, and CacheQuarantine actions**

```powershell
$validTargets = 'Hooks','Config','CompactPrompt','CacheQuarantine'
if ($RepairTarget | Where-Object { $_ -notin $validTargets }) { throw 'unknown repair target' }
```

- [x] **Step 4: Execute test suite without a repair invocation**

```powershell
powershell.exe -NoProfile -File .\tests\Test-CodexUltimateMegaRepair.ps1
```

Expected: `TEST_PASS`.

### Task 3: Harden the executable launcher and build artifacts

**Files:**
- Modify: `src\CodexUltimateMegaRepair\CodexUltimateMegaRepair.cs`
- Create: `build.ps1`
- Modify: `CodexUltimateMegaRepair.cmd`

- [x] **Step 1: Add launcher static test**

```powershell
if ((Get-Item .\bin\CodexUltimateMegaRepair.exe).Length -le 0) { throw 'missing exe' }
```

- [x] **Step 2: Compile the C# launcher from source**

```powershell
& $csc /nologo /target:exe /out:bin\CodexUltimateMegaRepair.exe src\CodexUltimateMegaRepair\CodexUltimateMegaRepair.cs
```

- [x] **Step 3: Run only the EXE self-test smoke check**

```powershell
.\bin\CodexUltimateMegaRepair.exe -SelfTest
```

Expected: `CODEX_ULTIMATE_MEGA_REPAIR_SELFTEST_PASS`.

### Task 4: Document and package

**Files:**
- Create: `README.md`
- Modify: `.gitignore`

- [x] **Step 1: Document safety guarantees, all commands, repairs, and rollback**

```markdown
Default mode is diagnostic. Repairs require `-Repair` and explicit targets.
```

- [ ] **Step 2: Check project status and commit only project files**

```powershell
git add .
git commit -m "Build transactional Codex repair suite"
git status --short
```

Expected: clean project repository.
