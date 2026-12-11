# 05 - Entra ID: roles, groups, Conditional Access, SSPR

## Goal

Secure and organize the tenant the way a small company with Microsoft 365 Business Premium would: an emergency access account, admin roles with least privilege, licenses assigned through dynamic groups, MFA through Conditional Access instead of Security Defaults, and self-service password reset that writes the new password back to Active Directory.

**Done when:** Conditional Access policies are enabled after a report-only test, and a password changed in the cloud arrives in AD.

## Result (10 Dec 2026)

| Item | Value |
| --- | --- |
| Emergency access | `bg-admin`, cloud-only, Global Administrator, excluded from all CA policies |
| Least privilege | `adm-helpdesk`, cloud-only, role Helpdesk Administrator |
| Groups | `DYN-Buchhaltung` (department), `LIC-M365-BusinessPremium` (all synchronized users), both dynamic |
| Licensing | Business Premium assigned to `LIC-M365-BusinessPremium`: 20 users via group + 1 direct (tenant admin) |
| Security Defaults | Disabled, replaced by Conditional Access |
| Conditional Access | CA01 MFA for all users, CA02 block legacy authentication; both tested in report-only, then enabled |
| Authentication methods | Microsoft Authenticator, FIDO2, temporary access pass, software OATH, email OTP for all users; SMS and voice off |
| SSPR | Pilot group `DYN-Buchhaltung`, 1 method, registration at sign-in, password writeback |

Not in this block (moved or skipped): "admins: MFA and compliant device" needs Intune and follows in block 6; blocking sign-ins from other countries (named locations) was skipped.

## Emergency access account

| Setting | Value |
| --- | --- |
| UPN | `bg-admin@mustergmbhlab.onmicrosoft.com` |
| Type | Cloud-only, no license |
| Role | Global Administrator |
| Password | Generated, changed at first sign-in to 20+ characters, stored in a password manager |
| MFA | Microsoft Authenticator |

Why: if a Conditional Access policy or an MFA outage locks out all administrators, this is the way back into the tenant. A cloud-only account does not depend on DC01 or the sync. It is excluded from every CA policy.

Microsoft requires MFA for the admin portals, including emergency accounts. In production the method would be a FIDO2 key kept in a safe; in the lab the Authenticator app on a personal phone is an accepted compromise.

## Least privilege: Helpdesk Administrator

Global Administrator is needed only to configure the tenant. Daily service desk work needs a narrow role; a compromised helpdesk account then does limited damage.

Test account `adm-helpdesk` (cloud-only, role Helpdesk Administrator), signed in with MFA:

| Test | Expected | Result |
| --- | --- | --- |
| Reset password of `Andrea Huber` (normal user) | Allowed | Allowed (after password writeback was enabled, see below) |
| Reset password of `Break Glass Admin` (Global Administrator) | Denied | Denied: "possibly no suitable administrator rights" |

![Helpdesk Administrator cannot reset a Global Administrator](../screenshots/05-helpdesk-reset-denied.png)

### Password reset of a synchronized user

For a user synchronized from AD the cloud cannot change the password on its own: AD is the source. Without password writeback the portal refuses:

![Writeback not enabled](../screenshots/05-writeback-not-enabled.png)

Cause and fix: [docs/04, Known issues](04-hybrid-identity.md#password-writeback-was-not-enabled-found-10-dec-2026).

With writeback enabled, the first attempt failed with "the local policy does not allow it": the temporary password had only lowercase letters and digits. The AD default policy requires three of four character categories. The request had reached DC01, which is what writeback is supposed to do.

![Rejected by AD password policy](../screenshots/05-ad-policy-reject.png)

With a compliant password the reset worked:

![Reset successful](../screenshots/05-reset-success.png)

Check in AD:

```powershell
Get-ADUser -Filter "Name -like '*Huber*'" -Properties pwdLastSet, PasswordExpired, whenChanged |
    Select-Object Name, pwdLastSet, PasswordExpired, whenChanged
# Andrea Huber  0  True  12/10/2026 10:59:45
```

`PasswordLastSet` is empty here on purpose: a temporary password with "change at next sign-in" sets `pwdLastSet = 0`. After Andrea changed it at `myaccount.microsoft.com`, AD showed `PasswordLastSet 11:38:25`, `PasswordExpired False`: a password change by the user in the cloud also arrives in AD.

## Groups and group-based licensing

`Department` is set in AD for all 20 users (2 Geschäftsführung, 5 Buchhaltung, 9 Vertrieb, 4 IT) and synchronized.

| Group | Type | Rule | Members |
| --- | --- | --- | --- |
| `DYN-Buchhaltung` | Security, dynamic user | `(user.department -eq "Buchhaltung")` | 5 |
| `LIC-M365-BusinessPremium` | Security, dynamic user | `(user.dirSyncEnabled -eq true)` | 20 |

![Groups](../screenshots/05-groups.png)

Licenses are assigned in the Microsoft 365 admin center (Billing → Licenses → Microsoft 365 Business Premium → assign to group). A new employee created in AD gets the license automatically after the next sync: no manual step in onboarding.

![Group-based licensing](../screenshots/05-group-licensing.png)

21 of 25 licenses used: 20 through the group, 1 assigned directly to the tenant admin. No errors under "Errors & issues".

Dynamic groups cannot be role-assignable; the option "Microsoft Entra roles can be assigned to the group" stays off and cannot be changed later.

## Conditional Access

### Security Defaults off

Security Defaults are one switch: MFA for everyone, no exceptions, no conditions. Conditional Access works with rules (who, which resource, under which conditions, what is required). Both cannot be active at the same time.

Entra ID → Overview → Properties → Manage security defaults → Disabled, reason "my organization plans to use Conditional Access". The option to let Microsoft create replacement policies was **not** selected: the tenant uses only its own documented policies, all with the emergency account excluded.

### Policies

| | CA01 - MFA für alle Benutzer | CA02 - Legacy-Authentifizierung blockieren |
| --- | --- | --- |
| Users | All users | All users |
| Excluded | `Break Glass Admin`, directory role *Directory Synchronization Accounts* | Same |
| Resources | All resources | All resources |
| Conditions | None | Client apps: Exchange ActiveSync clients, Other clients |
| Grant | Require multifactor authentication | Block access |
| State | Report-only → On | Report-only → On |

Why the sync account is excluded: Entra Connect signs in with a service account that cannot do MFA. Under CA01 the synchronization would stop.

Why CA02: POP3, IMAP, SMTP AUTH and old Office clients cannot do MFA. As long as they are allowed, a password spray attack can bypass CA01.

![Conditional Access policies](../screenshots/05-ca-policies.png)

### Rollout: report-only first

A new policy runs in report-only mode first. It does not block anything, but every sign-in records what the policy would have done.

CA01 was saved as "On" by mistake and set back to report-only before testing. Then a sign-in as Andrea Huber at `myaccount.microsoft.com` with password change. Sign-in log → entry → tab **Report-only**:

![Report-only result](../screenshots/05-ca01-report-only.png)

- CA01: "Report-only: User action required": MFA would have been required.
- CA02: not listed: a browser sign-in is not legacy authentication.

Sign-in error codes seen in the same test (useful for service desk work):

| Code | Meaning |
| --- | --- |
| 50126 | Invalid user name or password |
| 50055 | Password expired, must be changed (temporary password after reset) |

The sign-in log needed about 5-10 minutes to show the entries.

### What If

Conditional Access → Policies → What If: simulates a sign-in without performing it.

| User, app, client | Applied policies |
| --- | --- |
| Andrea Huber, Office 365, Windows, browser | CA01 |
| Break Glass Admin, same | none (excluded) |

![What If: Andrea Huber](../screenshots/05-whatif-andrea.png)

![What If: Break Glass Admin](../screenshots/05-whatif-breakglass.png)

After both checks, CA01 and CA02 were set to **On**. Synchronized users are asked to register MFA at their next sign-in.

Export of CA01 and CA02 as JSON: [`policies/`](../policies/README.md) (11 Dec 2026). CA01 was changed in block 6: Microsoft Intune Enrollment is excluded ([docs/06](06-intune.md#enrollment-blocked-by-ca01-0x8018002a--50079-11-dec-2026)).

## Authentication methods

The SSPR settings page no longer lists methods except security questions (retired in March 2027, not used). Methods for MFA and SSPR are managed in one place: Entra ID → Authentication methods → Policies.

![Authentication methods policy](../screenshots/05-auth-methods.png)

## Self-service password reset

"Forgot my password" is the most common service desk ticket. With SSPR the user resets the password after an MFA check; writeback stores it in AD. Rollout starts with a pilot group.

| Setting | Value |
| --- | --- |
| Enabled for | Selected: `DYN-Buchhaltung` |
| Number of methods | 1 |
| Require registration at sign-in | Yes |
| On-premises integration | Password writeback for synced users: Yes |

### Tests

| Test | Result |
| --- | --- |
| Andrea Huber (not in Buchhaltung, outside the pilot) at `aka.ms/sspr` | Refused: "password reset is not enabled for your account": the pilot scope works |
| Julia Pichler (Buchhaltung): temporary password, first sign-in, password change, MFA registration | Done |
| Julia Pichler at `aka.ms/sspr`: identity check with Authenticator, new password | Identity check passed; new password rejected by AD policy |

![SSPR outside the pilot group](../screenshots/05-sspr-out-of-scope.png)

![SSPR rejected by password policy](../screenshots/05-sspr-min-password-age.png)

Cause of the rejection: password writeback enforces the on-premises password policy, including the minimum password age. The default in the domain is one day, and Julia had changed her password a few minutes earlier.

```powershell
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordAge   # 1.00:00:00
```

![Minimum password age](../screenshots/05-ad-pwdlastset-minage.png)

The chain SSPR → identity check → writeback → AD policy check is verified. A successful reset was not repeated after 24 hours. Lowering the minimum age for a test was not done: without it a user can cycle through the password history and reuse an old password.

## Troubleshooting

| Problem | Cause | Solution |
| --- | --- | --- |
| Reset of a synced user: "writeback is not enabled in your tenant" | Writeback not selected in Entra Connect | Enable in the wizard and in Password reset → On-premises integration |
| Reset: "the local policy does not allow it" | Password does not meet AD complexity | Password with three of four character categories |
| SSPR: "does not meet the requirements for length, complexity, age or history" | AD minimum password age (1 day) after a recent change | Expected; retry after 24 h |
| SSPR: "password reset is not enabled for your account" | User not in the pilot group | Expected for users outside `DYN-Buchhaltung` |
| Sign-in log empty right after a test | Log delay | Wait 5-10 minutes |
| `PasswordLastSet` empty after an admin reset | Temporary password: `pwdLastSet = 0` | Check `pwdLastSet` and `PasswordExpired` |
| Dynamic group rule with a typo (`Buchaltung`) would stay empty | Value is compared literally | Use "Validate rules" with a known member before saving |

## Next steps

Block 6: Intune automatic enrollment for CL01 (group policy), CL02 with Autopilot, compliance, configuration profiles, LAPS. Then CA03: MFA and compliant device for administrators.
