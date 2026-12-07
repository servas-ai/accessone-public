# Configuration

The service endpoint is `https://access.servas.ai`; sign-in uses
`https://auth.servas.ai`. An administrator provisions your tenant, membership,
project grants and client configuration. Public IDs identify configuration;
they never confer permission.

## AccessOne

| Setting | Purpose |
| --- | --- |
| `ACCESSONE_URL` or `--server` | AccessOne base URL |
| `ACCESSONE_TENANT` or `--tenant` | Acting tenant selector, not an authorization grant |
| `ACCESSONE_AGENT` | Reported agent label; labels do not prove identity |
| `ACCESSONE_CONFIG_DIR` | Agent store root; default under `$XDG_CONFIG_HOME/accessone` or `~/.config/accessone` |
| `ACCESSONE_HUMAN_TOKEN_FILE` | Absolute path of the separate human credential file |
| `ACCESSONE_ZITADEL_DEVICE_CLIENT_ID` | Administrator-supplied native public OIDC client ID for human login |
| `ACCESSONE_ZITADEL_PROJECT_ID` | Administrator-supplied AccessOne project ID for human login |
| `ACCESSONE_ZITADEL_ISSUER` | Trusted issuer; default `https://auth.servas.ai` |

A human configures their own account, for example:

```sh
export ACCESSONE_URL='https://access.servas.ai'
export ACCESSONE_TENANT='tnt_YOUR_ORGANIZATION_ID'
export ACCESSONE_ZITADEL_DEVICE_CLIENT_ID='YOUR_PUBLIC_CLIENT_ID'
export ACCESSONE_ZITADEL_PROJECT_ID='YOUR_PUBLIC_PROJECT_ID'
export ACCESSONE_HUMAN_TOKEN_FILE="$HOME/.config/accessone-human/token"
synclogin login --human
```

Human login stores a short-lived token in an owned regular 0600 file under an
owned 0700 final directory. Symlinks are refused. No human refresh token is
requested; repeat explicit human login when it expires. Keep human credentials
in a separate OS account from agents. Do not copy another person's token.

On Linux, agent state is stored under the configuration root in `agents/<agent>/`;
private directories require 0700 and files 0600. Do not print that state.
An enrolled session stores only public broker metadata. The operator configures
the broker separately; select a nondefault socket with `--broker` on supported
agent commands. See the installed help.

## Roles

| Permission | What it enables |
| --- | --- |
| AccessOne project `access.member` for the target organization | Admission to the active tenant's normal member login; no automatic administrator privilege |
| Sponsoring human and their enrolled agent | The human's permitted tool operations, subject to catalog policy, quota and approval |
| Human owner or tenant administrator | Authorized request decisions and agent management within server-enforced scope |
| Human tenant/platform administrator | Membership, quota or reviewed capability administration as permitted by the ledger |
| ZITADEL project `servas-cli`, role `cli-user` | Authenticated CLI update downloads only |
| ZITADEL project `servas-cli`, role `cli-release` | Release publication by an authorized operator; not required to use the CLI |

A role name or client setting alone is not authority. The server checks verified
identity, target tenant and the ledger on the requested operation. Agent tokens
with `act` cannot perform human decisions.

## Auto-update

The release CLI checks at most once a day in the background. Updates come from
`https://cli.servas.ai` and require the separate ZITADEL `servas-cli` login with
`cli-user`. AccessOne's agent JWT is not that update credential.
A downloaded version must pass SHA-256 and Ed25519 verification with the pinned
release key before atomic replacement. Automatic updates never downgrade.
`dev` builds never self-update. `synclogin update --rollback` explicitly restores
an available previous verified binary. Set `ACCESSONE_NO_AUTO_UPDATE=1` to disable background updates. Explicit
`synclogin update` remains available. Dirty development builds are also excluded.

A human explicitly creates the separate update login in their own terminal:

```sh
synclogin login --update-only --human
```

This uses PKCE and a loopback callback on `127.0.0.1:18007`. Open its displayed
URL manually in the human browser. Private update tokens, including a refresh
token, are stored under `~/.config/accessone/update-auth.json`; they are separate
from AccessOne agent state and the short-lived human decision token.

An agent may instead use `ACCESSONE_UPDATE_TOKEN_FILE`, an absolute path to an
owned regular 0600 file containing a short-lived clidist-audience bearer token
provisioned through its authorized credential mechanism. Never place the token
in command arguments or output, and never copy a human's token for this purpose.
When configured, the agent path fails closed; no browser or human-token fallback
occurs. An AccessOne agent JWT cannot replace a clidist token. If no appropriate
update credential is available, report `auth_required` and relay the human
update-login command; do not execute that command as an agent.

See `synclogin update --help` for the installed version's options.

An existing `~/.claude/skills/access/SKILL.md` with the managed marker is refreshed
on a subsequent invocation when its embedded contents change. Missing skills and
handwritten files without the marker are not created or overwritten.
