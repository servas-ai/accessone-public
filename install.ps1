# SPDX-License-Identifier: MIT
# Original AccessOne Windows x64 installer (PowerShell 5.1 or newer).
# Requires OpenSSL 3 on PATH for native Ed25519 verification.
# irm https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.ps1 | iex
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $ReleaseKey = 'fUyxc9eOwrlMrsEPHYTcYJoVTE8b/Lxj4B4I8lfEk/E='
    $Version = if ($env:ACCESS_VERSION) { $env:ACCESS_VERSION } else { 'v0.10.1' }
    if ($Version -cnotmatch '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$') { throw 'synclogin installer: invalid version' }
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'synclogin installer: Windows x64 is required' }
    $OpenSSL = (Get-Command openssl -CommandType Application -ErrorAction Stop).Source
    $OpenSSLVersion = & $OpenSSL version
    if ($LASTEXITCODE -ne 0 -or $OpenSSLVersion -notmatch '^OpenSSL 3\.') { throw 'synclogin installer: OpenSSL 3 is required on PATH' }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $Dir = if ($env:ACCESS_INSTALL_DIR) { $env:ACCESS_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA 'Programs\access' }
    $Dir = [IO.Path]::GetFullPath($Dir)
    $LocalRoot = [IO.Path]::GetFullPath($env:LOCALAPPDATA).TrimEnd('\')
    if (-not $Dir.StartsWith(($LocalRoot + '\'), [StringComparison]::OrdinalIgnoreCase)) { throw 'synclogin installer: install directory must be beneath LOCALAPPDATA' }
    $CurrentSID = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $TrustedSIDs = @($CurrentSID, 'S-1-5-18', 'S-1-5-32-544')
    $WriteRights = [Security.AccessControl.FileSystemRights]'Write,Delete,DeleteSubdirectoriesAndFiles,ChangePermissions,TakeOwnership'
    function Check-PrivateWriteACL([string]$Path) {
        $ACL = Get-Acl -LiteralPath $Path
        $RawACL = [Security.AccessControl.RawSecurityDescriptor]::new($ACL.GetSecurityDescriptorBinaryForm(), 0)
        if ($null -eq $RawACL.DiscretionaryAcl) { throw 'synclogin installer: null destination DACL is unsafe' }
        if ($TrustedSIDs -notcontains $ACL.GetOwner([Security.Principal.SecurityIdentifier]).Value) { throw 'synclogin installer: untrusted destination owner' }
        foreach ($Rule in $ACL.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
            if ($Rule.AccessControlType -eq [Security.AccessControl.AccessControlType]::Allow -and
                (([int64]$Rule.FileSystemRights -band [int64]$WriteRights) -ne 0 -or ([int64]$Rule.FileSystemRights -band 0x50000000) -ne 0) -and
                $TrustedSIDs -notcontains $Rule.IdentityReference.Value) { throw 'synclogin installer: destination permits writes by another principal' }
        }
    }
    $Target = Join-Path $Dir 'synclogin.exe'
    $Alias = Join-Path $Dir 'access.exe'
    $Replace = $env:ACCESS_REPLACE -eq '1'
    function Check-Destination {
        if (Test-Path -LiteralPath $Alias) {
            $AliasItem = Get-Item -LiteralPath $Alias -Force
            Check-PrivateWriteACL $Alias
            if ($AliasItem.LinkType -eq 'SymbolicLink') {
                if ([string]$AliasItem.Target -ne 'synclogin.exe') { throw 'synclogin installer: access alias points elsewhere' }
            } elseif ($AliasItem.PSIsContainer -or ($AliasItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not $Replace) {
                throw 'synclogin installer: access exists; set ACCESS_REPLACE=1 to migrate a regular file'
            }
        }
        $Current = $Dir
        while ($Current) {
            if (Test-Path -LiteralPath $Current) {
                $Item = Get-Item -LiteralPath $Current -Force
                if (-not $Item.PSIsContainer -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'synclogin installer: untrusted destination path' }
                Check-PrivateWriteACL $Current
            }
            if ($Current.Equals($LocalRoot, [StringComparison]::OrdinalIgnoreCase)) { break }
            $Parent = [IO.Directory]::GetParent($Current)
            $Current = if ($Parent) { $Parent.FullName } else { $null }
        }
        if (Test-Path -LiteralPath $Target) {
            $Item = Get-Item -LiteralPath $Target -Force
            if ($Item.PSIsContainer -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'synclogin installer: target must be a regular file' }
            Check-PrivateWriteACL $Target
            if (-not $Replace) { throw 'synclogin installer: target exists; set ACCESS_REPLACE=1 for an explicitly selected version' }
        }
    }
    Check-Destination
    $Tmp = Join-Path ([IO.Path]::GetTempPath()) ('access-install-' + [Guid]::NewGuid().ToString('N'))
    $Stage = $null
    $AliasStage = $null
    try {
        [IO.Directory]::CreateDirectory($Tmp) | Out-Null
        # Only the current user, Administrators and SYSTEM may access staging.
        $ACL = New-Object Security.AccessControl.DirectorySecurity
        $ACL.SetAccessRuleProtection($true, $false)
        $UserSID = [Security.Principal.WindowsIdentity]::GetCurrent().User
        $ACL.SetOwner($UserSID)
        foreach ($SID in @($UserSID, [Security.Principal.SecurityIdentifier]::new('S-1-5-18'), [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))) {
            $Rule = [Security.AccessControl.FileSystemAccessRule]::new($SID, [Security.AccessControl.FileSystemRights]::FullControl, [Security.AccessControl.InheritanceFlags]'ContainerInherit,ObjectInherit', [Security.AccessControl.PropagationFlags]::None, [Security.AccessControl.AccessControlType]::Allow)
            $ACL.AddAccessRule($Rule)
        }
        Set-Acl -LiteralPath $Tmp -AclObject $ACL
        $Asset = 'synclogin-windows-amd64.exe'
        $Base = "https://github.com/servas-ai/accessone-public/releases/download/$Version"
        foreach ($Name in @('SHA256SUMS', 'SHA256SUMS.sig', 'VERSION', $Asset)) {
            Invoke-WebRequest -UseBasicParsing -Uri "$Base/$Name" -OutFile (Join-Path $Tmp $Name) | Out-Null
        }
        $Manifest = Join-Path $Tmp 'SHA256SUMS'
        $SigText = [IO.File]::ReadAllText((Join-Path $Tmp 'SHA256SUMS.sig')).TrimEnd("`n")
        $Sig = [Convert]::FromBase64String($SigText)
        if ($Sig.Length -ne 64 -or [Convert]::ToBase64String($Sig) -cne $SigText) { throw 'synclogin installer: invalid signature encoding' }
        [IO.File]::WriteAllBytes((Join-Path $Tmp 'sig.raw'), $Sig)
        $Prefix = [byte[]](0x30,0x2a,0x30,0x05,0x06,0x03,0x2b,0x65,0x70,0x03,0x21,0x00)
        [IO.File]::WriteAllBytes((Join-Path $Tmp 'key.der'), [byte[]]($Prefix + [Convert]::FromBase64String($ReleaseKey)))
        & $OpenSSL pkeyutl -verify -pubin -keyform DER -inkey (Join-Path $Tmp 'key.der') -rawin -in $Manifest -sigfile (Join-Path $Tmp 'sig.raw') 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'synclogin installer: release signature verification failed' }
        foreach ($Name in @('VERSION', $Asset)) {
            $Pattern = '^([0-9a-f]{64})  ' + [Regex]::Escape($Name) + '$'
            $Entries = @([IO.File]::ReadAllLines($Manifest) | Where-Object { $_ -cmatch $Pattern })
            if ($Entries.Count -ne 1) { throw 'synclogin installer: signed manifest requires exactly one matching file entry' }
            $Expected = $Entries[0].Substring(0,64)
            $Actual = (Get-FileHash -LiteralPath (Join-Path $Tmp $Name) -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($Actual -cne $Expected) { throw 'synclogin installer: checksum mismatch' }
        }
        if ([IO.File]::ReadAllText((Join-Path $Tmp 'VERSION')) -cne ($Version + "`n")) { throw 'synclogin installer: signed VERSION differs from requested version' }
        [IO.Directory]::CreateDirectory($Dir) | Out-Null
        Check-Destination
        $Stage = Join-Path $Dir ('.access-install-' + [Guid]::NewGuid().ToString('N'))
        [IO.File]::Copy((Join-Path $Tmp $Asset), $Stage, $false)
        Set-Acl -LiteralPath $Stage -AclObject (Get-Acl -LiteralPath (Join-Path $Tmp $Asset))
        Check-PrivateWriteACL $Stage
        if ((Get-FileHash -LiteralPath $Stage -Algorithm SHA256).Hash.ToLowerInvariant() -cne $Expected) { throw 'synclogin installer: staged binary checksum mismatch' }
        Check-Destination
        $AliasStage = Join-Path $Dir ('.access-alias-' + [Guid]::NewGuid().ToString('N') + '.exe')
        New-Item -ItemType HardLink -Path $AliasStage -Target $Stage | Out-Null
        # Windows PowerShell 5.1 coerces $null to an empty string for .NET string
        # arguments; File.Replace requires a real null when no backup is wanted.
        if (Test-Path -LiteralPath $Target) { [IO.File]::Replace($Stage, $Target, [NullString]::Value) }
        else { [IO.File]::Move($Stage, $Target) }
        $Stage = $null
        if (Test-Path -LiteralPath $Alias) { Remove-Item -LiteralPath $Alias -Force }
        [IO.File]::Move($AliasStage, $Alias)
        $AliasStage = $null
        $UserPath = [Environment]::GetEnvironmentVariable('PATH', 'User')
        if (@($UserPath -split ';') -notcontains $Dir) { [Environment]::SetEnvironmentVariable('PATH', ((([string]$UserPath).TrimEnd(';') + ';' + $Dir).TrimStart(';')), 'User') }
        Write-Output "Installed verified synclogin $Version to $Target (not executed). Open a new terminal to use synclogin."
    }
    finally {
        if ($AliasStage) { Remove-Item -LiteralPath $AliasStage -Force -ErrorAction SilentlyContinue }
        if ($Stage -and (Test-Path -LiteralPath $Stage)) { Remove-Item -LiteralPath $Stage -Force }
        if (Test-Path -LiteralPath $Tmp) { Remove-Item -LiteralPath $Tmp -Recurse -Force }
    }
}
