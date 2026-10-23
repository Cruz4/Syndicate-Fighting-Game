@echo off
title Syndicate Play
cd /d "%~dp0.."
echo Starting a PUBLIC play link (Cloudflare tunnel or ngrok).
echo Close this window or run tools\stop_play.bat to take it offline.
echo.

where cloudflared >nul 2>&1
if errorlevel 1 (
  where ngrok >nul 2>&1
  if errorlevel 1 (
    echo Need cloudflared or ngrok on PATH for a public https link.
    echo   cloudflared: https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/
    echo Without that, use tools\start_play.bat and stay on the same Wi-Fi,
    echo or port-forward 8787.
    pause
    exit /b 1
  )
)

set PYTHONUNBUFFERED=1
if exist "tools\.venv\Scripts\python.exe" (
  "tools\.venv\Scripts\python.exe" -u "tools\netplay\serve.py" --tunnel
) else (
  python -u "tools\netplay\serve.py" --tunnel
)
if errorlevel 1 pause
