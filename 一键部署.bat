@echo off
chcp 65001 >nul
title UrsaMajor - one-click install
rem Any failure pauses so the message stays readable; with arguments (scripted use) it does not.
echo ==================================================
echo    UrsaMajor  one-click install / update
echo    No Python, no admin rights needed. Just wait.
echo ==================================================
echo.
set "PS1=%~dp0deploy.ps1"
if exist "%PS1%" goto run
set "PS1=%TEMP%\UrsaMajor_deploy.ps1"
if exist "%PS1%" del /q "%PS1%"
echo Downloading installer script...
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/0000000042/UrsaMajor/releases/latest/download/deploy.ps1' -OutFile '%PS1%'"
if exist "%PS1%" goto run
echo.
echo Download failed. Check your internet connection and run this file again.
set "RC=1"
goto fail
:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" %*
set "RC=%ERRORLEVEL%"
if "%RC%"=="0" exit /b 0
:fail
if "%~1"=="" pause
exit /b %RC%
