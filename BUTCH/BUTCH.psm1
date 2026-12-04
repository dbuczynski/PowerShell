<#
.SYNOPSIS
    BUTCH — a PowerShell module for IT administrators working in Active Directory environments.

.DESCRIPTION
    The BUTCH module provides a set of utility functions designed to simplify common
    IT administration tasks, including:

      - Credential management and AD authentication (Initialize-BUTCH, Test-BUTCH_AdCredentials)
      - BitLocker recovery key retrieval from Active Directory (Get-BUTCH_BitLockerRecoveryKey)
      - Active Directory user group membership retrieval (Get-BUTCH_UserMembership)
      - Administrative AD account provisioning (New-BUTCH_ADAccount)
      - Activity simulation, sleep prevention, and Edge auto-refresh (Start-BUTCH_SimulateActivity, Stop-BUTCH_SimulateActivity)
      - Secure file distribution with hash verification (Export-BUTCH_FileHash)
      - Structured transcript / session logging (Start-BUTCH_Transcript)
      - Module lifecycle management (Initialize-BUTCH, Clear-BUTCH, Update-BUTCH)

    Before using most functions, initialize the module with:
        Initialize-BUTCH   (alias: Init-BUTCH)

    To check the current state:
        Get-BUTCH

    To update the module to the latest version:
        Update-BUTCH

.NOTES
    Author:   Daniel Buczynski <DanielBuczynski@gmail.com>
    Release:  2026.12.4 12:40
    Version:  2026.12.4.7
    License:  MIT
    Source:   https://github.com/dbuczynski/PowerShell

.LINK
    https://github.com/dbuczynski/PowerShell

.LINK
    https://raw.githubusercontent.com/dbuczynski/PowerShell/main/Install-BUTCH.ps1
#>

# Initialize module-scoped variables to avoid "variable not set" errors in strict mode
$script:BUTCH_IsInitialized = $false
$script:BUTCH_Username = $null
$script:BUTCH_Password = $null
$script:BUTCH_HashDestinationPath = $null
$script:BUTCH_TranscriptPath = $null
$script:BUTCH_ADAccountPath = $null
$script:BUTCH_MailTemplate = $null
$script:BUTCH_Signature = $null
$script:BUTCH_SimulateActivityURL = $null
$script:BUTCH_SimulateActivityBeep = $false
$script:BUTCH_SimulateActivityRefreshEvery = 3
$script:BUTCH_SimulateActivityRefresh = $false
$script:BUTCH_SimulateActivityMaxIdleSeconds = 60
$script:BUTCH_SimulateActivityBackground = $false
$script:BUTCH_SimulateActivityOnDays = $null
$script:BUTCH_SimulateActivityOnHours = $null
$script:BUTCH_InitializedAt = $null
$script:BUTCH_IsInitializedFromPrompt = $false

$culture = $host.CurrentCulture.Name -replace '-\w*$', ''

Import-LocalizedData -UICulture $culture -BindingVariable Strings -FileName Strings -ErrorAction Ignore
if (-not $Strings) {
    Import-LocalizedData -UICulture 'en' -BindingVariable Strings -FileName Strings -ErrorAction Ignore
}

# Private helper — defined here, NOT exported, inaccessible outside the module
function Read-BUTCH_Profile {
    $profilePath = Join-Path $env:APPDATA 'BUTCH\profile.json'
    if (-not (Test-Path $profilePath)) { return $null }
    try {
        $data = Get-Content $profilePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $securePassword = $data.PasswordEncrypted | ConvertTo-SecureString   # DPAPI — no key required
        $plainPassword = [System.Net.NetworkCredential]::new('', $securePassword).Password
        $simUrl     = if ($data.PSObject.Properties['SimulateActivityURL'])            { [string]$data.SimulateActivityURL } else { $null }
        $simBeep    = if ($data.PSObject.Properties['SimulateActivityBeep'])           { [bool]$data.SimulateActivityBeep } else { $false }
        $simRefEv   = if ($data.PSObject.Properties['SimulateActivityRefreshEvery'] -and ([int]$data.SimulateActivityRefreshEvery -ge 1)) { [int]$data.SimulateActivityRefreshEvery } else { 3 }
        $simRefresh = if ($data.PSObject.Properties['SimulateActivityRefresh'])        { [bool]$data.SimulateActivityRefresh } else { $false }
        $simMaxIdle = if ($data.PSObject.Properties['SimulateActivityMaxIdleSeconds'] -and ([int]$data.SimulateActivityMaxIdleSeconds -ge 1)) { [int]$data.SimulateActivityMaxIdleSeconds } else { 60 }
        $simBg      = if ($data.PSObject.Properties['SimulateActivityBackground'])     { [bool]$data.SimulateActivityBackground } else { $false }
        $simDays    = if ($data.PSObject.Properties['SimulateActivityOnDays'])         { [string]$data.SimulateActivityOnDays } else { '1-5' }
        $simHours   = if ($data.PSObject.Properties['SimulateActivityOnHours'])        { [string]$data.SimulateActivityOnHours } else { '8-16' }

        return [PSCustomObject]@{
            Username                       = [string]$data.Username
            Password                       = [string]$plainPassword
            HashDestinationPath            = [string]$data.HashDestinationPath
            TranscriptPath                 = [string]$data.TranscriptPath
            ADAccountPath                  = [string]$data.ADAccountPath
            MailTemplate                   = [string]$data.MailTemplate
            Signature                      = [string]$data.Signature
            SimulateActivityURL            = $simUrl
            SimulateActivityBeep           = $simBeep
            SimulateActivityRefreshEvery   = $simRefEv
            SimulateActivityRefresh        = $simRefresh
            SimulateActivityMaxIdleSeconds = $simMaxIdle
            SimulateActivityBackground     = $simBg
            SimulateActivityOnDays         = $simDays
            SimulateActivityOnHours        = $simHours
        }
    }
    catch {
        Write-Warning "BUTCH: Could not read saved profile: $_"
        return $null
    }
}

foreach ($directory in @('Public')) {
    $dirPath = Join-Path $PSScriptRoot $directory
    if (Test-Path $dirPath) {
        Get-ChildItem -Path $dirPath -Filter '*.ps1' -Recurse | ForEach-Object {
            try {
                . $_.FullName
            }
            catch {
                Write-Warning "BUTCH: Failed to load script $($_.FullName): $_"
            }
        }
    }
}

# Auto-load saved profile if available (silent — no prompts)
$__butchProfile = Read-BUTCH_Profile
if ($null -ne $__butchProfile) {
    $script:BUTCH_Username = $__butchProfile.Username
    $script:BUTCH_Password = $__butchProfile.Password
    $script:BUTCH_HashDestinationPath = $__butchProfile.HashDestinationPath
    $script:BUTCH_TranscriptPath = $__butchProfile.TranscriptPath
    $script:BUTCH_ADAccountPath = $__butchProfile.ADAccountPath
    $script:BUTCH_MailTemplate = $__butchProfile.MailTemplate
    $script:BUTCH_Signature = $__butchProfile.Signature
    $script:BUTCH_SimulateActivityURL = $__butchProfile.SimulateActivityURL
    $script:BUTCH_SimulateActivityBeep = $__butchProfile.SimulateActivityBeep
    $script:BUTCH_SimulateActivityRefreshEvery = $__butchProfile.SimulateActivityRefreshEvery
    $script:BUTCH_SimulateActivityRefresh = $__butchProfile.SimulateActivityRefresh
    $script:BUTCH_SimulateActivityMaxIdleSeconds = $__butchProfile.SimulateActivityMaxIdleSeconds
    $script:BUTCH_SimulateActivityBackground = $__butchProfile.SimulateActivityBackground
    $script:BUTCH_SimulateActivityOnDays = $__butchProfile.SimulateActivityOnDays
    $script:BUTCH_SimulateActivityOnHours = $__butchProfile.SimulateActivityOnHours
    $script:BUTCH_IsInitialized = $true
    [datetime]$script:BUTCH_InitializedAt = Get-Date
    [bool]$script:BUTCH_IsInitializedFromPrompt = $false
    Remove-Variable __butchProfile -ErrorAction SilentlyContinue
}

# Funkcja wywoływana automatycznie podczas Remove-Module
$MyInvocation.MyCommand.ScriptBlock.Module.OnRemove = {
    Write-Host "BUTCH Module is being removed. Cleaning up variables..." -ForegroundColor Cyan
    Clear-BUTCH -Force
}

$moduleVersion = "unknown"
$psdPath = Join-Path $PSScriptRoot "BUTCH.psd1"
if (Test-Path $psdPath) {
    try {
        $psdData = Import-PowerShellDataFile -Path $psdPath
        if ($null -ne $psdData -and $null -ne $psdData.ModuleVersion) {
            $moduleVersion = $psdData.ModuleVersion
        }
    }
    catch {}
}

$ESC = [char]27
$Reset = "$ESC[0m"

# Standard colors
# $Black = "$ESC[30m"
# $Red = "$ESC[31m"
# $Green = "$ESC[32m"
$Yellow = "$ESC[33m"
# $Blue = "$ESC[34m"
# $Magenta = "$ESC[35m"
$Cyan = "$ESC[36m"
# $White = "$ESC[37m"

# Bright variants
# $BrightBlack = "$ESC[90m"
# $BrightRed = "$ESC[91m"
# $BrightGreen = "$ESC[92m"
$BrightYellow = "$ESC[93m"
# $BrightBlue = "$ESC[94m"
# $BrightMagenta = "$ESC[95m"
$BrightCyan = "$ESC[96m"
# $BrightWhite = "$ESC[97m"

# Display module information upon import
Write-Information -InformationAction Continue ""
Write-Information -InformationAction Continue "${Cyan}============================================================ ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${Cyan} BUTCH PowerShell Module (v$moduleVersion)${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${Cyan}============================================================ ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue " Author:   Daniel Buczynski"
Write-Information -InformationAction Continue " Contact:  DanielBuczynski@gmail.com"
Write-Information -InformationAction Continue " License:  MIT License"
Write-Information -InformationAction Continue " Source:   https://github.com/dbuczynski/PowerShell"
Write-Information -InformationAction Continue ""
Write-Information -InformationAction Continue " NOTE: Please run: > ${Yellow}Init-BUTCH ${Reset}" # -ForegroundColor Yellow -NoNewline
Write-Information -InformationAction Continue " to add elevated credentials."
Write-Information -InformationAction Continue " These credentials may be required by some functions for"
Write-Information -InformationAction Continue " accessing Active Directory, network resources, and more."
Write-Information -InformationAction Continue "${Cyan}============================================================ ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${Cyan} Most important function: ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${BrightYellow}Initialize-BUTCH ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Clear-BUTCH ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Update-BUTCH ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Get-BUTCH_BitLockerRecoveryKey ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Get-BUTCH_UserMembership ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}New-BUTCH_ADAccount ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Start-BUTCH_SimulateActivity ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Stop-BUTCH_SimulateActivity ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Start-BUTCH_Transcript ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Test-BUTCH_AdCredentials ${Reset} "
Write-Information -InformationAction Continue "${Cyan}============================================================ ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${Cyan} Aliases: ${Reset} " # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${BrightYellow}ST  ${Reset}          --> ${BrightCyan} Start-BUTCH_Transcript${Reset}"
Write-Information -InformationAction Continue "${BrightYellow}Reset-BUTCH ${Reset}  --> ${BrightCyan} Clear-BUTCH ${Reset} "
Write-Information -InformationAction Continue "${BrightYellow}Init-BUTCH ${Reset}   --> ${BrightCyan} Initialize-BUTCH ${Reset}"
Write-Information -InformationAction Continue "${Cyan}============================================================ ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue "${Cyan}Aktualizacja on-line:     ${Reset}" # oregroundColor Cyan

Write-Information -InformationAction Continue "${BrightYellow}irm https://raw.githubusercontent.com/dbuczynski/PowerShell/main/Install-BUTCH.ps1 | iex ${Reset}" # -ForegroundColor Cyan

Write-Information -InformationAction Continue "${Cyan}============================================================ ${Reset}" # -ForegroundColor Cyan
Write-Information -InformationAction Continue ""

Export-ModuleMember -Function @(
    'Initialize-BUTCH',
    'Clear-BUTCH',
    'Get-BUTCH',
    'Update-BUTCH',
    'Export-BUTCH_FileHash',
    'Get-BUTCH_BitLockerRecoveryKey',
    'Start-BUTCH_Transcript',
    'Test-BUTCH_AdCredentials',
    'New-BUTCH_RandomPassword',
    'Get-BUTCH_RemoteAdministrator',
    'Get-BUTCH_UserMembership',
    'Start-BUTCH_SimulateActivity',
    'Stop-BUTCH_SimulateActivity',
    'New-BUTCH_ADAccount'
) -Alias @(
    'Init-BUTCH',
    'Reset-BUTCH',
    'ST'
)
