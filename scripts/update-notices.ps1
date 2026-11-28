param([switch]$JavaTcpPipes)
$ErrorActionPreference = 'Stop'
$portalRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'build-lock.ps1')
$portalLock = Enter-StaBuildLock $portalRoot
$portalOldJava = $env:JAVA_TOOL_OPTIONS
$portalOldInventory = $env:STA_LICENSE_INVENTORY
$portalLocation = Get-Location
try {
    Set-Location $portalRoot
    $env:PATH = "$env:USERPROFILE\.cargo\bin;$env:PATH"
    New-Item -ItemType Directory -Path '.tools' -Force | Out-Null
    $portalMetadata = & cargo.exe metadata --manifest-path src-tauri/Cargo.toml --format-version 1 --filter-platform aarch64-linux-android --locked
    if ($LASTEXITCODE -ne 0) { throw 'Cannot read locked Cargo metadata.' }
    [IO.File]::WriteAllText((Join-Path $portalRoot '.tools/licenses-android.json'), ($portalMetadata -join [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    . (Join-Path $PSScriptRoot 'android-env.ps1')
    if ($JavaTcpPipes) { . (Join-Path $PSScriptRoot 'java-tcp-pipes.ps1') }
    $env:STA_LICENSE_INVENTORY = Join-Path $portalRoot '.tools/licenses-android-runtime.json'
    Push-Location 'src-tauri/gen/android'
    try {
        & ./gradlew.bat --no-daemon --no-configuration-cache --console=plain -I ../../../scripts/licenses-android.init.gradle :app:staLicenseInventory
        if ($LASTEXITCODE -ne 0) { throw 'Cannot resolve Android runtime license inventory. Run an APK build first to generate Tauri metadata.' }
    } finally { Pop-Location }
    & node.exe scripts/licenses.cjs
    if ($LASTEXITCODE -ne 0) { throw 'License generation failed.' }
} finally {
    $env:JAVA_TOOL_OPTIONS = $portalOldJava
    $env:STA_LICENSE_INVENTORY = $portalOldInventory
    Set-Location $portalLocation
    Exit-StaBuildLock $portalLock
}
