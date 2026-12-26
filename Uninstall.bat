@echo off
title Monster Silent Mode - Uninstall
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0MonsterSilentMode.ps1" -Uninstall
