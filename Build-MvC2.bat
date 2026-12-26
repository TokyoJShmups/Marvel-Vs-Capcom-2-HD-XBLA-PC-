@echo off
rem Marvel vs. Capcom 2 build kit: builds MvC2.exe from your own copy of the game.
rem You can drag your game package (the file inside 58410976\000D0000) or default.xex onto this file.
title Marvel vs. Capcom 2 build kit
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\build.ps1" -Game "%~1"
echo.
pause
