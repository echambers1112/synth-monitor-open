# 7. Security

This chapter is the overview: what the monitor exposes, who can do what, and where
credentials live. The detailed configuration references are linked from each section.

## What is exposed, and to whom

```mermaid
flowchart LR
  subgraph open["No sign-in, by design"]
    H["/api/health<br/>container health check"]
    L["/login · /setup<br/>sign-in pages"]
  end
  subgraph polled["Session or API token (anyone, until tokens are required)"]
    R["/api/results/latest<br/>Skylar One step results"]
    M["/api/monitor/status<br/>Skylar One tester health"]
    SLO["/api/slos/latest · /api/endpoints/latest"]
    SS["/api/runs/:id/screenshot<br/>failure screenshots"]
  end
  subgraph read["Session, or a Read API token"]
    RD["/api/tests · /api/runs/latest<br/>/api/logs · CSV exports"]
  end
  subgraph gated["Session required, always"]
    UI["/ui/* web UI"]
    W["every change · /api/users/*"]
    TR["/api/runs/:id/trace<br/>Operator only"]
  end
  SL1[Skylar One collector] -->|polling token| polled
  SCR[Dashboards and scripts] -->|Read token| read
  ORCH[Docker / Podman] --> H
  PPL[People] --> UI
```

**The five routes Skylar One polls** (test results, tester health, SLOs, endpoints and
run screenshots) answer a signed-in person or a deployment **API token**. A monitor
installed new requires a token from the start. A monitor upgraded from a release before
API tokens answers anyone who can reach these routes, as it always did, until an Admin
turns on **Require API tokens** on the Access page; until then the *Skylar One API* row on the
Skylar One page
warns, with a count of the calls answered without a token. See
[API tokens](#api-tokens) below.

What these routes return is chosen on the assumption that someone without a session may
read it: names, durations, pass/fail, a bounded error summary, and the public link. They
return no credentials, no vault topology, and nothing that names the sign-in method. A
failed run's whole-run row also carries its likely cause: a fixed cause code, a fixed
detail code (such as `ERR_NAME_NOT_RESOLVED` or `503`) and the host the cause concerns, so
whoever can read the route can read which host a failing test was trying to reach. That
was accepted because the host is what the operator acts on. It is never a path, query,
port, IP address, locator or page text.

Since v0.28.0 the links in those events carry a test's, SLO's or endpoint's numeric id
(`/ui/t/12`) rather than its name, so the id is readable there too. It is a number that
means something only to this monitor, and the page it opens needs a session. The whole-run
row also carries the test's availability over the last 24 hours, the figure an SLO on that
test alone would show.

On a control plane, a test can run from more than one location, and then the polled routes
also carry **location display names**: in the `<test> @ <location>` device names, in the
event text (*passes from London / Outside*), and in tester health's list of locations.
That was accepted because the names are what tells an operator where a failure is, and
device names already carry them. Choose location names you are content for anyone who can
reach those paths to read. They never carry an address, a worker's name, a credential name
or a resolver.

From schema 34, for Skylar One's device tree, tester health also carries **Application
names**, the all-in-one location name an Admin sets, and on a control plane each worker's
id on the monitor with its location's name, when it last synced and the concurrency cap and
build version it last reported. Choose Application names as you would group names, which
reach Skylar One already. A worker's own name never leaves the signed-in pages.

To narrow who can reach the polled routes by address as well, nginx carries a **collector
allowlist**: the `geo $sl1_allowed` block in `nginx/nginx.conf`. It ships open. Add your
collectors' CIDRs, set `default 0`, and rebuild the nginx image. Pair this with a firewall
rule on 443. Requiring API tokens does not depend on the caller's address, so it still
holds behind a load balancer or an OpenShift route that hides it.

## API tokens

An API token lets Skylar One, a dashboard or a script read the monitor's API without
signing in. Tokens belong to the deployment, not to a person: a token keeps working when
the Admin who made it leaves.

- **Admins create and revoke them** on the **Access** page (System › Access). Each has a name, a reach
  and an expiry (never, 90 days, a year, or a date). The token is shown once, when it is
  made; the monitor keeps only a hash. Creating, revoking and requiring tokens are recorded
  in the account history.
- **Two reaches.** *Skylar One polling* reaches the five routes Skylar One polls and
  nothing else. *Read* reaches those and every other API read a Viewer can make, except
  failure traces, which can hold captured credentials.
- **A token never changes anything.** It cannot make a write, open a page, download a
  trace or reach an Operator or Admin route. It is not a user.
- **Skylar One sends it** as the password of the Basic/Snippet credential, with any
  username. The username must not be blank: Skylar One sends nothing when it is
  ([Chapter 4](04-connecting-skylar-one.md#step-2-point-a-credential-at-the-monitor)).
- **Refused calls are listed** on the Access page with the reason and the address they
  came from, because a refused Skylar One poll raises no event in Skylar One. That list, a
  token's last use and the count of calls answered without a token are kept in memory, and
  start again when the monitor restarts.
- **Moving an existing monitor to tokens** without a gap in collection is in
  [Chapter 4](04-connecting-skylar-one.md#moving-an-existing-monitor-to-api-tokens).

Full reference: [Sign-in reference › API tokens](../reference/authentication.md#api-tokens).

## Sign-in

**Every monitor requires sign-in**, and there is no setting that turns it off. Three
identity sources are available; the default needs no configuration at all:

| Identity source | On-switch | Users sign in with | Typical use |
|---|---|---|---|
| **Built-in accounts** | none: the default | A username and password held by the monitor, created by an Admin on **Users** | Trials, labs, and teams without a directory |
| **LDAP / Active Directory** | `AUTH_LDAP_URL` | Their directory username and password. Membership of one gating group grants entry | On-premises customers |
| **OpenID Connect** | `AUTH_OIDC_ISSUER_URL` | A *Sign in with …* button that redirects to the identity provider (Salesforce, Entra ID, Okta, Keycloak) | SSO environments |

Behaviours worth knowing:

- **A new monitor is claimed with a one-time code from its log**, not a default password
  ([Chapter 3](03-installing-the-monitor.md#claim-the-monitor)). The code changes on every
  restart. Until the monitor is claimed, **anyone who can read its logs can claim it**,
  including a log aggregator, so claim it promptly.
- **No default credential exists**, in the product, the image or this manual. An Admin
  creates each account with a temporary password that is shown once, expires after 24
  hours, and must be replaced at first sign-in.
- **Passwords**: at least 15 characters, no composition rules, checked against a list of
  common passwords and refused if mostly the username or the product's name. Stored only as
  an Argon2id hash.
- **Guessing is throttled** per address (10 attempts a minute on each sign-in form) and per
  account (suspended for 15 minutes after 100 consecutive failures, except from browsers
  that have signed in to it successfully before). Every failure shows the same message, so
  the page never reveals whether an account exists.
- **Under a directory or single sign-on, built-in Admins are break-glass access** for when
  the directory is down. They sign in from a collapsed form below the directory's, only
  Admins can, and they are created, reset and enabled only from the host
  ([Chapter 6](06-operating.md#if-nobody-can-sign-in-as-an-admin)). The **Access** page
  lists recent break-glass activity to Admins.
- **A partial directory or SSO configuration refuses to start**, listing everything
  missing. Setting both on-switches refuses too.
- **The identity source proves who someone is; the monitor decides what they may do.**
  Directory and SSO users start as Viewers. `AUTH_BOOTSTRAP_ADMINS` names directory or SSO
  users to promote to Admin; it does nothing for built-in accounts.
- **Lockout recovery is a command on the host**, never switching sign-in off: see
  [Chapter 6](06-operating.md#if-nobody-can-sign-in-as-an-admin). `AUTH_DISABLED` is
  retired and ignored.
- **Monitoring never depends on sign-in.** A directory or provider outage blocks people
  from the UI; an unclaimed monitor still runs its tests. Tests and Skylar One collection
  carry on: Skylar One presents an API token, never a person's sign-in.

Full reference, including non-AD directories, Salesforce specifics and diagnosing failed
sign-ins: [Sign-in reference › Web UI Authentication](../reference/authentication.md#web-ui-authentication).

## Roles

| Tier | Can |
|---|---|
| **Viewer** | Read everything (results, history, screenshots), except failure traces |
| **Operator** | Plus act on existing tests: run now, pause, TLS toggle, documentation link, and download traces |
| **Admin** | Plus change what tests *are* (drafts and Go live, uploading, schedules, settings, deleting) and who may do what (roles) |

Controls a tier cannot use are not shown. Every action is also enforced on the server, so
hiding a button is never the protection. Role changes, disabling and password resets take
effect on the user's next request, not their next sign-in: the monitor reads the account on
every request. Sessions last eight hours. Signing out ends only the session in that
browser; deleting `data/session.key` and restarting signs everyone out.

**Uploading a test spec is an Admin action, and so is anything a spec can do.** A spec is
arbitrary code that runs as the monitor, with access to its database and its session key,
so a person who can add or change a spec (by upload or replacement in the UI, or by
writing to the host's `tests/` directory or to `data/specs/`, where uploads are stored) can
do anything an Admin can, including changing accounts. The upload checks a file's shape,
not its intent. Grant Admin, and write access to `tests/` and `data/`, accordingly.

Drafts are Admin-only for the same reason, and so is everything a draft's test run
produces, its screenshot included: a test run executes the spec exactly as a scheduled
run would. Test runs are kept out of the test's history, the Failures page and Skylar One.

## Credentials and tests

Where a test's credentials can live, and what protects them:

| Where | At rest | Reaches |
|---|---|---|
| `.env` on the monitor host | Plaintext, readable by the account running the container | Only the test runs that **declare** each variable in `env_scope` |
| CyberArk (optional, below) | In the vault | Fetched per run into memory, then only to that run |
| The database | **Never** for target credentials. It holds the per-test **settings** an Admin types into a draft or a test's *Settings* (an address, a switch), which Admins can read; the monitor refuses a password or key there. It also holds built-in users' password **hashes** (Argon2id), never a password | Settings: only the test they belong to |
| `data/session.key` | The key that encrypts sign-in sessions, file mode `0600`, beside the database | The monitor only. A copy of `./data` with it can forge a session, so treat backups as secrets |
| Stored errors and step titles | **Redacted.** A test's own secret values are removed in literal, URL-encoded and form-encoded spellings before anything is written | n/a |
| Failure **traces** | **Not redacted.** A trace records what the test typed | Operators and Admins only, by download. Files `0600` in a `0700` directory. At most two per test |

Recommendations:

- Give each monitored application its **own least-privilege account**, used by nothing else.
- The monitor's own secrets (`AUTH_*`, `VAULT_*`: directory and OIDC credentials, the
  session key, the CyberArk client key) are **never** delivered to a test. Registration
  refuses them, and the scheduler withholds them even from a definition written another way.
- Give every test an explicit **`env_scope`**. A test without one receives every legacy
  `TEST_*`/`TARGET_*` variable, and the log says so on every run.
- Keep `.env` owned by the account that runs the containers, mode `0600`.
- Rotate monitoring passwords as you would a service account's. Update `.env`, then
  recreate the monitor.

## CyberArk

With `VAULT_CCP_URL` set, a test can declare **where** each credential lives (Safe and
Object) instead of carrying its value. The monitor fetches it from the CyberArk Central
Credential Provider before each run, holds it in memory only, and passes it to that run
alone.

- **If retrieval fails, the run does not happen.** The target was not tested, so no
  result is recorded. Instead SL1 receives a *tester* event, **Synth tester: vault
  unreachable**.
- **The vault works with every identity source**, built-in accounts included: every
  reader of the UI is signed in.
- `/api/health` reports the vault probe's verdict (`ok`, `unreachable`, `auth-rejected`,
  `misconfigured`), never its address, AppID, Safe or Object.

Full reference: [CyberArk reference](../reference/cyberark.md#cyberark-credential-retrieval).

## TLS certificates

nginx terminates HTTPS with a **self-signed certificate generated on its first start**, so
each deployment has its own key and none ships in the image. To use a certificate from your
own CA, mount a directory holding `selfsigned.crt` (the certificate, then any intermediates)
and `selfsigned.key` at `/etc/nginx/ssl` on the nginx service:

```yaml
  nginx:
    volumes:
      - ./certs:/etc/nginx/ssl:ro
```

A supplied certificate is used as-is and never overwritten. If people reach the UI by name,
issue it for that name and set `SYNTH_PUBLIC_URL` to match, so event links do not produce
certificate warnings.

**Outbound**, the browser validates target certificates by default. Turn that off **per
test** (the TLS toggle), only for targets you know are self-signed, and never globally on a
production monitor.

## Hardening checklist

- [ ] Claimed promptly after install, with at least two Admins. Under LDAP or OIDC, one
      break-glass built-in Admin whose password is kept with your emergency credentials.
- [ ] A certificate from your CA, matching `SYNTH_PUBLIC_URL`.
- [ ] **Require API tokens** on, and the Skylar One page's *Skylar One API* row reading
      *tokens required*.
- [ ] The nginx collector allowlist set, plus a firewall rule allowing 443 from collectors
      and users only.
- [ ] Every test has an explicit `env_scope`, and none logs `has no declared env_scope`.
- [ ] A dedicated least-privilege account per monitored application.
- [ ] `.env` mode `0600`. CyberArk considered for production credentials.
- [ ] The `debug` service not running, or bound to `127.0.0.1` and reached by SSH tunnel.
- [ ] Backups of `./data` covered by your normal process, and stored as secrets: they
      include `session.key` and the password hashes.
- [ ] No `AUTH_DISABLED` left in `.env`.

The maintainers keep an internal security posture record, with its known gaps ranked, in
the product repository. It is not part of this bundle.
