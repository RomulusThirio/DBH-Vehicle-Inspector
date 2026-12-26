@echo off
setlocal
title DBH Vehicle Inspector
echo Checking GitHub for the latest installer...
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; try { $url='https://raw.githubusercontent.com/RomulusThirio/DBH-Vehicle-Inspector/main/install.ps1'; $source=(Invoke-WebRequest -UseBasicParsing -Uri $url -Headers @{'Cache-Control'='no-cache'} -TimeoutSec 30).Content; if (!$source) { throw 'Empty download' }; & ([scriptblock]::Create($source)) } catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }"
set "result=%errorlevel%"
pause
exit /b %result%
