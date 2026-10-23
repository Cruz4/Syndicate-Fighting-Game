@echo off
set GODOT=C:\Users\jcruz\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe
set GAME=G:\Reverse Engine Anything\Syndicate Fighting Game\game
set OUT=G:\Reverse Engine Anything\Syndicate Fighting Game\build\syndicate_new.exe
"%GODOT%" --headless --path "%GAME%" --export-release "Windows Desktop" "%OUT%"
exit /b %ERRORLEVEL%
