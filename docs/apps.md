# Applications

`synclogin apps` requires a separately signed-in human platform administrator.
Agents relay these commands to that person and never load human credentials.
Use [configuration](configuration.md) to set the service, tenant and public
client/project identifiers. Then run the commands in your own human terminal:

```sh
synclogin version --json
synclogin apps --help
synclogin login --human
synclogin apps import --json
synclogin apps list --limit 1000 --json
synclogin apps show APP --json
```

Use the exact APP registry ID returned by list/show. Follow any cursor to inspect
the complete inventory. Import reads existing provider applications and does not
change them. Imported clients are not automatically eligible for login.

Before enabling an imported client, compare its exact client ID and complete
callback list with the previously approved scope. Stop on any discrepancy;
requesting login eligibility does not authorize broader redirects. Preserve
unspecified callback and role fields by omitting those flags.

```sh
synclogin apps update APP --revision CURRENT_REVISION --login-enabled=true --json
```

Portal selection is an explicit additional choice for a previously approved web
client. Use `--portal=true` on that client's update only after verifying its
callback and intended portal role. Do not enable every imported application.
The login reader must be activated for the approved register by the service
operator before this completes a live login cutover.

```sh
synclogin apps disable APP --json
synclogin apps show APP --json
```

Disable prevents new login use; already issued sessions and tokens retain their
own revocation lifetimes. Personal Create → Login → Disable acceptance remains a
separate end-to-end check.

`add` and `rotate-secret` may display a newly issued secret once. Keep it private;
never paste it into a ticket or chat. List/show do not retrieve secrets. The
legacy `apps add --type machine` path is not the tool-server identity workflow:
it creates a client secret. Tool servers use the separately released JWT
service-identity registration path. Do not use this candidate to onboard them.

The server enforces permissions and revision checks. On an uncertain outcome,
inspect state before retrying. `reconcile` inspects pending operations; adopting
provider state is a separate explicit administrator action.
