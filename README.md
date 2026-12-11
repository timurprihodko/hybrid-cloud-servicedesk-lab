# Hybrid Cloud & Service Desk Lab

Lab environment that simulates the IT of a small Viennese company ("Muster GmbH", 20 employees): an on-premises Active Directory behind a Sophos firewall, hybrid identity with Microsoft Entra ID, device management with Intune, Microsoft 365 administration, a service desk in Jira Service Management and patch management with Action1.

Follow-up to my first lab, [homelab](https://github.com/timurprihodko/homelab) (on-premises AD DS, DNS, DHCP, GPO, Linux domain join). This project extends it from on-premises to hybrid and cloud administration.

## Status

| # | Block | Status |
| --- | --- | --- |
| 1 | VirtualBox host and VMs | Done: FW01, DC01, CL01; CL02 installed and kept in OOBE (Autopilot not configured) |
| 2 | Sophos Firewall: zones, rules, VPN | In progress: base configuration, DHCP relay and CLIENT-to-DC rule done; strict WAN rules, web filter and VPN pending |
| 3 | Active Directory foundation | Done: forest `muster.internal`, DNS, DHCP, OUs, 20 users, CL01 joined |
| 4 | Hybrid identity (AD to Entra ID) | Done: Entra Connect Sync with password hash sync and writeback, 20 users, CL01 hybrid joined ([docs](docs/04-hybrid-identity.md)) |
| 5 | Entra ID: MFA, Conditional Access, SSPR, roles | Done (reduced scope): break-glass account, Helpdesk Administrator, dynamic groups and group licensing, CA for MFA and legacy auth, SSPR pilot ([docs](docs/05-entra-id.md)); CA for admins with compliant device moves to block 6 |
| 6 | Intune: enrollment, compliance, apps, Autopilot | Done (reduced scope): CL01 enrolled by group policy and compliant, CA03 for admins (report-only), silent BitLocker, Windows LAPS, USB block, Microsoft 365 Apps, remote actions ([docs](docs/06-intune.md)); Autopilot and update rings not configured |
| 7 | Exchange Online, Teams, SharePoint | Planned |
| 8 | Defender for Business and Action1 | Planned |
| 9 | Service desk in Jira Service Management (15 tickets) | In progress: space, priorities, calendar, SLAs and portal set up ([docs](docs/09-service-desk.md)); tickets and knowledge base pending |
| 10 | File server: share with AGDLP permissions on DC01 | Planned |
| 11 | Backup with Veeam Community Edition: DC01 backup and restore test | Planned |

## Architecture

```
                       Internet
                           |
                 VirtualBox NAT (WAN)
                           |
            +--------------+--------------+
            |   FW01 - Sophos Firewall    |   Port1 MGMT 172.16.16.16/24
            |   SFOS 22.0.3               |   (host-only, admin access only)
            +------+---------------+------+
                   |               |
        Port3 SERVER zone   Port4 CLIENT zone
         10.10.10.0/24       10.10.20.0/24
                   |               |
            DC01 10.10.10.10    CL01, CL02
            AD DS, DNS, DHCP    DHCP via relay to DC01
```

Cloud services: Microsoft 365 Business Premium trial, tenant `mustergmbhlab.onmicrosoft.com`, 18 Nov - 17 Dec 2026 (Entra ID, Intune, Exchange Online, Defender for Business), Jira Service Management Free, Action1. DC01 synchronizes users and devices with Entra Connect Sync.

## Networks

| Network | VirtualBox type | Subnet | Gateway | Purpose |
| --- | --- | --- | --- | --- |
| WAN | NAT | assigned by VirtualBox | - | Internet access for FW01 only |
| MGMT | Host-only | 172.16.16.0/24 | - | Sophos web admin from the host |
| SERVER | Internal network | 10.10.10.0/24 | 10.10.10.1 | Servers |
| CLIENT | Internal network | 10.10.20.0/24 | 10.10.20.1 | Clients |
| VPN | Sophos remote access | 10.10.99.0/24 | 10.10.99.1 | Remote users (planned) |

## Virtual machines

| VM | OS | Role | vCPU | RAM | Disk |
| --- | --- | --- | --- | --- | --- |
| FW01 | Sophos Firewall Home (SFOS 22.0.3) | Gateway, zones, NAT, VPN | 1 (see [known issue](docs/04-hybrid-identity.md#fw01-hung-during-boot-18-nov-2026)) | 4 GB | 80 GB dynamic |
| DC01 | Windows Server 2025 Standard Evaluation (Desktop Experience) | AD DS, DNS, DHCP, Entra Connect | 2 | 3 GB | 60 GB dynamic |
| CL01 | Windows 11 Enterprise Evaluation (build 26300) | Domain member, Microsoft Entra hybrid joined, managed by Intune | 2 | 4 GB | 64 GB dynamic |
| CL02 | Windows 11 Enterprise Evaluation (build 26300) | Kept in OOBE; planned for Autopilot, not configured | 2 | 4 GB | 64 GB dynamic |

Host: Windows 11 Home, 32 GB RAM, 8 cores / 16 threads, VirtualBox.

## Documentation

- [01 - VirtualBox setup](docs/01-virtualbox-setup.md)
- [02 - Sophos Firewall](docs/02-sophos-firewall.md)
- [03 - Active Directory foundation](docs/03-active-directory.md)
- [04 - Hybrid identity](docs/04-hybrid-identity.md)
- [05 - Entra ID: roles, groups, Conditional Access, SSPR](docs/05-entra-id.md)
- [06 - Intune: enrollment, compliance, configuration, apps](docs/06-intune.md)
- [Exported policies](policies/README.md)
- [09 - Service desk](docs/09-service-desk.md)
- [Scripts](scripts/README.md)

## Repository structure

```
hybrid-cloud-servicedesk-lab/
├── README.md
├── README.de.md
├── docs/          one file per block
├── policies/      exported Conditional Access, Intune and Sophos settings (no secrets)
├── runbooks/      onboarding, offboarding, lost device
├── tickets/       15 service desk cases: symptom, cause, solution
├── kb/            knowledge base articles (German)
├── scripts/       PowerShell scripts (AD, DNS, DHCP, users, domain join)
└── screenshots/
```

## Security note

This repository contains no passwords, keys, serial numbers, tenant IDs or public IP addresses. Screenshots are redacted before upload.
