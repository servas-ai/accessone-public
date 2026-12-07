# Usage

Read the contract and installed commands first:

```sh
synclogin version --json
synclogin guide
synclogin --help
```

## Humans

Use your own computer or OS account. Obtain your tenant and public OIDC client
configuration from your administrator, as described in [configuration](configuration.md).

```sh
synclogin login --human
synclogin requests
synclogin show req_FULL_REQUEST_ID
```

Open only the link from the login you initiated yourself. The human login can
approve requests; do not use an agent-relayed human login. Inspect the exact
request, arguments, tool and tenant before deciding:

```sh
synclogin approve req_FULL_REQUEST_ID --for 2h --uses 1
synclogin deny req_FULL_REQUEST_ID
synclogin revoke req_FULL_REQUEST_ID
```

A decision window binds all normalized arguments and lasts at most eight hours.
Approval does not execute a tool operation. The original agent retries its original
operation with the same idempotency key after the human has decided.

## Agents

After an operator provisions the protected Linux broker:

```sh
synclogin agents enroll --json
synclogin whoami --json
synclogin status --json
```

Relay the returned verification URL and public code to the sponsoring human.
Only the human confirms. Enrollment does not grant administrator authority.
A missing broker fails closed; never replace it with a readable private key.

For a temporary interactive agent session, the separate Device Flow is available:

```sh
synclogin login --json
```

It exits promptly with `auth_required` and public confirmation fields. After the
human confirms, repeat the same login command to finish. An agent never starts
`synclogin login --human` or uses the human's stored token.

```sh
synclogin wait req_FULL_REQUEST_ID --json
synclogin quota show tenant/tnt_YOUR_TENANT tool.resource.measure --json
synclogin sdk pull --json
synclogin sdk run -- node script.mjs
```

`wait` reads a request; it executes nothing. `quota show` lets an agent inspect
its own allowed quota path. SDK pull exposes the permitted tools; generated
scripts remain subject to the same tool checks and human approval gates.

## Administration

The human administrator can manage reviewed capabilities, tenant/team membership
and quotas with `synclogin caps`, `tenants`, `teams`, `members`, `quota`, `secrets`
and `clients`. Read each command's `--help`; visibility and mutation authority are
checked by the server. Agents relay human administration commands to the human.
Never place secret values in command-line arguments.

See [applications](apps.md) for the human-only app register introduced in the
prepared v0.10.1 candidate, including exact callback review and import limits.

## Updates

```sh
synclogin update
synclogin update --rollback
```

The updater checks release integrity before replacement and does not automatically
downgrade. Rollback is an explicit recovery operation for an available previous
verified binary. Version `dev` is reserved for development builds and does not
self-update. See [configuration](configuration.md) for disabling background checks.
