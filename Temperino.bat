@echo off
rem Temperino - ottimizzazione di Windows 11 per i PC delle scuole
rem Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva (LICENSE.txt)
rem Avvia il menu con i permessi di amministratore.
setlocal
title Temperino

net session >nul 2>&1
if %errorlevel% equ 0 goto elevato
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs -WindowStyle Maximized"
exit /b

:elevato
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0moduli\Menu.ps1"
exit /b
