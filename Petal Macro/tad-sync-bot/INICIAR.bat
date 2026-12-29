@echo off
title Tad Sync
cd /d "%~dp0"
set "PY=python"
where py >nul 2>nul && set "PY=py -3"
%PY% --version >nul 2>nul || (echo Python is missing. Install it from python.org and check Add python.exe to PATH. & pause & exit /b 1)
:start
%PY% -m pip install -q --disable-pip-version-check -r requirements.txt || (echo Could not install the required packages. & pause & exit /b 1)
%PY% app.py
if %errorlevel% equ 75 goto start
pause
