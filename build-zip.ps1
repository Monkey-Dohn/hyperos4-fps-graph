# build-zip.ps1 — reproducible Magisk module zip builder for HyperOS4 FPS Graph.
#
# Produces the BARE module zip (no META-INF), the structure verified installable on
# Magisk 31.1 (see docs/V2.1-VERIFICATION.md). Entries, in order:
#   system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk
#   system/system_ext/priv-app/AuthManager/AuthManager.apk
#   module.prop
#   post-fs-data.sh
#   service.sh
#   README.md
#
# Reproducibility contract: entry NAMES + uncompressed CONTENT (CRC32) match the
# released zip for the same git revision. Archive bytes may differ (compression /
# timestamps), so compare per-entry CRC32, not the archive hash. To reproduce a
# published release exactly, check out its tag first (e.g. `git checkout v2.1`).
#
# Guards against the historical Windows repack bug (DEVELOPMENT §16.5): files are
# copied byte-for-byte (no newline translation), and post-fs-data.sh is asserted LF-only.
#
# Usage:  pwsh -File build-zip.ps1 [-OutFile <path>]
# Default OutFile: ..\OldGameTurbo-v2.2-rebuilt.zip  (does NOT overwrite the released zip)

param(
    [string]$OutFile = (Join-Path (Split-Path $PSScriptRoot -Parent) "OldGameTurbo-v2.2-rebuilt.zip")
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$repo = $PSScriptRoot
$entries = @(
    "system/product/priv-app/MIUISecurityCenter/MIUISecurityCenter.apk",
    "system/system_ext/priv-app/AuthManager/AuthManager.apk",
    "module.prop",
    "post-fs-data.sh",
    "service.sh",
    "README.md"
)

# --- guard: shell scripts must be LF-only, else Magisk/sh on Android misbehaves ---
foreach ($shName in @("post-fs-data.sh", "service.sh")) {
    $shBytes = [System.IO.File]::ReadAllBytes((Join-Path $repo $shName))
    if ($shBytes -contains 13) { throw "$shName contains CR (CRLF). Fix line endings before packing." }
}

# --- guard: all sources present ---
foreach ($e in $entries) {
    $p = Join-Path $repo ($e -replace '/', '\')
    if (-not (Test-Path -LiteralPath $p)) { throw "missing source: $e" }
}

if (Test-Path -LiteralPath $OutFile) { Remove-Item -LiteralPath $OutFile -Force }
$fs = [System.IO.File]::Open($OutFile, [System.IO.FileMode]::CreateNew)
$zip = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($e in $entries) {
        $p = Join-Path $repo ($e -replace '/', '\')
        $entry = $zip.CreateEntry($e, [System.IO.Compression.CompressionLevel]::Optimal)
        $src = [System.IO.File]::OpenRead($p)
        $dst = $entry.Open()
        $src.CopyTo($dst)
        $dst.Dispose(); $src.Dispose()
    }
} finally {
    $zip.Dispose(); $fs.Dispose()
}

# --- report: per-entry CRC32 + length, and archive sha256 ---
$check = [System.IO.Compression.ZipFile]::OpenRead($OutFile)
foreach ($en in $check.Entries) {
    "{0}  len={1}  crc={2:X8}" -f $en.FullName, $en.Length, $en.Crc32
}
$check.Dispose()
"archive: $OutFile"
"sha256:  " + (Get-FileHash -LiteralPath $OutFile -Algorithm SHA256).Hash.ToLower()