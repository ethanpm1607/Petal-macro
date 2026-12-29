@echo off
rem Makes stats\report.html with the data saved in the folder "stats" and opens it. Nothing is sent.
if not exist "%~dp0submacros\AutoHotkey32.exe" (echo Put this file in your Petal folder, next to START.bat, and open it again. & pause & exit /b 1)
start "" "%~dp0submacros\AutoHotkey32.exe" "%~dp0submacros\stats_report.ahk"
