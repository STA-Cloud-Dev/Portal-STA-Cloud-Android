param([string]$Version, [switch]$ShowOnly)
$ErrorActionPreference = 'Stop'
$portalRoot = Split-Path -Parent $PSScriptRoot
$portalVersionPath = Join-Path $portalRoot 'verapk.txt'
$portalUtf8 = [Text.UTF8Encoding]::new($false)
function Get-PortalVersion {
    (Get-Content -LiteralPath $portalVersionPath -Raw).Trim()
}
function Set-PortalVersion([string]$Value) {
    . (Join-Path $PSScriptRoot 'build-lock.ps1')
    $portalVersionLock = Enter-StaBuildLock $portalRoot
    try {
    if ($Value -notmatch '^(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$') {
        throw 'Use major.minor.patch with each part 0-999 and no leading zeros.'
    }
    $portalParts = $Value.Split('.') | ForEach-Object { [int]$_ }
    $portalCode = $portalParts[0] * 1000000 + $portalParts[1] * 1000 + $portalParts[2]
    if ($portalCode -lt 1) { throw 'Android versionCode must be positive.' }
    $portalPending = [ordered]@{}
    foreach ($portalRelative in @('package.json','src-tauri/tauri.conf.json')) {
        $portalPath = Join-Path $portalRoot $portalRelative
        if (-not (Test-Path -LiteralPath $portalPath)) { continue }
        $portalData = Get-Content -LiteralPath $portalPath -Raw | ConvertFrom-Json
        $portalData.version = $Value
        if ($portalRelative.EndsWith('tauri.conf.json')) {
            $portalData.bundle.android.versionCode = $portalCode
        }
        $portalPending[$portalPath] = ($portalData | ConvertTo-Json -Depth 40) + [Environment]::NewLine
    }
    foreach ($portalRelative in @('src-tauri/Cargo.toml')) {
        $portalPath = Join-Path $portalRoot $portalRelative
        if (-not (Test-Path -LiteralPath $portalPath)) { continue }
        $portalText = Get-Content -LiteralPath $portalPath -Raw
        $portalPattern = '(?ms)(^\[package\]\s*\r?\n(?:(?!^\[).)*?^version\s*=\s*")[^"]+("[^\r\n]*)'
        if (-not [regex]::IsMatch($portalText, $portalPattern)) { throw 'Cannot locate Cargo package version.' }
        $portalPending[$portalPath] = [regex]::Replace($portalText, $portalPattern, ('${1}' + $Value + '${2}'))
    }
    foreach ($portalRelative in @('package-lock.json')) {
        $portalPath = Join-Path $portalRoot $portalRelative
        if (-not (Test-Path -LiteralPath $portalPath)) { continue }
        $portalText = & node.exe (Join-Path $PSScriptRoot 'version-lock.cjs') $portalPath $Value
        if ($LASTEXITCODE -ne 0) { throw 'Cannot prepare npm lockfile version.' }
        $portalPending[$portalPath] = ($portalText -join [Environment]::NewLine) + [Environment]::NewLine
    }
    foreach ($portalRelative in @('src-tauri/Cargo.lock')) {
        $portalPath = Join-Path $portalRoot $portalRelative
        if (-not (Test-Path -LiteralPath $portalPath)) { continue }
        $portalText = Get-Content -LiteralPath $portalPath -Raw
        $portalPending[$portalPath] = [regex]::Replace($portalText, '(?m)(^name = "portal-sta-cloud"\r?\nversion = ")[^"]+(")', ('${1}' + $Value + '${2}'))
    }
    $portalPending[$portalVersionPath] = $Value + [Environment]::NewLine
    $portalOriginals = @{}
    foreach ($portalPath in $portalPending.Keys) { $portalOriginals[$portalPath] = [IO.File]::ReadAllBytes($portalPath) }
    try {
        foreach ($portalPath in $portalPending.Keys) { [IO.File]::WriteAllText($portalPath, $portalPending[$portalPath], $portalUtf8) }
    } catch {
        foreach ($portalPath in $portalOriginals.Keys) { [IO.File]::WriteAllBytes($portalPath, $portalOriginals[$portalPath]) }
        throw
    }
    Write-Host "[OK] Portal STA Cloud Android: $Value | versionCode: $portalCode"
    } finally {
        Exit-StaBuildLock $portalVersionLock
    }
}
if ($Version) { Set-PortalVersion $Version; exit 0 }
if ($ShowOnly) { Write-Host "Portal STA Cloud Android: $(Get-PortalVersion)"; exit 0 }
do {
    Write-Host "`nPortal STA Cloud Android: $(Get-PortalVersion)"
    Write-Host '1 - Keep version and exit'
    Write-Host '2 - Change Android version'
    Write-Host '0 - Exit'
    $portalChoice = Read-Host 'Select'
    switch ($portalChoice) {
        '1' { exit 0 }
        '2' { try { Set-PortalVersion (Read-Host 'New version (example 0.1.0)') } catch { Write-Host $_.Exception.Message -ForegroundColor Red } }
        '0' { exit 0 }
        default { Write-Host 'Select 1, 2 or 0.' }
    }
} while ($true)
