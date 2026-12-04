function Get-BUTCH {
    <#
    .SYNOPSIS
        Displays the current BUTCH module variables and initialization state.

    .DESCRIPTION
        This function returns a custom object containing the BUTCH module version and the current values
        of the module-scoped variables (Username, paths, SimulateActivity defaults, and initialization status).
        For security reasons, the password is not displayed.

    .EXAMPLE
        Get-BUTCH
        Returns the module version and current initialization state.

    .INPUTS
        None

    .OUTPUTS
        [PSCustomObject]

    .NOTES
        Author: DanielBuczynski@gmail.com
        Release: 2026.12.4 12:40
        Version: 2026.12.4.7
        License: MIT
        This function is a part of the BUTCH PowerShell module.
        
    .LINK
        Latest version: https://github.com/dbuczynski/PowerShell


    #>
    [CmdletBinding()]
    param()

    BEGIN {
        $moduleVersion = $null
        if ($MyInvocation.MyCommand.Module -and $MyInvocation.MyCommand.Module.Version -and ($MyInvocation.MyCommand.Module.Version.ToString() -ne '0.0')) {
            $moduleVersion = $MyInvocation.MyCommand.Module.Version.ToString()
        }
        else {
            $psdPath = Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'BUTCH.psd1'
            if (Test-Path $psdPath) {
                try {
                    $psdData = Import-PowerShellDataFile -Path $psdPath
                    if ($psdData -and $psdData.ModuleVersion) {
                        $moduleVersion = [string]$psdData.ModuleVersion
                    }
                }
                catch {}
            }
        }
        if ([string]::IsNullOrWhiteSpace($moduleVersion)) {
            $moduleVersion = 'unknown'
        }
    }

    PROCESS {
        $isInit = Get-Variable -Name 'BUTCH_IsInitialized' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
        if ($isInit -eq $true) {
            [PSCustomObject]@{
                ModuleVersion                  = $moduleVersion
                IsInitialized                  = $true
                Username                       = Get-Variable -Name 'BUTCH_Username' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                HasPassword                    = [bool](Get-Variable -Name 'BUTCH_Password' -Scope Script -ValueOnly -ErrorAction SilentlyContinue)
                HashDestinationPath            = Get-Variable -Name 'BUTCH_HashDestinationPath' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                TranscriptPath                 = Get-Variable -Name 'BUTCH_TranscriptPath' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                ADAccountPath                  = Get-Variable -Name 'BUTCH_ADAccountPath' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                MailTemplate                   = Get-Variable -Name 'BUTCH_MailTemplate' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                Signature                      = Get-Variable -Name 'BUTCH_Signature' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityURL            = Get-Variable -Name 'BUTCH_SimulateActivityURL' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityBeep           = Get-Variable -Name 'BUTCH_SimulateActivityBeep' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityRefreshEvery   = Get-Variable -Name 'BUTCH_SimulateActivityRefreshEvery' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityRefresh        = Get-Variable -Name 'BUTCH_SimulateActivityRefresh' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityMaxIdleSeconds = Get-Variable -Name 'BUTCH_SimulateActivityMaxIdleSeconds' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityBackground     = Get-Variable -Name 'BUTCH_SimulateActivityBackground' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityOnDays         = Get-Variable -Name 'BUTCH_SimulateActivityOnDays' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                SimulateActivityOnHours        = Get-Variable -Name 'BUTCH_SimulateActivityOnHours' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                InitializedAt                  = Get-Variable -Name 'BUTCH_InitializedAt' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
                IsInitializedFromPrompt        = Get-Variable -Name 'BUTCH_IsInitializedFromPrompt' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
            }
        }
        else {
            [PSCustomObject]@{
                ModuleVersion = $moduleVersion
                IsInitialized = [bool]$isInit
            }
        }
    }
    END {
        
    }
}
