@echo off
setlocal
if "%~1"=="" (
  echo Drag a screenshot or .txt file onto this script.
  pause
  exit /b 1
)
if /I "%~x1"==".txt" (
 "%~dp0CheckNote.exe" "%~f1"
) else (
 "%~dp0ReadNote.exe" "%~f1"
 if not errorlevel 1 "%~dp0CheckNote.exe" "%~f1.txt"
)
pause
