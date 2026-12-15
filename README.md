<p align="center"><img src="assets/cover.png" alt="AccessOne — one access for humans and agents" width="100%"></p>

<h1 align="center">AccessOne · synclogin</h1>
<p align="center"><strong>Human-backed access and approval for people and AI agents.</strong></p>
<p align="center">
<img alt="Release status: awaiting first signed release" src="https://img.shields.io/badge/status-awaiting%20signed%20release-d99b28">
<img alt="Clients: Linux, macOS, Windows" src="https://img.shields.io/badge/clients-Linux%20%7C%20macOS%20%7C%20Windows-0aa2c0">
<img alt="License: proprietary binaries" src="https://img.shields.io/badge/license-proprietary%20binaries-555">
<a href="docs/agents.md"><img alt="Agent documentation" src="https://img.shields.io/badge/agent%20docs-Claude%20Code%20%7C%20Codex-111"></a>
</p>
<p align="center"><a href="docs/installation.md">Install</a> · <a href="docs/admin-handbook.md">Admin handbook</a> · <a href="docs/usage.md">Usage</a> · <a href="docs/agents.md">Agents</a> · <a href="docs/configuration.md">Configuration</a> · <a href="docs/security.md">Security</a> · <a href="docs/troubleshooting.md">Troubleshooting</a></p>

AccessOne connects a human's identity, an agent acting on their behalf and the
permissions for a tool operation. The `synclogin` CLI signs people in, enrolls agents,
shows identity and access requests, and lets authorized humans decide requests.
Your account, tenant membership and granted roles determine what you can do.
Downloading a binary does not grant access.

The current signed release is `v0.16.0`. On Linux and macOS it installs the program `sl`; `synclogin` and `access` stay available and run the same installation. `v0.10.1` was the first release of the renamed `synclogin` CLI.
Upgrading from an `access` release (v0.9.x or older): see [installation](docs/installation.md#upgrading-from-access).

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

## Install from your terminal

Linux and macOS:

```sh
curl -fsSL https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.sh | sh -s -- --version v0.17.0
sl version   # or: synclogin version
```

Windows PowerShell:

```powershell
$env:ACCESS_VERSION = 'v0.17.0'
irm https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.ps1 | iex
sl.exe version   # or: synclogin version
```

The installers must verify the Ed25519 signature over `SHA256SUMS` and the
selected binary's SHA-256 before installing it. See [installation](docs/installation.md)
for prerequisites, platform limits and the [verification key](keys/README.md).

## Sign in

A human runs this in their own terminal after receiving their tenant and public
client configuration from their administrator:

```sh
synclogin login --human
synclogin requests
```

An agent with a provisioned Linux broker starts enrollment:

```sh
synclogin agents enroll --json
synclogin whoami --json
```

The agent relays the enrollment link and public code to its sponsoring human.
The human confirms with a passkey. Agents never run `synclogin login --human`,
read human credentials or approve their own requests. See [agents](docs/agents.md).

## Commands and documentation

| Guide | Purpose |
| --- | --- |
| [Installation](docs/installation.md) | Signed terminal installation and supported assets |
| [Administrator handbook](docs/admin-handbook.md) | Run AccessOne from the CLI: approvals, apps, quotas, secrets, troubleshooting |
| [Usage](docs/usage.md) | Login, requests, decisions and agent operations |
| [Applications](docs/apps.md) | Human app-register administration and exact callback approval |
| [Agents](docs/agents.md) | Enrollment, response handling and trust boundaries |
| [Configuration](docs/configuration.md) | Tenant, credential storage and update settings |
| [Security](docs/security.md) | Roles, verification, revocation and platform limits |
| [Troubleshooting](docs/troubleshooting.md) | Authentication, denial and update failures |
| [Agent skill](skills/access/SKILL.md) | Rules to install into an agent harness |
| [Workspace snippet](skills/AGENTS.snippet.md) | Short instructions for an AGENTS.md |
| [Examples](examples/README.md) | Human and agent command examples |
| [Release notes](release-notes/README.md) | Availability and release acceptance status |

Run `synclogin guide` and `synclogin --help` for the installed version's contract.
The updater uses `https://cli.servas.ai`, a separate ZITADEL login in project
`servas-cli` with role `cli-user`, and the pinned release key. Public installation
from this repository requires no private repository access or VPN.

This repository distributes compiled releases, documentation, skills and public
keys. It does not distribute product source code or signing secrets.
See [LICENSE](LICENSE) and [SECURITY.md](SECURITY.md).

Copyright © 2026 servas.ai. All rights reserved.
