# 06 - Intune: enrollment, compliance, configuration, apps

## Goal

Manage the hybrid joined client with Intune the way a small company with Microsoft 365 Business Premium would: automatic enrollment, a compliance policy linked to Conditional Access, BitLocker and LAPS with keys and passwords in Entra ID, a device restriction, Microsoft 365 Apps without user action, and the remote actions a service desk uses every day.

**Done when:** CL01 is enrolled and compliant, Microsoft 365 Apps install on their own, and the BitLocker key and LAPS password can be retrieved in the portal.

Scope reduced to the basics of first-level and client administration work. Not configured: Autopilot (CL02), update rings, Company Portal.

## Result (11 Dec 2026)

| Item | Value |
| --- | --- |
| Enrollment | CL01 (hybrid joined) enrolled by group policy with user credentials; corporate device, primary user `thomas.bauer` |
| Compliance | `COMP-Win-Baseline`: minimum OS, encryption, firewall, Defender, real-time protection; CL01 compliant |
| Conditional Access | CA03: admins need MFA **and** a compliant device; report-only |
| Disk encryption | `ES-BitLocker-Silent`: silent encryption, recovery key in Entra ID and AD DS, key rotation |
| Local admin password | `ES-LAPS`: Windows LAPS, password in Entra ID, 30 days |
| Device restriction | `CFG-USB-Block`: removable disks blocked |
| Apps | Microsoft 365 Apps (Word, Excel, PowerPoint, Outlook), required for all devices, installed on CL01 |
| Remote actions | Sync, show BitLocker key, show LAPS password, rotate BitLocker key |
| Export | All policies as JSON in [`policies/`](../policies/README.md) |

Two problems are described under [Known issues](#known-issues): CA01 blocked the enrollment, and silent BitLocker did not start on the hybrid joined device.

## Automatic enrollment of CL01

A hybrid joined device does not enroll in Intune on its own. A group policy creates a scheduled task on the client that enrolls it with the token (PRT) of the signed-in user.

1. Intune admin center → Devices → Windows → Enrollment → Automatic enrollment: **MDM user scope: All**, WIP user scope: None, URLs default.
2. GPO `GPO-Intune-AutoEnrollment` on DC01, linked to `Muster/Computer`: Computer Configuration → Administrative Templates → Windows Components → MDM → **Enable automatic MDM enrollment using default Azure AD credentials**: Enabled, **User Credential**.

![MDM user scope](../screenshots/06-auto-enrollment-mdm-scope.png)

![GPO setting](../screenshots/06-gpo-mdm-enrollment-setting.png)

Check on CL01:

```powershell
gpupdate /force
gpresult /r /scope computer     # Applied Group Policy Objects: GPO-Intune-AutoEnrollment
Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\MDM"   # AutoEnrollMDM 1, UseAADCredentialType 1
dsregcmd /status                # AzureAdJoined YES, DomainJoined YES, MdmUrl set, AzureAdPrt YES
```

![gpresult on CL01](../screenshots/06-cl01-gpresult.png)

Result log: Event Viewer → Microsoft → Windows → DeviceManagement-Enterprise-Diagnostics-Provider → **Enrollment**. Event 75 = success, 76 = failure with error code. The first runs failed (see [Known issues](#enrollment-blocked-by-ca01-0x8018002a--50079-11-dec-2026)); after the fix, event 75 at 11:41 and CL01 in Intune.

![Event 75](../screenshots/06-enrollment-event-75.png)

## Compliance policy

A compliance policy defines a "healthy" device; Conditional Access can then require it.

`COMP-Win-Baseline`, Windows 10 and later, all devices:

| Setting | Value |
| --- | --- |
| Minimum OS version | 10.0.26100 |
| Encryption of data storage | Require |
| Firewall, Defender Antimalware, real-time protection | Require |
| Action for noncompliance | Mark noncompliant immediately |

![Compliance policy](../screenshots/06-compliance-policy.png)

Device Health settings (BitLocker, Secure Boot) were left out: they rely on TPM attestation, and right after enrollment the attestation claim failed (event 3013), most likely because of the VirtualBox vTPM; not investigated. Encryption is checked by the storage encryption setting instead.

First evaluation: not compliant, only encryption failed (`2016281112`). After BitLocker was fixed: compliant.

![CL01 compliant](../screenshots/06-cl01-compliant.png)

## CA03: MFA and compliant device for admins

| Setting | Value |
| --- | --- |
| Users | Roles Global Administrator, Helpdesk Administrator; `Break Glass Admin` excluded |
| Resources | All resources |
| Platforms | All, except macOS, iOS, Android, Linux |
| Grant | MFA **and** compliant device |
| State | Report-only |

![CA policies with CA03](../screenshots/06-ca-policies-ca03.png)

Report-only because `admin@` works from the host, which is not managed by Intune; with CA03 on, the admin would be locked out. In production admins work from a compliant device and the policy is on. The portal's offer to exclude the current user was declined: the evaluation of the main admin is the point of the test, and `bg-admin` remains as the way back.

Not checked yet: the report-only result in the sign-in log of `admin@`.

## Configuration

### Silent BitLocker

Endpoint security → Disk encryption → BitLocker, `ES-BitLocker-Silent`, all devices:

| Setting | Value |
| --- | --- |
| Require device encryption | Enabled |
| Allow warning for other disk encryption | Disabled (no prompt to the user) |
| Allow standard user encryption | Enabled |
| Recovery password rotation | On for Entra ID joined and hybrid joined devices |
| OS drive recovery | 48-digit recovery password, save to AD DS, do not enable BitLocker until stored in AD DS (added later, see [Known issues](#silent-bitlocker-did-not-start-on-the-hybrid-joined-device-event-851-11-dec-2026)) |

![BitLocker policy](../screenshots/06-bitlocker-policy.png)

Starting point: Windows 11 had already encrypted the used space without a protector (`Protection Off`, no key protectors). The policy did not re-encrypt; it added the protectors and turned protection on:

```powershell
manage-bde -status C:   # Protection On; Key Protectors: Numerical Password, TPM
```

![BitLocker protection on](../screenshots/06-bitlocker-protection-on.png)

### Windows LAPS

Each device gets its own local administrator password, rotated and stored in Entra ID.

1. Entra admin center → Devices → Device settings → **Enable Microsoft Entra LAPS**: Yes.
2. Endpoint security → Account protection → Windows LAPS, `ES-LAPS`, all devices: backup to **Microsoft Entra ID only**, password age **30 days**, everything else default (built-in Administrator, RID 500).

![LAPS in Entra ID](../screenshots/06-entra-laps-enabled.png)

![LAPS policy](../screenshots/06-laps-policy.png)

### USB storage block

Settings catalog, `CFG-USB-Block`, all devices:

| Setting | Value |
| --- | --- |
| Removable Disks: Deny read access (Administrative Templates → System → Removable Storage Access) | Enabled |
| Removable Disk Deny Write Access (category Storage) | Enabled |

![USB block](../screenshots/06-cfg-usb-block.png)

In the Removable Storage Access category the write setting exists only as a user setting; the device setting is in the Storage category. "All Removable Storage classes" was not used because it also blocks the virtual CD drive for the VirtualBox Guest Additions. Not tested with a USB stick.

## Apps: Microsoft 365 Apps

Apps → Windows → Add → Microsoft 365 Apps: Word, Excel, PowerPoint, Outlook; 64-bit; Current Channel; remove other versions; Office Open XML; license terms accepted; Bing search service off. Required, all devices.

Assigned at 12:38, installed on CL01 in under 40 minutes without user action.

![Microsoft 365 Apps installed](../screenshots/06-m365-apps-installed.png)

## Remote actions and service desk tasks

| Task | Where | Result |
| --- | --- | --- |
| Sync | Intune → device → Sync; on the client: Settings → Accounts → Access work or school → Info → Sync | Policies and apps evaluated at once instead of the next check-in (about 8 h) |
| BitLocker recovery key | Intune → device → BitLocker recovery keys | Key stored at 12:59 |
| Local admin password | Intune → device → Local admin password | `Administrator`, rotated 12:38, next 10 Jan 2027 |
| Rotate BitLocker key | Intune → device → ... → BitLocker key rotation | New key at 13:02, old key stays in the list |

![Sync](../screenshots/06-remote-sync.png)

![BitLocker key after rotation](../screenshots/06-bitlocker-key-rotation.png)

![LAPS password](../screenshots/06-laps-password.png)

## Known issues

### Enrollment blocked by CA01 (0x8018002a / 50079, 11 Dec 2026)

**Symptom:** GPO applied, CL01 hybrid joined with a valid PRT, but no device in Intune. Enrollment log: event 76 every five minutes, `0x8018002a`.

![Event 76](../screenshots/06-enrollment-event-76.png)

**First hypothesis (wrong):** the client had no MDM URL because the hybrid join happened before the MDM scope was set. `dsregcmd /status` showed `MdmUrl` filled; dropped.

**Diagnosis:** Entra sign-in logs → **User sign-ins (non-interactive)**, `thomas.bauer`: resource *Microsoft Intune Enrollment*, failure every five minutes at the times of event 76, error **50079** (MFA required, no method registered), incoming token: PRT.

![Sign-in 50079](../screenshots/06-signin-50079.png)

**Cause:** CA01 requires MFA for all resources, including Intune Enrollment. The enrollment runs in the background with the PRT from a password sign-in and cannot complete MFA.

**Solution:** exclude Microsoft Intune Enrollment from CA01. The app was not in the resource picker because the tenant had no service principal for it. Created on the host:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass   # Graph module did not load without it
Install-Module Microsoft.Graph.Applications -Scope CurrentUser
Connect-MgGraph -Scopes "Application.ReadWrite.All"
New-MgServicePrincipal -AppId d4ebce55-015a-49b5-a083-c84d1797ae8c   # Microsoft Intune Enrollment
```

![Resource picker without Intune Enrollment](../screenshots/06-ca-resource-picker-no-enrollment-app.png)

![CA01 exclusion](../screenshots/06-ca01-exclusion-intune-enrollment.png)

Next run of the task: event 75.

**Trade-off:** a device can now be enrolled without MFA by anyone with a user's password; all other resources still require MFA. In production: block personal Windows devices in enrollment restrictions and use Windows Hello for Business, whose sign-in counts as MFA.

### Silent BitLocker did not start on the hybrid joined device (event 851, 11 Dec 2026)

**Symptom:** `ES-BitLocker-Silent` "Succeeded" for CL01, but `Protection Off`, no protectors; compliance not met.

**Diagnosis:** Windows RE enabled, TPM present. BitLocker-API → Management: event **851** "Failed to enable Silent Encryption. Group policy prevents you from backing up your recovery password to Active Directory for this drive type." No BitLocker group policy on CL01 (`HKLM\SOFTWARE\Policies\Microsoft\FVE` missing).

![Event 851](../screenshots/06-bitlocker-event-851.png)

**Cause (derived from the error and the fix):** nothing blocked the AD DS backup, but it was not allowed explicitly; on a device that is also domain joined, silent encryption did not start without it.

**Solution:** OS drive recovery options in the policy, with save to AD DS. After a sync: `Protection On`, key in Intune at 12:59. The copy in AD DS was not checked; on DC01:

```powershell
Get-ADObject -SearchBase (Get-ADComputer CL01).DistinguishedName -Filter 'objectClass -eq "msFVE-RecoveryInformation"'
```

## Not configured

Autopilot (CL02): hardware hash upload, deployment profile, enrollment during OOBE without manual steps; skipped to save about two hours. Update rings (pilot and production with different deferral periods) and Company Portal: little value with one test device.

## Troubleshooting

| Problem | Cause | Solution |
| --- | --- | --- |
| EnterpriseMgmt folder in Task Scheduler empty | View not refreshed | F5 |
| No events 75/76 in the Admin channel | On this build they are in the Enrollment channel | DeviceManagement-Enterprise-Diagnostics-Provider → Enrollment |
| `Connect-MgGraph`: module found but not loaded | Execution policy on the host | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` |
| Device compliant before any policy exists | Tenant marks devices without a policy as compliant | Expected; create a compliance policy |
| Intune shows old status after a change | Device checks in about every 8 hours | Sync from the portal or the client |

## Next steps

Block 7: Exchange Online (shared mailbox, distribution list, offboarding runbook) and a Teams team for Buchhaltung, before the trial ends on 17 Dec 2026.
