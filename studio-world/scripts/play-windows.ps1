# Studio World — one-shot Windows setup + play
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $Root

Write-Host ""
Write-Host "=== Studio World ===" -ForegroundColor Cyan
Write-Host "Root: $Root"
Write-Host ""

function Test-Node {
  try {
    $v = node -v 2>$null
    if ($v) { Write-Host "Node $v OK"; return $true }
  } catch {}
  Write-Host "ERROR: Install Node.js LTS from https://nodejs.org/ then run PLAY.bat again." -ForegroundColor Red
  return $false
}

function Install-Npm($dir) {
  if (-not (Test-Path $dir)) { return }
  Write-Host "npm install in $dir ..."
  Push-Location $dir
  npm install --no-fund --no-audit 2>&1 | Out-Host
  Pop-Location
}

function Start-GameServer {
  $serverDir = Join-Path $Root "server"
  $port = 4100
  try {
    $existing = Get-NetTCPConnection -LocalPort $port -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) {
      Write-Host "Game server already listening on port $port — skipping start." -ForegroundColor Yellow
      return
    }
  } catch {}
  Write-Host "Starting game server on http://127.0.0.1:$port ..."
  Start-Process -FilePath "node" -ArgumentList "index.mjs" -WorkingDirectory $serverDir -WindowStyle Minimized
  Start-Sleep -Seconds 1
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$port/health" -UseBasicParsing -TimeoutSec 5
    if ($r.StatusCode -eq 200) { Write-Host "Server health OK" -ForegroundColor Green }
  } catch {
    Write-Host "WARN: Server may still be starting. Wait a few seconds and press F5 in Godot." -ForegroundColor Yellow
  }
}

function Get-GodotExe {
  $pathFile = Join-Path $Root "tools\godot_path.txt"
  if (Test-Path $pathFile) {
    $p = (Get-Content $pathFile -Raw).Trim()
    if ($p -and (Test-Path $p)) { return $p }
  }
  $candidates = @(
    "$env:ProgramFiles\Godot\Godot_v4.7-stable_win64.exe",
    "$env:ProgramFiles\Godot\Godot_v4.7-stable_win64_console.exe",
    "$env:ProgramFiles\Godot\Godot.exe",
    "$env:LOCALAPPDATA\Programs\Godot\Godot_v4.7-stable_win64.exe",
    "$env:LOCALAPPDATA\Programs\Godot\Godot.exe"
  )
  foreach ($c in $candidates) {
    if (Test-Path $c) { return $c }
  }
  $found = Get-ChildItem -Path "$env:ProgramFiles", "$env:LOCALAPPDATA\Programs" -Filter "Godot*.exe" -Recurse -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match "4\.7|Godot_v4" } | Select-Object -First 1
  if ($found) { return $found.FullName }
  return $null
}

function Open-GodotProject {
  $project = Join-Path $Root "client\project.godot"
  if (-not (Test-Path $project)) {
    Write-Host "Missing $project" -ForegroundColor Red
    return
  }
  $godot = Get-GodotExe
  if (-not $godot) {
    Write-Host ""
    Write-Host "Godot 4.7 not found automatically." -ForegroundColor Yellow
    Write-Host "1) Install from https://godotengine.org/download"
    Write-Host "2) Put the full path to Godot.exe in: tools\godot_path.txt"
    Write-Host "3) Open folder client\ in Godot, press F5"
    Start-Process explorer.exe (Join-Path $Root "client")
    return
  }
  Write-Host "Opening Godot: $godot"
  Start-Process -FilePath $godot -ArgumentList @("--editor", "`"$project`"")
  Write-Host ""
  Write-Host "In Godot press F5 to play." -ForegroundColor Green
}

if (-not (Test-Node)) { exit 1 }

$curated = Join-Path $Root "client\assets\sbs_curated\floor_marble.png"
if (-not (Test-Path $curated)) {
  Write-Host "Fetching CC0 isometric art packs (first run)..."
  bash (Join-Path $Root "scripts\fetch-cc0-iso-packs.sh") 2>&1 | Out-Host
  python3 (Join-Path $Root "scripts\import-external-assets.py") 2>&1 | Out-Host
}

Install-Npm (Join-Path $Root "server")
Install-Npm (Join-Path $Root "bridge")

function Start-Bridge {
  $bridgeDir = Join-Path $Root "bridge"
  $port = 39200
  try {
    $existing = Get-NetTCPConnection -LocalPort $port -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) { return }
  } catch {}
  Write-Host "Starting game bridge on ws://127.0.0.1:$port/bridge (Studio 4000 optional) ..."
  Start-Process -FilePath "node" -ArgumentList "index.mjs" -WorkingDirectory $bridgeDir -WindowStyle Minimized
}

Start-GameServer
Start-Bridge
Open-GodotProject

Write-Host ""
Write-Host "Done. Keep this window open while you play (server runs in background)." -ForegroundColor Cyan
Write-Host "Read PLAY.md for controls and asset locations."
Write-Host ""
