@echo off
setlocal
cd /d "%~dp0"
echo ============================================================
echo Portal STA Cloud Android - Clean
echo ============================================================
echo 1. Clean build files: node_modules, output, dist, target, caches
echo 2. Deep clean: option 1 plus .tools and .xwin-cache
echo 0. Exit
echo.
echo Both options KEEP .private-signing, source code and Git.
echo Portal Gradle/Kotlin daemons holding this project's helper JAR will be stopped.
echo Output installers will be deleted. Upload/copy them first if needed.
echo Restore tools with install-package.bat or start a build to download them.
echo.
if /I "%~1"=="-NoPause" goto automated
choice /C 120 /N /M "Choose [1/2/0]: "
if errorlevel 3 exit /b 0
if errorlevel 2 goto deep
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\clean.ps1"
goto result
:deep
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\clean.ps1" -Deep
:result
set "STA_CLEAN_EXIT=%ERRORLEVEL%"
if not "%STA_CLEAN_EXIT%"=="0" echo CLEAN FAILED. Read the error above.
echo.
pause
exit /b %STA_CLEAN_EXIT%
:automated
set "PORTAL_CLEAN_ARGS=%*"
set "PORTAL_CLEAN_ARGS=%PORTAL_CLEAN_ARGS:~9%"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\clean.ps1" %PORTAL_CLEAN_ARGS%
exit /b %ERRORLEVEL%
