@echo off
title AI Gather - token viewer
cd /d "%~dp0"
if not exist .venv\ready.txt (echo Open "1 SETUP.bat" first. & pause & exit /b)
.venv\Scripts\python viewer.py
echo.
pause
