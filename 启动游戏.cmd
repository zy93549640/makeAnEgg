@echo off
setlocal
if defined GODOT_BIN if exist "%GODOT_BIN%" (
    set "GAME_GODOT=%GODOT_BIN%"
    goto launch
)
for %%G in (godot.exe godot4.exe) do (
    where /q %%G
    if not errorlevel 1 (
        set "GAME_GODOT=%%G"
        goto launch
    )
)
for %%G in ("%USERPROFILE%\Desktop\Godot\Godot_v4.*-stable_win64.exe") do (
    if exist "%%~fG" (
        set "GAME_GODOT=%%~fG"
        goto launch
    )
)
echo Set GODOT_BIN to the Godot 4.7 executable, or open project.godot in the editor.
pause
exit /b 1

:launch
echo Checking and importing project resources...
echo Godot: "%GAME_GODOT%"
"%GAME_GODOT%" --version
rem Git contains source assets; each computer must build its own .godot cache.
rem Run an incremental import on every launch so newly pulled assets work too.
"%GAME_GODOT%" --headless --path "%~dp0." --editor --import
if errorlevel 1 (
    echo Resource import failed. Check the errors above before starting the game.
    pause
    exit /b 1
)
start "" "%GAME_GODOT%" --path "%~dp0."
exit /b 0
