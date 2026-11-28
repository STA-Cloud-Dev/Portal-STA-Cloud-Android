param([switch]$CheckOnly, [switch]$SkipChecks, [switch]$ReuseDependencies, [switch]$ReuseTools, [switch]$JavaTcpPipes)
$ErrorActionPreference = 'Stop'
$OutputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = $OutputEncoding
$staRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'build-lock.ps1')
$portalLock = Enter-StaBuildLock $staRoot
$portalLocation = Get-Location
$portalStarted = Get-Date
$portalOutput = Join-Path $staRoot 'output'
$portalStatus = 'failed'
$portalTranscript = $false
$portalEnvNames = @('STA_ANDROID_STORE_PASSWORD','STA_ANDROID_KEYSTORE','STA_ANDROID_KEY_ALIAS','TAURI_SIGNING_PRIVATE_KEY','TAURI_SIGNING_PRIVATE_KEY_PASSWORD','JAVA_TOOL_OPTIONS')
$portalSavedEnv = @{}
foreach ($portalEnvName in $portalEnvNames) { $portalSavedEnv[$portalEnvName] = [Environment]::GetEnvironmentVariable($portalEnvName, 'Process') }
function Run-Portal([string]$Program, [string[]]$Arguments) {
    Write-Host ">>> $Program $($Arguments -join ' ')"
    $portalPreviousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $Program @Arguments 2>&1 | ForEach-Object {
            if ($_ -is [Management.Automation.ErrorRecord]) { Write-Host $_.Exception.Message }
            else { Write-Host $_ }
        }
        $portalExitCode = $LASTEXITCODE
    } finally { $ErrorActionPreference = $portalPreviousPreference }
    if ($portalExitCode -ne 0) { throw "$Program failed (exit $portalExitCode)." }
}
function Read-PortalLog {
    $portalStream = [IO.File]::Open((Join-Path $portalOutput 'android-build.log'), [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    $portalReader = [IO.StreamReader]::new($portalStream)
    try { $portalReader.ReadToEnd() } finally { $portalReader.Dispose(); $portalStream.Dispose() }
}
try {
    Set-Location $staRoot
    New-Item -ItemType Directory -Path $portalOutput -Force | Out-Null
    Start-Transcript -LiteralPath (Join-Path $portalOutput 'android-build.log') -Force | Out-Null
    $portalTranscript = $true
    $env:PATH = "$env:USERPROFILE\.cargo\bin;$env:PATH"
    Run-Portal 'node.exe' @('scripts/check-project.cjs')
    $portalVersion = (Get-Content 'verapk.txt' -Raw).Trim()
    $portalStore = Join-Path $staRoot '.private-signing\android-release.jks'
    $portalPasswordPath = Join-Path $staRoot '.private-signing\android-release-password.dpapi'
    foreach ($portalPath in @($portalStore, $portalPasswordPath)) {
        if (-not (Test-Path -LiteralPath $portalPath)) { throw 'Restore the original Android release keystore and DPAPI password. This project never generates replacement keys.' }
    }
    if (-not $CheckOnly -and -not $ReuseTools) { & (Join-Path $PSScriptRoot 'install-packages.ps1') -Platform Android -LockHeld }
    . (Join-Path $PSScriptRoot 'android-env.ps1')
    . (Join-Path $PSScriptRoot 'portable-env.ps1')
    $env:CC_x86_64_pc_windows_msvc = $env:CC
    $env:CXX_x86_64_pc_windows_msvc = $env:CXX
    $env:AR_x86_64_pc_windows_msvc = $env:AR
    $env:CC = $null; $env:CXX = $null; $env:AR = $null
    $portalNdkBin = Join-Path $env:NDK_HOME 'toolchains\llvm\prebuilt\windows-x86_64\bin'
    $env:CC_aarch64_linux_android = Join-Path $portalNdkBin 'clang.exe'
    $env:AR_aarch64_linux_android = Join-Path $portalNdkBin 'llvm-ar.exe'
    $env:CFLAGS_aarch64_linux_android = '--target=aarch64-linux-android26'
    foreach ($portalPath in @((Join-Path $env:JAVA_HOME 'bin\java.exe'), (Join-Path $env:JAVA_HOME 'bin\keytool.exe'), (Join-Path $env:NDK_HOME 'source.properties'), (Join-Path $env:ANDROID_HOME 'platforms\android-36\android.jar'), (Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\apksigner.bat'))) {
        if (-not (Test-Path -LiteralPath $portalPath)) { throw "Missing tool: $portalPath. Run install-package.bat." }
    }
    if ($CheckOnly) { $portalStatus = 'preflight_success'; Write-Host 'Portal Android preflight passed.'; return }
    if ($JavaTcpPipes) { . (Join-Path $PSScriptRoot 'java-tcp-pipes.ps1') }
    if (-not $ReuseDependencies) { Run-Portal 'npm.cmd' @('ci') }
    if (-not (Test-Path -LiteralPath 'node_modules\.bin\tauri.cmd')) { throw 'Run npm ci first or omit -ReuseDependencies.' }
    if (-not $SkipChecks) {
        Run-Portal 'npm.cmd' @('test')
        Run-Portal 'npm.cmd' @('audit','--audit-level=high')
        Run-Portal 'cargo.exe' @('fmt','--manifest-path','src-tauri/Cargo.toml','--','--check')
        Run-Portal 'cargo.exe' @('clippy','--manifest-path','src-tauri/Cargo.toml','--target','aarch64-linux-android','--locked','--','-D','warnings')
    }
    if (-not (Test-Path -LiteralPath 'src-tauri\gen\android\gradlew.bat')) { throw 'Restore the tracked Android project from Git. Do not regenerate over the customized Portal source.' }
    $portalGradle = Get-Content 'src-tauri\gen\android\app\build.gradle.kts' -Raw
    if (-not $portalGradle.Contains('STA_ANDROID_KEYSTORE')) { throw 'Android signing configuration is missing.' }
    Add-Type -AssemblyName System.Security
    $portalPlain = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($portalPasswordPath), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
    try { $env:STA_ANDROID_STORE_PASSWORD = [Text.Encoding]::UTF8.GetString($portalPlain) } finally { [Array]::Clear($portalPlain, 0, $portalPlain.Length) }
    $env:STA_ANDROID_KEYSTORE = $portalStore
    $env:STA_ANDROID_KEY_ALIAS = 'sta-edge'
    $portalFallback = $false
    try { Run-Portal 'npm.cmd' @('run','android:build') } catch {
        $portalLibrary = Join-Path $staRoot 'src-tauri\target\aarch64-linux-android\release\libportal_sta_cloud.so'
        $portalBuildLog = Read-PortalLog
        if (-not $JavaTcpPipes -and $portalBuildLog.Contains('Unable to establish loopback connection')) {
            . (Join-Path $PSScriptRoot 'java-tcp-pipes.ps1')
            Run-Portal 'npm.cmd' @('run','android:build')
        } elseif ((Test-Path -LiteralPath $portalLibrary) -and $portalBuildLog.Contains('Creation symbolic link is not allowed')) {
            $portalFallback = $true
        } else { throw }
    }
    if ($portalFallback) {
        Write-Host 'Using JNI file copy for this Windows host; no system security settings changed.'
        $portalJni = Join-Path $staRoot 'src-tauri\gen\android\app\src\main\jniLibs\arm64-v8a'
        New-Item -ItemType Directory -Path $portalJni -Force | Out-Null
        Copy-Item -LiteralPath $portalLibrary -Destination (Join-Path $portalJni 'libportal_sta_cloud.so') -Force
        Push-Location (Join-Path $staRoot 'src-tauri\gen\android')
        try {
            Run-Portal '.\gradlew.bat' @('--no-daemon',':app:assembleArm64Release','-x',':app:rustBuildArm64Release','-PabiList=arm64-v8a','-ParchList=arm64','-PtargetList=aarch64')
        } finally { Pop-Location }
    }
    $portalArtifact = Get-ChildItem 'src-tauri\gen\android\app\build\outputs\apk' -Recurse -Filter '*release*.apk' | Where-Object { $_.Name -notmatch 'unsigned' -and $_.LastWriteTime -ge $portalStarted } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $portalArtifact) { throw 'No fresh signed release APK produced.' }
    if ((Get-Content 'verapk.txt' -Raw).Trim() -ne $portalVersion) { throw 'Version changed during the build. Rebuild before exporting an APK.' }
    $portalName = "Portal-STA-Cloud-Android-arm64-V$($portalVersion.Replace('.','-')).apk"
    $portalDest = Join-Path $portalOutput $portalName
    Copy-Item -LiteralPath $portalArtifact.FullName -Destination $portalDest -Force
    # AGP already generates V4 for the final signed APK. Copy its matching
    # sidecar directly; older SDK apksigner CLIs do not support "v4 only".
    $portalIdsig = $portalArtifact.FullName + '.idsig'
    if (-not (Test-Path -LiteralPath $portalIdsig)) { throw 'Gradle did not generate the matching V4 signature.' }
    Copy-Item -LiteralPath $portalIdsig -Destination "$portalDest.idsig" -Force
    $portalApksigJar = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\lib\apksigner.jar'
    $portalVerifier = Join-Path $staRoot '.tools\apk-verifier\classes'
    New-Item -ItemType Directory -Path $portalVerifier -Force | Out-Null
    Run-Portal (Join-Path $env:JAVA_HOME 'bin\javac.exe') @('--release','17','-cp',$portalApksigJar,'-d',$portalVerifier,(Join-Path $PSScriptRoot 'java\StaApkVerifier.java'))
    Run-Portal (Join-Path $env:JAVA_HOME 'bin\java.exe') @('-cp',"$portalVerifier;$portalApksigJar",'vn.stacloud.build.StaApkVerifier',$portalDest,"$portalDest.idsig")
    $portalAapt = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\aapt.exe'
    $portalBadging = & $portalAapt dump badging $portalDest
    if ($LASTEXITCODE -ne 0 -or -not ($portalBadging -match "package: name='vn.stacloud.portal' versionCode='")) { throw 'APK package identity verification failed.' }
    $portalFiles = @($portalDest, "$portalDest.idsig")
    $portalUpdaterKey = Join-Path $staRoot '.private-signing\updater.key.dpapi'
    if (Test-Path -LiteralPath $portalUpdaterKey) {
        $portalPlain = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($portalUpdaterKey), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        try { $env:TAURI_SIGNING_PRIVATE_KEY = [Text.Encoding]::UTF8.GetString($portalPlain) } finally { [Array]::Clear($portalPlain, 0, $portalPlain.Length) }
        $env:TAURI_SIGNING_PRIVATE_KEY_PASSWORD = ''
        Run-Portal (Join-Path $staRoot 'node_modules\.bin\tauri.cmd') @('signer','sign','--app-version',$portalVersion,'--password=',$portalDest)
        $portalFiles += "$portalDest.sig"
    }
    $portalFiles | ForEach-Object { $portalHash = (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash.ToLowerInvariant(); "$portalHash  $([IO.Path]::GetFileName($_))" } | Set-Content -LiteralPath (Join-Path $portalOutput 'SHA256SUMS-Android.txt') -Encoding ASCII
    $portalStatus = 'success'
    Write-Host "APK build successful: $portalDest"
} catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
} finally {
    foreach ($portalEnvName in $portalEnvNames) { [Environment]::SetEnvironmentVariable($portalEnvName, $portalSavedEnv[$portalEnvName], 'Process') }
    @{status=$portalStatus;finishedAt=(Get-Date).ToString('o')} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $portalOutput 'android-build-state.json')
    if ($portalTranscript) { Stop-Transcript | Out-Null }
    Set-Location $portalLocation
    Exit-StaBuildLock $portalLock
}
