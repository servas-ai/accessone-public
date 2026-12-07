# Administrator handbook

Run AccessOne from the `synclogin` CLI, front to back. Short, task by task.
Examples use `synclogin` v0.10.1. Check yours with `synclogin version`.

Rules that never change:

- Admin commands are **human only**. An agent never runs them and never
  uses your token. If an agent needs one, it tells you the command; you run it.
- Always use **full IDs** (`req_...`, `agt_...`, `usr_...`, `team_...`,
  `tnt_...`, `svc_...`, APP registry IDs). Names, emails and short IDs are
  not keys. List/show gives you the full ID.
- Add `--json` when you want to copy values or script.
- Nothing here creates identity-provider accounts or deletes things (see
  [What the CLI cannot do](#what-the-cli-cannot-do)).

## 1. Setup and human login

Install (pick the signed release explicitly):

```sh
curl -fsSL https://raw.githubusercontent.com/servas-ai/accessone-public/main/install.sh | sh -s -- --version v0.10.1
synclogin version
```

Put your settings in one private file and load it from your shell profile.
Example: `~/.config/accessone/human.env`, loaded with
`source ~/.config/accessone/human.env` (for example from `~/.zshrc`):

```sh
export ACCESSONE_URL='https://access.servas.ai'
export ACCESSONE_TENANT='tnt_YOUR_TENANT'
export ACCESSONE_ZITADEL_DEVICE_CLIENT_ID='YOUR_PUBLIC_CLIENT_ID'
export ACCESSONE_ZITADEL_PROJECT_ID='YOUR_PUBLIC_PROJECT_ID'
export ACCESSONE_HUMAN_TOKEN_FILE="$HOME/.config/accessone-human/token"
```

Public IDs identify configuration; they grant nothing. Do not put tokens in
this file. Do not share it into agent sessions.

Log in, in **your own terminal**:

```sh
synclogin login --human     # open the shown link yourself, confirm
synclogin whoami            # who am I, which tenant
synclogin status
```

The human token is short-lived and has no refresh token. When it expires
(`auth_required`), run `synclogin login --human` again. The token lives in the file
named by `ACCESSONE_HUMAN_TOKEN_FILE` (mode 0600). Keep it in a separate OS
account from your agents. See [configuration](configuration.md).

Select another tenant for one command with `--tenant tnt_ID`.

## 2. Daily tasks

### 2.1 Approve or deny a request

An agent asks; you decide. Always look at the exact request first.

```sh
synclogin requests                       # list (filter: --state STATE)
synclogin show req_FULL_ID               # tool, arguments, tenant, agent
synclogin approve req_FULL_ID            # once (default)
synclogin approve req_FULL_ID --for 2h --uses 5   # time window, max 5 uses
synclogin deny req_FULL_ID
synclogin revoke req_FULL_ID             # take an approval back
```

- `--once` is the default. A window is at most 8 hours.
- A decision binds all arguments, resource, person, agent, service and tenant.
  Other arguments need a new request.
- Approving does not run anything. The agent retries its original operation
  with the same idempotency key.
- `synclogin wait req_ID` is for agents; it only reads state.

### 2.2 List and revoke agents

```sh
synclogin agents list                    # all agents of the tenant
synclogin agents revoke agt_FULL_ID      # stops this agent
```

Revoke is immediate for new calls. Re-enrolling is a new enrollment you confirm
with a passkey (`synclogin agents enroll` runs on the agent's machine).

### 2.3 List and revoke MCP clients (ChatGPT, Claude, ...)

```sh
synclogin clients list
synclogin clients revoke CLIENT_ID
```

Revoking stops token refresh at once and every MCP request on its next call.

### 2.4 Applications (login clients)

Needs the human platform administrator. Types: `web`, `native`, `device`,
`machine`. Web and native need at least one redirect URI. Prefer `web`,
`native`, `device`; `machine` is legacy (client secret). Tool servers use the
separate service-identity path, not `apps add --type machine`.

```sh
synclogin apps list                      # --limit up to 1000, follow --cursor
synclogin apps show APP                  # APP = registry ID, not the name

# add (web: HTTPS redirects only)
synclogin apps add example --type web \
  --redirect https://example.test/callback \
  --post-logout https://example.test/signed-out \
  --roles reader,writer --json

# add native: loopback HTTP or reverse-DNS scheme redirect
synclogin apps add my-cli --type native --redirect http://127.0.0.1:18007/callback

# update: a supplied list REPLACES the old list; omit a flag to keep it
synclogin apps update APP --redirect https://example.test/new-callback --revision N
synclogin apps update APP --display-name 'Example' --login-enabled=true

synclogin apps disable APP               # no new logins (existing tokens live on)
synclogin apps enable APP
synclogin apps rotate-secret APP         # new secret, shown ONCE
synclogin apps import                    # read existing ZITADEL apps; changes nothing
synclogin apps reconcile APP             # inspect a pending/stuck operation
```

Rules:

- Redirects are exact. No wildcards, no credentials, no fragments.
- `add` and `rotate-secret` print a client secret **once**, also with `--json`.
  Capture it into a private file or secret store. Never paste it into chat or
  tickets. `show` cannot get it again.
- Imported apps are **not** login-enabled. Compare client ID and the complete
  callback list with what you approved, then `update --login-enabled=true`.
- `--portal=true` marks the portal app. Only for a verified, approved app.
- Roles: `synclogin apps roles list|add|remove APP --roles ...` and
  `roles assign|revoke APP --roles ROLE --subject usr_ID`. `roles remove`
  needs `--confirm`.
- `reconcile APP --accept-current --confirm` adopts the current provider state
  after you checked it. It never repeats the original change.
- Lost reply or exit 88? Run `apps show APP` first, then decide. Do not blindly
  repeat.

Details: [applications](apps.md).

### 2.5 Quotas

Quota paths (the "level"):

| Level | Path |
| --- | --- |
| Tenant | `tenant/tnt_ID` |
| Team | `tenant/tnt_ID/team/team_ID` |
| User | `tenant/tnt_ID/user/usr_ID` |
| Agent | `tenant/tnt_ID/agent/agt_ID` |
| Default for new users | `tenant/tnt_ID/default-user` |
| Default for new agents | `tenant/tnt_ID/default-agent` |

```sh
synclogin quota show tenant/tnt_ID                       # one level
synclogin quota show tenant/tnt_ID/user/usr_ID 'vmcli.*' # filter by budget glob
synclogin quota set  tenant/tnt_ID vmcli.vm.cores=64 vmcli.vm.count=8
synclogin quota set  tenant/tnt_ID/user/usr_ID vmcli.vm.cores=16
synclogin quota set  tenant/tnt_ID/default-agent vmcli.vm.count=2
synclogin quota unset tenant/tnt_ID/user/usr_ID vmcli.vm.cores
```

- A request is charged on every level of its path; the smallest remaining
  amount wins. Unset means unlimited on that level (parents still apply).
- Lowering a limit keeps existing resources and only blocks new reservations.
- Defaults apply only to **new** users/agents. They never rewrite existing ones.
- `null` also unsets a limit. Budget names come from approved tool manifests.
- Hitting a limit shows `quota_exceeded` (exit 87) with level, limit and usage.

### 2.6 Tenants, teams, members

```sh
synclogin tenants list
synclogin tenants show tnt_ID
synclogin tenants add ZITADEL_ORG_ID --name 'Name'   # register an existing ZITADEL org
synclogin tenants suspend tnt_ID
synclogin tenants tools enable|disable svc_ID --tenant tnt_ID

synclogin teams list
synclogin teams show team_ID
synclogin teams add 'Team name'

synclogin members list
synclogin members add usr_ID --team team_ID
synclogin members update usr_ID --team team_ID   # without --team: removes the team
synclogin members set usr_ID --title 'CTO'       # badge title, max 40 chars
synclogin members set usr_ID --clear-title
synclogin members disable usr_ID
```

- `members add` registers a person who **already** has the `access.member`
  grant in ZITADEL. It grants no role.
- A title is cosmetic only. It does not change permissions or team.
- `tenants suspend` stops a whole tenant. There is no resume command in v0.10.1;
  check `synclogin tenants --help` on your build before using it.

### 2.7 Capability review

Tool servers publish capability manifests. A change waits for you.

```sh
synclogin caps review                    # complete old/new manifests, --limit/--cursor
synclogin caps approve CAPABILITY --revision VERSION --digest sha256:HASH
synclogin caps reject  CAPABILITY --revision VERSION --digest sha256:HASH --reason 'why'
```

Copy `--revision` and `--digest` exactly from the review output. A changed or
stale proposal is refused; run `review` again. Read the **new** manifest, not
only the diff summary: tools, arguments, budgets, approval requirements.

### 2.8 Secrets

Path: `tenant/tnt_ID/service/svc_ID/name`. Values go in via stdin only, never
as arguments. There is **no read command**.

```sh
printf '%s' "$VALUE" | synclogin secrets put tenant/tnt_ID/service/svc_ID/api-key
synclogin secrets list tenant/tnt_ID/service/svc_ID      # names only
synclogin secrets grant tenant/tnt_ID/service/svc_ID/api-key --service svc_ID
synclogin secrets rm tenant/tnt_ID/service/svc_ID/api-key
```

`grant` binds the exact path to its own registered service. Prefer reading the
value from a protected file (`synclogin secrets put PATH < file`) so it does not
land in shell history.

## What the CLI cannot do

| You want | Reality | Why |
| --- | --- | --- |
| Create a user / send an invite | Do it in ZITADEL, give the `access.member` grant, then `synclogin members add` | AccessOne does not write to the identity provider |
| Delete an app, team, tenant, member, agent | Not possible. Use `apps disable`, `members disable`, `tenants suspend`, `agents revoke` | Audit trail and safe recovery; no destructive command exists |
| Read a secret back | Not possible | Secrets are write-only by design |
| Show an app secret again | Not possible; `rotate-secret` issues a new one | Shown once |
| Approve for an agent, or let an agent approve | Not possible | Server refuses agent tokens for decisions |
| Grant yourself admin | Not possible | Roles come from ZITADEL and server policy, not from the CLI |

## Troubleshooting

| Symptom | Meaning and fix |
| --- | --- |
| `auth_required` (exit 80) | Your login expired or is missing. `synclogin login --human` again in your terminal. Check `ACCESSONE_HUMAN_TOKEN_FILE` is set (`source ~/.config/accessone/human.env`) |
| `forbidden` (exit 86) | Logged in, but not allowed: wrong tenant, not platform/tenant admin, or the account is disabled. Check `synclogin whoami` and `--tenant`. Do not retry through another identity |
| `invalid_args` (exit 2) | Fix your command. Read `synclogin <cmd> --help`. Nothing was executed |
| `quota_exceeded` (exit 87) | A limit on some level is full. `synclogin quota show <path>`, then raise or free |
| `outcome_unknown` (exit 88) | The change may have happened. Inspect (`show`/`list`) before repeating |
| `accessone_unavailable` (exit 89) | Server down or recovering. Retry once after `retry_after_s`, then check the status of the service |
| HTTP 429 / "Too many requests" | Rate limit (fixed windows, for example 600 requests per minute per client address, tighter for login). Wait for the `Retry-After` time (30-60 s) and retry once. Do not loop. Limits are set by the platform administrator on the server |
| Approval page says rate limited | Same: wait one minute |
| Request already decided | `synclogin show req_ID` for its state; start a new request only if needed |
| `args_mismatch` (exit 84) | The agent retried with other arguments than approved. A new request is needed |

Exit codes 80-89 are shared by several errors. Branch on the `error` field with
`--json`.

### Update and rollback

```sh
synclogin update               # install latest signed release (kept: previous binary)
synclogin update --rollback    # go back to the previous verified binary
synclogin login --update-only --human   # separate login for downloads (role cli-user)
```

- Updates come from `https://cli.servas.ai` and are verified (SHA-256 and
  Ed25519). The update login is separate from AccessOne.
- Update returns 401: run the update login above.
- Automatic checks run at most once a day. Turn off with
  `ACCESSONE_NO_AUTO_UPDATE=1`. `dev` builds never self-update.
- After a rollback, run `synclogin version` and repeat the failing command.

## See also

[Usage](usage.md) · [Applications](apps.md) · [Agents](agents.md) ·
[Configuration](configuration.md) · [Security](security.md) ·
[Troubleshooting](troubleshooting.md)
