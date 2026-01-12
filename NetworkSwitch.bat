@echo off
title Network Primary Switch
cd /d "%~dp0"

:: --- Admin check ---
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo ========================================================
    echo   ERROR: This tool must be run as Administrator!
    echo   Right-click this .bat and choose:
    echo         "Run as administrator"
    echo ========================================================
    echo.
    echo Press any key to exit...
    pause >nul
    exit /b
)

:: --- Mode selection ---
if /I "%1"=="auto" (
    powershell -NoProfile -ExecutionPolicy Bypass -File ".\ChoosePrimaryNework.ps1" -Auto
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -File ".\ChoosePrimaryNework.ps1"
)

echo.
echo Press any key to exit...
pause >nul
