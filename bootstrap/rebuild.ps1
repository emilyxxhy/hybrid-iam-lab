#Requires -RunAsAdministrator
#Requires -Modules ActiveDirectory, GroupPolicy
<#
.SYNOPSIS
    Rebuilds lab.local on a freshly promoted DC from an export folder.

.DESCRIPTION
    Recreates OUs, groups, users, memberships, SMB shares + NTFS ACLs, GPOs and
    links, audit policy and Windows LAPS permissions.

    Intended for a fresh DC. On a re-run, existing AD objects are skipped, but
    GPOs are re-imported, share permissions are reset and the password policy
    is reapplied, so later changes to those are overwritten.

.EXAMPLE
    .\rebuild.ps1 -ExportPath C:\rebuild\dc01-20261025-1721
#>
param(
    [Parameter(Mandatory)] [string] $ExportPath,
    [securestring] $InitialPassword = (Read-Host "Initial password for recreated users" -AsSecureString)
)

$ErrorActionPreference = 'Stop'
$Domain    = Get-ADDomain
$DomainDN  = $Domain.DistinguishedName
$Builtins  = 'Administrator', 'Guest', 'krbtgt', 'User 1'

function Step($Name, [scriptblock] $Body) {
    Write-Host "==> $Name" -ForegroundColor Cyan
    & $Body
}

function Import-ExportCsv($File) { Import-Csv (Join-Path $ExportPath $File) }

# Only objects under OUs we create; CN=Users / CN=Builtin exist already
function Test-CustomOU($DN) { $DN -like 'OU=*' -and $DN -notlike 'OU=Domain Controllers,*' }

Step "OUs" {
    # Parents before children: sort by depth
    Import-ExportCsv ous.csv |
        Where-Object { Test-CustomOU $_.DistinguishedName } |
        Sort-Object { ($_.DistinguishedName -split ',OU=').Count } |
        ForEach-Object {
            $parent = $_.DistinguishedName -replace '^OU=[^,]+,', ''
            if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$($_.DistinguishedName)'")) {
                New-ADOrganizationalUnit -Name $_.Name -Path $parent `
                    -ProtectedFromAccidentalDeletion ($_.ProtectedFromAccidentalDeletion -eq 'True')
                Write-Host "  + $($_.DistinguishedName)"
            }
        }
}

Step "Groups" {
    Import-ExportCsv groups.csv | Where-Object { Test-CustomOU $_.OU } | ForEach-Object {
        if (-not (Get-ADGroup -Filter "SamAccountName -eq '$($_.SamAccountName)'")) {
            $desc = if ($_.Description) { $_.Description } else { $null }
            New-ADGroup -Name $_.Name -SamAccountName $_.SamAccountName -Path $_.OU `
                -GroupScope $_.GroupScope -GroupCategory $_.GroupCategory -Description $desc
            Write-Host "  + $($_.SamAccountName)"
        }
    }
}

Step "Users" {
    Import-ExportCsv users.csv | Where-Object { $_.SamAccountName -notin $Builtins } | ForEach-Object {
        if (Get-ADUser -Filter "SamAccountName -eq '$($_.SamAccountName)'") { return }
        $params = @{
            SamAccountName        = $_.SamAccountName
            Name                  = if ($_.DisplayName) { $_.DisplayName } else { $_.SamAccountName }
            Path                  = $_.OU
            AccountPassword       = $InitialPassword
            Enabled               = ($_.Enabled -eq 'True')
            ChangePasswordAtLogon = $true
        }
        foreach ($attr in 'GivenName', 'Surname', 'DisplayName', 'UserPrincipalName',
                          'Department', 'Title', 'EmailAddress', 'Description') {
            if ($_.$attr) { $params[$attr] = $_.$attr }
        }
        New-ADUser @params
        Write-Host "  + $($_.SamAccountName)"
    }
}

Step "Group memberships" {
    # Member column holds SamAccountName; built-in accounts, computers and the
    # implicit Domain Users primary group are skipped
    Import-ExportCsv group-memberships.csv |
        Where-Object { $_.MemberType -in 'user', 'group' -and $_.Member -notin $Builtins -and $_.Group -ne 'Domain Users' } |
        ForEach-Object {
            try {
                Add-ADGroupMember -Identity $_.Group -Members $_.Member
            } catch {
                Write-Warning "  $($_.Exception.Message)"
            }
        }
}

Step "Shares and NTFS ACLs" {
    $acls = Import-ExportCsv ntfs-acls.csv
    Import-ExportCsv shares.csv | Where-Object { $_.Path -like 'C:\Shares\*' } | ForEach-Object {
        New-Item -ItemType Directory -Path $_.Path -Force | Out-Null

        $acl = Get-Acl $_.Path
        $acl.SetAccessRuleProtection($true, $false)   # break inheritance, drop inherited ACEs
        $acl.Access | ForEach-Object { [void] $acl.RemoveAccessRule($_) }
        foreach ($ace in $acls | Where-Object Share -eq $_.Name) {
            $rights = $ace.FileSystemRights -replace '^\d+$', 'FullControl'   # numeric generic rights (CREATOR OWNER)
            $rule = New-Object Security.AccessControl.FileSystemAccessRule(
                $ace.IdentityReference, $rights, $ace.InheritanceFlags,
                $ace.PropagationFlags, $ace.AccessControlType)
            $acl.AddAccessRule($rule)
        }
        Set-Acl $_.Path $acl

        if (-not (Get-SmbShare -Name $_.Name -ErrorAction SilentlyContinue)) {
            New-SmbShare -Name $_.Name -Path $_.Path -FullAccess 'NT AUTHORITY\Authenticated Users' | Out-Null
            Write-Host "  + \\$env:COMPUTERNAME\$($_.Name)"
        }
    }
}

Step "Password policy" {
    $p = Get-Content (Join-Path $ExportPath password-policy.txt) | Out-String
    $get = { param($k) [regex]::Match($p, "$k\s+:\s+(\S+)").Groups[1].Value }
    Set-ADDefaultDomainPasswordPolicy -Identity $Domain.DNSRoot `
        -ComplexityEnabled ([bool]::Parse((& $get ComplexityEnabled))) `
        -MinPasswordLength (& $get MinPasswordLength) `
        -PasswordHistoryCount (& $get PasswordHistoryCount) `
        -MaxPasswordAge (& $get MaxPasswordAge) `
        -MinPasswordAge (& $get MinPasswordAge) `
        -LockoutThreshold (& $get LockoutThreshold) `
        -LockoutDuration (& $get LockoutDuration) `
        -LockoutObservationWindow (& $get LockoutObservationWindow)
}

Step "GPOs" {
    # The Tier 0 GPO denies logon to the OLD domain's Tier0-Admins SID. Rewrite it to
    # the new SID in a temp copy of the backup before importing.
    $gpoSrc = Join-Path $ExportPath gpos
    $gpoTmp = Join-Path $env:TEMP "gpo-import-$(Get-Date -Format yyyyMMddHHmmss)"
    Copy-Item $gpoSrc $gpoTmp -Recurse

    $oldSid = 'S-1-5-21-1956360506-4031421058-3340654724-1182'
    $newSid = (Get-ADGroup Tier0-Admins).SID.Value
    Get-ChildItem $gpoTmp -Recurse -Filter GptTmpl.inf | ForEach-Object {
        $text = Get-Content $_.FullName -Raw -Encoding Unicode
        if ($text -match [regex]::Escape($oldSid)) {
            Set-Content $_.FullName ($text -replace [regex]::Escape($oldSid), $newSid) -Encoding Unicode
            Write-Host "  Tier0-Admins SID remapped"
        }
    }

    Import-ExportCsv gpo-backup-index.csv | ForEach-Object {
        Import-GPO -BackupId $_.Id -Path $gpoTmp -TargetName $_.DisplayName -CreateIfNeeded | Out-Null
        Write-Host "  + $($_.DisplayName)"
    }
    # LAPS Policy is linked but missing from the index; import it by name from the backup set
    if (-not (Get-GPO -Name 'LAPS Policy' -ErrorAction SilentlyContinue)) {
        Import-GPO -BackupGpoName 'LAPS Policy' -Path $gpoTmp -TargetName 'LAPS Policy' -CreateIfNeeded | Out-Null
        Write-Host "  + LAPS Policy"
    }
    Remove-Item $gpoTmp -Recurse -Force
}

Step "GPO links" {
    Import-ExportCsv gpo-links.csv | ForEach-Object {
        $existing = (Get-GPInheritance -Target $_.Target).GpoLinks.DisplayName
        if ($_.DisplayName -notin $existing) {
            New-GPLink -Name $_.DisplayName -Target $_.Target `
                -LinkEnabled ($(if ($_.Enabled -eq 'True') { 'Yes' } else { 'No' })) `
                -Enforced ($(if ($_.Enforced -eq 'True') { 'Yes' } else { 'No' })) | Out-Null
            Write-Host "  + $($_.DisplayName) -> $($_.Target)"
        }
    }
}

Step "Audit policy" {
    auditpol /restore /file:"$(Join-Path $ExportPath auditpol.csv)" | Out-Null
}

Step "Windows LAPS" {
    if (-not (Get-Command Update-LapsADSchema -ErrorAction SilentlyContinue)) {
        Write-Warning "  Windows LAPS module not found (needs the April 2023+ cumulative update). Skipping."
        return
    }
    Update-LapsADSchema -Confirm:$false
    $ws = "OU=Workstations,$DomainDN"
    Set-LapsADComputerSelfPermission -Identity $ws | Out-Null
    Set-LapsADReadPasswordPermission -Identity $ws -AllowedPrincipals "$($Domain.NetBIOSName)\G-IT" | Out-Null
}

Write-Host "`nDone. Verify with: dcdiag /q; Get-ADUser -Filter * | Measure-Object; Get-GPO -All" -ForegroundColor Green
