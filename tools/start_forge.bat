@echo off
setlocal
cd /d "%~dp0.."
if exist "tools\forge\config.local.json" (
  call "%~dp0start_forge_local.bat"
  exit /b %ERRORLEVEL%
)
echo No tools\forge\config.local.json — starting Forge in OpenAI image mode.
echo For local GPU images: run tools\use_forge_local.bat then start again.
set PY=tools\.venv\Scripts\python.exe
set STORAGE=%APPDATA%\Godot\app_userdata\Syndicate Fighting Game
if not exist "%PY%" (
  echo Missing Python venv at tools\.venv
  exit /b 1
)
"%PY%" tools\forge\server.py --storage "%STORAGE%" --port 8766
