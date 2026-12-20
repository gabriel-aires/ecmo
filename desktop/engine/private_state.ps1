# Windows PowerShell 5.1. The Ruby caller supplies an absolute path as data.
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference = 'Stop'
$me = [Security.Principal.WindowsIdentity]::GetCurrent().User
$trusted = @($me.Value, 'S-1-5-18', 'S-1-5-32-544') # user, SYSTEM, Administrators
$sid = [Security.Principal.SecurityIdentifier]

function Test-PrivateItem([System.IO.FileSystemInfo]$Item) {
    if ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected link' }
    $acl = $Item.GetAccessControl()
    if ($acl.GetOwner($sid).Value -notin $trusted) { throw 'Unexpected owner' }
    $rules = $acl.GetAccessRules($true, $true, $sid)
    $ownAccess = $false
    foreach ($rule in $rules) {
        if ($rule.AccessControlType -ne 'Allow') { continue }
        if ($rule.IdentityReference.Value -notin $trusted) { throw 'Unexpected access' }
        if ($rule.IdentityReference.Value -eq $me.Value) { $ownAccess = $true }
    }
    if (!$ownAccess) { throw 'Missing user access' }
}

if (![IO.Directory]::Exists($Directory)) {
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner($me)
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $me, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
    [void][IO.Directory]::CreateDirectory($Directory, $acl)
}

$root = [IO.DirectoryInfo]::new($Directory)
Test-PrivateItem $root
foreach ($item in $root.EnumerateFileSystemInfos('desktop.sqlite3*')) {
    if ($item -isnot [IO.FileInfo]) { throw 'Unexpected directory' }
    Test-PrivateItem $item
    if ((Get-Item -Force -LiteralPath $item.FullName).LinkType) { throw 'Unexpected link' }
}
