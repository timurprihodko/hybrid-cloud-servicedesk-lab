# 04 - Hybrid identity (AD to Entra ID)

## Goal

Connect the on-premises forest `muster.internal` to a Microsoft 365 tenant: users from Active Directory sign in to Microsoft 365 with the same name and password, and the domain-joined client CL01 is registered in Microsoft Entra ID as a hybrid joined device.

**Done when:** an AD user signs in to Microsoft 365 with the AD password, and CL01 shows `AzureAdJoined : YES` and `DomainJoined : YES`.

## Result

| Item | Value |
| --- | --- |
| Tenant | Microsoft 365 Business Premium trial (25 licenses), `mustergmbhlab.onmicrosoft.com` |
| Trial | 18 Nov - 17 Dec 2026, recurring billing switched off ("cancel at expiration") |
| Sync tool | Microsoft Entra Connect Sync on DC01, custom installation |
| Sign-in method | Password hash synchronization (PHS), no Seamless SSO |
| Sync scope | OUs `Muster/Benutzer` and `Muster/Computer` only; `Admins` is not synchronized |
| Password writeback | Enabled (10 Dec, see Known issues) |
| Device join | Microsoft Entra hybrid join for Windows 10/11 domain-joined devices, SCP in `muster.internal` |
| Result | 20 users synchronized, CL01 hybrid joined, primary refresh token issued |

Why the free `onmicrosoft.com` domain: a custom domain would need a paid domain and DNS records. The lab uses the tenant's default domain on purpose; in a real company the UPN suffix would be the company's own domain.

Why Entra Connect Sync and not Cloud Sync: Connect Sync supports hybrid join configuration, password writeback and detailed sync diagnostics on the server. The wizard recommends moving to Cloud Sync; that is not part of the lab.

## Preparation on DC01 (18 Nov 2026)

### UPN suffix

Entra Connect takes the sign-in name from the AD attribute `userPrincipalName`. With `@muster.internal` the cloud sign-in name would not match a domain of the tenant. The tenant domain was added as an additional UPN suffix of the forest and set for the 20 users.

Script: [`06-Set-UpnSuffix.ps1`](../scripts/06-Set-UpnSuffix.ps1). Changing forest UPN suffixes needs Enterprise Admins; `adm-timur` was added to the group temporarily and removed after block 4.

1. Dry run: table "old UPN → new UPN", 20 rows, nothing in `Admins`.
2. Apply with `-Apply`.

### AD Recycle Bin

Enabled before the first synchronization. Without it, a user deleted by mistake in AD is also deleted in Entra ID at the next sync cycle and can only be restored with all attributes from the Recycle Bin. The change cannot be undone, so a snapshot was taken before (`DC01-pre-entra`, offline, after UPN change and Recycle Bin, before Entra Connect).

```powershell
Enable-ADOptionalFeature 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target muster.internal
```

## Entra Connect Sync installation

Downloaded from the Entra admin center (Hybrid management → Microsoft Entra Connect → Connect Sync) on DC01. Supported on Windows Server 2025 with the current cumulative update.

| Wizard page | Choice | Reason |
| --- | --- | --- |
| Express / Customize | Customize | Control over sign-in method and OU filter |
| User sign-in | Password hash synchronization | No dependency on DC01 for cloud sign-in; simplest method |
| Connect to Entra ID | `admin@mustergmbhlab.onmicrosoft.com` with MFA | Global Administrator needed once for setup |
| Directory | `muster.internal`, "create new AD account" | Entra Connect creates its own connector account with minimal rights |
| Entra sign-in | `userPrincipalName`, continue without matching all UPN suffixes | `muster.internal` is not a verified domain and is not used for sign-in |
| Domain/OU filtering | `Muster/Benutzer`, `Muster/Computer` | Admin accounts stay on-premises only |
| Optional features | Password hash synchronization | Password writeback was planned here but not selected (see Known issues) |

### Checks after the first sync cycle

The module is not in the default path on Server 2025:

```powershell
Import-Module 'C:\Program Files\Microsoft Azure AD Sync\Bin\ADSync\ADSync.psd1'
Get-ADSyncScheduler | Select-Object SyncCycleEnabled, CurrentlyEffectiveSyncCycleInterval
Get-ADSyncRunProfileResult | Select-Object -First 6 ConnectorName, RunProfileName, Result
```

| Run profile | Result | Meaning |
| --- | --- | --- |
| Full Import `muster.internal` | success | Objects read from the selected OUs |
| Full Import tenant | completed-no-objects | Empty tenant before the first run |
| Full Synchronization (both) | success | Objects joined, sync rules applied |
| Export tenant | success | Users created in Entra ID |
| Export `muster.internal` | success | Write-back of internal attributes |

Scheduler: enabled, interval 30 minutes.

In Entra ID: 20 users with "On-premises sync enabled: Yes", UPN `…@mustergmbhlab.onmicrosoft.com`, attributes such as city and department taken over from AD.

### Password hash sync test

Password of `andrea.huber` reset in AD, then sign-in at `myapps.microsoft.com` with the new password: accepted. Events 656/657 in the Application log of DC01 show the password hash being sent to the tenant.

## Hybrid join of CL01

### Configuration (Entra Connect wizard)

**Configure device options → Configure Microsoft Entra hybrid join →** Windows 10 or later domain-joined devices → SCP for `muster.internal` with authentication service Microsoft Entra ID.

The SCP (service connection point) is an object in the AD configuration partition. A domain-joined computer reads it to find out which tenant it should register with.

### Registration flow with password hash sync (managed domain)

1. CL01 reads the SCP and creates a device key pair; the scheduled task `Automatic-Device-Join` writes a certificate into `userCertificate` of the computer object in AD.
2. Entra Connect synchronizes the computer object (OU `Muster/Computer` is in scope).
3. On the next attempt CL01 completes the registration with Entra ID.
4. At the next user sign-in CL01 receives a primary refresh token (PRT) for single sign-on to cloud apps.

### Execution (10 Dec 2026)

The first attempt on 18 Nov failed in the `pre-check` phase: CL01 had no IP address (see Known issues: DHCP). After the DHCP fix:

```powershell
# CL01, elevated
schtasks /run /tn "\Microsoft\Windows\Workplace Join\Automatic-Device-Join"

# DC01
Get-ADComputer CL01 -Properties userCertificate |
    Select-Object DistinguishedName, @{n='Certs';e={$_.userCertificate.Count}}
#   CN=CL01,OU=Computer,OU=Muster,DC=muster,DC=internal   1
Start-ADSyncSyncCycle -PolicyType Delta
```

Then sign-out and sign-in as `thomas.bauer` on CL01.

### Verification

`dsregcmd /status` before: `AzureAdJoined : NO`, but `AD Configuration Test`, `DRS Discovery Test` and `DRS Connectivity Test` passed. The SCP and the connection to the device registration service were therefore fine; only the registration itself was missing.

After:

![dsregcmd Device State](../screenshots/04-dsregcmd-device-state.png)

- `AzureAdJoined : YES`, `DomainJoined : YES`
- `DeviceAuthStatus : SUCCESS`, `TpmProtected : YES` (device key stored in the virtual TPM)

![dsregcmd SSO State](../screenshots/04-dsregcmd-sso-state.png)

- `AzureAdPrt : YES`, `CloudTgt : YES`: single sign-on to cloud resources works.

In the Entra admin center, CL01 is listed with join type "Microsoft Entra hybrid joined". The column "Registered" showed "Pending" for some minutes after the join, although the device already authenticated.

![CL01 hybrid joined in Entra ID](../screenshots/04-entra-device-hybrid-joined.png)

### Cleanup

`adm-timur` removed from Enterprise Admins (needed only for the UPN suffix, Entra Connect installation and SCP). It stays in Domain Admins.

```powershell
Remove-ADGroupMember -Identity "Enterprise Admins" -Members adm-timur -Confirm:$false
Get-ADGroupMember "Enterprise Admins" | Select-Object SamAccountName   # Administrator
```

## Known issues

### FW01 hung during boot (18 Nov 2026)

**Symptom:** FW01 (Sophos) stopped after the boot message, no login prompt on the console. Task Manager on the host: one CPU thread at 100 %, no disk activity. Without FW01, DC01 has no internet access, so the Entra Connect installation was blocked.

**First hypothesis (wrong):** Windows Memory Integrity / virtualization-based security on the host forces VirtualBox onto the slower Hyper-V backend (NEM), and SFOS does not boot under it. `VBox.log` did contain `Attempting fall back to NEM`.

**Check against data:** the logs from 13 Nov, when FW01 booted normally, contained the same NEM lines. NEM was therefore not the difference and the hypothesis was dropped. Memory Integrity had been switched off during the test; it has to be switched back on on the host.

**Cause:** the current `VBox.log` ended after the start of the second virtual CPU (`VCPU 1`); no device initialization followed. The SFOS kernel hung while bringing up the second vCPU.

**Solution:** FW01 reduced to one vCPU. FW01 booted, all configuration from block 2 was intact.

```powershell
& 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe' modifyvm "FW01" --cpus 1
```

One vCPU is enough for the lab load. Why two vCPUs worked on 13 Nov is still open.

Lesson: compare a hypothesis with a known good state before acting on it.

### CL01 got no IP address: DHCP server stopped serving (10 Dec 2026)

**Symptom:** CL01 had no IPv4 address (`ipconfig /release`: "An address has not yet been associated with the network endpoint"). The hybrid join could not complete. On DC01 the DHCP service was `Running`, the server was authorized (`Get-DhcpServerInDC`) and the scope was active, so the usual checks looked fine.

**Diagnosis:** DHCP audit log on DC01:

```powershell
Get-ChildItem C:\Windows\System32\dhcp\DhcpSrvLog-*.log | Sort-Object LastWriteTime |
    Select-Object -Last 1 | Get-Content -Tail 20
```

![DHCP log: unreachable domain, authorization failure](../screenshots/04-dhcp-log-authorization-failure.png)

- `00 Started` at 09:46:42
- `50 Unreachable Domain` and `56 Authorization failure, stopped servicing` ten seconds later

**Cause:** a Windows DHCP server in a domain checks at start whether it is authorized in AD (protection against rogue DHCP servers). DHCP on DC01 started before AD DS and DNS on the same machine were ready, the check failed and the service stopped handing out leases while its status stayed `Running`. The firewall order is not involved: the check runs locally on DC01 (DNS `127.0.0.1`). The service does not repeat the check right away, so waiting does not help.

**Solution:**

```powershell
Restart-Service DHCPServer                         # immediate fix: 55 Authorized(servicing)
sc.exe config DHCPServer start= delayed-auto       # permanent fix
```

Delayed start runs the service about two minutes after the other automatic services. Verified with a reboot of DC01: `00 Started` followed by `55 Authorized(servicing)`, no 50/56. CL01 then received 10.10.20.100.

![DHCP after delayed start](../screenshots/04-dhcp-delayed-start-authorized.png)

Note: [docs/03](03-active-directory.md#health-check-and-virtualbox-hardening) listed event 1059 after boot as harmless because 1044 followed. On 10 Dec the retry did not happen in time. The DHCP log codes 50/56/55 are the reliable indicator.

### Password writeback was not enabled (found 10 Dec 2026)

**Symptom:** password reset for a synchronized user in the Entra admin center: "the password cannot be reset because password writeback is not enabled in your tenant".

**Cause:** the feature had been planned for the installation on 18 Nov, but the checkbox on the "Optional features" page had not been selected.

![Optional features: writeback not selected](../screenshots/04-entra-connect-writeback-missing.png)

**Solution:** Entra Connect wizard → Customize synchronization options → Optional features → **Password writeback** → Configure. Then in the Entra admin center: Password reset → On-premises integration → "Enable password writeback for synced users": Yes.

Side note: `Get-ADSyncAADCompanyFeature` needs a cloud sign-in in current versions, and `Get-ADSyncGlobalSettings` does not list password writeback. The reliable check is the wizard page.

Lesson: a setting from the plan is checked in the system, not assumed.

## Troubleshooting

| Problem | Cause | Solution |
| --- | --- | --- |
| `VBoxManage` not recognized on the host | Not in `PATH` | Call by full path: `& 'C:\Program Files\Oracle\VirtualBox\VBoxManage.exe'` |
| `cd C:\Program Files\...`: positional parameter error | Path with a space without quotes | Quote the path |
| `Import-Module ADSync` not found | Module not in `PSModulePath` | Import by full path (see Checks) |
| FW01 web admin closed on port 4444 after boot, ping OK | Sophos services still starting with one vCPU | Wait 5-10 minutes |
| Entra Connect wizard open: `Start-ADSyncSyncCycle` would fail | The wizard suspends the scheduler | Close the wizard before starting a sync |
| Entra device list: "Registered: Pending" after a successful join | Portal updates with a delay | Refresh later; `dsregcmd` is the reference |

## Next steps

Block 5: break-glass account, admin roles, groups and licensing, Conditional Access, self-service password reset ([docs/05](05-entra-id.md)).
