@echo off
title Syndicate Sprite Studio
cd /d "%~dp0.."
echo Starting Sprite Studio from:
echo   %CD%
echo Push clip writes into this folder's game files.

where python >nul 2>&1
if errorlevel 1 (
  echo Install Python from https://www.python.org/downloads/
  echo Check "Add python.exe to PATH", then run this again.
  pause
  exit /b 1
)

"tools\.venv\Scripts\python.exe" -c "import sys" >nul 2>&1
if errorlevel 1 (
  echo Setting up Sprite Studio on this computer...
  if exist "tools\.venv" rmdir /s /q "tools\.venv"
  python -m venv "tools\.venv"
  if errorlevel 1 (
    echo Python venv failed.
    pause
    exit /b 1
  )
)

"tools\.venv\Scripts\python.exe" -m pip install -q -r "tools\sprite_studio\requirements.txt"
if errorlevel 1 (
  echo Could not install pillow/numpy.
  pause
  exit /b 1
)

"tools\.venv\Scripts\python.exe" "tools\sprite_studio\server.py"
if errorlevel 1 pause
