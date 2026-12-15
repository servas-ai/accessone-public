# Installation

On Linux and macOS the CLI is `sl`. `synclogin` and `access` point to the same
installation, so existing scripts keep working. The installer never replaces a
different program named `sl` (for example Debian's `sl` package): if one comes
first in your `PATH`, keep using `synclogin`, and the CLI prints `synclogin` in
its hints. On Windows the CLI is `sl.exe` as well (since v0.17.0), with
`synclogin.exe` and `access.exe` as hard links to it; in PowerShell type
`sl.exe`, because plain `sl` is PowerShell's `Set-Location` alias. Existing
`ACCESSONE_*` variables, credentials and state paths are unchanged.

On macOS the installer verifies the signature with OpenSSL 3. The system
`openssl` (LibreSSL) cannot do that: install it once with `brew install openssl@3`;
the installer finds Homebrew's copy by itself.

`v0.16.0` is the first release that installs `sl` on macOS, `v0.15.0` the first on Linux. `v0.10.1` was the first signed `synclogin` release. Do not run unsigned draft binaries.

## Upgrading from access

`access update` in v0.9.x or older only accepts `access-*` assets and therefore
cannot switch to the renamed `synclogin-*` assets. Run the installer once more
with explicit replacement; it verifies the signed release, installs `synclogin`
and keeps `access` as a transition alias:

```sh
curl -fsSL https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.sh | sh -s -- --version v0.10.1 --replace
```

```powershell
$env:ACCESS_VERSION = 'v0.10.1'; $env:ACCESS_REPLACE = '1'
irm https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.ps1 | iex
```

Credentials and state are kept. Afterwards `synclogin update` works as before.
On Windows the installer requires OpenSSL 3 on `PATH` (for example the
"Win64 OpenSSL Light" package); a fresh Windows 11 does not ship it.

## Platforms

| Operating system | Architecture | Release asset |
| --- | --- | --- |
| Linux | x86-64 | `synclogin-linux-amd64` |
| Linux | ARM64 | `synclogin-linux-arm64` |
| macOS | Intel | `synclogin-darwin-amd64` |
| macOS | Apple silicon | `synclogin-darwin-arm64` |
| Windows | x86-64 | `sl-windows-amd64.exe` (identical copy `synclogin-windows-amd64.exe`) |

A binary being available for a platform does not establish that every feature is
supported there. Protected unattended enrollment requires the separately installed
Linux broker. The existing agent credential store is validated on Linux; do not
assume equivalent credential isolation on Windows or macOS.

## Terminal installers

Prerequisites: OpenSSL 3 on PATH for Ed25519 verification, plus `curl` and
standard Unix utilities on Linux/macOS. On macOS, install `openssl@3` with
Homebrew and add its `bin` directory to PATH. Windows requires PowerShell 5.1+
and OpenSSL 3 on PATH. The installer stops if verification is unavailable.

Once the signed release is public, install on Linux or macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.sh | sh
synclogin version
```

On Windows PowerShell:

```powershell
irm https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.ps1 | iex
sl.exe version   # or: synclogin version
```

The expected initial version is `v0.10.1`. POSIX options include `--version`,
`--bin-dir` and explicit `--replace`; `ACCESS_VERSION` may select the version.
For PowerShell, use `ACCESS_VERSION`, `ACCESS_INSTALL_DIR` and explicit
`ACCESS_REPLACE=1`. The default Windows location is
`%LOCALAPPDATA%\Programs\access\sl.exe`; reopen the terminal for PATH.
Linux/macOS install `~/.local/bin/synclogin` and create an `access` symlink.
Windows keeps `Programs\access` as its default directory and installs `sl.exe`
with `synclogin.exe` and `access.exe` as hard links to it (releases before v0.17.0:
`synclogin.exe` and `access.exe`). An existing `synclogin.exe` installation gains
`sl.exe` on its first start after the automatic update. A different program named
`sl.exe` is never replaced. Developer Mode and extra link privileges are not required.
Existing targets are never overwritten without the replacement option.
The installers do not execute the downloaded binary. Follow the installer output for the
installation directory and PATH. Review a downloaded installer before executing
it if your organization's policy requires that. No GitHub account is needed.

## Verification

The installer must authenticate the exact bytes of `SHA256SUMS` against the
pinned Ed25519 [public key](../keys/README.md), then compare the binary's SHA-256
against that authenticated file and verify the signed `VERSION` equals the requested release. A missing signature, unknown key or checksum
mismatch must stop installation. Never bypass verification to resolve a failed
install. The signature is Base64 of raw Ed25519 bytes, not OpenPGP.

Managed devices may require platform code signing under their own policy. These
terminal releases have no Windows Authenticode certificate or Apple notarization.
Consult your administrator if execution is blocked; do not disable device policy.

## Updates and login

`synclogin update` uses authenticated `https://cli.servas.ai` distribution. It needs
the separate `servas-cli` project role `cli-user`. An AccessOne agent session is
not a ZITADEL update credential. The human uses `synclogin login --update-only --human`; an agent never runs it.
See [configuration](configuration.md) for the explicit agent token-file path
and `ACCESSONE_NO_AUTO_UPDATE=1` background-disable setting.

The installer provides only the client. It does not provision tenant membership,
roles, a Linux enrollment broker or human sign-in configuration. Your AccessOne
administrator supplies those setup details. Continue with [usage](usage.md).

Windows custom installation directories must be beneath `LOCALAPPDATA`. Existing
directory ancestors and targets must have a trusted owner and allow writes only
to the current user, SYSTEM or Administrators; shared writable paths are refused.
The private staged binary is hashed again before the atomic installation.
