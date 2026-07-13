[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$source = Join-Path $root 'src\CodexUltimateMegaRepair\CodexUltimateMegaRepair.cs'
$outputDir = Join-Path $root 'bin'
$output = Join-Path $outputDir 'CodexUltimateMegaRepair.exe'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { throw 'C# compiler csc.exe was not found.' }
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
& $csc /nologo /target:exe /optimize+ /out:$output $source
if ($LASTEXITCODE -ne 0) { throw "C# compilation failed with exit code $LASTEXITCODE" }
if (-not (Test-Path -LiteralPath $output -PathType Leaf) -or (Get-Item -LiteralPath $output).Length -le 0) { throw 'Build output is missing or empty.' }
Write-Host "BUILD_PASS=$output"
