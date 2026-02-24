# Export Vik prototype to HTML5/Web (for testing size and hosting).
# Run from repo root or from prototype/: .\prototype\export_web.ps1  or  .\export_web.ps1
# Add export preset in Godot: Project → Export → Add → Web.

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent (Get-Item $MyInvocation.MyCommand.Path).FullName
$ProjectDir = $ScriptDir
$ExportOutput = "../../Vik-web/index.html"
$PresetName = "Web"

# Resolve Godot executable
$Godot = $env:GODOT_PATH
if (-not $Godot) {
    $fromPath = Get-Command godot -ErrorAction SilentlyContinue
    if ($fromPath) { $Godot = $fromPath.Source }
}
if (-not $Godot) {
    $common = @(
        "C:\Godot\Godot_v4.6.1-stable_win64.exe",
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
  3. Add export preset in Godot: Project → Export → Add → Web, then run this script again
"@
}

# Ensure Vik-web directory exists (sibling of FjordGame, used for GitHub Pages)
$WebDir = Join-Path (Split-Path -Parent (Split-Path -Parent $ProjectDir)) "Vik-web"
if (-not (Test-Path $WebDir)) { New-Item -ItemType Directory -Path $WebDir | Out-Null }

# Remove wip_graphics junction if present so it is never included in export (dev-only textures).
$WipGraphicsJunction = Join-Path $ProjectDir "game_rendering\ship\assets\textures\wip_graphics"
if (Test-Path $WipGraphicsJunction) {
    Remove-Item -Path $WipGraphicsJunction -Force
    Write-Host "Removed wip_graphics junction so export does not bundle dev-only textures."
}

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

Write-Host "Exporting Vik (Web)..." -ForegroundColor Cyan
Write-Host "  Godot:   $Godot"
Write-Host "  Project: $ProjectDir"
Write-Host "  Output:  $ExportOutput"
Write-Host ""

$ExportHtmlPath = Join-Path (Split-Path -Parent (Split-Path -Parent $ProjectDir)) "Vik-web\index.html"
try {
    & $Godot --headless --path $ProjectDir --export-release $PresetName $ExportOutput
    $exitCode = $LASTEXITCODE
    # Godot headless may not set exit code on success; treat success if index.html was written
    if ($null -eq $exitCode -or $exitCode -eq '') {
        $exitCode = if (Test-Path $ExportHtmlPath) { 0 } else { 1 }
    }
} finally {
    if ($restoreLogging -and (Test-Path $ProjectGodotBak)) {
        Move-Item -Path $ProjectGodotBak -Destination $ProjectGodot -Force
        Write-Host "Restored project.godot (file_logging re-enabled for dev)."
    }
}

if ($exitCode -eq 0) {
    $webDir = Join-Path (Split-Path -Parent (Split-Path -Parent $ProjectDir)) "Vik-web"
    if (Test-Path $webDir) {
        $files = Get-ChildItem -Path $webDir -File -Recurse
        $totalBytes = ($files | Measure-Object -Property Length -Sum).Sum
        Write-Host ""
        Write-Host "Export OK: $webDir" -ForegroundColor Green
        Write-Host ""
        Write-Host "File sizes (GitHub limit per file: 100 MB):" -ForegroundColor Cyan
        foreach ($f in $files) {
            $sizeMb = [math]::Round($f.Length / 1MB, 2)
            $warn = if ($f.Length -gt 100MB) { "  [OVER 100 MB]" } else { "" }
            Write-Host ("  {0,-40} {1,10:N2} MB{2}" -f $f.Name, $sizeMb, $warn)
        }
        $totalMb = [math]::Round($totalBytes / 1MB, 2)
        Write-Host ("  {0,-40} {1,10:N2} MB (total)" -f "---", $totalMb)
        Write-Host ""
        Write-Host "Serve the folder with a local web server or upload to GitHub Pages / Netlify / Itch.io."
    } else {
        Write-Host ""
        Write-Host "Export OK (output folder not found for size summary)." -ForegroundColor Green
    }
} else {
    Write-Host ""
    Write-Host "Export failed (exit code $exitCode)." -ForegroundColor Red
    Write-Host "If preset is missing: In Godot Editor go to Project → Export → Add → Web, then run again."
}
exit [int]$exitCode
