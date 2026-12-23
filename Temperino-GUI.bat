@echo off
rem Temperino - ottimizzazione di Windows 11 per i PC delle scuole
rem Autore: Mario Greco (2026). Copyleft: licenza GNU GPL v3 o successiva (LICENSE.txt)
rem Avvia l'interfaccia grafica con i permessi di amministratore.
setlocal
title Temperino

net session >nul 2>&1
if %errorlevel% equ 0 goto elevato
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
exit /b

:elevato
cd /d "%~dp0"
rem La finestra nera resta ridotta a icona: se qualcosa non va, li compaiono gli errori.
powershell -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Minimized -File "%~dp0gui\TemperinoGUI.ps1"
if errorlevel 1 pause
exit /b
