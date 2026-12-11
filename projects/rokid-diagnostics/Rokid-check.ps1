# Rokid RV101: read-only ADB diagnostics for Windows PowerShell.
# Put this file next to adb.exe. The output stays on your computer.
$adb = Join-Path $PSScriptRoot 'adb.exe'
if (!(Test-Path -LiteralPath $adb)) { throw 'Put Rokid-check.ps1 next to adb.exe.' }
$devices = @(& $adb devices | Where-Object { $_ -match '^\S+\s+device\s*$' })
if ($devices.Count -ne 1) { throw 'Connect and authorize exactly one ADB device: the Rokid glasses.' }
$serial = ($devices[0] -split '\s+')[0]
$model = ((& $adb -s $serial shell getprop ro.product.model) -join '').Trim()
$brand = ((& $adb -s $serial shell getprop ro.product.brand) -join '').Trim()
if ("$brand $model" -notmatch 'rokid|rv101|rg-glasses') { throw "Unrecognized device ($model). Check that ADB sees the glasses, not your phone." }
$firmware = & $adb -s $serial shell getprop ro.build.display.id
$out = Join-Path $PSScriptRoot ('Rokid-check-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.txt')
@("Model: $model", "Firmware: $firmware") | Set-Content -LiteralPath $out -Encoding UTF8
function Save-Line($line) { Add-Content -LiteralPath $out -Encoding UTF8 -Value $line }
function Focus {
    foreach ($line in (& $adb -s $serial shell dumpsys window windows)) {
        if ($line -match '(mCurrentFocus|mFocusedApp).*\s([a-zA-Z0-9_.]+/[a-zA-Z0-9_.$]+)') {
            "$($Matches[1]): $($Matches[2])"
        }
    }
}
function Snapshot([string]$phase, [bool]$quick = $false) {
    Save-Line "===== $phase $(Get-Date -Format 'HH:mm:ss.fff') ====="
    $focus = @(Focus)
    if ($focus.Count) { foreach ($line in $focus) { Save-Line $line } }
    else { Save-Line 'Focused app not reported.' }
    if ($quick) { return }
    & $adb -s $serial shell cat /proc/meminfo |
        Where-Object { $_ -match '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' } |
        ForEach-Object { Save-Line $_ }
    & $adb -s $serial shell dumpsys thermalservice |
        Where-Object { $_ -match '^\s*Thermal Status\s*:' } |
        ForEach-Object { Save-Line $_ }
    & $adb -s $serial shell dumpsys battery |
        Where-Object { $_ -match '^\s*temperature:\s*\d+' } |
        ForEach-Object { Save-Line "Battery $_ (tenths of a degree C, if exposed)" }
}
$null = Read-Host 'Start YouTube on the glasses. Press ENTER while it plays'
Snapshot 'BEFORE CALL'
$pkg = Read-Host 'Optional: enter exact Android video app package for exit history; otherwise press ENTER'
if ($pkg -and $pkg -notmatch '^[A-Za-z0-9_]+(\.[A-Za-z0-9_]+)+$') { throw 'Invalid package name.' }
$null = Read-Host 'Have someone call. Press ENTER while it rings'
Snapshot 'RINGING' $true
$null = Read-Host 'End the call. Press ENTER after checking if playback recovers'
Snapshot 'AFTER CALL'
if ($pkg) {
    Save-Line '===== VIDEO APP EXIT HISTORY (can include earlier sessions) ====='
    & $adb -s $serial shell dumpsys activity exit-info $pkg |
        Where-Object { $_ -match 'timestamp=|^\s*reason=|^\s*subreason=' } |
        ForEach-Object { Save-Line $_ }
}
Write-Host "Saved: $out"
Write-Host 'Review the report before sharing. It can contain app and component names.'
