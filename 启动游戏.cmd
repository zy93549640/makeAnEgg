@echo off
setlocal
if defined GODOT_BIN if exist "%GODOT_BIN%" (
    start "" "%GODOT_BIN%" --path "%~dp0."
    exit /b 0
)
for %%G in (godot.exe godot4.exe) do (
    where /q %%G
    if not errorlevel 1 (
        start "" %%G --path "%~dp0."
        exit /b 0
    )
)
for %%G in ("%USERPROFILE%\Desktop\Godot\Godot_v4.*-stable_win64.exe") do (
    if exist "%%~fG" (
        start "" "%%~fG" --path "%~dp0."
        exit /b 0
    )
)
echo Set GODOT_BIN to the Godot 4.7 executable, or open project.godot in the editor.
pause
exit /b 1
