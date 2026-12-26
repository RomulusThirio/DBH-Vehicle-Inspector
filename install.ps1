$ErrorActionPreference = 'Stop'
$DBH_BUILD = 'v9'
$ProgressPreference = 'SilentlyContinue'
$rule = '  ' + ('-' * 56)
Write-Host ''
Write-Host '  DBH VEHICLE INSPECTOR' -ForegroundColor Magenta
Write-Host "  Drive Beyond Horizons    /    $DBH_BUILD diagnostic" -ForegroundColor Gray
Write-Host $rule -ForegroundColor DarkGray
$steam = @($env:SteamPath, (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath, "${env:ProgramFiles(x86)}\Steam") | Where-Object { $_ -and (Test-Path "$_\steamapps\libraryfolders.vdf") } | Select-Object -First 1
if (!$steam) { throw 'Could not locate Steam. Set SteamPath to the Steam folder.' }
$libraries = @($steam) + @(foreach ($line in Get-Content "$steam\steamapps\libraryfolders.vdf" -Encoding UTF8) {
    if ($line -match '^\s*"path"\s+"([^"]+)"') { $Matches[1].Replace('\\','\') }
})
$game = foreach ($library in $libraries | Select-Object -Unique) {
    $manifest = "$library\steamapps\appmanifest_2625420.acf"
    if (!(Test-Path -LiteralPath $manifest)) { continue }
    $data = Get-Content -LiteralPath $manifest -Raw -Encoding UTF8
    if ($data -match '"installdir"\s+"([^"\\/]+)"') {
        $bin = "$library\steamapps\common\$($Matches[1])\DriveBeyondHorizons\Binaries\Win64"
        if (Test-Path -LiteralPath "$bin\DriveBeyondHorizons-Win64-Shipping.exe") { $bin; break }
    }
}
if (!$game) { throw 'Steam app 2625420 was not found. Finish installing Drive Beyond Horizons first.' }
$drive = [IO.Path]::GetPathRoot($game)
$build = if ($data -match '"buildid"\s+"(\d+)"') { "   Build " + $Matches[1] } else { '' }
Write-Host "  [1/4]  Steam game     Found on $drive$build"
if (Get-Process -Name 'DriveBeyondHorizons*' -ErrorAction SilentlyContinue) { throw 'Close Drive Beyond Horizons and retry.' }
$loader = "$game\ue4ss"
$proxy = "$game\dwmapi.dll"
$new = !(Test-Path "$loader\UE4SS.dll")
if ($new -and ((Test-Path $proxy) -or (Test-Path $loader) -or (Test-Path "$game\UE4SS.dll"))) {
    throw 'Existing proxy or partial loader found. Nothing overwritten. Check your UE4SS installation.'
}
$work = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
New-Item -Type Directory -Path $work | Out-Null
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $rev = '339e79da6a9bffed6a32be43ae07e60ef62bc0c8'
    $dest = "$loader\Mods\DBHVehicleInspector\Scripts\main.lua"
    $old = 'Not installed'
    if (Test-Path -LiteralPath $dest) {
        $old = 'Unknown version'
        if ((Get-Content -LiteralPath $dest -Raw) -match '(v[0-9.]+) ready') { $old = $Matches[1] }
    }
    Write-Host "  [2/4]  Inspector      $old  ->  $DBH_BUILD"
    Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/RomulusThirio/DBH-Vehicle-Inspector/$rev/DBHVehicleInspector/Scripts/main.lua" -OutFile "$work\main.lua"
    if (!(Select-String -LiteralPath "$work\main.lua" -SimpleMatch 'RegisterKeyBind(Key.J' -Quiet)) { throw 'Invalid mod download.' }
    if (!(Select-String -LiteralPath "$work\main.lua" -SimpleMatch "$DBH_BUILD ready" -Quiet)) { throw 'Downloaded version mismatch.' }
    if ($new) {
        Write-Host '  [3/4]  UE4SS          Installing v4.0.0...'
        $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/UE4SS-RE/RE-UE4SS/releases/tags/v4.0.0'
        $asset = $release.assets | Where-Object { $_.name -eq 'UE4SS_v4.0.0.zip' }
        if (!$asset -or $asset.digest -notmatch '^sha256:[0-9a-f]{64}$') { throw 'Could not verify the UE4SS release metadata.' }
        Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile "$work\loader.zip"
        if ("sha256:$((Get-FileHash -LiteralPath "$work\loader.zip").Hash)" -ne $asset.digest) { throw 'UE4SS checksum failed.' }
        Expand-Archive -LiteralPath "$work\loader.zip" -DestinationPath "$work\stage"
        if (!(Test-Path "$work\stage\ue4ss\UE4SS.dll") -or !(Test-Path "$work\stage\dwmapi.dll")) { throw 'Unexpected loader layout.' }
        Copy-Item -LiteralPath "$work\stage\ue4ss" -Destination $loader -Recurse
        [IO.File]::Copy("$work\stage\dwmapi.dll",$proxy,$false)
    } else {
        Write-Host '  [3/4]  UE4SS          Already installed'
    }
    $mod = "$loader\Mods\DBHVehicleInspector"
    [IO.Directory]::CreateDirectory("$mod\Scripts") | Out-Null
    $result = 'Installed'
    if (Test-Path -LiteralPath $dest) {
        if ((Get-FileHash -LiteralPath $dest).Hash -eq (Get-FileHash -LiteralPath "$work\main.lua").Hash) {
            $result = 'Already current'
        } else {
            Copy-Item -LiteralPath $dest -Destination "$dest.previous" -Force
            $result = 'Updated'
        }
    }
    if ($result -ne 'Already current') { Copy-Item -LiteralPath "$work\main.lua" -Destination $dest -Force }
    [IO.File]::WriteAllText("$mod\enabled.txt",'')
    if ((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath "$work\main.lua").Hash) { throw 'Installed file verification failed.' }
    Write-Host "  [4/4]  Verification   Files match"
    Write-Host $rule -ForegroundColor DarkGray
    Write-Host "  $result  |  DBH Vehicle Inspector $DBH_BUILD" -ForegroundColor Green
    Write-Host ''
    Write-Host '  IN GAME' -ForegroundColor Magenta
    Write-Host '  Aim at a car until its parts counter appears.'
    Write-Host '  [J]  Show or hide the inspection list'
    Write-Host '  [Up / Down]     Switch Original and Imported kits'
    Write-Host '  [Left / Right]  Change pages on long lists'
    Write-Host ''
    Write-Host '  Run this same launcher for updates.' -ForegroundColor Gray
    Write-Host '  Log in the game folder' -ForegroundColor DarkGray
    Write-Host '  DriveBeyondHorizons\Binaries\Win64\ue4ss\UE4SS.log' -ForegroundColor Gray
    Write-Host ''
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
