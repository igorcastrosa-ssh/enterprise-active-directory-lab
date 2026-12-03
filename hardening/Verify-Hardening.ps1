param(
    [ValidateSet("Before", "After")]
    [string]$Phase = "Before"
)

$ErrorActionPreference = "Stop"

$Benchmark = "CIS Windows Server 2022 v5.1.0"
$Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$ReportPath = "C:\AD-Hardening\Reports\$Phase"

New-Item -ItemType Directory -Path $ReportPath -Force |
    Out-Null

$Results = @()

# ==========================================
# Assessment function
# ==========================================

function Test-Control {
    param(
        [string]$ID,
        [string]$Category,
        [string]$Name,
        [string]$Expected,
        [scriptblock]$Collect,
        [scriptblock]$Validate
    )

    try {
        $Actual = & $Collect

        if ($null -eq $Actual) {
            throw "Configuration value unavailable"
        }

        if (& $Validate $Actual) {
            $Status = "PASS"
        }
        else {
            $Status = "FAIL"
        }
    }
    catch {
        $Actual = $_.Exception.Message
        $Status = "ERROR"
    }

    $script:Results += [PSCustomObject]@{
        ControlID = $ID
        Category  = $Category
        Setting   = $Name
        Expected  = $Expected
        Actual    = "$Actual"
        Status    = $Status
        Computer  = $env:COMPUTERNAME
        Timestamp = $Timestamp
        Benchmark = $Benchmark
        Phase     = $Phase
    }

    $Color = switch ($Status) {
        "PASS"  { "Green" }
        "FAIL"  { "Red" }
        "ERROR" { "Yellow" }
    }

    Write-Host "[$Status] $ID - $Name" `
        -ForegroundColor $Color
}

function Get-RegistryValue {
    param($Path, $Name)

    if (-not (Test-Path $Path)) {
        return "Not configured"
    }

    $Item = Get-ItemProperty -Path $Path
    $Property = $Item.PSObject.Properties[$Name]

    if ($null -eq $Property) {
        return "Not configured"
    }

    return $Property.Value
}

function Get-AuditSetting {
    param([string]$Name)

    $Output = auditpol /get "/subcategory:$Name" /r

    if ($LASTEXITCODE -ne 0) {
        throw "Auditpol query failed"
    }

    $Row = $Output | ConvertFrom-Csv |
        Where-Object { $_.Subcategory -eq $Name } |
        Select-Object -First 1

    if ($null -eq $Row) {
        throw "Audit subcategory not found"
    }

    return $Row.'Inclusion Setting'
}

Write-Host "`nACTIVE DIRECTORY HARDENING ASSESSMENT" `
    -ForegroundColor Cyan

Write-Host "Computer: $env:COMPUTERNAME"
Write-Host "Benchmark: $Benchmark"
Write-Host "Phase: $Phase"
Write-Host "Date: $Timestamp`n"

# ==========================================
# 1. Password Policy - 6 checks
# ==========================================

Test-Control "1.1.1" "Password" "Password history" ">= 24" {
    (Get-ADDefaultDomainPasswordPolicy).PasswordHistoryCount
} { param($v) $v -ge 24 }

Test-Control "1.1.2" "Password" "Maximum password age" "1-365 days" {
    (Get-ADDefaultDomainPasswordPolicy).MaxPasswordAge.TotalDays
} { param($v) $v -ge 1 -and $v -le 365 }

Test-Control "1.1.3" "Password" "Minimum password age" ">= 1 day" {
    (Get-ADDefaultDomainPasswordPolicy).MinPasswordAge.TotalDays
} { param($v) $v -ge 1 }

Test-Control "1.1.4" "Password" "Minimum password length" ">= 14" {
    (Get-ADDefaultDomainPasswordPolicy).MinPasswordLength
} { param($v) $v -ge 14 }

Test-Control "1.1.5" "Password" "Password complexity" "True" {
    (Get-ADDefaultDomainPasswordPolicy).ComplexityEnabled
} { param($v) $v -eq $true }

Test-Control "1.1.7" "Password" "Reversible encryption" "False" {
    (Get-ADDefaultDomainPasswordPolicy).ReversibleEncryptionEnabled
} { param($v) $v -eq $false }

# ==========================================
# 2. Account Lockout - 3 checks
# ==========================================

Test-Control "1.2.1" "Lockout" "Lockout duration" ">= 15 minutes" {
    (Get-ADDefaultDomainPasswordPolicy).LockoutDuration.TotalMinutes
} { param($v) $v -ge 15 }

Test-Control "1.2.2" "Lockout" "Lockout threshold" "1-5 attempts" {
    (Get-ADDefaultDomainPasswordPolicy).LockoutThreshold
} { param($v) $v -ge 1 -and $v -le 5 }

Test-Control "1.2.4" "Lockout" "Lockout counter reset" ">= 15 minutes" {
    (Get-ADDefaultDomainPasswordPolicy).LockoutObservationWindow.TotalMinutes
} { param($v) $v -ge 15 }

# ==========================================
# 3. Security Options - 4 checks
# ==========================================

Test-Control "2.3.2.1" "Security Options" "Force advanced auditing" "1" {
    Get-RegistryValue `
        "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" `
        "SCENoApplyLegacyAuditPolicy"
} { param($v) $v -eq 1 }

Test-Control "2.3.5.4" "Security Options" "LDAP server signing" "2" {
    Get-RegistryValue `
        "HKLM:\SYSTEM\CurrentControlSet\Services\NTDS\Parameters" `
        "LDAPServerIntegrity"
} { param($v) $v -eq 2 }

Test-Control "2.3.8.1" "Security Options" "SMB client signing" "True" {
    (Get-SmbClientConfiguration).RequireSecuritySignature
} { param($v) $v -eq $true }

Test-Control "2.3.11.5" "Security Options" "Prevent LM hash storage" "1" {
    Get-RegistryValue `
        "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" `
        "NoLMHash"
} { param($v) $v -eq 1 }

# ==========================================
# 4. SMB Security - 3 checks
# ==========================================

Test-Control "18.4.3" "SMB" "SMBv1 server disabled" "False" {
    (Get-SmbServerConfiguration).EnableSMB1Protocol
} { param($v) $v -eq $false }

Test-Control "LAB-001" "SMB" "SMBv2 enabled" "True" {
    (Get-SmbServerConfiguration).EnableSMB2Protocol
} { param($v) $v -eq $true }

Test-Control "2.3.9.2" "SMB" "SMB server signing" "True" {
    (Get-SmbServerConfiguration).RequireSecuritySignature
} { param($v) $v -eq $true }

# ==========================================
# 5. Windows Firewall - 6 checks
# ==========================================

Test-Control "9.1.1" "Firewall" "Domain firewall" "True" {
    (Get-NetFirewallProfile -Name Domain -PolicyStore ActiveStore).Enabled
} { param($v) "$v" -eq "True" }

Test-Control "9.2.1" "Firewall" "Private firewall" "True" {
    (Get-NetFirewallProfile -Name Private -PolicyStore ActiveStore).Enabled
} { param($v) "$v" -eq "True" }

Test-Control "9.3.1" "Firewall" "Public firewall" "True" {
    (Get-NetFirewallProfile -Name Public -PolicyStore ActiveStore).Enabled
} { param($v) "$v" -eq "True" }

Test-Control "9.1.2" "Firewall" "Domain inbound action" "Block" {
    (Get-NetFirewallProfile -Name Domain -PolicyStore ActiveStore).DefaultInboundAction
} { param($v) "$v" -eq "Block" }

Test-Control "9.2.2" "Firewall" "Private inbound action" "Block" {
    (Get-NetFirewallProfile -Name Private -PolicyStore ActiveStore).DefaultInboundAction
} { param($v) "$v" -eq "Block" }

Test-Control "9.3.2" "Firewall" "Public inbound action" "Block" {
    (Get-NetFirewallProfile -Name Public -PolicyStore ActiveStore).DefaultInboundAction
} { param($v) "$v" -eq "Block" }

# ==========================================
# 6. Advanced Auditing - 14 checks
# ==========================================

Test-Control "17.1.1" "Audit" "Credential Validation" "Success and Failure" {
    Get-AuditSetting "Credential Validation"
} { param($v) $v -eq "Success and Failure" }

Test-Control "17.1.2" "Audit" "Kerberos Authentication" "Success and Failure" {
    Get-AuditSetting "Kerberos Authentication Service"
} { param($v) $v -eq "Success and Failure" }

Test-Control "17.1.3" "Audit" "Kerberos Service Tickets" "Success and Failure" {
    Get-AuditSetting "Kerberos Service Ticket Operations"
} { param($v) $v -eq "Success and Failure" }

Test-Control "17.2.2" "Audit" "Computer Account Management" "Includes Success" {
    Get-AuditSetting "Computer Account Management"
} { param($v) $v -match "Success" }

Test-Control "17.2.5" "Audit" "Security Group Management" "Includes Success" {
    Get-AuditSetting "Security Group Management"
} { param($v) $v -match "Success" }

Test-Control "17.2.6" "Audit" "User Account Management" "Success and Failure" {
    Get-AuditSetting "User Account Management"
} { param($v) $v -eq "Success and Failure" }

Test-Control "17.3.2" "Audit" "Process Creation" "Includes Success" {
    Get-AuditSetting "Process Creation"
} { param($v) $v -match "Success" }

Test-Control "17.4.2" "Audit" "Directory Service Changes" "Includes Success" {
    Get-AuditSetting "Directory Service Changes"
} { param($v) $v -match "Success" }

Test-Control "17.5.1" "Audit" "Account Lockout" "Includes Failure" {
    Get-AuditSetting "Account Lockout"
} { param($v) $v -match "Failure" }

Test-Control "17.5.4" "Audit" "Logon" "Success and Failure" {
    Get-AuditSetting "Logon"
} { param($v) $v -eq "Success and Failure" }

Test-Control "17.5.6" "Audit" "Special Logon" "Includes Success" {
    Get-AuditSetting "Special Logon"
} { param($v) $v -match "Success" }

Test-Control "17.6.3" "Audit" "Other Object Access Events" "Success and Failure" {
    Get-AuditSetting "Other Object Access Events"
} { param($v) $v -eq "Success and Failure" }

Test-Control "17.7.1" "Audit" "Audit Policy Change" "Includes Success" {
    Get-AuditSetting "Audit Policy Change"
} { param($v) $v -match "Success" }

Test-Control "17.9.5" "Audit" "System Integrity" "Success and Failure" {
    Get-AuditSetting "System Integrity"
} { param($v) $v -eq "Success and Failure" }

# ==========================================
# 7. Endpoint Protection - 2 checks
# ==========================================

Test-Control "LAB-002" "Defender" "Antivirus enabled" "True" {
    (Get-MpComputerStatus).AntivirusEnabled
} { param($v) $v -eq $true }

Test-Control "LAB-003" "Defender" "Real-time protection" "True" {
    (Get-MpComputerStatus).RealTimeProtectionEnabled
} { param($v) $v -eq $true }

# ==========================================
# 8. Enhanced Logging - 2 checks
# ==========================================

Test-Control "18.9.3.1" "Logging" "Process command-line logging" "1" {
    Get-RegistryValue `
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit" `
        "ProcessCreationIncludeCmdLine_Enabled"
} { param($v) $v -eq 1 }

Test-Control "18.10.88.1" "Level 2 Logging" "PowerShell Script Block Logging" "1" {
    Get-RegistryValue `
        "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging" `
        "EnableScriptBlockLogging"
} { param($v) $v -eq 1 }

# ==========================================
# 9. Assessment Results
# ==========================================

$Total = $Results.Count

$Passed = @(
    $Results | Where-Object Status -eq "PASS"
).Count

$Failed = @(
    $Results | Where-Object Status -eq "FAIL"
).Count

$Errors = @(
    $Results | Where-Object Status -eq "ERROR"
).Count

$Score = [math]::Round(($Passed / $Total) * 100, 2)

$Summary = [PSCustomObject]@{
    Computer  = $env:COMPUTERNAME
    Benchmark = $Benchmark
    Phase     = $Phase
    Timestamp = $Timestamp
    Total     = $Total
    Passed    = $Passed
    Failed    = $Failed
    Errors    = $Errors
    Score     = $Score
}

Write-Host "`n===================================="
Write-Host "ASSESSMENT SUMMARY" -ForegroundColor Cyan
Write-Host "===================================="
Write-Host "Total checks: $Total"
Write-Host "Passed: $Passed" -ForegroundColor Green
Write-Host "Failed: $Failed" -ForegroundColor Red
Write-Host "Errors: $Errors" -ForegroundColor Yellow
Write-Host "Assessment score: $Score%"

Write-Host "`nFAILED OR UNVERIFIED CHECKS" `
    -ForegroundColor Yellow

$Results |
    Where-Object Status -ne "PASS" |
    Format-Table ControlID, Setting, Expected, Actual, Status -AutoSize

# ==========================================
# 10. Export Evidence
# ==========================================

$Results | Export-Csv `
    "$ReportPath\assessment.csv" -NoTypeInformation

$Results | ConvertTo-Json -Depth 5 |
    Set-Content "$ReportPath\assessment.json" -Encoding UTF8

$Summary | ConvertTo-Json |
    Set-Content "$ReportPath\summary.json" -Encoding UTF8

Write-Host "`nReports saved to: $ReportPath" `
    -ForegroundColor Cyan
