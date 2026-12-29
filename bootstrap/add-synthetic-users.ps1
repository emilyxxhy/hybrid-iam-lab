#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Adds made-up people from a CSV to OU=Employees and their groups.

.DESCRIPTION
    Dry run by default: prints the plan and changes nothing. Add -Apply to create.
    Safe to re-run: users are matched on EmployeeID and existing ones are skipped.
    Optional CSV columns: Groups (separated by ;, replaces the department group)
    and LastDay (yyyy-MM-dd, the account expires at the end of that day).
    Each account gets a random password that is never shown or saved, and must
    change it at first sign-in. Reset the password in AD to use an account.

.EXAMPLE
    .\add-synthetic-users.ps1 -CsvPath .\synthetic-users.csv
    .\add-synthetic-users.ps1 -CsvPath .\synthetic-users.csv -Apply
#>
param(
    [Parameter(Mandatory)] [string] $CsvPath,
    [string] $UpnSuffix = (Get-ADForest).UPNSuffixes[0],
    [switch] $Apply
)
$ErrorActionPreference = 'Stop'
if (-not $UpnSuffix) { throw 'No UPN suffix found. Pass -UpnSuffix.' }
$ou   = "OU=Employees,$((Get-ADDomain).DistinguishedName)"
$rows = @(Import-Csv $CsvPath)

function New-RandomPassword {
    $bytes = New-Object byte[] 24
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes); $rng.Dispose()
    # The suffix guarantees every character class the domain policy asks for
    ConvertTo-SecureString ([Convert]::ToBase64String($bytes) + 'aA1!') -AsPlainText -Force
}

# Check everything before changing anything
$byId = @{}; $bySam = @{}; $byName = @{}
Get-ADUser -Filter * -Properties EmployeeID | ForEach-Object {
    if ($_.EmployeeID) { $byId[$_.EmployeeID] = $_ }
    $bySam[$_.SamAccountName] = $_; $byName[$_.Name] = $_
}
function Get-GroupNames($Row) {
    if ($Row.Groups) { $Row.Groups -split ';' } else { "G-$($Row.Department -replace ' ')" }
}
$members = @{}
foreach ($r in $rows) {
    foreach ($g in Get-GroupNames $r) { $members[$g] = @($members[$g]) + $r.SamAccountName | Where-Object { $_ } }
}
# Only these groups may come from a CSV, so a bad file can't create an admin
$allowed = 'G-Engineering', 'G-Sales', 'G-Finance', 'G-Marketing', 'G-HumanResources', 'G-DataScience', 'G-IT', 'G-Security',
    'G-Interns', 'G-Interns-Engineering', 'G-Interns-Sales', 'G-Interns-Marketing', 'G-Interns-DataScience'
$blocked = @($members.Keys | Where-Object { $_ -notin $allowed })
if ($blocked) { throw "Groups not allowed: $($blocked -join ', ')" }
$members.Keys | ForEach-Object { Get-ADGroup $_ | Out-Null }   # stop here if a group is missing
$todo = @($rows | Where-Object { -not $byId.ContainsKey($_.EmployeeID) })
$conflicts = @($todo | Where-Object {
    $bySam.ContainsKey($_.SamAccountName) -or $byName.ContainsKey("$($_.GivenName) $($_.Surname)")
})

"In CSV: $($rows.Count)  To create: $($todo.Count)  Already there: $($rows.Count - $todo.Count)  Conflicts: $($conflicts.Count)"
$todo | Group-Object Department, { (Get-GroupNames $_) -join ' + ' } | Sort-Object Count -Descending |
    ForEach-Object { "  {0,3}  {1} -> {2}" -f $_.Count, $_.Group[0].Department, ((Get-GroupNames $_.Group[0]) -join ' + ') }
if ($conflicts) { throw "Name conflicts: $($conflicts.SamAccountName -join ', ')" }
if (-not $Apply) { 'DRY RUN: nothing changed. Add -Apply to create.'; return }

foreach ($r in $todo) {
    $name = "$($r.GivenName) $($r.Surname)"
    $extra = @{}
    if ($r.LastDay) { $extra.AccountExpirationDate = ([datetime]$r.LastDay).AddDays(1) }
    New-ADUser @extra -Path $ou -Name $name -DisplayName $name -GivenName $r.GivenName -Surname $r.Surname `
        -SamAccountName $r.SamAccountName -UserPrincipalName "$($r.SamAccountName)@$UpnSuffix" `
        -Department $r.Department -Title $r.Title -EmployeeID $r.EmployeeID `
        -Description 'Synthetic lab user' -AccountPassword (New-RandomPassword) `
        -ChangePasswordAtLogon $true -Enabled $true
}
# Membership comes from the CSV, so a re-run also repairs a half-finished run
$added = 0
foreach ($g in $members.Keys) {
    $already = @((Get-ADGroupMember $g).SamAccountName)
    $new = @($members[$g] | Where-Object { $_ -notin $already })
    if ($new) { Add-ADGroupMember $g -Members $new; $added += $new.Count }
}
"CREATED: $($todo.Count)  MEMBERSHIPS ADDED: $added"
