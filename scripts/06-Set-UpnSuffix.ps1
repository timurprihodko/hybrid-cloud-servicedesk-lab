# Block 4 - add the Microsoft 365 tenant domain as UPN suffix and switch the users in OU Muster/Benutzer.
# Needs Enterprise Admins (forest UPN suffixes). Users in OU Admins are not changed.
# Dry run (default):  .\06-Set-UpnSuffix.ps1 -Suffix mustergmbhlab.onmicrosoft.com
# Apply:              .\06-Set-UpnSuffix.ps1 -Suffix mustergmbhlab.onmicrosoft.com -Apply
param(
    [Parameter(Mandatory)][string]$Suffix,
    [switch]$Apply
)
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$base = "OU=Benutzer,OU=Muster,$((Get-ADDomain).DistinguishedName)"
$users = Get-ADUser -SearchBase $base -SearchScope Subtree -Filter "UserPrincipalName -like '*@muster.internal'"

$users | ForEach-Object {
    [pscustomobject]@{
        Sam = $_.SamAccountName
        Old = $_.UserPrincipalName
        New = $_.UserPrincipalName -replace '@muster\.internal$', "@$Suffix"
    }
} | Format-Table -AutoSize
"Users: $($users.Count)"

if (-not $Apply) { "Dry run only. Run again with -Apply."; return }

if ((Get-ADForest).UPNSuffixes -notcontains $Suffix) {
    Get-ADForest | Set-ADForest -UPNSuffixes @{ Add = $Suffix }
}
$users | ForEach-Object {
    Set-ADUser -Identity $_ -UserPrincipalName ($_.UserPrincipalName -replace '@muster\.internal$', "@$Suffix")
}
Get-ADUser -SearchBase $base -Filter * | Select-Object SamAccountName, UserPrincipalName
