# Examples

These commands require a signed published CLI and an authorized account.
Replace the public ID examples with values supplied by your administrator.
Never paste secrets into a shell command or support report.

## Human terminal

```sh
access login --human
access requests
access show req_FULL_REQUEST_ID
# After inspecting this exact operation and its arguments:
access approve req_FULL_REQUEST_ID --for 1h --uses 1
```

Agents never run this human flow or make the decision.

## Enrolled agent terminal

After an operator provisions the Linux broker:

```sh
access agents enroll --json
# Relay the public URL and code. The human confirms with their passkey.
access whoami --json
access status --json
access sdk pull --json
access sdk run -- node script.mjs
```

Generated SDK scripts are still subject to tool permission checks. On approval
required, relay the trusted decision fields and stop. After the human confirms
the decision, retry the original operation with the same idempotency key.

## Recovering an update

```sh
access version --json
access update
# Explicit recovery only, when a previous verified binary is available:
access update --rollback
```
