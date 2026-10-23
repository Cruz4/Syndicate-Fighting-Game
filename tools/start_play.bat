@echo off
title Syndicate Play
cd /d "%~dp0.."
echo Starting the play-link server from:
echo   %CD%
echo.
echo Same Wi-Fi: send the LAN URL.
echo Over the internet: run tools\start_play_public.bat instead.
echo Offline / updates: close this window, or tools\stop_play.bat
echo.

set PYTHONUNBUFFERED=1
if exist "tools\.venv\Scripts\python.exe" (
  "tools\.venv\Scripts\python.exe" -u "tools\netplay\serve.py"
) else (
  where python >nul 2>&1
  if errorlevel 1 (
    echo Install Python, or use the project's tools\.venv
    pause
    exit /b 1
  )
  python -u "tools\netplay\serve.py"
)
if errorlevel 1 pause
