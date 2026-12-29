@echo off
title AI Gather - training all night
cd /d "%~dp0"
if not exist .venv\ready.txt (echo Open "1 SETUP.bat" first. & pause & exit /b)
echo Close the game and the macro first. Leave this window open and the PC on.
echo It trains 4 models, one after the other. Each one is a mode: Fast, Balanced, Precise and Max.
echo If you close this window, open it again and it goes on from where it stopped.
echo.
.venv\Scripts\python train.py --night
echo.
pause
