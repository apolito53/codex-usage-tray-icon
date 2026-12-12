param([Parameter(Mandatory)] [string] $PhysicalExecutable)

$ErrorActionPreference = 'Stop'
$sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
$shell = $null
$windows = $null
$desktop = $null
$desktopShell = $null
try {
    # A new Shell.Application alone can retain the caller's packaged context;
    # FindWindowSW retrieves the existing Explorer desktop instead.
    $shell = New-Object -ComObject Shell.Application
    $windows = $shell.Windows()
    $desktopHandle = 0
    $desktop = $windows.FindWindowSW(0, 0, 8, [ref]$desktopHandle, 1)
    if (-not $desktop) {
        throw 'Explorer is not running in this session. Start the tray after signing in.'
    }

    $desktopShell = $desktop.Document.Application
    $desktopShell.ShellExecute($PhysicalExecutable, '',
        [System.IO.Path]::GetDirectoryName($PhysicalExecutable), 'open', 0)
}
finally {
    foreach ($comObject in @($desktopShell, $desktop, $windows, $shell)) {
        if ($null -ne $comObject) {
            [System.Runtime.InteropServices.Marshal]::ReleaseComObject($comObject) | Out-Null
        }
    }
}

$deadline = [DateTime]::UtcNow.AddSeconds(10)
do {
    $tray = Get-CimInstance Win32_Process -Filter "Name = 'CodexUsageTray.exe' AND SessionId = $sessionId" |
        Where-Object { $_.ExecutablePath -eq $PhysicalExecutable } |
        Select-Object -First 1
    if ($tray) { break }
    Start-Sleep -Milliseconds 200
} while ([DateTime]::UtcNow -lt $deadline)

if ($tray) {
    # A duplicate copy can appear briefly before discovering the mutex is
    # owned elsewhere. Verify the observed process actually stays running.
    Start-Sleep -Seconds 1
    $tray = Get-CimInstance Win32_Process -Filter "ProcessId = $($tray.ProcessId)" |
        Where-Object { $_.ExecutablePath -eq $PhysicalExecutable }
}
if (-not $tray -or [CodexUsageTrayDesktop]::InCallerJob([int]$tray.ProcessId)) {
    throw ("Could not verify an independent tray process for $PhysicalExecutable. " +
        "If Windows blocked startup, check the CodeIntegrity/Operational log for event 3077.")
}

Write-Host "Launched $PhysicalExecutable through Explorer (PID $($tray.ProcessId); terminal job: False)."
