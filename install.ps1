# SPDX-License-Identifier: MIT
# Original AccessOne Windows x64 installer (PowerShell 5.1 or newer).
# Requires OpenSSL 3 on PATH for native Ed25519 verification.
# irm https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.ps1 | iex
# Options (environment): ACCESS_VERSION, ACCESS_INSTALL_DIR, ACCESS_REPLACE=1,
# ACCESS_REQUIRE_SL=1. As a file, -RequireSl is the same as ACCESS_REQUIRE_SL=1.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $ReleaseKey = 'fUyxc9eOwrlMrsEPHYTcYJoVTE8b/Lxj4B4I8lfEk/E='
    $Version = if ($env:ACCESS_VERSION) { $env:ACCESS_VERSION } else { 'v0.10.1' }
    $RequireSl = $env:ACCESS_REQUIRE_SL -eq '1'
    foreach ($Arg in $args) {
        if ($Arg -ieq '-RequireSl') { $RequireSl = $true } else { throw "synclogin installer: unknown argument: $Arg" }
    }
    if ($Version -cnotmatch '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$') { throw 'synclogin installer: invalid version' }
    if (-not [Environment]::Is64BitOperatingSystem) { throw 'synclogin installer: Windows x64 is required' }
    $OpenSSL = (Get-Command openssl -CommandType Application -ErrorAction Stop).Source
    $OpenSSLVersion = & $OpenSSL version
    if ($LASTEXITCODE -ne 0 -or $OpenSSLVersion -notmatch '^OpenSSL 3\.') { throw 'synclogin installer: OpenSSL 3 is required on PATH' }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $Dir = if ($env:ACCESS_INSTALL_DIR) { $env:ACCESS_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA 'Programs\access' }
    $Dir = [IO.Path]::GetFullPath($Dir).TrimEnd('\')
    $LocalRoot = [IO.Path]::GetFullPath($env:LOCALAPPDATA).TrimEnd('\')
    if (-not $Dir.StartsWith(($LocalRoot + '\'), [StringComparison]::OrdinalIgnoreCase)) { throw 'synclogin installer: install directory must be beneath LOCALAPPDATA' }
    # Same directory the client uses for update.json (selfupdate.StateDir).
    $StateDir = if ($env:XDG_STATE_HOME -and [IO.Path]::IsPathRooted($env:XDG_STATE_HOME)) { Join-Path $env:XDG_STATE_HOME 'access' } else { Join-Path $env:USERPROFILE '.local\state\access' }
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
    $Replace = $env:ACCESS_REPLACE -eq '1'
    $Expected = $null
    # A file is ours only if its digest is the verified payload or one this
    # installer or the updater recorded. Marker bytes alone prove nothing.
    # The file is read, never executed.
    function Test-Ours([string]$Path) {
        try {
            $Item = Get-Item -LiteralPath $Path -Force
            if ($Item.PSIsContainer -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
            $Hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($Expected -and $Hash -ceq $Expected) { return $true }
            $Record = Join-Path $StateDir 'install.json'
            if ((Test-Path -LiteralPath $Record -PathType Leaf) -and ([IO.File]::ReadAllText($Record).Trim() -ceq ('{"sha256":"' + $Hash + '"}'))) { return $true }
            $Update = Join-Path $StateDir 'update.json'
            if ((Test-Path -LiteralPath $Update -PathType Leaf) -and ([IO.File]::ReadAllText($Update) -match ('"(installed|previous)_sha256":"' + $Hash + '"'))) { return $true }
        } catch { }
        return $false
    }
    function Check-Ancestors {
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
    }
    # Every name of the chosen layout. A foreign sl.exe is excluded earlier and
    # never reaches this point.
    function Check-Names([string[]]$Names) {
        foreach ($Name in $Names) {
            $Path = Join-Path $Dir $Name
            if (-not (Test-Path -LiteralPath $Path)) { continue }
            $Item = Get-Item -LiteralPath $Path -Force
            Check-PrivateWriteACL $Path
            if ($Item.LinkType -eq 'SymbolicLink' -and $Name -ne $Names[0]) {
                if (@('synclogin.exe', 'sl.exe') -notcontains [string]$Item.Target) { throw "synclogin installer: $Name alias points elsewhere" }
                continue
            }
            if ($Item.PSIsContainer -or ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                if ($Name -eq $Names[0]) { throw 'synclogin installer: target must be a regular file' }
                throw "synclogin installer: $Name exists; set ACCESS_REPLACE=1 to migrate a regular file"
            }
            if ($Name -eq 'sl.exe') {
                if (-not (Test-Ours $Path)) { throw 'synclogin installer: sl.exe appeared or is foreign' }
            } elseif (-not $Replace -and -not (Test-Ours $Path)) {
                if ($Name -eq $Names[0]) { throw 'synclogin installer: target exists; set ACCESS_REPLACE=1 for an explicitly selected version' }
                throw "synclogin installer: $Name exists; set ACCESS_REPLACE=1 to migrate a regular file"
            }
        }
    }
    Check-Ancestors
    $Tmp = Join-Path ([IO.Path]::GetTempPath()) ('access-install-' + [Guid]::NewGuid().ToString('N'))
    $Stage = $null
    $PeerStages = @()
    $RecordStage = $null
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
        $Base = "https://github.com/servas-ai/accessone-public/releases/download/$Version"
        foreach ($Name in @('SHA256SUMS', 'SHA256SUMS.sig', 'VERSION')) {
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
        # Zero or one manifest entry: $null when absent.
        function Get-ManifestHash([string]$Name) {
            $Pattern = '^([0-9a-f]{64})  ' + [Regex]::Escape($Name) + '$'
            $Entries = @([IO.File]::ReadAllLines($Manifest) | Where-Object { $_ -cmatch $Pattern })
            if ($Entries.Count -gt 1) { throw 'synclogin installer: signed manifest requires exactly one matching file entry' }
            if ($Entries.Count -eq 0) { return $null }
            return $Entries[0].Substring(0,64)
        }
        function Assert-Digest([string]$Name, [string]$Digest) {
            if ($null -eq $Digest) { throw 'synclogin installer: signed manifest requires exactly one matching file entry' }
            if ((Get-FileHash -LiteralPath (Join-Path $Tmp $Name) -Algorithm SHA256).Hash.ToLowerInvariant() -cne $Digest) { throw 'synclogin installer: checksum mismatch' }
        }
        Assert-Digest 'VERSION' (Get-ManifestHash 'VERSION')
        if ([IO.File]::ReadAllText((Join-Path $Tmp 'VERSION')) -cne ($Version + "`n")) { throw 'synclogin installer: signed VERSION differs from requested version' }
        # Releases before the bridge have only the legacy asset and keep the
        # legacy layout. A bridge release lists both with identical digests;
        # the binary is downloaded once.
        $LegacyAsset = 'synclogin-windows-amd64.exe'
        $LegacyHash = Get-ManifestHash $LegacyAsset
        if ($null -eq $LegacyHash) { throw 'synclogin installer: signed manifest requires exactly one matching file entry' }
        $SlHash = Get-ManifestHash 'sl-windows-amd64.exe'
        $HasSl = $null -ne $SlHash
        if ($HasSl -and $SlHash -cne $LegacyHash) { throw 'synclogin installer: signed sl and synclogin assets differ' }
        $Asset = if ($HasSl) { 'sl-windows-amd64.exe' } else { $LegacyAsset }
        Invoke-WebRequest -UseBasicParsing -Uri "$Base/$Asset" -OutFile (Join-Path $Tmp $Asset) | Out-Null
        Assert-Digest $Asset $LegacyHash
        $Expected = $LegacyHash

        # PATH order Windows uses: system entries first, then user entries.
        $MachinePathValue = [Environment]::GetEnvironmentVariable('PATH', 'Machine')
        $UserPathValue = [Environment]::GetEnvironmentVariable('PATH', 'User')
        function Normalize-PathEntry([string]$Raw) {
            $Entry = [Environment]::ExpandEnvironmentVariables($Raw.Trim().Trim('"')).TrimEnd('\')
            if (-not $Entry) { return $null }
            try { return [IO.Path]::GetFullPath($Entry).TrimEnd('\') } catch { return $null }
        }
        $PathEntries = @()
        foreach ($Scope in @(@('Machine', $MachinePathValue), @('User', $UserPathValue))) {
            foreach ($Raw in ([string]$Scope[1] -split ';')) {
                $Entry = Normalize-PathEntry $Raw
                if ($Entry) { $PathEntries += [pscustomobject]@{ Dir = $Entry; Scope = $Scope[0] } }
            }
        }
        function Index-Of([string]$Path) {
            for ($i = 0; $i -lt $PathEntries.Count; $i++) { if ($PathEntries[$i].Dir.Equals($Path, [StringComparison]::OrdinalIgnoreCase)) { return $i } }
            return -1
        }
        # Resolution order inside one directory. Only sl.exe can be ours. These
        # files are looked at, never executed. The PowerShell alias is expected
        # and not foreign.
        $Candidates = @('sl.com', 'sl.exe', 'sl.bat', 'sl.cmd', 'sl.ps1')
        $Foreign = $null; $ForeignIndex = -1; $ForeignScope = $null
        for ($i = 0; $i -lt $PathEntries.Count -and -not $Foreign; $i++) {
            $Found = $false
            foreach ($Candidate in $Candidates) {
                $Path = Join-Path $PathEntries[$i].Dir $Candidate
                if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { continue }
                if ($PathEntries[$i].Dir.Equals($Dir, [StringComparison]::OrdinalIgnoreCase) -and $Candidate -eq 'sl.exe' -and (Test-Ours $Path)) { $Found = $true; break }
                $Foreign = $Path; $ForeignIndex = $i; $ForeignScope = $PathEntries[$i].Scope
                break
            }
            if ($Found) { break }
        }
        $BinIndex = Index-Of $Dir
        $TargetForeign = $null
        foreach ($Candidate in @('sl.com', 'sl.exe')) {
            $Path = Join-Path $Dir $Candidate
            if ((Test-Path -LiteralPath $Path -PathType Leaf) -and -not ($Candidate -eq 'sl.exe' -and (Test-Ours $Path))) { $TargetForeign = $Path; break }
        }
        $UseSl = $HasSl
        $Notes = @()
        $MoveToFront = $false
        if (-not $HasSl) {
            $UseSl = $false
            $Notes += 'This release has no sl.exe asset. The legacy names synclogin.exe and access.exe were installed.'
        } elseif ($TargetForeign) {
            $UseSl = $false
            $Notes += "A different program named sl exists at $TargetForeign. It was not replaced. Use synclogin, or choose another ACCESS_INSTALL_DIR."
        } elseif ($Foreign -and -not ($BinIndex -ge 0 -and $BinIndex -le $ForeignIndex)) {
            if ($ForeignScope -eq 'Machine') {
                $UseSl = $false
                $Notes += "A different program named sl at $Foreign comes first on the system PATH and cannot be overridden without administrator rights. It was not changed. Use synclogin."
            } else {
                $MoveToFront = $true
                $Notes += "sl in $Dir now comes before $Foreign; $Foreign was not changed. Run it with its full path if you still need it."
            }
        } elseif ($Foreign) {
            $Notes += "sl in $Dir now comes before $Foreign; $Foreign was not changed. Run it with its full path if you still need it."
        }
        if (-not $UseSl -and $RequireSl) {
            $Where = if ($TargetForeign) { $TargetForeign } elseif ($Foreign) { $Foreign } else { Join-Path $Dir 'sl.exe' }
            throw "synclogin installer: cannot install sl safely ($Where). No files changed."
        }
        $Names = if ($UseSl) { @('sl.exe', 'synclogin.exe', 'access.exe') } else { @('synclogin.exe', 'access.exe') }
        $Target = Join-Path $Dir $Names[0]
        Check-Ancestors
        Check-Names $Names
        [IO.Directory]::CreateDirectory($Dir) | Out-Null
        Check-Ancestors
        Check-Names $Names
        $Stage = Join-Path $Dir ('.access-install-' + [Guid]::NewGuid().ToString('N'))
        [IO.File]::Copy((Join-Path $Tmp $Asset), $Stage, $false)
        Set-Acl -LiteralPath $Stage -AclObject (Get-Acl -LiteralPath (Join-Path $Tmp $Asset))
        Check-PrivateWriteACL $Stage
        if ((Get-FileHash -LiteralPath $Stage -Algorithm SHA256).Hash.ToLowerInvariant() -cne $Expected) { throw 'synclogin installer: staged binary checksum mismatch' }
        Check-Names $Names
        foreach ($Peer in $Names[1..($Names.Count - 1)]) {
            $PeerStage = Join-Path $Dir ('.access-alias-' + [Guid]::NewGuid().ToString('N') + '.exe')
            New-Item -ItemType HardLink -Path $PeerStage -Target $Stage | Out-Null
            $PeerStages += [pscustomobject]@{ Stage = $PeerStage; Path = (Join-Path $Dir $Peer) }
        }
        # An explicit migration keeps the previous client for manual recovery.
        $Saved = $null
        $OldClient = Join-Path $Dir 'synclogin.exe'
        if ($UseSl -and (Test-Path -LiteralPath $OldClient -PathType Leaf) -and (Get-Item -LiteralPath $OldClient -Force).LinkType -ne 'SymbolicLink' -and -not (Test-Ours $OldClient)) {
            $Saved = Join-Path $Dir ('previous-client-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
            [IO.Directory]::CreateDirectory($Saved) | Out-Null
            New-Item -ItemType HardLink -Path (Join-Path $Saved 'synclogin.exe') -Target $OldClient | Out-Null
        }
        # Windows PowerShell 5.1 coerces $null to an empty string for .NET string
        # arguments; File.Replace requires a real null when no backup is wanted.
        if (Test-Path -LiteralPath $Target) { [IO.File]::Replace($Stage, $Target, [NullString]::Value) }
        else { [IO.File]::Move($Stage, $Target) }
        $Stage = $null
        foreach ($Peer in $PeerStages) {
            if (Test-Path -LiteralPath $Peer.Path) { Remove-Item -LiteralPath $Peer.Path -Force }
            [IO.File]::Move($Peer.Stage, $Peer.Path)
            $Peer.Stage = $null
        }
        # Record the digest we wrote so later runs recognise sl.exe as ours.
        if (-not (Test-Path -LiteralPath $StateDir)) {
            [IO.Directory]::CreateDirectory($StateDir) | Out-Null
            Set-Acl -LiteralPath $StateDir -AclObject $ACL
        }
        $RecordStage = Join-Path $StateDir ('.install-' + [Guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($RecordStage, ('{"sha256":"' + $Expected + '"}' + "`n"), (New-Object Text.UTF8Encoding($false)))
        $Record = Join-Path $StateDir 'install.json'
        if (Test-Path -LiteralPath $Record) { [IO.File]::Replace($RecordStage, $Record, [NullString]::Value) } else { [IO.File]::Move($RecordStage, $Record) }
        $RecordStage = $null
        # PATH: prepend when the directory is missing or has to beat a foreign
        # sl; otherwise leave it as it is. The installer never edits a profile.
        $UserEntries = @(([string]$UserPathValue -split ';') | Where-Object { $_ })
        $OnPath = (Index-Of $Dir) -ge 0
        if ($MoveToFront -or -not $OnPath) {
            $Rest = @($UserEntries | Where-Object { $Normal = Normalize-PathEntry $_; -not ($Normal -and $Normal.Equals($Dir, [StringComparison]::OrdinalIgnoreCase)) })
            [Environment]::SetEnvironmentVariable('PATH', ((@($Dir) + $Rest) -join ';'), 'User')
        }
        if ($UseSl) {
            Write-Output "Installed verified sl $Version to $Target (not executed). sl.exe, synclogin.exe and access.exe are hard links of one file."
            Write-Output 'In PowerShell, sl is the built-in alias of Set-Location: run sl.exe there. cmd, bash, scripts and agent tool calls use plain sl.'
            Write-Output 'For bare sl in one PowerShell session: Remove-Item Alias:sl -Force. The installer does not edit your PowerShell profile.'
        } else {
            Write-Output "Installed verified synclogin $Version to $Target (not executed). Open a new terminal to use synclogin."
        }
        if ($Saved) { Write-Output "Previous client saved for manual recovery at $(Join-Path $Saved 'synclogin.exe')" }
        foreach ($Note in $Notes) { Write-Output $Note }
        if ($UseSl) { Write-Output 'Next: open a new terminal and run sl.exe login --update-only --human once, in your own terminal.' }
    }
    finally {
        foreach ($Peer in $PeerStages) { if ($Peer.Stage) { Remove-Item -LiteralPath $Peer.Stage -Force -ErrorAction SilentlyContinue } }
        if ($RecordStage) { Remove-Item -LiteralPath $RecordStage -Force -ErrorAction SilentlyContinue }
        if ($Stage -and (Test-Path -LiteralPath $Stage)) { Remove-Item -LiteralPath $Stage -Force }
        if (Test-Path -LiteralPath $Tmp) { Remove-Item -LiteralPath $Tmp -Recurse -Force }
    }
} @args
