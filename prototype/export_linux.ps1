# Export Vik prototype to a single Linux executable (no Godot required to run).
# Run from repo root or from prototype/: pwsh ./prototype/export_linux.ps1  or  pwsh ./export_linux.ps1
# Requires PowerShell Core (pwsh) on Linux. Add a Linux/X11 export preset in Godot Editor first.

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent (Get-Item $MyInvocation.MyCommand.Path).FullName
$ProjectDir = $ScriptDir
$ExportOutput = "exports/Vik.x86_64"
$PresetName = "Linux/X11"

# Resolve Godot executable (Linux paths)
$Godot = $env:GODOT_PATH
if (-not $Godot) {
    $fromPath = Get-Command godot -ErrorAction SilentlyContinue
    if ($fromPath) { $Godot = $fromPath.Source }
}
if (-not $Godot) {
    $common = @(
        "/usr/bin/godot",
        "/usr/local/bin/godot",
        "$HOME/Godot/Godot_v4.6-stable_linux.x86_64",
        "$HOME/Godot/Godot_v4.5-stable_linux.x86_64",
        "$HOME/Godot/Godot_v4.4-stable_linux.x86_64",
        "$HOME/Godot/Godot_v4.3-stable_linux.x86_64",
        "$HOME/Godot/Godot_v4.2-stable_linux.x86_64",
        "$HOME/Godot/Godot_v4.1-stable_linux.x86_64",
        "$HOME/Godot/Godot_v4.0-stable_linux.x86_64"
    )
    foreach ($p in $common) {
        if (Test-Path $p) { $Godot = $p; break }
    }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    Write-Error @"
Godot executable not found. Do one of:
  1. Add Godot to PATH (e.g. install via package manager or extract to ~/Godot)
  2. Set env var: `$env:GODOT_PATH = "/path/to/Godot_v4.x_linux.x86_64"
  3. Add export preset in Godot: Editor → Project → Export → Add → Linux/X11, then run this script again
"@
}

# Ensure exports directory exists
$ExportsDir = Join-Path $ProjectDir "exports"
if (-not (Test-Path $ExportsDir)) { New-Item -ItemType Directory -Path $ExportsDir | Out-Null }

# Disable file logging in project.godot for export (dev-only in repo)
$ProjectGodot = Join-Path $ProjectDir "project.godot"
$ProjectGodotBak = Join-Path $ProjectDir "project.godot.export_bak"
$restoreLogging = $false
if (Test-Path $ProjectGodot) {
    $content = Get-Content $ProjectGodot -Raw
    if ($content -match 'file_logging/enable_file_logging=true') {
        Set-Content -Path $ProjectGodotBak -Value $content -NoNewline
        Set-Content -Path $ProjectGodot -Value ($content -replace 'file_logging/enable_file_logging=true', 'file_logging/enable_file_logging=false') -NoNewline
        $restoreLogging = $true
    }
}

Write-Host "Exporting Vik (Linux)..." -ForegroundColor Cyan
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
    Write-Host "Make executable if needed: chmod +x $ExportOutput"
    Write-Host "You can distribute this file; recipient runs it on Linux (no Godot)."
} else {
    Write-Host ""
    Write-Host "Export failed (exit code $exitCode)." -ForegroundColor Red
    Write-Host "If preset is missing: In Godot Editor go to Project → Export → Add → Linux/X11, then run again."
}
exit $exitCode
