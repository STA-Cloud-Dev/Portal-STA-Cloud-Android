# JAVA_TOOL_OPTIONS bootclasspath entries are not necessarily in the Windows
# process command line. Ask the matching JVM before stopping a build daemon.
function Stop-PortalBuildDaemons([string]$Root, [switch]$WhatIf) {
    $portalRootPath = [IO.Path]::GetFullPath($Root).TrimEnd('\','/')
    $portalJarPrefix = ($portalRootPath + '\.tools\java-pipe\').Replace('\','/')
    $portalDaemons = @(Get-CimInstance Win32_Process -Filter "name = 'java.exe' OR name = 'javaw.exe'")
    foreach ($portalDaemon in $portalDaemons) {
        if ($portalDaemon.CommandLine -notmatch 'org\.gradle\.launcher\.daemon\.bootstrap\.GradleDaemon|org\.jetbrains\.kotlin\.daemon\.KotlinCompileDaemon') { continue }
        if (-not $portalDaemon.ExecutablePath) { continue }
        $portalJcmd = Join-Path (Split-Path -Parent $portalDaemon.ExecutablePath) 'jcmd.exe'
        if (-not (Test-Path -LiteralPath $portalJcmd -PathType Leaf)) { continue }
        $portalPreviousPreference = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $portalVmInfo = (& $portalJcmd $portalDaemon.ProcessId VM.command_line 2>$null | Out-String).Replace('\','/')
            $portalProbeExit = $LASTEXITCODE
        } finally { $ErrorActionPreference = $portalPreviousPreference }
        if ($portalProbeExit -ne 0) { continue }
        # Require a bootclasspath entry belonging to this exact workspace.
        $portalBootLine = ($portalVmInfo -split '\r?\n' | Where-Object { $_ -match '^jvm_args:' }) -join ' '
        $portalBootMatch = [regex]::Match($portalBootLine, '(?i)-Xbootclasspath/a:"?(?<path>[^"\r\n]*?sta-tcp-pipes\.jar)(?=["\s]|$)')
        if (-not $portalBootMatch.Success) { continue }
        try {
            # Expand Windows short names on both sides (e.g. DOTUAN~1).
            $portalLoadedJar = [IO.Path]::GetFullPath($portalBootMatch.Groups['path'].Value).Replace('\','/')
        } catch { continue }
        if (-not $portalLoadedJar.StartsWith($portalJarPrefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
        if ($WhatIf) {
            Write-Host "Would stop Portal build daemon PID $($portalDaemon.ProcessId)"
            continue
        }
        # Check creation time again to avoid stopping a reused PID.
        $portalCurrent = Get-CimInstance Win32_Process -Filter "ProcessId = $($portalDaemon.ProcessId)"
        if (-not $portalCurrent -or $portalCurrent.CreationDate -ne $portalDaemon.CreationDate) { continue }
        Write-Host "Stopping Portal build daemon PID $($portalDaemon.ProcessId)"
        Stop-Process -Id $portalDaemon.ProcessId -ErrorAction Stop
        Wait-Process -Id $portalDaemon.ProcessId -Timeout 15 -ErrorAction SilentlyContinue
    }
}
