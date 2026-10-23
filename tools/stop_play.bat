@echo off
cd /d "%~dp0.."
echo Stopping the play-link server...
if exist "tools\.venv\Scripts\python.exe" (
  "tools\.venv\Scripts\python.exe" -c "import urllib.request; urllib.request.urlopen(urllib.request.Request('http://127.0.0.1:8787/api/stop', method='POST'), timeout=2)" 2>nul
)
powershell -NoProfile -Command "if (Test-Path 'tools\netplay\.play.pid') { Stop-Process -Id (Get-Content 'tools\netplay\.play.pid') -Force -ErrorAction SilentlyContinue; Remove-Item 'tools\netplay\.play.pid' -ErrorAction SilentlyContinue }"
taskkill /FI "WINDOWTITLE eq Syndicate Play*" /F >nul 2>&1
echo Play link is offline. Arcade and Versus still work.
pause
