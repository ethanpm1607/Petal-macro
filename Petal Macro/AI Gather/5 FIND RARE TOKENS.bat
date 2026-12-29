@echo off
title AI Gather - find rare tokens
cd /d "%~dp0"
if not exist .venv\ready.txt (echo Open "1 SETUP.bat" first. & pause & exit /b)
echo Wait until the training says DONE before you open this. Close Roblox too.
echo It looks through your photos and changes nothing. It takes a few minutes.
echo.
.venv\Scripts\python find_rare.py
echo.
pause
