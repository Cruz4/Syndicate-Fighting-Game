@echo off
setlocal
cd /d "%~dp0..\.."
set PY=tools\.venv\Scripts\python.exe
set CLIPS=teleport,counter_parry,knockout,smoke_screen,order_up,the_feast,heavy_market,the_masterpiece,light_c,air_l,heavy_b,air_m,air_h,run,jump_forward

echo Publishing accepted redraw output into game assets...
"%PY%" tools\forge\redraw.py publish sauce_boss --only %CLIPS%

echo.
echo Running QA audit...
"%PY%" tools\forge\audit_clips.py --fighter sauce_boss --repair-list
echo.
echo If clips still FAIL, check tools\forge\redraw\sauce_boss\log.txt and re-run:
echo   %PY% tools\forge\redraw.py gen sauce_boss --only CLIP --redo CLIP --workers 1
pause
