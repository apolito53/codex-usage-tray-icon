# Run the real install and startup scripts against temporary files. Substitute
# Explorer, the tray process and the desktop registry, including their failures.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$fixture = Join-Path $temp ('tray install ' + [guid]::NewGuid().ToString('N'))
$originalAppData = $env:LOCALAPPDATA
$install = Join-Path $fixture 'install.ps1'
$start = Join-Path $fixture 'start.ps1'
$exe = Join-Path $fixture 'Programs\CodexUsageTray\CodexUsageTray.exe'
$state = @{ run = '"C:\old\LocalCache\CodexUsageTray.exe"'; events = @(); running = $false }

function Get-CimInstance {
    if ($state.running) { [pscustomobject]@{ ExecutablePath = $exe; ProcessId = 2147483647 } }
}
function Stop-Process {
    param($Id, [switch] $Force)
    if ($Id -ne 2147483647) { throw 'Unexpected process' }
    $state.events += 'stop'
    $state.running = $false
}
function Invoke-CimMethod {
    param($Namespace, $ClassName, $MethodName, $Arguments)
    if ($ClassName -ne 'StdRegProv' -or $Arguments.sSubKeyName -ne 'Software\Microsoft\Windows\CurrentVersion\Run') {
        throw 'Unexpected registry access'
    }
    $state.events += $MethodName
    switch ($MethodName) {
        'CreateKey' {}
        'SetStringValue' { $state.run = $Arguments.sValue }
        'DeleteValue' { $state.run = $null }
        'GetStringValue' { if (!$state.run) { return @{ ReturnValue = 2 } } }
        default { throw "Unexpected registry method: $MethodName" }
    }
    return @{ ReturnValue = 0; sValue = $state.run }
}

function Assert-TrayEvents($expected) {
    $actual = $state.events -join ','
    if ($actual -ne $expected) { throw "Expected '$expected', got '$actual'." }
    $state.events = @()
}

function Invoke-BlockedInstall {
    $state.build = 'blocked'
    try { & $install; throw 'A blocked install succeeded.' }
    catch { if ($_.Exception.Message -ne 'Simulated blocked launch') { throw } }
}

try {
    $env:LOCALAPPDATA = $fixture
    $scripts = New-Item -ItemType Directory -Path (Join-Path $fixture 'scripts') -Force
    New-Item -ItemType Directory -Path (Join-Path $fixture 'bin') | Out-Null
    Copy-Item -LiteralPath (Join-Path $repo 'install.ps1'), (Join-Path $repo 'start.ps1') -Destination $fixture
    Copy-Item -LiteralPath (Join-Path $repo 'scripts\DesktopLaunch.cs') -Destination $scripts.FullName
    Set-Content -LiteralPath (Join-Path $fixture 'build.ps1') -Value @'
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'bin\CodexUsageTray.exe'), $state.build)
'@
    Set-Content -LiteralPath (Join-Path $scripts.FullName 'StartDesktopTray.ps1') -Value @'
param($PhysicalExecutable)
if ($PhysicalExecutable -ne $exe) { throw "Unexpected launch path: $PhysicalExecutable" }
$version = [IO.File]::ReadAllText($PhysicalExecutable)
$state.events += "launch-$version"
if ($version -eq 'blocked') { throw 'Simulated blocked launch' }
$state.running = $true
'@

    Invoke-BlockedInstall
    Assert-TrayEvents 'launch-blocked'
    if (Test-Path -LiteralPath $exe) { throw 'A blocked first install was left behind.' }

    $state.build = 'first'
    & $install
    Assert-TrayEvents 'launch-first,CreateKey,SetStringValue,GetStringValue'
    if ($state.run -ne ('"' + $exe + '"')) { throw 'Startup did not migrate to the quoted desktop path.' }

    # An explicit package-local directory and a write through a redirected
    # directory must both fail before stopping the tray or replacing startup.
    $cache = Join-Path $fixture 'Packages\Example\LocalCache\Local'
    $aliasPath = Join-Path $fixture 'redirected'
    New-Item -ItemType Directory -Path $cache -Force | Out-Null
    New-Item -ItemType Junction -Path $aliasPath -Target $cache | Out-Null
    try {
        foreach ($location in @($cache, $aliasPath)) {
            $env:LOCALAPPDATA = $location
            try { & $install; throw 'Accepted a redirected install.' }
            catch { if ($_.Exception.Message -notlike 'The install path is redirected.*') { throw } }
            Assert-TrayEvents ''
        }
    }
    finally {
        $env:LOCALAPPDATA = $fixture
        [IO.Directory]::Delete($aliasPath)
    }

    Invoke-BlockedInstall
    Assert-TrayEvents 'stop,launch-blocked,launch-first'
    if ([IO.File]::ReadAllText($exe) -ne 'first' -or !$state.running) { throw 'Failed upgrade was not restored.' }

    $state.build = 'second'
    & $install -NoStartup
    Assert-TrayEvents 'stop,launch-second,DeleteValue,GetStringValue'
    if ($state.run -or [IO.File]::ReadAllText($exe) -ne 'second') { throw 'NoStartup upgrade failed.' }
    if (@(Get-ChildItem -LiteralPath (Split-Path $exe) -File).Count -ne 1) { throw 'Installer left temporary files.' }

    & $start -StartupMode DisableOnly -ExecutablePath (Join-Path $fixture 'missing.exe')
    Assert-TrayEvents 'DeleteValue,GetStringValue'
    Write-Host 'Passed blocked install, startup migration, redirection, rollback, NoStartup and DisableOnly checks.'
}
finally {
    $env:LOCALAPPDATA = $originalAppData
    if ([IO.Path]::GetDirectoryName($fixture) -eq $temp.TrimEnd('\') -and (Test-Path -LiteralPath $fixture)) {
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}
