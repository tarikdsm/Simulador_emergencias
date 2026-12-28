@echo off
setlocal
cd /d "%~dp0"
if not exist ".engine\Godot_v4.8-stable_win64.exe" (
    powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ".\tools\setup.ps1"
    if errorlevel 1 (
        pause
        exit /b 1
    )
)
start "" ".engine\Godot_v4.8-stable_win64.exe" --path game --editor
