param([switch]$Deep, [switch]$WhatIf)
$ErrorActionPreference = 'Stop'
$staRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot)).TrimEnd('\','/')
if (-not (Test-Path -LiteralPath (Join-Path $staRoot 'verapk.txt')) -or -not (Test-Path -LiteralPath (Join-Path $staRoot 'build-apk.bat'))) {
    throw 'Project root not recognized. Run Clean.bat from Portal STA Cloud Android.'
}
$staTargets = @(
    'output', 'dist', 'node_modules', 'target', 'coverage',
    'src-tauri\target', 'src-tauri\gen\schemas',
    'src-tauri\gen\android\.gradle', 'src-tauri\gen\android\.kotlin', 'src-tauri\gen\android\.tauri',
    'src-tauri\gen\android\build', 'src-tauri\gen\android\app\build',
    'src-tauri\gen\android\app\.cxx', 'src-tauri\gen\android\app\src\main\jniLibs',
    'src-tauri\gen\android\buildSrc\build', 'src-tauri\gen\android\buildSrc\.gradle'
)
if ($Deep) { $staTargets += @('.tools', '.xwin-cache') }

# Check every path and ancestor before recursive deletion. Never follow a junction
# or symlink out of the project, including one nested inside a build directory.
function Assert-StaCleanPath([string]$Path) {
    $staAbsolute = [IO.Path]::GetFullPath($Path)
    if (-not $staAbsolute.StartsWith($staRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing path outside project: $staAbsolute"
    }
    $staCursor = $staAbsolute
    while ($staCursor -and $staCursor -ne $staRoot) {
        if (Test-Path -LiteralPath $staCursor) {
            $staItem = Get-Item -LiteralPath $staCursor -Force
            if ($staItem.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Refusing linked path; remove the link manually first: $staCursor"
            }
        }
        $staCursor = Split-Path -Parent $staCursor
    }
}

$staBuildLock = $null
try {
    if (-not $WhatIf) {
        . (Join-Path $PSScriptRoot 'build-lock.ps1')
        $staBuildLock = Enter-StaBuildLock $staRoot
    }
    $staExisting = @()
    foreach ($staRelative in $staTargets) {
        $staPath = Join-Path $staRoot $staRelative
        Assert-StaCleanPath $staPath
        if (Test-Path -LiteralPath $staPath) {
            if (-not $WhatIf) {
                foreach ($staChild in (Get-ChildItem -LiteralPath $staPath -Force -Recurse)) {
                    if ($staChild.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                        throw "Refusing nested link; remove the link manually first: $($staChild.FullName)"
                    }
                }
            }
            $staExisting += $staPath
        }
    }
    . (Join-Path $PSScriptRoot 'stop-build-daemons.ps1')
    Stop-PortalBuildDaemons -Root $staRoot -WhatIf:$WhatIf
    # Detect JAR locks before deleting output or dependencies. This also gives
    # an actionable error for a non-build application we must not terminate.
    if ($Deep -and -not $WhatIf) {
        $portalToolsPath = Join-Path $staRoot '.tools'
        if (Test-Path -LiteralPath $portalToolsPath) {
            foreach ($portalJar in (Get-ChildItem -LiteralPath $portalToolsPath -Recurse -File -Filter '*.jar')) {
                try {
                    $portalJarStream = [IO.File]::Open($portalJar.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
                    $portalJarStream.Dispose()
                } catch {
                    throw "A process still holds $($portalJar.FullName). Close that application and retry Clean; no cleanup targets have been deleted."
                }
            }
        }
    }
    # Preflight all targets before deleting any, so a linked path cannot cause
    # a partially completed cleanup followed by an avoidable validation failure.
    foreach ($staPath in $staExisting) {
        if ($WhatIf) { Write-Host "Would remove: $staPath" }
        else {
            Assert-StaCleanPath $staPath
            Write-Host "Removing: $staPath"
            Remove-Item -LiteralPath $staPath -Recurse -Force
        }
    }
    Write-Host 'Done. Source, Git, logos, version files and .private-signing are preserved.'
    Write-Host 'Run install-package.bat to restore tools after Deep clean. Builds also prepare missing tools automatically.'
} finally {
    if ($staBuildLock) { Exit-StaBuildLock $staBuildLock }
}
