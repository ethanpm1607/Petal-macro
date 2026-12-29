@echo off
title AI Gather - training
cd /d "%~dp0"
if not exist .venv\ready.txt (echo Open "1 SETUP.bat" first. & pause & exit /b)
echo Stop the macro first: training uses the whole graphics card and the game can lag.
echo If you close this window, open it again and it goes on from where it stopped.
echo.
.venv\Scripts\python train.py
echo.
pause
