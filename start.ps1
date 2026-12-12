[CmdletBinding()]
param(
    [string] $ExecutablePath = (Join-Path $env:LOCALAPPDATA 'Programs\CodexUsageTray\CodexUsageTray.exe'),
    [ValidateSet('Preserve', 'Enable', 'Disable', 'DisableOnly')]
    [string] $StartupMode = 'Preserve'
)

$ErrorActionPreference = 'Stop'

$physicalExecutable = $null
if ($StartupMode -ne 'DisableOnly') {
    $resolvedExecutable = (Resolve-Path -LiteralPath $ExecutablePath).ProviderPath
    if (-not (Test-Path -LiteralPath $resolvedExecutable -PathType Leaf) -or
        [System.IO.Path]::GetExtension($resolvedExecutable) -ne '.exe') {
        throw "Expected a tray executable: $resolvedExecutable"
    }

    # A packaged terminal can redirect AppData paths and place its children in
    # a kill-on-close job. Resolve the backing file before desktop launch.
    if (-not ('CodexUsageTrayDesktop' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'scripts\DesktopLaunch.cs')
    }
    $physicalExecutable = [CodexUsageTrayDesktop]::ResolvePhysicalPath($resolvedExecutable)
    # A successful registry write says nothing about whether Windows will run
    # this build. Leave the previous startup command alone until launch succeeds.
    & (Join-Path $PSScriptRoot 'scripts\StartDesktopTray.ps1') -PhysicalExecutable $physicalExecutable
}
if ($StartupMode -ne 'Preserve') {
    # StdRegProv accesses the desktop registry even in a packaged terminal.
    $registryArgs = @{
        hDefKey = [uint32]2147483649
        sSubKeyName = 'Software\Microsoft\Windows\CurrentVersion\Run'
        sValueName = 'CodexUsageTray'
    }
    if ($StartupMode -eq 'Enable') {
        $keyResult = Invoke-CimMethod -Namespace root/default -ClassName StdRegProv `
            -MethodName CreateKey -Arguments @{
                hDefKey = $registryArgs.hDefKey
                sSubKeyName = $registryArgs.sSubKeyName
            }
        if ($keyResult.ReturnValue -ne 0) {
            throw "Could not open the desktop startup key ($($keyResult.ReturnValue))."
        }
        $writeArgs = $registryArgs.Clone()
        $writeArgs.sValue = '"' + $physicalExecutable + '"'
        $startupResult = Invoke-CimMethod -Namespace root/default -ClassName StdRegProv `
            -MethodName SetStringValue -Arguments $writeArgs
        if ($startupResult.ReturnValue -ne 0) {
            throw "Could not register desktop startup ($($startupResult.ReturnValue))."
        }
    } else {
        $startupResult = Invoke-CimMethod -Namespace root/default -ClassName StdRegProv `
            -MethodName DeleteValue -Arguments $registryArgs
        if ($startupResult.ReturnValue -notin @(0, 1, 2)) {
            throw "Could not remove desktop startup ($($startupResult.ReturnValue))."
        }
    }

    $startup = Invoke-CimMethod -Namespace root/default -ClassName StdRegProv `
        -MethodName GetStringValue -Arguments $registryArgs
    $startupVerified = if ($StartupMode -eq 'Enable') {
        $startup.ReturnValue -eq 0 -and
            $startup.sValue -eq ('"' + $physicalExecutable + '"')
    } else {
        $startup.ReturnValue -eq 2 -or $startup.ReturnValue -eq 1
    }
    if (-not $startupVerified) {
        throw "The desktop startup registration was not verified ($StartupMode)."
    }
}

if ($StartupMode -eq 'DisableOnly') {
    Write-Host 'Desktop startup registration removed.'
}
