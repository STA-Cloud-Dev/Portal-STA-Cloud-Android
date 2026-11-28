$ErrorActionPreference = 'Stop'
$staRoot = Split-Path -Parent $PSScriptRoot
$portalProviderSource = Join-Path $PSScriptRoot 'java\StaTcpSelectorProvider.java'
$portalProviderHash = (Get-FileHash -LiteralPath $portalProviderSource -Algorithm SHA256).Hash.Substring(0,16).ToLowerInvariant()
$portalProviderRoot = Join-Path $staRoot ".tools\java-pipe\$portalProviderHash"
$staClasses = Join-Path $portalProviderRoot 'classes'
$staJar = Join-Path $portalProviderRoot 'sta-tcp-pipes.jar'
if (-not (Test-Path -LiteralPath $staJar)) {
    New-Item -ItemType Directory -Path $staClasses -Force | Out-Null
    & (Join-Path $env:JAVA_HOME 'bin\javac.exe') '--add-exports' 'java.base/sun.nio.ch=ALL-UNNAMED' '-d' $staClasses $portalProviderSource
    if ($LASTEXITCODE -ne 0) { throw 'Cannot compile the build-only Java TCP pipe provider.' }
    & (Join-Path $env:JAVA_HOME 'bin\jar.exe') '--create' '--file' $staJar '-C' $staClasses '.'
    if ($LASTEXITCODE -ne 0) { throw 'Cannot package Java TCP pipe provider.' }
}
$staJarJava = $staJar.Replace('\','/')
if (-not $env:JAVA_TOOL_OPTIONS -or -not $env:JAVA_TOOL_OPTIONS.Contains($staJarJava)) {
    $env:JAVA_TOOL_OPTIONS = "$env:JAVA_TOOL_OPTIONS --add-exports=java.base/sun.nio.ch=ALL-UNNAMED -Xbootclasspath/a:`"$staJarJava`" -Djava.nio.channels.spi.SelectorProvider=vn.stacloud.build.StaTcpSelectorProvider"
}
Write-Host 'Build-only JVM TCP pipes enabled. No system settings were changed.'
