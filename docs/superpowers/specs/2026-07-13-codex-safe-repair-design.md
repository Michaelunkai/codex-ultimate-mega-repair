# Codex Ultimate Mega Repair: Safe Repair Design

## Purpose

Replace the fragile, path-specific repair orchestration with a Windows PowerShell 5-compatible Codex maintenance tool. It must incorporate the *useful* checks from `C:\Users\micha\bin\fix-codex.ps1` without its destructive behavior, and must never run merely because the executable is built or inspected.

## Safety contract

- Default mode is `-Diagnose`, which is strictly read-only except for writing its report under `%USERPROFILE%\.codex\logs`.
- Repair mode requires an explicit `-Repair` switch; each selected repair creates a timestamped transaction directory and manifest before changing a file.
- The tool never deletes files, overwrites backups, trims instruction files, creates junctions, resets state, or creates scheduled tasks automatically.
- Potentially oversized files are reported, not removed. Cache cleanup is an optional quarantine action that moves entries into the transaction directory and is reversible.
- `-Rollback <transactionId>` restores every file moved or changed by a completed transaction.
- Repairs are narrowly scoped, idempotent, and use atomic file replacement. Invalid JSON or TOML is never rewritten.

## Components

1. **C# launcher** resolves the PowerShell companion script relative to its own location, forwards arguments safely, and returns the child exit code.
2. **PowerShell suite** discovers Codex paths from `%USERPROFILE%`, `%LOCALAPPDATA%`, and the actual runtime directories rather than relying on fixed hashes or patched application paths.
3. **Diagnostics** inspect directory access, config and hook JSON validity, runtime availability, hook runtime references, file-size risks, and `codex doctor` availability. Results are saved as JSON and text logs.
4. **Repair actions** are opt-in: update stale `cua_node` hashes in valid `hooks.json`; set `hooks = true` in a simple valid TOML config; create the minimal compact-invariants prompt only if missing; and quarantine selected regenerable cache files. Every action is selected with `-RepairTarget`.
5. **Transactions** copy originals to `%USERPROFILE%\.codex\repair-backups\<timestamp-guid>` and record a JSON manifest. Rollback uses only that manifest and refuses paths outside `.codex`.
6. **Self-test** parses the script, validates expected parameter sets, verifies that default invocation cannot enter repair mode, and checks the launcher/script layout without applying repairs.

## Interface

```text
CodexUltimateMegaRepair.exe -Diagnose
CodexUltimateMegaRepair.exe -Diagnose -IncludeDoctor
CodexUltimateMegaRepair.exe -Repair -RepairTarget Hooks,Config,CompactPrompt
CodexUltimateMegaRepair.exe -Repair -RepairTarget CacheQuarantine -WhatIf
CodexUltimateMegaRepair.exe -Rollback <transaction-id>
CodexUltimateMegaRepair.exe -SelfTest
```

## Verification

- Static PowerShell parser check and script self-test.
- C# compilation using the installed C# compiler.
- EXE help/self-test smoke test only; no `-Repair` or `-Rollback` command is run.
- Assert generated EXE is non-empty and points to its adjacent script.

## Explicit non-goals

No tool can guarantee every future Codex failure is repairable. This suite favors evidence, reversible repairs, and actionable diagnostics over broad or destructive changes. It does not modify Codex binaries, credentials, sessions, plugins, archived sessions, workspace data, or third-party browser profiles.
