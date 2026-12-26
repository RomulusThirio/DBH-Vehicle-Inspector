$ErrorActionPreference = 'Stop'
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
Write-Host "Game found at $game"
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
    $DBH_BUILD = 'v3'
    $rev = '7f0c49bef5cf30e37af1def46ad8de403e2a54ad'
    Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/RomulusThirio/DBH-Vehicle-Inspector/$rev/DBHVehicleInspector/Scripts/main.lua" -OutFile "$work\main.lua"
    if (!(Select-String -LiteralPath "$work\main.lua" -SimpleMatch 'RegisterKeyBind(Key.J' -Quiet)) { throw 'Invalid mod download.' }
    if (!(Select-String -LiteralPath "$work\main.lua" -SimpleMatch "$DBH_BUILD ready" -Quiet)) { throw 'Downloaded version mismatch.' }
    if ($new) {
        Write-Host 'Downloading UE4SS v4.0.0 from its official release...'
        $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/UE4SS-RE/RE-UE4SS/releases/tags/v4.0.0'
        $asset = $release.assets | Where-Object { $_.name -eq 'UE4SS_v4.0.0.zip' }
        if (!$asset -or $asset.digest -notmatch '^sha256:[0-9a-f]{64}$') { throw 'Could not verify the UE4SS release metadata.' }
        Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile "$work\loader.zip"
        if ("sha256:$((Get-FileHash -LiteralPath "$work\loader.zip").Hash)" -ne $asset.digest) { throw 'UE4SS checksum failed.' }
        Expand-Archive -LiteralPath "$work\loader.zip" -DestinationPath "$work\stage"
        if (!(Test-Path "$work\stage\ue4ss\UE4SS.dll") -or !(Test-Path "$work\stage\dwmapi.dll")) { throw 'Unexpected loader layout.' }
        Copy-Item -LiteralPath "$work\stage\ue4ss" -Destination $loader -Recurse
        [IO.File]::Copy("$work\stage\dwmapi.dll",$proxy,$false)
    }
    $mod = "$loader\Mods\DBHVehicleInspector"
    [IO.Directory]::CreateDirectory("$mod\Scripts") | Out-Null
    $dest = "$mod\Scripts\main.lua"
    if (Test-Path $dest) { Copy-Item -LiteralPath $dest -Destination "$dest.previous" -Force }
    Copy-Item -LiteralPath "$work\main.lua" -Destination $dest -Force
    [IO.File]::WriteAllText("$mod\enabled.txt",'')
    if ((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath "$work\main.lua").Hash) { throw 'Installed file verification failed.' }
    Write-Host "DBH Vehicle Inspector $DBH_BUILD installed and verified." -ForegroundColor Green
    Write-Host 'Diagnostic build installed. Aim at a vehicle with the part count visible and press J once. Press J again to hide the list.'
    Write-Host "Local results: $loader\UE4SS.log"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
