# Sign-in reference: built-in accounts, LDAP, OpenID Connect and roles

The detailed reference for the monitor's own sign-in. The
[System Manual, Chapter 7](../manual/07-security.md#sign-in) summarises it; the staged
procedure for turning LDAP on is [`ad-auth-rollout.md`](../rollout/ad-auth-rollout.md).

## Web UI Authentication

**Every deployment requires sign-in.** There is no open mode and no setting that restores one. What changes between deployments is only *who proves the identity* — and each source has exactly one on-switch:

- **Neither `AUTH_LDAP_URL` nor `AUTH_OIDC_ISSUER_URL` set** — **built-in accounts**, held by the monitor itself. Nothing needs to be set: a new monitor prints a one-time setup code in its log, and whoever holds it creates the first Admin. See [Built-in accounts](#built-in-accounts). This is the default.
- **`AUTH_LDAP_URL` set** — a directory: users type a username and password, the app binds to the directory, and membership of a gating group grants entry. See [Configuration (LDAP)](#configuration-ldap). An existing LDAP deployment **needs no new variable** on this build.
- **`AUTH_OIDC_ISSUER_URL` set** — an OpenID Connect provider: users click "Sign in with …", authenticate at the provider, and are sent back with a verified identity. See [OpenID Connect](#openid-connect).

**Setting both refuses to start.** One deployment has one front door; the startup message names both variables and asks you to remove whichever does not apply. Swapping one source for another is fine, but user records are keyed to their identity source, so users re-provisioned through another source return as Viewers (see [How OIDC sign-in works](#how-oidc-sign-in-works)). Under a directory or OpenID Connect, built-in **Admins** keep working as break-glass access — see [Break-glass Admins under a directory](#break-glass-admins-under-a-directory).

`/ui/*`, `/api/users/*` and every change require a signed-in session. The routes Skylar One polls answer a session or a deployment API token, and the API's other reads answer a session or a *Read* token ([API tokens](#api-tokens)). The health check, the sign-in pages and their stylesheet stay reachable without either.

Upgrading from a release that ran without sign-in is covered in [System Manual › 6. Operating › Upgrading to built-in accounts](../manual/06-operating.md#upgrading-to-built-in-accounts).

Turning LDAP on for the first time in a customer environment is a staged exercise with prerequisites only their directory team can supply — follow [`docs/rollout/ad-auth-rollout.md`](../rollout/ad-auth-rollout.md) rather than improvising it. That document covers the LDAP method only; OpenID Connect is documented here.

The identity source only ever *proves who someone is*. It never decides what they may do — see [Roles](#roles) below.

**Sign-in does not touch the SL1 contract.** Skylar One never signs in as a person. The five routes it polls — `GET /api/results/latest`, `GET /api/monitor/status`, `GET /api/slos/latest`, `GET /api/endpoints/latest` and `GET /api/runs/:id/screenshot` — answer a session or a deployment API token, so changing the identity source never changes what Skylar One needs. A monitor installed new requires a token on them; one upgraded from a release before API tokens answers them without one until an Admin turns on **Require API tokens** ([API tokens](#api-tokens)). The results route's whole-run row names a failed run's likely cause, its fixed detail code and the host it concerns, so that host is readable by whoever can read the route; never a path, query, port, IP address or page text ([System Manual › 7. Security › What is exposed, and to whom](../manual/07-security.md#what-is-exposed-and-to-whom)). `/api/health` stays open — it is the container's `HEALTHCHECK`, and gating it would make Docker restart a healthy container. The only other paths that need neither a session nor a token are sign-in plumbing: `/login`, `/logout`, `/setup`, under a directory or OpenID Connect `/login/local` (break-glass), and under OpenID Connect `/login/oidc` and `/login/oidc/callback` — each exists to create the session and so cannot require one. The failure **trace** download (`GET /api/runs/:id/trace`) is deliberately *not* among them, and no token reaches it: a trace holds what the test typed and what the target returned, unredacted, so it needs an Operator session; a Viewer sees the control disabled, with a note saying who can download it. After rolling back to a pre-trace image, delete `data/traces/` by hand: an older build neither serves nor cleans it. Restricting the machine-consumed paths by source address is a separate, network-layer control in `nginx/nginx.conf`; note that the `debug` compose service serves port 8000 directly and bypasses nginx entirely, so it is not a protected posture — it binds to `127.0.0.1` unless `DEBUG_BIND_ADDRESS` widens it.

### Built-in accounts

Usernames and passwords held by the monitor, hashed with Argon2id (OWASP's parameters) in its own database. No email server is involved and none is needed: an Admin hands a new user their first password out of band.

#### Claiming a new monitor

A monitor with built-in accounts and no enabled built-in Admin is in **setup**: every page redirects to `/setup`, API calls answer `401 {"error": "Setup required", "next": "/setup"}`, and monitoring and SL1 collection run as normal. At start-up — and whenever setup recurs — the monitor prints a boxed message to its log:

```bash
docker compose logs monitor        # podman compose … logs monitor, or podman logs <monitor-container>
```

```
  SETUP REQUIRED: CLAIM THIS MONITOR
  No Admin account exists yet, so nobody can sign in. Open /setup on this monitor in a
  browser and enter this one-time setup code:
  XXXX-XXXX-XXXX-…
```

Open `https://<host>/setup`, enter the code, choose a username (lower-case letters, digits, `.`, `_` and `-`, up to 64 characters) and a password (see [Passwords](#passwords)), and you are signed in as the first Admin.

- **The code changes every time the monitor restarts**, and stops working the moment an Admin exists by any route — the setup page, the [recovery command](#the-account-command), or a restored database. A code in an old log line is dead after a restart.
- **Until the monitor is claimed, anyone who can read its logs can claim it.** That includes anyone with `docker compose` access on the host and any log aggregator the container's output is shipped to. Claim a new monitor promptly, before its logs travel further than you intend.
- Wrong codes are throttled like sign-in (below). The code is held in the monitor's memory only — never in the database, so it is not in a backup.
- Under a directory or OpenID Connect a monitor is never in setup: directory users sign in whether or not a built-in Admin exists.

#### Managing users

Admins manage accounts on the **Users** page (`/ui/admin/users`):

- **Create** (built-in accounts only): a username and a role. The monitor generates a **temporary password** and shows it **once**, with a Copy button. Give it to the person out of band. It expires after **24 hours**, and they must choose their own password at first sign-in before reaching any other page. An Admin never chooses another person's password.
- **Reset** (built-in accounts only): a new temporary password, under the same rules. It also re-enables the account and lifts a sign-in suspension, and it ends every session the account holds.
- **Disable / Enable**: disabling ends the account's sessions on their next request and refuses sign-in until it is enabled again. It works for every kind of account, and for a directory or SSO user it is **the** revocation.
- **Delete**: removes the record. A deleted built-in account is gone. **Deleting a directory or SSO user only removes the record** — while their directory still admits them they can sign in again, as a Viewer. Disable them instead.
- **Role**: Viewer, Operator or Admin.

Every change — role, reset, disable, enable, delete — **takes effect on that person's next request**, not at their next sign-in: the role and the account's state are read from the database on every request. Nobody can disable, delete, demote or reset themselves, and **the last Admin who can sign in cannot be disabled, deleted or demoted**. Every account event is recorded with who did it and to whom, and that history is never removed by data retention.

#### Passwords

- **At least 15 characters**; up to 256 bytes accepted, so a long passphrase always fits.
- **No composition rules** — nothing requires a digit or a symbol. A few unrelated words make a good password.
- **Not a common password**: it is checked against a bundled list of passwords seen in breaches.
- **Not mostly your username or the product's name** (`synthetic`, `monitor`, `sciencelogic`, `skylar`).
- **No periodic expiry.** Change it when you have reason to.

Every reason a password is refused is listed at once, beside the field.

#### Changing your own password

A signed-in built-in user changes their password from **Change password** beside *Sign out* in the top bar (`/account/password`): the current password, then the new one twice. Every other browser signed in to that account is signed out; the one you used carries on. Directory and SSO users have no password here and do not see the link.

#### Throttling and failed sign-ins

Two layers:

- **Per source**: each sign-in form — `/login`, `/login/local`, `/setup` and `/account/password` — accepts **10 attempts a minute** from one client address. Behind the bundled nginx the client is the address nginx saw (see `TRUSTED_PROXY_ADDRS` in [System Manual › 8. Reference](../manual/08-reference.md#core)).
- **Per username**: after **100 consecutive failed passwords** for one built-in account, sign-in for that username is suspended for **15 minutes** from the last failure, from every address. The count is kept in the database, so a restart does not clear it. A successful sign-in clears the count, and so does a reset. **A browser that has signed in to that account successfully before is not suspended**: a successful sign-in leaves a signed, 90-day *known-device* cookie, so someone guessing at `admin` cannot lock out the Admins who already use the monitor.

Every refusal — unknown username, wrong password, disabled account, suspended username, throttled address — shows the same page, *Invalid username or password*, with a line saying repeated failures block sign-in temporarily and a reference to quote (see [Diagnosing a failed sign-in](#diagnosing-a-failed-sign-in)). The one exception is an expired temporary password, which says so — but only after the password itself was right.

#### Break-glass Admins under a directory

With `AUTH_LDAP_URL` or `AUTH_OIDC_ISSUER_URL` set, people sign in through the directory or provider. Built-in accounts with the **Admin** role keep working as **break-glass** access for when the directory is unreachable, or when nobody signing in through it is an Admin here:

- The sign-in page shows the directory's form or button first, and below it a collapsed **Sign in with a built-in account (administrators only)** form. It is always shown, whether or not a built-in Admin exists.
- Only built-in **Admins** can sign in this way. A built-in Viewer or Operator cannot, and demoting a built-in Admin under a directory ends their session.
- **No new built-in account can be created from the web UI under a directory**, and resetting or enabling *any* built-in account, or raising one's role, is refused there too: reset and enable are done with the [account command](#the-account-command) from a shell on the host, and a break-glass Admin is created there rather than promoted. Otherwise a directory Admin could set a break-glass password they know — even by demoting the account, resetting it and promoting it back — and keep Admin access after leaving the directory. Disabling, deleting and demoting one stay on the Users page — they only take access away.
- Every break-glass sign-in is logged at `warn` and recorded. The **Access** page (System › Access, Admin only) shows the break-glass sign-ins and account changes of the last 30 days, and the Access card on the **Status** page warns everyone when no break-glass Admin exists.

A directory deployment should create one break-glass Admin and keep its password where your team keeps emergency credentials:

```bash
docker compose exec monitor node dist/cli/accounts.js create-admin breakglass
```

If the directory configuration is later removed, the monitor falls back to built-in accounts: built-in users sign in, directory users cannot (their records and roles persist).

### Configuration (LDAP)

This section and its subsections cover the directory method. Every variable below lives in `.env`. Setting `AUTH_LDAP_URL` is what switches the identity source from built-in accounts to the directory; each variable marked **required** must then also be set. The OpenID Connect method has its own table under [OpenID Connect](#openid-connect).

| Variable | Required | Description |
|---|---|---|
| `AUTH_LDAP_URL` | — | The on-switch. LDAP(S) URL of a domain controller, e.g. `ldaps://dc01.corp.example:636`. Unset → built-in accounts. Prefer `ldaps://`: both the service-account and the user password cross this connection |
| `AUTH_LDAP_BIND_DN` | yes | Service account used to *search* the directory before any user password is checked. SL1's LDAP/AD editor calls this the **Read Credential**. Read access only — this app never writes to AD |
| `AUTH_LDAP_BIND_PASSWORD` | yes | Password for that service account |
| `AUTH_LDAP_SEARCH_BASE` | yes | Subtree the user search starts from. Narrow it to the OU holding user accounts rather than the domain root |
| `AUTH_LDAP_GATING_GROUP_DN` | yes | The single group that grants entry. Non-members are refused and **no local record is created** for them |
| `AUTH_SESSION_KEY` | no | Key that encrypts the session cookie. Unset, the monitor generates one into `session.key` beside the database. See [Session key](#session-key) |
| `AUTH_LDAP_SEARCH_FILTER` | no | Filter used to find the user, in SL1's own placeholder syntax: `%u` = what the user typed, `%e` = the full email address. Unset, a working AD default matches an enabled account by either `sAMAccountName` or `userPrincipalName`. Override only if your directory keys users differently. A template containing neither `%u` nor `%e` fails at startup — it could not identify a specific user |
| `AUTH_LDAP_USERNAME_SUFFIX` | no | Appended to a bare username so people type `jdoe` rather than `jdoe@corp.example`. Mirrors SL1's **User Name Suffix**. Unset, users authenticate with exactly what they type |
| `AUTH_LDAP_ID_ATTR` | no | Attribute holding the stable user key. Default `objectGUID` (AD). Use `entryUUID` on OpenLDAP / OUD / 389DS. **Must be unique and must survive a rename** — roles hang off it. See [Non-AD directories](#non-active-directory-directories) |
| `AUTH_LDAP_MEMBERSHIP_MODE` | no | How the directory records group membership: `nested-chain` (default, AD), `group-member`, or `user-attribute`. An unrecognised value stops startup |
| `AUTH_LDAP_MEMBERSHIP_ATTR` | no | Attribute carrying membership. Defaults to `member` for `group-member` and `memberOf` for `user-attribute`. OUD and OpenDJ use `ismemberof` |
| `AUTH_LDAP_TLS_CA` | no | PEM bundle trusted for the directory's certificate, for an internal CA. Adds a trust anchor; it does **not** disable verification. A path that cannot be read, or is not PEM, stops startup |
| `AUTH_BOOTSTRAP_ADMINS` | no | Directory and SSO usernames granted Admin instead of the default Viewer — `sAMAccountName` under LDAP, the email address under OIDC, where the address must also satisfy the verified-email requirement. Shared by both methods; ignored, with a startup warning, under built-in accounts. See [Recovering from a lost Admin](#recovering-from-a-lost-admin) |

### Non-Active-Directory directories

Everything above defaults to Active Directory's conventions, so an AD deployment
needs none of the settings in this section. A directory that is **not** AD —
Oracle Unified Directory, OpenDJ, OpenLDAP, 389 Directory Server — differs in
three places, and all three deny every login in the same unhelpful way: *"Invalid
username or password"*, which points the user at their own password when the
cause is configuration.

| What differs | Setting | Typical non-AD value |
|---|---|---|
| The stable user identifier | `AUTH_LDAP_ID_ATTR` | `entryUUID` |
| Where group membership is recorded | `AUTH_LDAP_MEMBERSHIP_MODE` | `user-attribute` or `group-member` |
| What that attribute is called | `AUTH_LDAP_MEMBERSHIP_ATTR` | `ismemberof` or `member` |

Plus `AUTH_LDAP_TLS_CA` if the directory's certificate comes from an internal CA.

**Oracle Unified Directory / OpenDJ:**

```bash
AUTH_LDAP_ID_ATTR=entryUUID
AUTH_LDAP_MEMBERSHIP_MODE=user-attribute
AUTH_LDAP_MEMBERSHIP_ATTR=ismemberof
AUTH_LDAP_TLS_CA=/etc/ssl/certs/internal-ca.pem
```

**OpenLDAP with the `memberof` overlay enabled** — the same, but the attribute is
spelled differently:

```bash
AUTH_LDAP_MEMBERSHIP_ATTR=memberOf
```

**OpenLDAP without that overlay**, where membership lives on the group entry:

```bash
AUTH_LDAP_ID_ATTR=entryUUID
AUTH_LDAP_MEMBERSHIP_MODE=group-member
AUTH_LDAP_MEMBERSHIP_ATTR=member        # or uniqueMember, matching your schema
```

You should not need `AUTH_LDAP_SEARCH_FILTER`: setting a non-AD membership mode
also switches the default user filter to a portable one
(`(&(objectClass=inetOrgPerson)(|(uid=%u)(mail=%e)))`). Override it only if your
directory keys users differently again.

#### Two things worth knowing before you set these

**The portable filter does not check for disabled accounts.** AD's default
filter excludes them via `userAccountControl`, and there is no portable
equivalent — OpenLDAP spells it `pwdAccountLockedTime`, OUD
`ds-pwp-account-disabled`. Rather than ship a clause that silently matches
nothing, the portable default omits it. **If a disabled account must not be able
to sign in, add your directory's own attribute to `AUTH_LDAP_SEARCH_FILTER`.**
Note that a disabled account usually cannot bind at all, so this is a second line
of defence rather than the only one — but it is one AD deployments have and
others do not.

**Changing `AUTH_LDAP_ID_ATTR` later is an identity change, not a tuning knob.**
Local user records are keyed on it. Change it on a deployment that already has
users and the existing records are orphaned: everyone returns as a Viewer and
every role must be reassigned. Pick it before the first sign-in.

Related: pick an attribute the directory guarantees is unique. `cn`, `uid`,
`mail` and `dn` generally are not — `uid` is unique only within a subtree, and on
OpenLDAP only with the `unique` overlay loaded. Two entries sharing a value
become **one** local account, and the second person to sign in inherits the
first's role. Startup warns if you name one of these, but it cannot check the
directory for you.

Do **not** point `AUTH_LDAP_GATING_GROUP_DN` at a primary group such as `Domain Users` (RID 513). Active Directory omits a user's primary group from `memberOf`, so gating on one denies everybody with an error that reads as "not a member". Startup warns when it spots this. Nested groups do work — membership resolves through them.

#### Session key

The session cookie is encrypted with a 32-byte key, for every identity source. **You do not have to supply one.** With `AUTH_SESSION_KEY` unset, the monitor generates a key at first start into a file, `session.key`, beside the database (`/data/session.key` in the image, `./data/session.key` on the host), mode `0600`, and reuses it on every later start. The log says so once, when it is created.

- **It is deliberately not in the database**, so a copy of the database alone — a support copy, a migration test — cannot be used to forge a session. **A backup of the whole `/data` directory does include it**, and is therefore a secret: anyone holding both files can mint an Admin session for that monitor.
- **To sign everyone out at once**, delete `session.key` and restart the monitor. A new key is generated; every session, and every known-device cookie (see [Throttling](#throttling-and-failed-sign-ins)), stops working.
- A `session.key` that does not hold a valid key — empty or torn after a host crash, say — is moved aside to `session.key.bad-<timestamp>` and replaced with a new key, with a boxed warning in the log. The monitor starts; everyone is signed out. (A malformed `AUTH_SESSION_KEY`, which you typed, still stops start-up.)

To supply your own instead — for example to keep it in a secrets manager — set `AUTH_SESSION_KEY`, which then wins over the file. It is a **64-character hex string**:

```bash
openssl rand -hex 32
```

Anyone holding this key can mint a valid session, so treat it as a credential. Changing it signs everyone out. The value is *decoded* as hex rather than used as raw text, so a base64 string or a passphrase of the same length is rejected at startup with a message saying so. Use the command above and nothing else.

#### Partial configuration fails startup, deliberately

Everywhere else in this codebase an incomplete configuration warns and continues. Auth is the exception: if an on-switch (`AUTH_LDAP_URL` or `AUTH_OIDC_ISSUER_URL`) is set and any required variable for that method is missing or malformed, the server **refuses to start** and prints every fault at once. Setting both on-switches is refused the same way, and so is a malformed `AUTH_SESSION_KEY`.

This is intentional. Warning and continuing would leave the operator who set the on-switch believing in a front door that is not there. A server that will not start is loud; a misconfigured one is not.

The monitor also refuses to start on a Node.js runtime without Argon2 support (Node 24.7 or later; the published image has it), because no built-in password could be hashed or checked.

A directory that is configured but **unreachable** fails closed: sign-in through it is refused with an explicit "directory is unavailable" message rather than falling back to anything. Built-in break-glass Admins can still sign in. Monitoring itself is unaffected — the scheduler keeps running tests through a directory outage.

#### `AUTH_DISABLED` is retired

`AUTH_DISABLED` used to run the monitor without sign-in. It no longer does anything: a monitor with it set **starts with sign-in as normal**, ignores the variable, and prints a boxed warning naming the recovery command. Remove it from `.env` to silence the warning. If you set it because you are locked out, use [the account command](#the-account-command) instead.

Rolling back to a release older than built-in accounts is the one place it still matters — see [System Manual › 6. Operating › Upgrading to built-in accounts](../manual/06-operating.md#upgrading-to-built-in-accounts).

#### The startup directory probe

When the method is LDAP, the server checks the directory just after it starts listening: it binds as the service account and confirms the gating group DN resolves. The result is logged either way.

The probe **warns and the server keeps running**. A domain controller restarting during a deploy window should not take monitoring down with it, and a failed probe changes no behavior — sign-in was going to fail regardless. It exists so the failure is visible at deploy time rather than at the first user's login attempt.

It distinguishes three faults that otherwise look identical to a user:

| Probe result | What it means | Where to look |
|---|---|---|
| `could not reach <url>` | No answer at all — DNS, refused connection, TLS, or timeout | `AUTH_LDAP_URL`, network reachability from the container, TLS trust for `ldaps://` |
| `rejected the service account` | The directory answered and refused the bind | `AUTH_LDAP_BIND_DN`, `AUTH_LDAP_BIND_PASSWORD`. A rotated service-account password is the usual cause |
| `gating group ... returned no entry` | Bound successfully, but the group DN did not resolve | `AUTH_LDAP_GATING_GROUP_DN` first, then the service account's read rights — a group it cannot read is indistinguishable from one that does not exist |
| `carries no "member" attribute` | The group resolved, but the configured membership strategy cannot read an answer from it | `AUTH_LDAP_MEMBERSHIP_MODE`. If membership is recorded on user entries rather than on the group, use `user-attribute`. Again, may also be a permissions problem |
| `no usable <attribute>` in the log, every login refused | `AUTH_LDAP_ID_ATTR` names an attribute this directory does not populate | Pick the directory's own stable identifier — `entryUUID` outside AD |
| `self-signed certificate in certificate chain` | The directory's certificate is issued by a CA this container does not trust | `AUTH_LDAP_TLS_CA`. Do **not** use `NODE_TLS_REJECT_UNAUTHORIZED=0` |

What the probe **cannot** tell you is whether the gating group names the right *audience*. A group that exists but covers the wrong people resolves perfectly and still denies every ordinary user. Confirm that with whoever administers the directory before enabling.

#### Diagnosing a failed sign-in

Every failed sign-in shows the user a short reference, e.g. `Reference: K3F9QA`, and logs the same reference alongside the real reason:

```bash
docker compose logs monitor | grep K3F9QA
```

The message the user sees is deliberately identical for a wrong password, an unknown account, a disabled or suspended account, a throttled address, and a valid directory user outside the gating group — distinguishing them would confirm that an account exists and that its password was correct. The reference carries no information itself; it exists so one string quoted by a user leads straight to the log line that names the real cause.

The internal reasons under LDAP are `invalid-credentials`, `not-a-member`, `invalid-input`, and directory-unreachable errors. The OpenID Connect vocabulary is different and is listed under [Diagnosing a failed OIDC sign-in](#diagnosing-a-failed-oidc-sign-in).

A person whose session ends because an Admin disabled, deleted or reset their account lands on the sign-in page with *Your session ended — please sign in again*, the same sentence whatever the cause.

#### Recovering from a lockout

Keyed on the symptom as it actually presents, since the cause is rarely what it looks like:

| Symptom | Likely cause | Resolution |
|---|---|---|
| Every page redirects to `/setup` | Built-in accounts and no enabled built-in Admin: a new monitor, or the last Admin was deleted out of band | Read the setup code from `docker compose logs monitor` and claim it — see [Claiming a new monitor](#claiming-a-new-monitor) |
| A built-in user has forgotten their password | — | An Admin resets it on the Users page. If they were the only Admin, use [the account command](#the-account-command) |
| A built-in user keeps failing with the right password | 100 consecutive failures suspended the username for 15 minutes — someone is guessing at it | Wait, sign in from a browser that has signed in to that account before, or reset it. Grep the reference to see the cause |
| "Your temporary password has expired" | More than 24 hours since it was issued | An Admin resets it again |
| Container will not start; log says both on-switches are set | `AUTH_LDAP_URL` and `AUTH_OIDC_ISSUER_URL` are both present | Remove whichever method this deployment does not use |
| Container will not start; log names missing variables | Partial configuration | Set the named variables. This check is deliberate — see above |
| Container will not start; log names `AUTH_SESSION_KEY` or `session.key` | Key is not 64 hex characters | Regenerate with `openssl rand -hex 32`, or delete `session.key` to have one generated |
| Container will not start; log says the runtime has no Argon2 | Node older than 24.7 | Use the published image |
| Log shows a boxed **AUTH_DISABLED IS IGNORED** | A leftover `AUTH_DISABLED` | Remove it from `.env`; it no longer does anything |
| **Every** directory user sees "Invalid username or password" | Wrong gating group DN, or a service account that cannot read it | Check the startup probe output. If the probe passed, confirm the group covers the intended audience. A break-glass Admin can still sign in |
| **One** user sees it, others sign in fine | Genuinely wrong password, disabled or suspended account, or not in the group | Grep the reference from their screen |
| "The directory is unavailable" on the login page | Directory unreachable, or service-account bind rejected | Check the probe output for which of the two. Break-glass Admins sign in with the built-in form below it |
| Users sign in but everything is read-only | They are Viewers — the default tier | An Admin promotes them; see [Roles](#roles) |
| Nobody can administer anything | No Admin who can sign in exists, or nobody knows their password | [Recovering from a lost Admin](#recovering-from-a-lost-admin) |

Throughout every one of these, **monitoring keeps running**. The scheduler, Playwright runs, and SL1 collection do not depend on the directory or on anyone being signed in. A lockout is an access problem, not an outage — and the way out is always a command on the host, never switching sign-in off.

### OpenID Connect

The second authentication method. Users are sent to an OpenID Connect identity provider, authenticate there, and come back with a verified identity; from the session onward nothing differs from an LDAP deployment — the same gate, the same tiers, the same Users page. The implementation is provider-agnostic (it uses the provider's discovery document), and it has been run against Salesforce (see [Salesforce](#salesforce)). A site with a directory can stay on LDAP; nothing in this section applies to an LDAP deployment, which needs no new variable.

Every variable below lives in `.env`. Setting `AUTH_OIDC_ISSUER_URL` is what switches the identity source to the provider; each variable marked **required** must then also be set. `AUTH_LDAP_URL` must be unset — setting both refuses to start.

| Variable | Required | Description |
|---|---|---|
| `AUTH_OIDC_ISSUER_URL` | — | The on-switch. The provider's **issuer**, not its discovery URL: the app fetches `<issuer>/.well-known/openid-configuration` itself and refuses a document whose `issuer` differs. Must be `https://`. For Salesforce this is the My Domain host, e.g. `https://acme.my.salesforce.com`. **Changing it later changes every user's identity key** — see below |
| `AUTH_OIDC_CLIENT_ID` | yes | The client (consumer) ID the provider issued for *this* application |
| `AUTH_OIDC_CLIENT_SECRET` | yes | Its secret. Read exactly as written — not trimmed — so a secret that ends in a space survives |
| `AUTH_OIDC_REDIRECT_URI` | yes | Where the provider sends the browser back: `https://<public host>/login/oidc/callback`. Must byte-match the value registered at the provider, must be `https://`, and may carry no query string or fragment. It is used verbatim in both legs of the flow and is **never derived from the request's `Host` header**. Startup warns if the host is a bare IP address, because some providers (Salesforce among them) refuse to register one |
| `AUTH_SESSION_KEY` | no | Same key and same rule as under LDAP, generated into `session.key` when unset — see [Session key](#session-key). It also encrypts the short-lived login-transaction cookie |
| `AUTH_OIDC_SCOPES` | no | Space- or comma-separated. Default `openid email profile`. Must include `openid` (without it the provider issues no ID token) and, in practice, `email` (without it there is no username to store). Case is preserved |
| `AUTH_OIDC_DISPLAY_NAME` | no | What the login page calls the provider: the button reads "Sign in with *name*". Default `single sign-on` |
| `AUTH_OIDC_REQUIRE_VERIFIED_EMAIL` | no | Default `true`: the provider must report `email_verified: true` or the login is denied. Only `true`/`1`/`yes` and `false`/`0`/`no` are accepted; anything else stops startup. `false` warns at startup — see [The verified-email requirement](#the-verified-email-requirement) |
| `AUTH_OIDC_ALLOWED_DOMAINS` | no | Comma- or space-separated email domains, compared case-insensitively on the part after the last `@`. Unset means no restriction. Cheap defence in depth: it keeps someone who can authenticate at the provider but is outside your organisation from landing as a Viewer |
| `AUTH_BOOTSTRAP_ADMINS` | no | Shared with LDAP. Under OIDC the entries are **email addresses** — see [`AUTH_BOOTSTRAP_ADMINS` under OIDC](#auth_bootstrap_admins-under-oidc) |

`AUTH_LDAP_*` variables are ignored under this method, and `AUTH_LDAP_TLS_CA` has no OIDC counterpart — see [Private certificate authorities](#private-certificate-authorities).

#### How OIDC sign-in works

The login page shows one link, "Sign in with *name*", to `GET /login/oidc`. That route builds an authorization request (authorization-code flow with PKCE, plus `state` and `nonce`, on every login), stores what it needs to check the answer in an encrypted cookie scoped to the callback path, and redirects the browser to the provider. The provider authenticates the user and sends them back to `GET /login/oidc/callback`, which exchanges the code for tokens over a server-to-server call, verifies the ID token (issuer, audience, expiry, nonce, and the **signature** against the provider's published keys), fetches the user's profile from the provider's UserInfo endpoint, applies the email checks below, and only then issues the session — through the same code path an LDAP login uses.

**Identity is keyed on `oidc:<issuer>:<sub>`**, stored in the same `ad_guid` column an LDAP user's `objectGUID` occupies, both halves exactly as the provider sent them. `sub` is the provider's opaque, stable subject identifier; it is *not* the email, because an email can be reassigned and keying on it would hand a departed user's role to whoever inherits their address. The issuer is part of the key because `sub` is only unique within one issuer. **That makes the issuer a keying decision:** if a deployment discovered against `login.salesforce.com` on day one and moved to the My Domain host later, every user would return as a brand-new Viewer with their roles orphaned on the old rows. Pick the issuer before the first sign-in, and treat changing it as a re-provisioning exercise. The startup probe logs the discovered issuer at every boot so drift is visible.

**The username is the email address**, taken from UserInfo. It is what the Users page shows, what the log lines carry, and what `AUTH_BOOTSTRAP_ADMINS` matches. Every first login lands as a **Viewer**; roles are assigned in the app and never read from provider claims or groups — the same rule as LDAP (see [Roles](#roles)).

Directory and SSO users have no password held here. Under OIDC the app never sees the user's password at all; only [break-glass Admins](#break-glass-admins-under-a-directory) sign in with a password the monitor checks.

#### The verified-email requirement

By default a login is denied unless the provider reports the email as verified — specifically, a JSON `true` in the `email_verified` claim. An absent claim counts as unverified. The email is the username and the username is what the bootstrap list promotes, so accepting an address the provider has not verified would let anyone who can set their own address at the provider set it to an Admin's.

**Salesforce can report `email_verified: false` for a real employee.** It does not force verification when an account is created, so a legitimate colleague can be denied with a reference that resolves to `email-unverified`. That is the requirement working as designed. The remedies are to have the address verified at Salesforce (the right fix) or to set `AUTH_OIDC_REQUIRE_VERIFIED_EMAIL=false`, which relaxes the check **for everyone**, warns at startup, and means an unverified address is now enough to match `AUTH_BOOTSTRAP_ADMINS`. Prefer the first.

The opt-out exists for providers that never emit the claim at all: **Entra ID does not**, so an Entra deployment must set it to `false` or every login is denied. A missing email still denies under the opt-out — there is nothing to store as the username.

#### `AUTH_BOOTSTRAP_ADMINS` under OIDC

The rule is the LDAP one with the username swapped: the list holds **email addresses**, compared case-insensitively against the address the provider returned, and it is re-applied on **every** login, so it remains a way back when the last Admin is gone (the other is [the account command](#the-account-command)). It never bypasses the verified-email requirement: a listed address that arrives unverified is denied like anyone else, and the log line for that denial ends in `(listed in AUTH_BOOTSTRAP_ADMINS)` so "I am on the admin list and cannot get in" is one grep rather than a puzzle.

```bash
AUTH_BOOTSTRAP_ADMINS=jdoe@corp.example
```

#### Sessions, sign-out, and the ten-minute login window

A started login must complete within **ten minutes**. The state the callback checks against lives in an encrypted cookie that expires then; a callback arriving after that is refused as `transaction-missing`, and clicking the sign-in link again is the recovery. One login may be in flight per browser: starting a second one (another tab, say) replaces the first, and the first tab's callback fails as `state-mismatch`. Both are ordinary — retry from the login page.

The app's own session is unchanged from LDAP: eight hours, cleared by sign-out. **Signing out here does not sign out at the provider.** Under single sign-on the user still holds a session at Salesforce, so their next "Sign in with …" completes instantly without a prompt. That is SSO working as designed, not a gap; provider-side logout is deliberately not wired, because on a provider that supports it, it would sign the person out of their mail and CRM for having left a monitoring dashboard.

**Deprovisioning at the provider takes effect at the next login**, not mid-session — a user deactivated at Salesforce keeps whatever session they hold until it expires or they sign out, up to eight hours. The immediate revocation is local: **disable** them on the Users page, which ends their session on its next request. Deleting their record is not a revocation — while the provider still admits them, they sign in again as a Viewer. Deleting `session.key` (or changing `AUTH_SESSION_KEY`) and restarting signs everyone out.

#### Salesforce

What a Salesforce deployment needs, learned the expensive way on an earlier Salesforce integration:

- **Issuer: the My Domain host**, e.g. `https://acme.my.salesforce.com`. `login.salesforce.com` also publishes a discovery document, but with a different issuer — and the issuer is in every user's key (above).
- **A Connected App for this application**, with OAuth scopes `openid`, `email` and `profile`. Another application's client ID and secret are not reusable.
- **The callback URL registered on the Connected App is `<public base>/login/oidc/callback`**, and `AUTH_OIDC_REDIRECT_URI` must match it byte for byte — scheme, host, port, path, no trailing slash unless registered with one. A mismatch is refused at the code exchange (`exchange-rejected` in the log) with a provider message that names nothing configurable. Ask whether an IP-address host is accepted before registering; if not, the deployment needs a DNS name and a certificate for it.
- **"Require PKCE" may be on or off.** The app always sends PKCE, so the checkbox changes nothing here.
- **Standard claims are served from UserInfo**, which the app always calls; the "Include Standard Claims" checkbox on the Connected App is not required.
- **`email_verified` can be `false` for a real employee** — see [The verified-email requirement](#the-verified-email-requirement).
- **The `debug` compose service cannot complete a login**: it serves plain HTTP on port 8000, and the redirect URI must be `https://`.

#### Calling the users API by hand

An OIDC identity key contains `:` and `/` (`oidc:https://acme.my.salesforce.com:https://login.salesforce.com/id/00D…/005…`). The Users page already percent-encodes it; when calling `PATCH /api/users/:guid/role` from a script or `curl`, **percent-encode the key** (`encodeURIComponent` in JavaScript, `--data-urlencode` or `jq -sRr @uri` in a shell). A raw key is split into path segments and answers 404.

#### The startup OIDC probe

When the method is OIDC, the server runs discovery against the issuer just after it starts listening and logs the result. Like the directory probe, it **warns and the server keeps running**: sign-in was going to fail regardless, and a provider outage inside a deploy window should not take monitoring down with it.

| Probe result | What it means | Where to look |
|---|---|---|
| discovery ok, issuer logged | The provider answered and its document's `issuer` equals `AUTH_OIDC_ISSUER_URL` | Check the logged issuer is the one you intend to key users on — My Domain, not `login.salesforce.com` |
| unreachable, with the host and error class | No usable answer — DNS, refused connection, TLS, timeout, or a non-JSON response such as a proxy error page | `AUTH_OIDC_ISSUER_URL`, outbound reachability from the container, TLS trust (see below) |
| `response_types_supported does not include "code"` | The provider does not advertise the authorization-code flow | The provider's configuration; this app supports no other flow |
| `code_challenge_methods_supported does not include "S256"` | The provider does not advertise PKCE, which is sent on every login | Usually informational; logins will tell you whether it is refused |
| `claims_supported does not include "email"` | Every login will be denied as `email-missing` | The provider's scopes and claims configuration |
| `claims_supported does not include "email_verified"` | Every login will be denied as `email-unverified` under the default | This is the early Entra ID warning; the message names `AUTH_OIDC_REQUIRE_VERIFIED_EMAIL` |
| `end_session_endpoint is not advertised` | Informational: provider-side logout is unavailable, and sign-out clears the local session only | Nothing — that is the documented behaviour either way |

**Discovery failing at boot does not stop the container.** The result is not cached as a failure: the next sign-in attempt retries discovery, and until it succeeds the login page shows "The identity provider is unavailable, so sign-in is temporarily disabled" with a reference. When the provider recovers, the next login succeeds without a restart. `/api/health` reports nothing about the provider — it is an unauthenticated endpoint, and an outage is visible at the login page within seconds anyway.

#### Private certificate authorities

The provider is reached over Node's default trust store, so a public provider (Salesforce, Entra ID, Okta) needs nothing. For an on-premises provider with an internally issued certificate (Keycloak, ADFS), mount the CA bundle and set `NODE_EXTRA_CA_CERTS=/path/to/ca.pem` on the container. **Never** set `NODE_TLS_REJECT_UNAUTHORIZED=0`: it disables certificate checking for every outbound TLS connection in the process, CyberArk included. There is deliberately no `AUTH_OIDC_TLS_CA` mirror of the LDAP knob yet.

#### Diagnosing a failed OIDC sign-in

Every failed sign-in shows the same page — "Sign-in failed." with a reference — whatever the cause, and logs the reference with the real reason as `oidc login denied: <reason>`. Grep the reference as under LDAP. The reasons:

| Reason | What happened | What to check |
|---|---|---|
| `transaction-missing` | The callback arrived with no usable login-transaction cookie: it expired (ten minutes), the callback URL was bookmarked or replayed, it was opened in a different browser than the one that started, or the page was reached by the Back button after a completed login. No provider call is made | Retry from the login page. If *every* user hits it, the cookie is not reaching the callback: with `NODE_ENV=production` it is marked `Secure`, and a browser will not send it to a callback reached over plain HTTP — the callback must be reached through nginx on 443 |
| `state-mismatch` | The callback's `state` did not match the pending transaction — usually a second sign-in was started in another tab, or a callback arrived with no `state` at all | Retry from the login page |
| `idp-error` | The provider returned an error (`access_denied`, `temporarily_unavailable`, `server_error`, …); the code and description are in the log line | The Connected App's user assignment for `access_denied`; the provider's status page for the outage codes |
| `exchange-rejected` | The provider refused to exchange the code; the log carries the HTTP status and the provider's error code | `AUTH_OIDC_CLIENT_SECRET`, then `AUTH_OIDC_REDIRECT_URI` against what is registered. A reused code (a replayed callback) also lands here |
| `token-invalid` | The ID token failed a check — issuer, audience, expiry, nonce, or signature — or its `sub`/`iss` were malformed, or UserInfo rejected the access token. The log names which | `AUTH_OIDC_ISSUER_URL` (My Domain vs `login.salesforce.com`), `AUTH_OIDC_CLIENT_ID` for an audience failure, the host's clock for an expiry failure |
| `subject-mismatch` | UserInfo returned a different `sub` than the ID token | A provider fault; nothing on this side |
| `email-missing` | UserInfo carried no email | `AUTH_OIDC_SCOPES` includes `email`, and the Connected App grants that scope |
| `email-unverified` | `email_verified` was absent or not `true`; the log says which, and carries the email | Verify the address at the provider, or the opt-out — see [The verified-email requirement](#the-verified-email-requirement) |
| `domain-denied` | The email's domain is not in `AUTH_OIDC_ALLOWED_DOMAINS`; the log carries the email | The allowlist, or whether this person should be signing in at all |

Two things are logged that the page never shows: on `email-unverified` and `domain-denied` the line carries the email, and when that email is in `AUTH_BOOTSTRAP_ADMINS` the line ends in `(listed in AUTH_BOOTSTRAP_ADMINS)`.

A separate page, "The identity provider is unavailable…", is a 503 rather than a denial: discovery, the code exchange, or UserInfo could not be reached. The log line reads `identity provider unreachable` with the host and error class; the user did nothing wrong and should retry.

The request log never carries the callback's query string, so `code=` and `state=` are not in `docker compose logs`; nor is the client secret, any token, or a cookie value.

### Roles

Three tiers, ordered Viewer < Operator < Admin. A built-in account gets the role chosen when it is created; a directory or SSO user starts as a **Viewer** on first successful sign-in.

| Tier | Can |
|---|---|
| **Viewer** | Read everything — dashboard, test detail, run history, screenshots — except failure traces, which they see listed but cannot download |
| **Operator** | Everything a Viewer can, plus *operational* actions on existing tests (toggling `ignore_https_errors`, triggering a run, setting a test's documentation link), downloading failure traces, and *organising* the monitoring: creating, renaming and moving tests between Applications, deleting an Application with no tests, setting a test's Application, setting the default and per-test performance targets, and creating, editing and deleting SLOs |
| **Admin** | Everything an Operator can, plus *definitional* changes — schedules, groups, registering, uploading and renaming tests, deleting an Application that still has tests, and managing users and roles — every System page but Status, and building and downloading a support bundle |

The line between Operator and Admin is **operational vs. definitional**. Acting on a test as it is defined, or organising tests into Applications and targets, is operational and belongs to Operator; changing what a test *is*, or changing who may do what, is definitional and belongs to Admin.

Every tier check is enforced **server-side on the route**. Hiding a control in the UI is presentation only; calling a privileged route directly as an insufficient role is refused with a 403.

#### Roles are assigned in the app, not at the identity source

This mirrors ScienceLogic Skylar One's **User Policy** pattern: the identity source authenticates, the application authorizes.

AD's entire job here is to answer two questions — is this password correct, and is this person in the gating group. An OpenID Connect provider's job is to say who this is (issuer plus subject) and what their verified email is. Neither carries per-role groups and neither needs them; nothing is read from provider claims. Tiers live in this application's database and are assigned by an Admin on the Users page. Nothing about adding, promoting, or demoting a user requires a change at the directory or the provider.

Consequences worth knowing:

- A user who loses gating-group membership, or is deactivated at the provider, can no longer sign in, but their local record and assigned role persist. Restoring their access restores their tier.
- **A role change takes effect on the user's next request**, not at their next sign-in: the role is read from the database on every request, never from the cookie. A demoted Admin loses Admin on their next click.
- A renamed AD user keeps their role: records are keyed on the immutable `objectGUID`, not on the username. An OIDC user whose email changes keeps theirs too: records are keyed on `oidc:<issuer>:<sub>`, and the Users page simply shows the new address after their next login. Built-in usernames cannot be renamed.
- **Sessions last eight hours from sign-in**, absolute. **Signing out clears only the browser you sign out of**; there is no "sign out everywhere" button. To end one person's sessions, an Admin disables or resets their account; to end everyone's, delete `session.key` and restart (see [Session key](#session-key)).

### Recovering from a lost Admin

If the last Admin has been demoted, has left, or nobody knows their password, nobody can manage users — those routes are Admin-only. Two guardrails make this rare: nobody can change their own role, disable or delete themselves, and **the last Admin who can sign in** cannot be demoted, disabled or deleted. When it happens anyway, the way back is a command run on the host, whatever the identity source:

```bash
# A new built-in Admin, with a temporary password printed once:
docker compose exec monitor node dist/cli/accounts.js create-admin rescue

# Or a new temporary password for an existing built-in account (also enables it):
docker compose exec monitor node dist/cli/accounts.js reset alice
```

Sign in with the printed temporary password, choose your own, and fix whatever went wrong on the Users page. Under a directory, the new account is a break-glass Admin and signs in through the built-in form.

Under a directory or OpenID Connect there is a second way: **`AUTH_BOOTSTRAP_ADMINS`**, re-evaluated on every sign-in, not only the first. Add the person's username — the `sAMAccountName` under LDAP, the email address under OIDC — restart, and have them sign in; they are promoted to Admin on that sign-in, and the promotion is logged:

```bash
AUTH_BOOTSTRAP_ADMINS=jdoe               # LDAP
AUTH_BOOTSTRAP_ADMINS=jdoe@corp.example  # OIDC
```

The list holds **usernames only, never passwords**, and grants nothing to someone who cannot already authenticate — against AD and pass the gating group, or at the identity provider with a verified email. A disabled account is not promoted. It applies only to directory and SSO identities: under built-in accounts it does nothing, and startup warns if it is set. Under OIDC the list never bypasses the verified-email requirement; see [`AUTH_BOOTSTRAP_ADMINS` under OIDC](#auth_bootstrap_admins-under-oidc).

#### The account command

`node dist/cli/accounts.js`, run inside the monitor container, manages built-in accounts without the web UI. It is the lockout recovery path; there is no setting that switches sign-in off.

```bash
docker compose exec monitor node dist/cli/accounts.js <command> [username]
# Podman bundle:
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml exec monitor node dist/cli/accounts.js <command> [username]
```

| Command | Does |
|---|---|
| `create-admin <username>` | Creates a built-in Admin with a temporary password (24 hours, must be changed at first sign-in). Works under every identity source — under a directory it is how a break-glass Admin is made. If the name is taken, it says so and suggests `reset` |
| `reset <username>` | A new temporary password for a built-in account. Also enables it, clears its failed sign-ins (lifting a suspension), and ends its sessions |
| `enable <username>` | Enables a disabled built-in account; it signs in with its existing password |
| `list-admins` | Lists built-in Admins with their state and last sign-in, and counts directory/SSO Admins |
| `help` | Usage |

- **The temporary password is printed once, to the terminal**, and nowhere else — not to the container log. Hand it over out of band.
- Every change is recorded in the account history with the actor `cli`, and a reset ends every session the account holds.
- `reset` and `enable` act on built-in accounts only; a directory or SSO user is enabled from the Users page, and their password lives in the directory.
- It **refuses to run as root** (it would leave root-owned database files the monitor cannot write); `docker compose exec` runs as the image's `node` user, so this only bites with `-u root`.
- It **never migrates the database**. It refuses a database whose schema version differs from its own build's — run it from the same image as the running monitor — and refuses a missing database rather than creating one. It reads `DB_PATH` like the monitor.
- Signing everyone out is not a command: delete `session.key` and restart.

### User-management API

The Users page is built on these routes, all Admin except `me`; [`docs/api.md`](../api.md) has the full reference, including request bodies and status codes.

| Route | Tier | Purpose |
|---|---|---|
| `GET /api/users` | Admin | Every known user with `ad_guid`, `username`, `role`, `kind`, `state`, `disabled`, `must_change_password`, `temp_password_expires_at`, `created_at`, `last_sign_in_at` |
| `GET /api/users/audit` | Admin | The account history, newest first, paged with `before`/`limit` |
| `POST /api/users` | Admin | Create a built-in account; returns its temporary password once |
| `PATCH /api/users/:guid/role` | Admin | Set a role. Takes effect on that user's next request |
| `POST /api/users/:guid/reset-password` | Admin | New temporary password for a built-in account |
| `POST /api/users/:guid/disable`, `…/enable` | Admin | Disable or enable any account |
| `DELETE /api/users/:guid` | Admin | Delete an account's record |
| `GET /api/users/me` | Viewer | The signed-in user's own `guid`, `username`, `role`, `kind` and `must_change_password`; answers during a forced password change |

`:guid` is the `ad_guid` value from `GET /api/users` — `local:<username>` for a built-in account, bare hex for an AD `objectGUID`, `oidc:<issuer>:<sub>` for an OIDC user. **Percent-encode it**: an OIDC key contains `:` and `/`, and sent raw it is split into path segments and answers 404. The account actions (`POST`, `DELETE`) accept only `Content-Type: application/json` with a JSON object body (`{}` when there are no fields). Promoting a user from a browser already signed in as an Admin:

```javascript
await fetch(`/api/users/${encodeURIComponent(adGuid)}/role`, {
  method: 'PATCH',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ role: 'operator' }),
});
```

`last_sign_in_at` is worth watching. Directory records persist after a user loses directory access, so the list accumulates people who can no longer sign in and shows no other outward sign of it.

### Support bundle API

The Support page's *Support bundle* section (System › Support) is built on these routes, all Admin. None is exempt from sign-in: a caller with no session is refused, and an Operator or Viewer gets a 403. What a bundle holds is in the [Support scripts reference](support-scripts.md#the-support-bundle).

| Route | Tier | Purpose |
|---|---|---|
| `POST /api/support-bundles` | Admin | Start a build. Body `{}`, or `{"hideNames": true, "maskHosts": true}`. Answers `202` with the job's `id`, or `409` while another build is running. Three starts per Admin per hour. Recorded in the account history |
| `GET /api/support-bundles/:id` | Admin | The build's state (`building`, `ready`, `failed` or `expired`), its progress, a failed build's message, and when a ready archive expires. Reads only |
| `POST /api/support-bundles/:id/download` | Admin | The archive, as an attachment. Body `{}`. A `POST`, not a `GET`, because every download is recorded in the account history. Twenty downloads per Admin per hour |

Both `POST` routes accept only `Content-Type: application/json` with a JSON object body, as the account actions do.

### API tokens

A deployment API token lets a machine read the monitor's API without a session: Skylar One's collectors, a dashboard, or a script. Tokens belong to the deployment, not to a person, so a token keeps working when the Admin who made it is disabled, demoted or deleted. **A token is not a user.** It never sets a signed-in user, so every route that checks a tier refuses it, and it can never make a change.

**Managing tokens.** An Admin creates and revokes tokens in the **API tokens** section of the **Access** page (System › Access, `/ui/system/access`); Operators and Viewers do not see it. Each token has:

- a **name**, 1 to 80 characters, unique among the tokens not revoked (ignoring case), saying who or what uses it;
- a **reach**, *Skylar One polling* or *Read* (below);
- an **expiry**: never, 90 days, a year, or a chosen date, which means the end of that day in UTC.

The token is shown **once**, in the response that creates it, and is never logged. The monitor stores only a SHA-256 hash of its secret. A lost token cannot be shown again: revoke it and create another. Revoking takes effect on the token's next call and cannot be undone. Creating a token, revoking one, and turning the requirement on or off are recorded in the account history as *API token created*, *API token revoked*, *API tokens required* and *API tokens no longer required*, with the Admin who did it. The routes are in [`docs/api.md`](../api.md#api-tokens--admin).

**The format** is `smk_<id>_<secret>`: a row id and 43 characters of a 256-bit random secret. The fixed prefix lets secret scanners and the support bundle recognise one; the bundle removes any value of that shape from every file. Ids are never reused.

**Sending one.** Either way works on every route a token reaches:

- `Authorization: Bearer smk_…`
- HTTP Basic, with the token as the **password**. The username is ignored, but must not be empty for Skylar One: its HTTP step sends Basic only when both the username and the password are set. This is how Skylar One sends it, from the Basic/Snippet credential aligned to the monitor's devices ([System Manual › 4](../manual/04-connecting-skylar-one.md#step-2-point-a-credential-at-the-monitor)).

Only a value starting `smk_` counts as a token. Any other Bearer value or Basic password counts as no token at all, so a credential holding an old password behaves as one holding nothing. A token is read only on `/api/*`: on a page it is ignored, and the request is treated as not signed in. A request with a valid session is the session's, and any token it carries is not read.

**Reaches.**

| Reach | Routes (`GET` and `HEAD` only) |
|---|---|
| **Skylar One polling** | `/api/results/latest`, `/api/monitor/status`, `/api/slos/latest`, `/api/endpoints/latest`, `/api/runs/:runId/screenshot` |
| **Read** | Those five, and every other API read a Viewer can make: `/api/runs/latest`, `/api/tests`, `/api/tests/:name`, `/api/tests/:name/status`, `/api/tests/:name/runs`, `/api/tests/:name/runs/:runId/steps`, `/api/tests/:name/export.csv`, `/api/logs`, `/api/slos/report.csv` |

No reach includes failure traces, which can hold captured credentials, any page under `/ui`, or any Operator or Admin route. Give each consumer its own token, with the narrower reach where it will do.

**Requiring tokens.** The **Require API tokens** setting on the Access page decides who the five polling routes answer:

- **Off:** they answer anyone who can reach the monitor, as releases before API tokens did. Each call answered without a token is counted. A call that does present a token is still checked, and refused if the token fails, so a wrong token in Skylar One shows up before the switch is turned on.
- **On:** they answer only a signed-in session or a token whose reach includes them.

A monitor whose database is first created on a release with API tokens starts with the setting **on**. A monitor upgraded from an earlier release starts with it **off**, and nothing changes for Skylar One until an Admin turns it on. The *Skylar One API* row on the Skylar One page warns while it is off, and `/api/monitor/status` reports it as `api_tokens_required`. The confirmation for turning it on states how many calls were answered without a token since the instance started. While the monitor is in setup, the polling routes follow the setting in the same way. The other `/api/*` routes need a session or a token whatever the setting. The order to move a monitor across without a gap in collection is in [System Manual › 4 › Moving an existing monitor to API tokens](../manual/04-connecting-skylar-one.md#moving-an-existing-monitor-to-api-tokens).

**Refusals.** A refused call answers JSON with a stable `reason`:

| Status | `reason` | When |
|---|---|---|
| `401` | `no_token` | A polling route, tokens are required, and there is neither a session nor a token |
| `401` | `unknown_token` | A value starting `smk_` that matches no token: malformed, a wrong secret, or an id with no row |
| `401` | `revoked` | The token's secret matched, and it has been revoked |
| `401` | `expired` | The token's secret matched, and its expiry has passed |
| `403` | `outside_reach` | A valid token, on a route or method its reach does not include |

```json
{ "error": "An API token is required", "reason": "no_token" }
```

*Revoked* and *expired* are given only when the secret matched, so a refusal never confirms that a guessed id exists. No refusal sends `WWW-Authenticate`, so a browser never prompts for, stores or resends a password. A call with no token to any other `/api/*` route gets the session gate's answer, unchanged: `401 {"error": "Authentication required"}`, or `401 {"error": "Setup required", "next": "/setup"}` while the monitor is in setup.

**Rate limits.** A call with a valid token is counted in that token's own bucket, so a collector polling many devices from one address and a script at the same address never spend each other's limit. The polling routes allow 600 calls a minute and the other routes 100. A call with no valid token, including a revoked, expired or forged one, is counted against its source address.

**What the Access page shows**, to Admins:

- The tokens: name, reach, who created each and when, expiry, state, and **last used**.
- *Refused calls*: grouped by reason and source address, with a count and the last time. A token is named only when its secret matched (revoked, expired, outside its reach); a call presenting an unknown token is shown by its source alone.
- While tokens are not required, the count of calls answered without a token, with the last one's time and address.
- An *API token expiry* row when an active token expires within 14 days.

**Last use, refusals and the tokenless count are kept in memory**, and start again when the monitor restarts; the page says since when. A poll is a `GET`, and recording each one in the database would make a read write. Workers serve none of these routes, so on a control plane the control plane's page holds them all.
