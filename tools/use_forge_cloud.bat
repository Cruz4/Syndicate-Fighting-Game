@echo off
setlocal
cd /d "%~dp0.."
if exist "tools\forge\config.local.json" (
  del /F "tools\forge\config.local.json"
  echo Removed config.local.json — Forge will use OpenAI for images again.
) else (
  echo Already in cloud image mode (no config.local.json).
)
echo Restart the forge server (tools\start_forge.bat) and Create Fighter in-game.
