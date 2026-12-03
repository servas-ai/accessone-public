# Security

## Release trust

Public binaries are free to download. Tool access still requires the appropriate
identity, tenant membership and permissions. This repository contains no source
code or signing private key. The operator signs the exact `SHA256SUMS` bytes with
the common clidist Ed25519 release key; installers and updates must verify that
signature and the selected artifact's SHA-256 before execution. See [keys](../keys/README.md).

Public content and binary strings are checked for internal hosts, private and
Tailnet addresses, local paths and credential patterns before publication.
A scan is a release check, not a claim that every possible secret format is
recognized. Never include credentials or customer data in reports.

## Identity and decisions

An agent acts for one human in one tenant. The tool server authorizes each
operation using synclog.in. An agent cannot approve its own request or use its
human's token as a substitute. Requested tenant IDs and reported labels never
grant membership. Unknown or unavailable authorization fails closed.

Human approvals bind the full operation arguments and a bounded decision window.
An approval is permission for the original tool retry, not an execution event.
Preserve the original idempotency key; on `outcome_unknown`, inspect state before
retrying an effect. A denial says `Nothing was executed.`

## Credentials and enrollment

The Linux root broker protects enrolled agent private keys from the agent UID.
A root operator provisions it; the CLI installer does not. Agents share an
identity when they share an OS UID. No human/agent isolation is promised within
one account. Human approval credentials should remain on the human's separate
computer or OS account. Never print credential files or supply tokens on the
command line.

Revocation stops future token issuance and is checked by normal authorization.
Do not infer that already running processes, sockets or tasks have stopped.
Already issued tokens have their documented finite lifetime and enforcement
boundaries. `logout --local` is not remote revocation.

## Platform and availability limits

The protected enrollment broker is Linux-only. Credential isolation for the
existing agent store is validated on Linux; Windows/macOS availability of a
compiled CLI is not equivalent cross-platform security acceptance. Managed
execution policies may require platform signatures unavailable in these
terminal releases; do not bypass those policies.

The initial public `v0.1.0` release and update acceptance remain pending until
the release operator signs and publishes the release and completes acceptance.
Report vulnerabilities privately through [servas.ai](https://servas.ai), as
specified in [SECURITY.md](../SECURITY.md).
