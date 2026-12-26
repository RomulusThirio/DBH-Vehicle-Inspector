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
if (Test-Path "$game\ue4ss\UE4SS.dll") { Write-Host 'UE4SS detected.' } else { Write-Host 'UE4SS not detected in the standard folder.' }
Write-Host 'Development preview only. No game files changed. Run Install.bat again after the first playable build is published.'
