@echo off
setlocal
title DBH Vehicle Inspector
echo Checking GitHub for the latest installer...
powershell.exe -NoProfile -Command "$ErrorActionPreference='Stop'; try { $url='https://api.github.com/repos/RomulusThirio/DBH-Vehicle-Inspector/contents/install.ps1?ref=main'; $file=Invoke-RestMethod -Uri $url -Headers @{'Cache-Control'='no-cache'} -TimeoutSec 30; $source=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($file.content)); if (!$source -or !$source.Contains('DBH_BUILD')) { throw 'Empty download' }; & ([scriptblock]::Create($source)) } catch { Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }"
set "result=%errorlevel%"
pause
exit /b %result%
