# Troubleshooting

Run `synclogin version --json`, `synclogin --help` and `synclogin guide`. Share only public
version/platform information and redacted errors. Never share tokens, private
keys, session files, complete environment dumps or customer data.

| Symptom | Next step |
| --- | --- |
| Installer cannot find `v0.10.1` | The first signed release may not yet be published; do not substitute an unsigned draft |
| Signature or checksum failure | Stop and report the release/platform privately; never skip verification |
| `auth_required` on an agent call | Use the agent login/enrollment flow and relay the public URL and code to the human |
| `auth_required` for a human decision | The human repeats `synclogin login --human` in their own terminal |
| `forbidden` | Verify tenant selection with your administrator; do not retry through another identity or path |
| Missing enrollment broker | Ask your operator to provision the protected Linux broker; no readable-key fallback |
| Enrollment requires passkey | The sponsoring human confirms the displayed enrollment in their browser; the agent never confirms |
| Update download returns 401 | Update credentials are separate from AccessOne login; the human runs `synclogin login --update-only --human` with `cli-user`, or the agent uses its explicitly provisioned `ACCESSONE_UPDATE_TOKEN_FILE` |
| Update is skipped for `dev` | Development builds do not self-update; install a signed versioned release |
| Binary replacement is denied | Check ownership and write permissions of the installed binary; use your organization's installation process |
| Windows/macOS agent store fails | Cross-platform secure agent storage is not accepted; use the supported Linux broker setup |
| `quota_exceeded` | Report the limiting level and figures; only an authorized administrator changes limits |
| `outcome_unknown` | Inspect request/tool state before retrying; the operation may already have applied |
| `accessone_unavailable` | Retry the same command at most once after `retry_after_s`, then report the outage |

For a failed human or enrollment login, compare the displayed public code and
ensure it is the flow you initiated. Do not authenticate an unexpected human-role
login relayed by an agent. The UI warning alone is not an isolation boundary
between processes using the same OS account.

`synclogin wait` only reads request state. It never executes the pending operation.
After a confirmed human decision, retry the original tool operation using the
same arguments and idempotency key.
