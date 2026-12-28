@echo off
setlocal
cd /d "%~dp0"
if not exist ".engine\Godot_v4.8-stable_win64.exe" goto setup
if not exist "game\.godot\imported" goto setup
goto play
:setup
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ".\tools\setup.ps1"
if errorlevel 1 goto failed
:play
start "" ".engine\Godot_v4.8-stable_win64.exe" --path game
exit /b 0
:failed
echo Nao foi possivel preparar a engine. Veja a mensagem acima.
pause
exit /b 1
