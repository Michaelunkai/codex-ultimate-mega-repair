@echo off
setlocal
set "SCRIPT=F:\study\AI_ML\AI_and_Machine_Learning\Artificial_Intelligence\cli\codex\codex-ultimate-mega-repair\Invoke-CodexUltimateMegaRepair.ps1"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
exit /b %ERRORLEVEL%
