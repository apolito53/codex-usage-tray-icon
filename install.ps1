[CmdletBinding()]
param(
    [switch] $NoStartup
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$buildScript = Join-Path $projectRoot 'build.ps1'
$builtExecutable = Join-Path $projectRoot 'bin\CodexUsageTray.exe'
$installRoot = Join-Path ([System.IO.Path]::GetFullPath($env:LOCALAPPDATA)) 'Programs\CodexUsageTray'
$installedExecutable = Join-Path $installRoot 'CodexUsageTray.exe'
$startScript = Join-Path $projectRoot 'start.ps1'
$sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId

function Get-InstalledTrayProcess {
    Get-CimInstance Win32_Process -Filter "Name = 'CodexUsageTray.exe' AND SessionId = $sessionId" |
        Where-Object { $_.ExecutablePath -eq $installedExecutable }
}

& $buildScript

if (-not ('CodexUsageTrayDesktop' -as [type])) {
    Add-Type -Path (Join-Path $projectRoot 'scripts\DesktopLaunch.cs')
}

# Stage a real write before stopping the tray. An MSIX shell can read an
# existing desktop file but redirect new writes to its private LocalCache.
New-Item -ItemType Directory -Path $installRoot -Force | Out-Null
$staged = Join-Path $installRoot ([System.IO.Path]::GetRandomFileName())
$backup = "$staged.bak"
$updating = Test-Path -LiteralPath $installedExecutable -PathType Leaf
$installed = $false
try {
    Copy-Item -LiteralPath $builtExecutable -Destination $staged
    if ($installRoot -like '*\Packages\*\LocalCache\Local\Programs\CodexUsageTray' -or
        [CodexUsageTrayDesktop]::ResolvePhysicalPath($staged) -ne $staged -or
        ($updating -and [CodexUsageTrayDesktop]::ResolvePhysicalPath($installedExecutable) -ne $installedExecutable)) {
        throw "The install path is redirected. Run .\install.ps1 from a desktop PowerShell window outside the packaged terminal."
    }

    $running = @(Get-InstalledTrayProcess)
    foreach ($tray in $running) {
        Stop-Process -Id $tray.ProcessId -Force
        Wait-Process -Id $tray.ProcessId -Timeout 5 -ErrorAction SilentlyContinue
        if (Get-Process -Id $tray.ProcessId -ErrorAction SilentlyContinue) {
            throw 'The installed tray process did not exit within five seconds.'
        }
    }

    if ($updating) {
        [System.IO.File]::Replace($staged, $installedExecutable, $backup)
    } else {
        [System.IO.File]::Move($staged, $installedExecutable)
    }
    $installed = $true

    $startupMode = if ($NoStartup) { 'Disable' } else { 'Enable' }
    & $startScript -ExecutablePath $installedExecutable -StartupMode $startupMode
}
catch {
    # A blocked replacement at the same path would break the previous Run
    # command too. Never swap files under a live process on a registry error.
    if ($installed -and -not (Get-InstalledTrayProcess)) {
        if ($updating) {
            [System.IO.File]::Replace($backup, $installedExecutable, $staged)
            Write-Warning 'Restored the previous tray executable.'
            if ($running.Count) {
                try { & $startScript -ExecutablePath $installedExecutable }
                catch { Write-Warning "Could not restart the previous tray: $_" }
            }
        } else {
            Remove-Item -LiteralPath $installedExecutable -Force
        }
    }
    throw
}
finally {
    if (Test-Path -LiteralPath $staged) {
        Remove-Item -LiteralPath $staged -Force
    }
}

if (Test-Path -LiteralPath $backup) {
    Remove-Item -LiteralPath $backup -Force
}
$pdbPath = [System.IO.Path]::ChangeExtension($builtExecutable, '.pdb')
if (Test-Path -LiteralPath $pdbPath) {
    Copy-Item -LiteralPath $pdbPath -Destination $installRoot -Force
}

Write-Host "Installed and launched $installedExecutable"
if ($NoStartup) {
    Write-Host 'Start with Windows: off'
}
else {
    Write-Host 'Start with Windows: on'
}
