# Changelog

## v0.2.0 — prepared, awaiting signed publication

- Human-only application list/show/import, configuration, roles and disable/enable.
- Explicit login eligibility and portal selection from the app register.
- Exact callback review before enabling imported clients. Import does not enable them.
- Tool-server identities use the separate JWT service-registration workflow;
  the legacy `apps add --type machine` path is not a tool-server onboarding path.

Signed publication and personal acceptance remain pending. See [applications](docs/apps.md).

## v0.1.0 — prepared, awaiting signed publication

- Public terminal distribution of the `access` CLI for Linux amd64/arm64,
  macOS amd64/arm64 and Windows amd64.
- Versioned client builds and Ed25519-signed SHA-256 release verification.
- Authenticated clidist updates, explicit update/rollback and managed agent skill.
- Human login, agent enrollment, identity, requests and administration guides.

These entries describe the prepared release scope. They do not assert that
operator signing, public publication or production update acceptance is complete.
