@echo off
title Syndicate Web Export
cd /d "%~dp0.."
echo Exporting the browser build to build\web
echo This can take a while (sprite pack is large). Close the running game first if export complains.
echo.

set GODOT=
if not "%GODOT_BIN%"=="" set "GODOT=%GODOT_BIN%"
if "%GODOT%"=="" if exist "C:\Users\jcruz\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" set "GODOT=C:\Users\jcruz\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
if "%GODOT%"=="" (
  where godot >nul 2>&1
  if not errorlevel 1 for /f "delims=" %%G in ('where godot') do (
    set "GODOT=%%G"
    goto :export
  )
)

:export
if "%GODOT%"=="" (
  echo Could not find Godot. Set GODOT_BIN to Godot_v4.7.2-stable_win64_console.exe
  pause
  exit /b 1
)

mkdir "build\web" >nul 2>&1
"%GODOT%" --headless --path game --export-release "Web" "..\build\web\index.html"
if errorlevel 1 (
  echo Export failed. Open Godot, Project - Export, confirm the Web preset and templates.
  pause
  exit /b 1
)
echo.
echo Web build is in build\web
echo Start tools\start_play.bat (or start_play_public.bat) so a friend can open the link.
pause
