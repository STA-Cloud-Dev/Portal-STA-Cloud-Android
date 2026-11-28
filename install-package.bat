@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0"
if errorlevel 1 exit /b 1
title Portal STA Cloud - Android build tools
set "PORTAL_ARGS=%*"
set "PORTAL_PAUSE=1"
if /I not "%~1"=="-NoPause" goto run
set "PORTAL_PAUSE=0"
set "PORTAL_ARGS=%PORTAL_ARGS:~9%"
:run
echo Portal STA Cloud - Android build tools
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install-packages.ps1" -Platform Android %PORTAL_ARGS%
set "PORTAL_EXIT=%ERRORLEVEL%"
if not "%PORTAL_EXIT%"=="0" echo FAILED. Read the error above for details.
if "%PORTAL_PAUSE%"=="1" pause
exit /b %PORTAL_EXIT%
