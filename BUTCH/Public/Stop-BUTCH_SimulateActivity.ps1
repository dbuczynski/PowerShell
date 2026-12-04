function Stop-BUTCH_SimulateActivity {
    <#
    .SYNOPSIS
        Stops and terminates all background activity simulation processes started by Start-BUTCH_SimulateActivity.

    .DESCRIPTION
        This function locates and terminates any detached background PowerShell processes running
        Start-BUTCH_SimulateActivity (as well as any legacy Keep-BUTCH_SystemAwake background workers).
        It checks both the stored PID file in %LOCALAPPDATA%\BUTCH\ and active PowerShell processes via CIM
        matching the background worker marker, terminates all discovered instances, and cleans up PID files.

    .EXAMPLE
        Stop-BUTCH_SimulateActivity
        Terminates all background instances of Start-BUTCH_SimulateActivity and removes the PID file.

    .EXAMPLE
        Stop-BUTCH_SimulateActivity -WhatIf
        Shows which background processes and PID files would be terminated or removed without actually stopping them.

    .EXAMPLE
        Stop-BUTCH_SimulateActivity -Verbose
        Terminates all background instances while displaying detailed progress information.

    .INPUTS
        None. This function does not accept pipeline input.

    .OUTPUTS
        None. This function does not produce pipeline output objects.

    .NOTES
        Author: DanielBuczynski@gmail.com
        Release: 2026.12.4 09:40
        Version: 2026.12.4.1
        License: MIT
        This function is a part of the BUTCH PowerShell module.

    .LINK
        Latest version: https://github.com/dbuczynski/PowerShell
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param ()

    $workerMarker       = 'BUTCH_SIMULATE_ACTIVITY_BACKGROUND_WORKER'
    $legacyWorkerMarker = 'BUTCH_KEEPAWAKE_BACKGROUND_WORKER'
    $pidDir             = Join-Path $env:LOCALAPPDATA 'BUTCH'
    $pidFile            = Join-Path $pidDir 'Start-BUTCH_SimulateActivity.pid'
    $legacyPidFile      = Join-Path $pidDir 'Keep-BUTCH_SystemAwake.pid'
    $workerLauncherFile = Join-Path $pidDir 'Start-BUTCH_SimulateActivity_Worker.ps1'

    $pids = [System.Collections.Generic.HashSet[int]]::new()

    # Check PID files if present
    foreach ($pf in @($pidFile, $legacyPidFile)) {
        if (Test-Path $pf) {
            Write-Verbose "Checking PID file: $pf"
            $rawPid = Get-Content -Path $pf -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\d+$' } | Select-Object -First 1
            if ($rawPid) {
                $savedPid = [int]$rawPid
                $proc = Get-Process -Id $savedPid -ErrorAction SilentlyContinue
                if ($proc -and ($proc.Name -match '^(powershell|pwsh)$')) {
                    [void]$pids.Add($savedPid)
                }
            }
        }
    }

    # Query CIM for any processes running the background worker marker
    try {
        Write-Verbose "Querying Win32_Process for background activity simulation workers..."
        $cimProcs = Get-CimInstance Win32_Process -Filter "Name = 'pwsh.exe' OR Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
            Where-Object {
                ($_.ProcessId -ne $PID) -and (
                    ($_.CommandLine -like "*$workerMarker*") -or
                    ($_.CommandLine -like "*$legacyWorkerMarker*")
                )
            }
        foreach ($cp in $cimProcs) {
            [void]$pids.Add([int]$cp.ProcessId)
        }
    }
    catch {
        Write-Verbose "CIM process query failed: $_"
    }

    # Validate that all collected PIDs are currently alive
    $runningPids = @()
    foreach ($id in $pids) {
        if (Get-Process -Id $id -ErrorAction SilentlyContinue) {
            $runningPids += $id
        }
    }

    if ($runningPids.Count -gt 0) {
        $stoppedPids = @()
        foreach ($id in $runningPids) {
            if ($PSCmdlet.ShouldProcess("Process ID $id", "Stop background Start-BUTCH_SimulateActivity worker")) {
                Stop-Process -Id $id -Force -ErrorAction SilentlyContinue
                $stoppedPids += $id
            }
        }

        foreach ($pf in @($pidFile, $legacyPidFile, $workerLauncherFile)) {
            if (Test-Path $pf) {
                if ($PSCmdlet.ShouldProcess($pf, "Remove temporary file")) {
                    Remove-Item -Path $pf -Force -ErrorAction SilentlyContinue
                }
            }
        }

        if ($stoppedPids.Count -gt 0) {
            Write-Host "Terminated background instance(s) of Start-BUTCH_SimulateActivity (PID: $($stoppedPids -join ', '))."
        }
    }
    else {
        foreach ($pf in @($pidFile, $legacyPidFile, $workerLauncherFile)) {
            if (Test-Path $pf) {
                if ($PSCmdlet.ShouldProcess($pf, "Remove stale file")) {
                    Remove-Item -Path $pf -Force -ErrorAction SilentlyContinue
                }
            }
        }
        Write-Host "No background instances of Start-BUTCH_SimulateActivity are currently running."
    }
}
