# Build standalone dist\groq_stt.exe from groq_stt.ahk
# Usage: .\build.ps1

$ErrorActionPreference = "Stop"

$Root = $PSScriptRoot
$Script = Join-Path $Root "groq_stt.ahk"
$DistDir = Join-Path $Root "dist"
$OutExe = Join-Path $DistDir "groq_stt.exe"
$Icon = Join-Path $Root "tmp\app_icon.ico"

$AhkBase = "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
if (-not (Test-Path $AhkBase)) {
    throw "AutoHotkey v2 not found at: $AhkBase"
}

$Ahk2ExeCandidates = @(
    (Join-Path $Root "tmp\ahk2exe\Ahk2Exe.exe"),
    "C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe"
)
$Ahk2Exe = $Ahk2ExeCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $Ahk2Exe) {
    throw "Ahk2Exe.exe not found. Download it from https://github.com/AutoHotkey/Ahk2Exe/releases into tmp\ahk2exe\ or install via AutoHotkey Setup."
}

Write-Host "1) Validating groq_stt.ahk..." -ForegroundColor Cyan
$ValProc = Start-Process -FilePath $AhkBase -ArgumentList '/ErrorStdOut', '/validate', "`"$Script`"" -Wait -PassThru -NoNewWindow
if ($ValProc.ExitCode -ne 0) {
    throw "Syntax validation failed (exit $($ValProc.ExitCode))."
}

New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$ArgsList = @(
    '/in', "`"$Script`"",
    '/out', "`"$OutExe`"",
    '/base', "`"$AhkBase`"",
    '/silent'
)
if (Test-Path $Icon) {
    $ArgsList += @('/icon', "`"$Icon`"")
}

Write-Host "2) Compiling with Ahk2Exe..." -ForegroundColor Cyan
$Proc = Start-Process -FilePath $Ahk2Exe -ArgumentList $ArgsList -Wait -PassThru
if ($Proc.ExitCode -ne 0) {
    throw "Ahk2Exe failed (exit $($Proc.ExitCode))."
}

$Info = Get-Item $OutExe
$SizeMB = [math]::Round($Info.Length / 1MB, 2)
Write-Host "OK -> $OutExe ($SizeMB MB)" -ForegroundColor Green
