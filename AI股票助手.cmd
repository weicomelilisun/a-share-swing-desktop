@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -STA -File "%~dp0main.ps1"
if errorlevel 1 pause
