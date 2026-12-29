@echo off
title AI Gather - report
cd /d "%~dp0"
if not exist .venv\ready.txt (echo Open "1 SETUP.bat" first. & pause & exit /b)
.venv\Scripts\python report.py || pause
