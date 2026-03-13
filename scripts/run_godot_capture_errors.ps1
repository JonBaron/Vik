# Run Godot headless and capture all errors to log file
# Usage: .\run_godot_capture_errors.ps1 [project_path]
# Example: .\run_godot_capture_errors.ps1 "c:\Source\JonTech\Vik-code\prototype"

$GodotExe = "C:\Godot\Godot_v4.6.1-stable_win64_console.exe"
$ProjectPath = $args[0]
$LogDir = "c:\Source\JonTech\Vik-code\logs"

if (-not $ProjectPath) {
    Write-Host "Usage: .\run_godot_capture_errors.ps1 <project_path>"
    Write-Host "  prototype:  .\run_godot_capture_errors.ps1 `"c:\Source\JonTech\Vik-code\prototype`""
    Write-Host "  ocean:      .\run_godot_capture_errors.ps1 `"c:\Source\JonTech\Vik-code\GodotOceanWaves-main`""
    exit 1
}

$ProjectName = Split-Path $ProjectPath -Leaf
$LogFile = Join-Path $LogDir "godot_$($ProjectName -replace '[^a-zA-Z0-9]','_')_errors.txt"

Write-Host "Running Godot editor (headless) for: $ProjectPath"
Write-Host "Log file: $LogFile"

& $GodotExe --path $ProjectPath --headless -e --quit-after 100 2>&1 | Out-File -FilePath $LogFile -Encoding utf8

Write-Host "Done. Check $LogFile for output and errors."
