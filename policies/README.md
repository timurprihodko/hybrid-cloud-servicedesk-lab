# Policies

Conditional Access and Intune policies of the tenant, exported with Microsoft Graph on 11 Dec 2026 ([`scripts/08-Export-CloudPolicies.ps1`](../scripts/08-Export-CloudPolicies.ps1)).

| File | Policy | Documentation |
| --- | --- | --- |
| `ca01-mfa-all-users.json` | CA01 - MFA für alle Benutzer (On) | [docs/05](../docs/05-entra-id.md#conditional-access), exclusion of Intune Enrollment: [docs/06](../docs/06-intune.md#enrollment-blocked-by-ca01-0x8018002a--50079-11-dec-2026) |
| `ca02-block-legacy-auth.json` | CA02 - Legacy-Authentifizierung blockieren (On) | [docs/05](../docs/05-entra-id.md#conditional-access) |
| `ca03-admins-mfa-compliant-device.json` | CA03 - Admins: MFA + kompatibles Gerät (report-only) | [docs/06](../docs/06-intune.md#ca03-mfa-and-compliant-device-for-admins) |
| `intune-compliance-win-baseline.json` | COMP-Win-Baseline | [docs/06](../docs/06-intune.md#compliance-policy) |
| `intune-config-usb-block.json` | CFG-USB-Block (settings catalog) | [docs/06](../docs/06-intune.md#usb-storage-block) |
| `intune-es-bitlocker-silent.json` | ES-BitLocker-Silent (endpoint security, disk encryption) | [docs/06](../docs/06-intune.md#silent-bitlocker) |
| `intune-es-laps.json` | ES-LAPS (endpoint security, account protection) | [docs/06](../docs/06-intune.md#windows-laps) |

Changes after the export:

- Formatted, object IDs and timestamps of the policies removed.
- Object ID of the break-glass account replaced with `<bg-admin-object-id>`.

IDs that stay in the files are the same in every tenant:

| ID | Meaning |
| --- | --- |
| `d4ebce55-015a-49b5-a083-c84d1797ae8c` | App ID of Microsoft Intune Enrollment |
| `62e90394-69f5-4237-9190-012177145e10` | Role Global Administrator |
| `729827e3-9c14-49f7-bb1b-9608f156bbb8` | Role Helpdesk Administrator |
| `d29b2b05-8046-44ba-8758-1e26182fcf32` | Role Directory Synchronization Accounts |

Import into another tenant: replace the placeholder with an existing object ID, then `POST` the file to the same Graph endpoint (`/identity/conditionalAccess/policies`, `/deviceManagement/deviceCompliancePolicies`, `/deviceManagement/configurationPolicies`). A compliance policy also needs `scheduledActionsForRule` for the POST. Not tested.
