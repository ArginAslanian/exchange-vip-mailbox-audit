<#
.SYNOPSIS
    VIP / Executive Mailbox Protection Audit

.DESCRIPTION
    Cross-references an Entra ID executive group's membership with Exchange Online.
    Audits active mailbox delegations (Full Access, Send As, Send on Behalf), litigation hold status, 
    and verifies if mailbox auditing is enabled. 
    Creates a CSV file for reporting.

    REQUIRED MICROSOFT GRAPH PERMISSIONS:
    - Group.Read.All       
    - GroupMember.Read.All 
    - User.Read.All        
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory=$true, HelpMessage="Enter your Admin UPN for login")]
    [string]$Username
)

# -------------------------------------------------------------------
# 0. Helper Functions
# -------------------------------------------------------------------

function Resolve-DelegateNames {
    param (
        [Parameter(Mandatory=$false)]
        [string[]]$DelegateList
    )

    if (!$DelegateList) { return $null }

    $ResolvedNames = @()
    foreach ($Delegate in $DelegateList) {
        if ([string]::IsNullOrWhiteSpace($Delegate)) { continue }

        $Recipient = Get-Recipient -Identity $Delegate -ErrorAction SilentlyContinue

        if ($Recipient) {
            $ResolvedNames += $Recipient.DisplayName
        } else {
            $ResolvedNames += $Delegate 
        }
    }

    return ($ResolvedNames -join "; ")
}

# -------------------------------------------------------------------
# 1. Module Verification and Installation
# -------------------------------------------------------------------

if (!(Get-Module -ListAvailable -Name ExchangeOnlineManagement)) {
    Write-Host "ExchangeOnlineManagement module not found. Installing..." -ForegroundColor Yellow
    Install-Module -Name ExchangeOnlineManagement -Force -AllowClobber -Scope CurrentUser
}

if (!(Get-Module -ListAvailable -Name Microsoft.Graph.Authentication)) {
    Write-Host "Microsoft.Graph modules not found. Installing..." -ForegroundColor Yellow
    Install-Module -Name Microsoft.Graph -Force -AllowClobber -Scope CurrentUser
}

# -------------------------------------------------------------------
# 2. Authentication (ORDER MATTERS)
# -------------------------------------------------------------------

Write-Host "Importing Exchange Online module..." -ForegroundColor DarkGray
Import-Module ExchangeOnlineManagement -ErrorAction Stop

Write-Host "Connecting to Exchange Online..." -ForegroundColor Cyan
Connect-ExchangeOnline -UserPrincipalName $Username -ShowBanner:$false

Write-Host "Importing Microsoft Graph modules..." -ForegroundColor DarkGray
Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
Import-Module Microsoft.Graph.Groups -ErrorAction Stop
Import-Module Microsoft.Graph.Users -ErrorAction Stop

Write-Host "Connecting to Microsoft Graph..." -ForegroundColor Cyan
Connect-MgGraph -Scopes "Group.Read.All", "GroupMember.Read.All", "User.Read.All"

# -------------------------------------------------------------------
# 3. User Input
# -------------------------------------------------------------------

$GroupName = Read-Host "Enter the exact name of the Entra ID VIP/Executive Group"

# -------------------------------------------------------------------
# 4. Fetch Group and Members from Entra ID
# -------------------------------------------------------------------

Write-Host "Searching for group: $GroupName" -ForegroundColor Cyan
$Group = Get-MgGroup -Filter "DisplayName eq '$GroupName'"

if (!$Group) {
    Write-Host "Error: Could not find a group named '$GroupName' in Entra ID. Exiting." -ForegroundColor Red
    Disconnect-ExchangeOnline -Confirm:$false
    Disconnect-MgGraph | Out-Null
    return
} elseif ($Group.Count -gt 1) {
    Write-Host "Error: Multiple groups found. Please ensure the name is unique. Exiting." -ForegroundColor Red
    Disconnect-ExchangeOnline -Confirm:$false
    Disconnect-MgGraph | Out-Null
    return
}

Write-Host "Fetching members of group: $($Group.DisplayName)" -ForegroundColor Cyan
$GroupMembers = Get-MgGroupMember -GroupId $Group.Id -All

if (!$GroupMembers) {
    Write-Host "Group is empty. Nothing to audit." -ForegroundColor Yellow
    Disconnect-ExchangeOnline -Confirm:$false
    Disconnect-MgGraph | Out-Null
    return
}

# -------------------------------------------------------------------
# 5. Audit Processing
# -------------------------------------------------------------------

$Report = @()
$TotalMembers = $GroupMembers.Count
$Counter = 0

foreach ($Member in $GroupMembers) {
    $Counter++
    $User = Get-MgUser -UserId $Member.Id -ErrorAction SilentlyContinue
    
    if (!$User -or !$User.UserPrincipalName) { continue }

    $UPN = $User.UserPrincipalName
    Write-Progress -Activity "Auditing VIP Mailboxes" -Status "Processing $UPN ($Counter / $TotalMembers)" -PercentComplete (($Counter / $TotalMembers) * 100)

    try {
        $Mailbox = Get-Mailbox -Identity $UPN -ErrorAction Stop

        # ---------------- Check Delegations ----------------
        # 1. Full Access 
        $FullAccessRaw = Get-MailboxPermission -Identity $UPN -ResultSize Unlimited | 
            Where-Object { ($_.AccessRights -contains "FullAccess") -and ($_.IsInherited -eq $false) -and ($_.User -notlike "NT AUTHORITY\*") -and ($_.User -ne $UPN) }
        $FullAccess = Resolve-DelegateNames -DelegateList $FullAccessRaw.User

        # 2. Send As 
        $SendAsRaw = Get-RecipientPermission -Identity $UPN -ResultSize Unlimited | 
            Where-Object { ($_.AccessRights -contains "SendAs") -and ($_.Trustee -notlike "NT AUTHORITY\*") -and ($_.Trustee -ne $UPN) }
        $SendAs = Resolve-DelegateNames -DelegateList $SendAsRaw.Trustee

        # 3. Send On Behalf
        $SendOnBehalf = Resolve-DelegateNames -DelegateList $Mailbox.GrantSendOnBehalfTo

        # ---------------- Build Output Object ----------------
        $AuditRecord = [PSCustomObject]@{
            DisplayName             = $User.DisplayName
            UserPrincipalName       = $UPN
            LitigationHoldEnabled   = $Mailbox.LitigationHoldEnabled
            MailboxAuditingEnabled  = $Mailbox.AuditEnabled
            FullAccessDelegates     = $FullAccess
            SendAsDelegates         = $SendAs
            SendOnBehalfDelegates   = $SendOnBehalf
        }

        $Report += $AuditRecord

    } catch {
        Write-Host "Error processing mailbox for $UPN. They may not have an Exchange Online mailbox." -ForegroundColor Red
    }
}

# -------------------------------------------------------------------
# 6. Export Results
# -------------------------------------------------------------------

$ExportPath = ".\VIP_Mailbox_Audit_$((Get-Date).ToString('yyyyMMdd_HHmmss')).csv"

if ($Report.Count -gt 0) {
    $Report | Export-Csv -Path $ExportPath -NoTypeInformation -Encoding UTF8
    Write-Host "`nAudit complete! Found $($Report.Count) VIP mailboxes." -ForegroundColor Green
    Write-Host "Report saved to: $ExportPath" -ForegroundColor Green
} else {
    Write-Host "`nAudit complete! No valid Exchange Online mailboxes found." -ForegroundColor Yellow
}

Disconnect-ExchangeOnline -Confirm:$false
Disconnect-MgGraph | Out-Null
