@echo off
setlocal
set ROOT=%~dp0..
set GAME=%ROOT%\game
set OUT=%ROOT%\build\syndicate.apk
set /p GODOT=<"%ROOT%\tools\godot_path.txt"
if not exist "%GODOT%" (
  echo Set tools\godot_path.txt to your Godot 4.7 console executable.
  exit /b 1
)
if not exist "%ROOT%\tools\android-debug.keystore" (
  echo Create tools\android-debug.keystore first, or run build_android_apk.sh once.
  exit /b 1
)
"%GODOT%" --headless --path "%GAME%" --export-debug "Android" "%OUT%"
dir "%OUT%"
