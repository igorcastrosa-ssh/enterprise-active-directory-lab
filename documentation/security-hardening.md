# Active Directory Security Hardening

## Overview

Hardened a Windows Server 2022 Active Directory environment using Group Policy, CIS Benchmark recommendations, and automated PowerShell verification.

The objective was to reduce the attack surface, strengthen identity security, and improve security visibility through centralized Wazuh monitoring.

## Security Assessment

- **Benchmark:** CIS Microsoft Windows Server 2022 v5.1.0
- **Target Profile:** Level 1 Domain Controller
- **Assessment Scope:** 39 security configuration checks
- **Verification Method:** Custom PowerShell assessment script
- **Evidence Format:** CSV, JSON, and GPO configuration reports

The assessment includes 36 CIS-referenced checks and 3 supplemental security checks.

## Implemented Controls

### Identity Security

- Minimum password length of 14 characters
- Password complexity enabled
- Password history of 24 passwords
- Maximum password age of 90 days
- Minimum password age of 1 day
- Reversible password encryption disabled
- Account lockout after 5 failed attempts
- Account lockout duration of 15 minutes
- Account lockout observation window of 15 minutes

### Network Security

- LDAP server signing required
- SMBv1 disabled
- SMBv2 enabled
- SMB client and server signing required
- Domain, private, and public firewall profiles enabled
- Default inbound firewall connections blocked

### Endpoint Security

- Microsoft Defender Antivirus enabled
- Real-time malware protection enabled
- Advanced audit policies enforced
- Process command-line logging enabled
- PowerShell Script Block Logging enabled

### Security Monitoring

- Centralized security monitoring through Wazuh
- Successful and failed authentication monitoring
- Privileged group membership monitoring
- Process creation monitoring
- Kerberos authentication monitoring
- Active Directory modification monitoring
- PowerShell activity monitoring
- File Integrity Monitoring (FIM)

## Automated Security Verification

Developed a PowerShell assessment script to evaluate effective security configurations against predefined requirements.

The script retrieves configuration data using:

- `Get-ADDefaultDomainPasswordPolicy`
- `auditpol`
- `Get-SmbServerConfiguration`
- `Get-SmbClientConfiguration`
- `Get-NetFirewallProfile`
- `Get-MpComputerStatus`
- Windows Registry queries

Each security check receives one of three results:

| Status | Description |
|---|---|
| PASS | Configuration meets the expected requirement |
| FAIL | Configuration does not meet the expected requirement |
| ERROR | Configuration could not be evaluated |

The assessment automatically generates CSV and JSON reports containing expected values, actual values, assessment results, timestamps, and target machine information.

## Security Gaps and Remediation

The initial automated assessment identified eight configuration gaps mapped to CIS Benchmark recommendations.

| CIS ID | Security Control | Before | After |
|---|---|---|---|
| 2.3.5.4 | LDAP Server Signing | Not Required | Required |
| 2.3.8.1 | SMB Client Signing | Disabled | Enabled |
| 9.1.2 | Domain Firewall Inbound Connections | Allow | Block |
| 17.1.3 | Kerberos Service Ticket Auditing | No Auditing | Success and Failure |
| 17.2.2 | Computer Account Management | No Auditing | Success |
| 17.4.2 | Directory Service Changes | No Auditing | Success |
| 17.5.6 | Special Logon Auditing | No Auditing | Success |
| 17.9.5 | System Integrity Auditing | No Auditing | Success and Failure |

All eight configuration gaps were remediated through Group Policy and verified by rerunning the same PowerShell assessment script.

## Assessment Results

| Metric | Before Remediation | After Remediation |
|---|---:|---:|
| Total Security Checks | 39 | 39 |
| Passed | 31 | 39 |
| Failed | 8 | 0 |
| Errors | 0 | 0 |
| Pass Rate | 79.49% | 100% |

**Overall improvement: 20.51 percentage points.**

## Supplemental Security Checks

Three additional checks were included to verify operational security beyond the selected CIS recommendations:

- SMBv2 availability
- Microsoft Defender Antivirus status
- Microsoft Defender real-time protection

These checks provide additional assurance that essential network functionality and endpoint protection remain operational.

## Security Hardening and Threat Detection

Advanced audit policies provide Windows security telemetry that Wazuh collects and analyzes.

| Windows Event ID | Security Activity |
|---|---|
| 4624 | Successful authentication |
| 4625 | Failed authentication |
| 4740 | Account lockout |
| 4720 | User account creation |
| 4728 | Global security group membership modification |
| 4688 | Process creation |
| 4104 | PowerShell Script Block Logging |
| 4769 | Kerberos service ticket request |
| 5136 | Active Directory object modification |

This architecture combines preventive security controls with centralized threat detection and incident investigation capabilities.


## Security Impact

- Reduced exposure to credential-based attacks.
- Mitigated certain LDAP and SMB relay attacks.
- Reduced unnecessary network exposure.
- Improved visibility into privileged activity and authentication events.
- Automated security configuration verification.
- Established reproducible security assessment evidence.

## Assessment Limitations

The assessment evaluates 39 predefined security configuration checks rather than the complete CIS Benchmark.

The initial assessment represents a partially hardened environment before the eight additional remediations.

The reported 100% pass rate applies only to the scoped assessment and does not represent full CIS Benchmark compliance.
