# Codex Ultimate Mega Repair

`CodexUltimateMegaRepair.exe` is a Windows companion for diagnosing and safely repairing selected local Codex configuration problems. It does **not** run a repair by default.

## Safety model

- Default invocation diagnoses and writes a JSON report under `%USERPROFILE%\.codex\logs`.
- Repairs require both `-Repair` and one or more explicit `-RepairTarget` values.
- Before a repair, originals are copied to `%USERPROFILE%\.codex\repair-backups\<transaction-id>` with a manifest.
- It never deletes sessions, plugins, workspaces, credentials, Codex binaries, or browser data.
- Cache cleanup is a reversible quarantine, never a deletion.

## Commands

```powershell
# Read-only diagnosis
.\bin\CodexUltimateMegaRepair.exe
.\bin\CodexUltimateMegaRepair.exe -Diagnose -IncludeDoctor

# Verify the installed package without changing Codex
.\bin\CodexUltimateMegaRepair.exe -SelfTest

# Preview a specifically requested repair without changing anything
.\bin\CodexUltimateMegaRepair.exe -Repair -RepairTarget Hooks,Config -WhatIf

# Apply explicit, backed-up repairs
.\bin\CodexUltimateMegaRepair.exe -Repair -RepairTarget Hooks,Config,CompactPrompt

# Restore a completed repair transaction
.\bin\CodexUltimateMegaRepair.exe -Rollback <transaction-id>
```

Available targets are `Hooks`, `Config`, `CompactPrompt`, and `CacheQuarantine`.

## Build and test

```powershell
.\build.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\Test-CodexUltimateMegaRepair.ps1
.\bin\CodexUltimateMegaRepair.exe -SelfTest
```

The compiled executable launches the adjacent PowerShell script relative to its own `bin` directory, so the project folder must remain intact.
