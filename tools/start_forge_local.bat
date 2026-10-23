@echo off
setlocal
cd /d "%~dp0.."
set PY=tools\.venv\Scripts\python.exe
set STORAGE=%APPDATA%\Godot\app_userdata\Syndicate Fighting Game

if not exist "%PY%" (
  echo Missing Python venv at tools\.venv
  exit /b 1
)

if not exist "tools\forge\config.local.json" (
  echo Copy tools\forge\config.local.json.example to tools\forge\config.local.json
  copy /Y "tools\forge\config.local.json.example" "tools\forge\config.local.json"
)

echo Stopping leftover Forge / SD copies...
for /f "tokens=5" %%p in ('netstat -ano ^| findstr ":8767" ^| findstr LISTENING') do taskkill /F /PID %%p >nul 2>&1
for /f "tokens=5" %%p in ('netstat -ano ^| findstr ":8766" ^| findstr LISTENING') do taskkill /F /PID %%p >nul 2>&1
timeout /t 2 /nobreak >nul

findstr /I /C:"\"preset\": \"http\"" "tools\forge\config.local.json" >nul
if %ERRORLEVEL%==0 goto start_sd
echo Not starting local SDXL Turbo.
"%PY%" -c "import json; p=json.load(open(r'tools\forge\config.local.json',encoding='utf-8')).get('preset','?'); print('Image preset: '+str(p))"
goto start_forge

:start_sd
echo Starting ONE local image server on 8767 (first launch may download SDXL Turbo)...
echo Leave that window open. Do not run this bat again while it is open.
start "Syndicate Local SD" "%PY%" tools\forge\local_sd_server.py --port 8767 --preload --fast --no-warmup
echo Waiting for SD server to answer on /health...
set /a TRIES=0
:wait_sd
timeout /t 3 /nobreak >nul
"%PY%" -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8767/health', timeout=3)" 2>nul
if %ERRORLEVEL%==0 goto start_forge
set /a TRIES+=1
if %TRIES% LSS 40 goto wait_sd
echo WARNING: Local SD did not respond yet. Forge will start anyway.

:start_forge
echo Starting forge factory on 8766...
echo The next lines should say Loading factory jobs... then Forge is live.
"%PY%" -u tools\forge\server.py --storage "%STORAGE%" --port 8766
echo.
echo Forge window closed (factory stopped).
pause
