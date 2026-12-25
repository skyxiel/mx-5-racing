@echo off
rem Starts the launcher with Windows PowerShell 5.1 and no console window left open.
start "" "%SystemRoot%\System32\conhost.exe" --headless "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0MX5-Launcher.ps1" %*
