@echo off
setlocal
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File ".\tools\setup.ps1" -IfNeeded
if errorlevel 1 goto failed
start "" ".engine\Godot_v4.8-stable_win64.exe" --path game
exit /b 0
:failed
echo Nao foi possivel preparar a engine. Veja a mensagem acima.
pause
exit /b 1
