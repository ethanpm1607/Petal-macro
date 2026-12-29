@echo off
title AI Gather - setup
cd /d "%~dp0"
rem The macro opens this file with "macro", and with "macro repair" to install everything again
set "MACRO=" & set "FIX=" & set "PY=" & set "ASKED="
if /i "%~1"=="macro" set "MACRO=1"
if /i "%~2"=="repair" set "FIX=1"
if not exist gather.py (echo Extract the whole .zip first, then open this file from the extracted folder. & pause & exit /b 1)
echo First it looks at what you already have. It downloads only what is missing: about 100 MB the first time. Do not close this window.
echo.
if exist .venv\ready.txt del /q .venv\ready.txt
if not defined FIX goto find
echo Repair: deleting the old installation...
if exist .venv rmdir /s /q .venv 2>nul
if exist .venv ping -n 4 127.0.0.1 >nul & rmdir /s /q .venv 2>nul
if exist .venv echo Some files are being used. Close TOKEN VIEWER and the other windows of AI Gather, and try again.& goto bad
:find
rem AIG_PYTHON is the one that the macro found. It has to be 3.11 to 3.13 and 64-bit
if defined AIG_PYTHON "%AIG_PYTHON%" -c "import sys;sys.exit(not((3,11)<=sys.version_info[:2]<=(3,13) and sys.maxsize>2**32))" >nul 2>nul && set PY="%AIG_PYTHON%"
for %%v in (3.12 3.13 3.11) do if not defined PY for /f %%x in ('py -%%v -c "import sys;print(4321 if sys.maxsize>2**32 else 0)" 2^>nul') do if "%%x"=="4321" set "PY=py -%%v"
if not defined PY for /f %%x in ('python -c "import sys;print(4321 if (3,11)<=sys.version_info[:2]<=(3,13) and sys.maxsize>2**32 else 0)" 2^>nul') do if "%%x"=="4321" set "PY=python"
for %%v in (312 313 311) do if not defined PY if exist "%LOCALAPPDATA%\Programs\Python\Python%%v\python.exe" set PY="%LOCALAPPDATA%\Programs\Python\Python%%v\python.exe"
if not defined PY goto nopy
echo Python: %PY%
if exist .venv\Scripts\python.exe .venv\Scripts\python -c "1" >nul 2>nul || rmdir /s /q .venv
if not exist .venv\Scripts\python.exe %PY% -m venv .venv || goto bad
set "PIP=" & set "KEEP="
if defined FIX set "PIP=--no-cache-dir" & set "KEEP=keep"
.venv\Scripts\python check.py need && goto test
echo.
echo Getting only what is missing...
.venv\Scripts\python -m pip install --disable-pip-version-check %PIP% -r requirements.txt || goto bad
:test
.venv\Scripts\python check.py %KEEP% || goto bad
echo ok> .venv\ready.txt
echo.
if not defined MACRO pause
exit /b 0
:nopy
if defined ASKED echo Python is installed. Close this window and install AI Gather again.& goto stop
echo You need Python 3.11, 3.12 or 3.13. You can keep the one you have. This installs 3.12 next to it.
choice /m "Install Python 3.12 now"
if errorlevel 2 exit /b 1
winget install -e --id Python.Python.3.12 --scope user --accept-package-agreements --accept-source-agreements || goto bad
set "ASKED=1"
echo.
goto find
:bad
echo.
echo Something failed. Take a screenshot of this window. You can try again and it goes on from there.
:stop
echo.
pause
exit /b 1
