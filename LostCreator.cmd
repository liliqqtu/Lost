@echo off
setlocal
cd /d "%~dp0"
if not exist "AUTHORING_ONLY" if exist "game\LostCreator.exe" (
  start "" "game\LostCreator.exe"
  exit /b
)
set "PY=python"
where py >nul 2>&1 && set "PY=py -3"
set "ENV_DIR=%LOCALAPPDATA%\LostCreator\venv"
set "PYTHONUTF8=1"
if exist "%ENV_DIR%\Scripts\python.exe" goto dependencies
%PY% -c "import sys; assert sys.version_info >= (3,11)" >nul 2>&1 || goto missing
%PY% -c "from jsonschema import Draft202012Validator" >nul 2>&1 && goto system
echo Preparing a private Python environment for Lost Creator...
%PY% -m venv "%ENV_DIR%" || goto failed
:dependencies
"%ENV_DIR%\Scripts\python.exe" -c "from jsonschema import Draft202012Validator" >nul 2>&1 || "%ENV_DIR%\Scripts\python.exe" -m pip install -r tools\content\requirements.txt || goto failed
"%ENV_DIR%\Scripts\python.exe" -B tools\creator\app.py
if errorlevel 1 goto failed
exit /b
:system
%PY% -B tools\creator\app.py
if errorlevel 1 goto failed
exit /b
:missing
echo Install Python 3.11+ from https://www.python.org/downloads/
:failed
if exist "AUTHORING_ONLY" (echo See README.md for setup help.) else (echo See docs\content\creator.md for setup help.)
pause
exit /b 1
