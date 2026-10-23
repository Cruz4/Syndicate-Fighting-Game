@echo off
setlocal
cd /d "%~dp0..\.."
set PY=tools\.venv\Scripts\python.exe
if not exist "%PY%" set PY=python

rem Every Nocturne clip that is under its md budget or is an affine copy of another move.
rem Left alone (pack art at budget, reads correctly): dash teleport counter_parry light_hit_reaction heavy_hit_reaction
set CLIPS=idle,walk_forward,walk_backward,crouch,jump,light_quick,heavy_normal,knockout,fang_slash,shadow_step,vamp_kick,goth_uppercut,mist_displace,low_spikes,rage_subgenre,crimson_stage,the_narcissist,light_b,light_c,elbow,crouch_light,air_l,heavy_b,crouch_heavy,air_m,air_h,air_k,low_sweep,run,charge,jump_forward,jump_backward,air_hit_light,air_hit_heavy,air_tumble,thrown,thrown_up,grabbed,select,intro,air_parry,uppercut,stand_block,crouch_block,parry_stun,chase,crash,throw,exchange,reflect,surge

echo Waiting for the local SD server to be free (another Forge job may be using the GPU)...
"%PY%" tools\forge\_wait_sd.py --idle || goto :fail

echo.
echo Drawing Nocturne clips from docs\sprite_briefs\04_nocturne.md ...
"%PY%" tools\forge\redraw.py gen nocturne --only %CLIPS% --workers 1

echo.
echo Publishing accepted clips into game assets (backup in tools\_backup_redraw\nocturne)...
"%PY%" tools\forge\redraw.py publish nocturne --only %CLIPS%

echo.
echo Running QA audit...
"%PY%" tools\forge\audit_clips.py --fighter nocturne --repair-list
echo.
echo Status:
"%PY%" tools\forge\redraw.py status nocturne
echo.
echo If clips still FAIL, check tools\forge\redraw\nocturne\log.txt and re-run:
echo   %PY% tools\forge\redraw.py gen nocturne --only CLIP --redo CLIP --workers 1
pause
exit /b 0

:fail
echo Local SD server never became ready. Start it with tools\start_forge_local.bat (see tools\forge\LOCAL_FORGE.md).
pause
exit /b 1
