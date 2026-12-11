# Block 6: export Conditional Access and Intune policies as JSON.
# Run on the host (not in a VM), in a normal PowerShell window.
# Needs the Microsoft.Graph.Authentication module:
#   Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
# Sign in with a Global Administrator. Only read permissions are requested.
# The raw export contains object IDs (for example of the break-glass account);
# they were replaced with placeholders before the files were added to policies/.

Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Import-Module Microsoft.Graph.Authentication
Connect-MgGraph -Scopes "Policy.Read.All", "DeviceManagementConfiguration.Read.All" -NoWelcome

$out = Join-Path $env:USERPROFILE "Desktop\policies"
New-Item -ItemType Directory -Force -Path $out | Out-Null

function Save($obj, $name) {
    $safe = ($name -replace '[^A-Za-z0-9\-]', '_')
    $obj | ConvertTo-Json -Depth 20 | Out-File -Encoding utf8 (Join-Path $out "$safe.json")
}

$g = "https://graph.microsoft.com"

# Conditional Access
(Invoke-MgGraphRequest GET "$g/v1.0/identity/conditionalAccess/policies").value |
    ForEach-Object { Save $_ ("ca-" + $_.displayName) }

# Intune compliance policies
(Invoke-MgGraphRequest GET "$g/beta/deviceManagement/deviceCompliancePolicies").value |
    ForEach-Object { Save $_ ("intune-compliance-" + $_.displayName) }

# Settings catalog and endpoint security (USB block, BitLocker, LAPS), with their settings
foreach ($p in (Invoke-MgGraphRequest GET "$g/beta/deviceManagement/configurationPolicies").value) {
    $p["settings"] = (Invoke-MgGraphRequest GET "$g/beta/deviceManagement/configurationPolicies/$($p.id)/settings").value
    Save $p ("intune-config-" + $p.name)
}

Disconnect-MgGraph | Out-Null
Get-ChildItem $out | Select-Object Name, Length
