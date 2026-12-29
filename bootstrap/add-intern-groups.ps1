#Requires -Modules ActiveDirectory
<#
.SYNOPSIS
    Creates the intern groups. Dry run by default; add -Apply to create.

.DESCRIPTION
    G-Interns marks every intern and grants nothing.
    G-Interns-<Dept> gives read-only access to that department's share, through
    the existing DL-<Dept>Data-RO group. IT, Security, Finance and HR interns get
    no share access by default, because those shares hold sensitive data.
#>
param([switch] $Apply)
$ErrorActionPreference = 'Stop'
$ou = "OU=Groups,$((Get-ADDomain).DistinguishedName)"
$plan = @([pscustomobject]@{ Name = 'G-Interns'; Desc = 'Employment type: Interns'; Parent = $null })
$plan += 'Engineering', 'Sales', 'Marketing', 'DataScience' | ForEach-Object {
    [pscustomobject]@{ Name = "G-Interns-$_"; Desc = "Role group: $_ interns (read-only)"; Parent = "DL-$($_)Data-RO" }
}
foreach ($g in $plan) {
    if ($g.Parent) { Get-ADGroup $g.Parent | Out-Null }
    $exists = [bool](Get-ADGroup -Filter "Name -eq '$($g.Name)'")
    "{0}  {1} -> {2}" -f $(if ($exists) { 'EXISTS' } elseif ($Apply) { 'CREATE' } else { 'WOULD CREATE' }), $g.Name, $(if ($g.Parent) { $g.Parent } else { '(no access)' })
    if ($Apply) {
        if (-not $exists) { New-ADGroup -Name $g.Name -SamAccountName $g.Name -Path $ou -GroupScope Global -GroupCategory Security -Description $g.Desc }
        if ($g.Parent) { Add-ADGroupMember $g.Parent -Members $g.Name }
    }
}
