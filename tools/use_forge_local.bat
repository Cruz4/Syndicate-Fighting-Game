@echo off
setlocal
cd /d "%~dp0.."
if not exist "tools\forge\config.local.json" (
  copy /Y "tools\forge\config.local.json.example" "tools\forge\config.local.json"
)
echo Local Forge enabled (tools\forge\config.local.json).
echo   Images: your GPU via tools\start_forge_local.bat
echo   Text:   director_offline=true — no OpenAI needed for plans/review
echo.
echo Next: close any old Forge window, then run tools\start_forge_local.bat
