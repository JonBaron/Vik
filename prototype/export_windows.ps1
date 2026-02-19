# Export Vik prototype to a single Windows .exe (no Godot required to run).
# Run from repo root or from prototype/: .\prototype\export_windows.ps1  or  .\export_windows.ps1

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent (Get-Item $MyInvocation.MyCommand.Path).FullName
$ProjectDir = $ScriptDir
$ExportOutput = "exports/Vik.exe"
$PresetName = "Windows Desktop"

# Resolve Godot executable
$Godot = $env:GODOT_PATH
if (-not $Godot) {
    $fromPath = Get-Command godot -ErrorAction SilentlyContinue
    if ($fromPath) { $Godot = $fromPath.Source }
}
if (-not $Godot) {
    $common = @(
        "C:\Program Files\Godot\Godot_v4.6-stable_win64.exe",
        "C:\Program Files\Godot\Godot_v4.5-stable_win64.exe",
        "C:\Program Files\Godot\Godot_v4.4-stable_win64.exe",
        "C:\Program Files\Godot\Godot_v4.3-stable_win64.exe",
        "C:\Program Files\Godot\Godot_v4.2-stable_win64.exe",
        "C:\Program Files\Godot\Godot_v4.1-stable_win64.exe",
        "C:\Program Files\Godot\Godot_v4.0-stable_win64.exe"
    )
    foreach ($p in $common) {
        if (Test-Path $p) { $Godot = $p; break }
    }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    Write-Error @"
Godot executable not found. Do one of:
  1. Add Godot to PATH (e.g. install via Scoop: scoop install godot)
  2. Set env var: `$env:GODOT_PATH = "C:\path\to\Godot_v4.x_win64.exe"
  3. Place this script in the same folder as Godot and set GODOT_PATH there
"@
}

# Ensure exports directory exists
$ExportsDir = Join-Path $ProjectDir "exports"
if (-not (Test-Path $ExportsDir)) { New-Item -ItemType Directory -Path $ExportsDir | Out-Null }

# Disable file logging in project.godot for export (dev-only in repo)
$ProjectGodot = Join-Path $ProjectDir "project.godot"
$ProjectGodotBak = Join-Path $ProjectDir "project.godot.export_bak"
$restoreLogging = $false
$content = Get-Content $ProjectGodot -Raw
if ($content -match 'file_logging/enable_file_logging=true') {
    Set-Content -Path $ProjectGodotBak -Value $content -NoNewline
    Set-Content -Path $ProjectGodot -Value ($content -replace 'file_logging/enable_file_logging=true', 'file_logging/enable_file_logging=false') -NoNewline
    $restoreLogging = $true
}

Write-Host "Exporting Vik (Windows)..." -ForegroundColor Cyan
Write-Host "  Godot:   $Godot"
Write-Host "  Project: $ProjectDir"
Write-Host "  Output:  $ExportOutput"
Write-Host ""

try {
& $Godot --headless --path $ProjectDir --export-release $PresetName $ExportOutput
$exitCode = $LASTEXITCODE
} finally {
    if ($restoreLogging -and (Test-Path $ProjectGodotBak)) {
        Move-Item -Path $ProjectGodotBak -Destination $ProjectGodot -Force
        Write-Host "Restored project.godot (file_logging re-enabled for dev)."
    }
}

if ($exitCode -eq 0) {
    $exePath = Join-Path $ProjectDir $ExportOutput
    Write-Host ""
    Write-Host "Export OK: $exePath" -ForegroundColor Green
    Write-Host "You can zip this .exe and send it; recipient runs it on Windows (no Godot)."
} else {
    Write-Host ""
    Write-Host "Export failed (exit code $exitCode)." -ForegroundColor Red
}
exit $exitCode
