# stability-check.ps1 — read-only daily stability probe for HyperOS4-FPS-Graph (R/§5 7-day gate).
#
# READ-ONLY: never writes device state, never reboots, never installs. Only adb shell
# reads + logcat reads. Safe to run unattended; skips cleanly when device absent.
#
# Checks (anomaly-only reporting; agent notifies user only on ANOMALY lines):
#   1 device present            -> SKIP if absent
#   2 SC/LBE crash increment    -> logcat -b crash since last run (ANOMALY if >0)
#   3 .remote PID stability     -> two samples 30s apart (ANOMALY if PID drifts = loop crash)
#   4 boot self-check log       -> latest mtime OK x2 / removed / no FAIL (ANOMALY on FAIL/bad)
#   5 no /data/app update layer -> pm path both pkgs (ANOMALY if /data/app)
#   6 key apps integrity        -> 7 pkgs pm path (ANOMALY on MISSING)
#
# State file (outside repo): ..\v2.1-verify\stability-state.json  (lastTs / remotePid / uptime)
# Usage: pwsh -File stability-check.ps1 [-Adb <path>] [-Serial <s>]
param(
    [string]$Adb = "C:\platform-tools\adb.exe",
    [string]$Serial = "bd1a576"
)
$ErrorActionPreference = "Continue"
$stateDir = Join-Path (Split-Path $PSScriptRoot -Parent) "v2.1-verify"
$stateFile = Join-Path $stateDir "stability-state.json"
$state = $null
if (Test-Path -LiteralPath $stateFile) {
    $state = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
}

function Sh([string]$cmd) { & $Adb -s $Serial shell $cmd 2>$null }

# 1 device present
$dev = & $Adb devices 2>$null | Select-String -Pattern "^$Serial\s+device"
if (-not $dev) {
    $off = & $Adb devices 2>$null | Select-String -Pattern "^$Serial\s+offline"
    if ($off) { "SKIP device-offline ($Serial) - cannot check; re-plug USB if persistent" }
    else { "SKIP device-absent ($Serial)" }
    exit 0
}

$now = Get-Date
"CHECK ts=$($now.ToString('yyyy-MM-dd HH:mm:ss'))"
"INFO uptime=$(Sh 'uptime')"

# 2 crash increment since last run
if ($state -and $state.lastTs) {
    $since = $state.lastTs.ToString('MM-dd HH:mm:ss.000', [System.Globalization.CultureInfo]::InvariantCulture)
    $crash = Sh "logcat -d -b crash -T '$since' | grep -c -e 'Process: com.miui.securitycenter' -e 'Process: com.lbe.security.miui'"
} else {
    $crash = Sh "logcat -d -b crash | grep -c -e 'Process: com.miui.securitycenter' -e 'Process: com.lbe.security.miui'"
}
if ([int]$crash -gt 0) { "ANOMALY crash-increment=$crash (SC/LBE)" } else { "PASS crash-increment=0" }

# 3 .remote PID stability (two samples 30s apart)
$p1 = (Sh "ps -A -o PID,NAME | grep 'com.miui.securitycenter.remote'") -replace '\s+', ' '
Start-Sleep 30
$p2 = (Sh "ps -A -o PID,NAME | grep 'com.miui.securitycenter.remote'") -replace '\s+', ' '
$pid1 = ($p1.Trim() -split ' ')[0]; $pid2 = ($p2.Trim() -split ' ')[0]
if (-not $pid1 -or -not $pid2) { "ANOMALY remote-process-missing" }
elseif ($pid1 -ne $pid2) { "ANOMALY remote-PID-drift $pid1 -> $pid2 (loop crash)" }
else { "PASS remote-PID-stable=$pid1" }

# 4 boot self-check log (latest boot block)
$log = Sh "su -c 'tail -n 24 /cache/oldgameturbo.log'"
if ($log -match 'FAIL|bad') { "ANOMALY boot-selfcheck: $($log -join ' | ')" }
elseif ($log -match 'RESULT: all checks passed' -or $log -match 'mtime OK') { "PASS boot-selfcheck" }
else { "INFO boot-selfcheck log-empty-or-rotated" }

# 5 no /data/app update layer
foreach ($p in @("com.miui.securitycenter", "com.lbe.security.miui")) {
    $path = Sh "pm path $p"
    if ($path -match '/data/app') { "ANOMALY update-layer $p -> $path" } else { "PASS codePath $p" }
}

# 6 key apps integrity
foreach ($p in @("com.android.camera", "com.android.settings", "com.miui.home", "com.android.phone", "com.miui.securitycenter", "com.miui.gallery", "com.lbe.security.miui")) {
    $r = Sh "pm path $p"
    if ($r -match 'package:') { "PASS app $p" } else { "ANOMALY app-MISSING $p" }
}

# state
if (-not (Test-Path -LiteralPath $stateDir)) { New-Item -ItemType Directory -Path $stateDir | Out-Null }
@{ lastTs = $now.ToString('o'); remotePid = $pid2; uptime = (Sh 'cat /proc/uptime') } |
    ConvertTo-Json | Set-Content -LiteralPath $stateFile -Encoding utf8
"DONE"