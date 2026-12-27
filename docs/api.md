# API Reference

Every HTTP route this service exposes, what it takes, what it returns, and what
tier it requires.

**Base URL.** In production the container listens on port 8000 behind the
`nginx` service, which terminates TLS on 443 — so external callers use
`https://<host>/...`. The `debug` compose service publishes 8000 directly
(`http://localhost:8000/...`, host-only unless `DEBUG_BIND_ADDRESS` widens it)
and bypasses nginx entirely; that is a development posture, not a protected
one.

**Content types.** Request bodies are `application/json` unless noted. Responses
are JSON unless noted (four exceptions: the screenshot endpoint returns
`image/png`, the trace download returns `application/zip`, the CSV exports
return `text/csv`, and `/ui/*` returns HTML).

**Errors.** Every JSON route returns errors in one shape:

```json
{ "error": "Test not found" }
```

Some routes add fields alongside `error` (`POST /api/tests/:name/run` adds
`status`); none replace it.

**Rate limit.** 100 requests per minute per client across the UI and API, and
a separate 600 per minute per client for each of the machine routes —
`/api/results/latest`, `/api/monitor/status`, `/api/slos/latest`,
`/api/endpoints/latest`, `/api/runs/:runId/screenshot` and `/api/health` — so browser traffic can never exhaust SL1's polling
(`src/auth/client-source.ts`). Exceeding either returns 429. A call carrying a
valid [API token](#api-tokens) is counted in that token's own bucket, not its
address's. Otherwise, behind the bundled
nginx the client is the address nginx saw (its `X-Real-IP`); that header is
believed only from the proxy (`TRUSTED_PROXY_ADDRS`). The sign-in forms carry
a stricter limit of their own — see [Authentication](#authentication).

**Kept in sync by hand.** This file is written, not generated — adding a route
does not update it. Issue #88 tracks replacing it with an OpenAPI spec generated
from the route schemas Fastify already holds; that work is scheduled after the
CyberArk integration, which is expected to add endpoints.

---

## Authentication

**Every deployment requires sign-in.** There is no open mode. The identity
source is chosen by at most one on-switch:

| Identity source | Behaviour |
|---|---|
| Neither `AUTH_LDAP_URL` nor `AUTH_OIDC_ISSUER_URL` set (built-in accounts, the default) | Usernames and passwords held by the monitor. Sign-in is a username/password form. A monitor with no enabled built-in Admin is in **setup** until claimed at `/setup` with the one-time code from its log. |
| `AUTH_LDAP_URL` set (LDAP) | Directory users sign in with a username/password form. Built-in **Admins** can also sign in, as break-glass, at `/login/local`. |
| `AUTH_OIDC_ISSUER_URL` set (OIDC) | Directory users sign in through the identity provider; there is no password endpoint for them. Built-in Admins sign in at `/login/local`, as under LDAP. |
| Both set | The server refuses to start. |

Under every source a session cookie is required for everything except the
exempt paths below and the reads a deployment [API token](#api-tokens) reaches,
and tiers are enforced on every route. A token is not a user: it never passes a
tier check, so it can never make a change.

**Signing in with a password** — built-in accounts, or LDAP. `POST /login` with
`application/x-www-form-urlencoded` (not JSON), fields `username` and
`password`, optionally `next`. Success is a `302` to `next` (default `/ui`) with
a session cookie; send that cookie on subsequent requests. Failure re-renders
the sign-in page (HTML) with a generic message and a reference. Break-glass
sign-in under LDAP or OIDC is the same request to `POST /login/local`, which
exists only under those methods. Both refuse a `Sec-Fetch-Site` other than
`same-origin` (an absent header is allowed, for non-browser clients). Under
built-in accounts, `POST /login` while the monitor is in setup redirects to
`/setup` without reading the credentials.

**Signing in under OIDC.** `GET /login/oidc` redirects the browser to the
provider and sets a ten-minute, path-scoped transaction cookie; the provider
sends the browser back to `GET /login/oidc/callback?code=…&state=…`, which
verifies the answer and sets the same session cookie a password sign-in does.
This is a browser flow — it cannot be driven from `curl` without a real login
at the provider. `POST /login` does not exist under OIDC (404).

`POST /logout` or `GET /logout` ends the session **in that browser only**; there
is no route that signs a user out everywhere. Under OIDC it clears the local
session only; the user remains signed in at the provider.

**Sessions** last eight hours from sign-in. The cookie names the user and a
session generation; the role, and whether the account is still enabled, are
**read from the database on every request**. So a role change, a disable, a
password reset or a delete takes effect on the target user's **next request**,
not at their next sign-in. A session ended that way gets `401` on an API route,
or a redirect to `/login?ended=1` (one neutral notice for every cause) on a
page.

**Tiers** are `viewer < operator < admin`, stored on the app's own `users.role`
— the directory answers only "is this password right" and "is this person in the
gating group"; the OIDC provider answers only "who is this" and "what is their
verified email". Roles are never read from provider claims.

**Refusals from the gate**, before any route runs:

| Situation | API request | Browser request (path starts with `/ui`, or `Accept: text/html`) |
|---|---|---|
| Built-in accounts, no enabled built-in Admin yet | `401 {"error": "Setup required", "next": "/setup"}` | `302` to `/setup` |
| No session, or a session that has ended | `401 {"error": "Authentication required"}` | `302` to `/login?next=…` (or `/login?ended=1`) |
| The user holds a temporary password | `403 {"error": "Password change required", "next": "/account/password"}` | `302` to `/account/password?next=…` |
| Signed in, tier too low | `403 {"error": "Insufficient permissions"}` | — |

`next` names the page a person has to visit in a browser; an API client
cannot complete either step itself. A user with a temporary password can reach
only `/account/password`, `/logout` and `GET /api/users/me` until they have
chosen their own.

**Rate limits on sign-in.** Each form that checks a secret — `POST /login`,
`POST /login/local`, `POST /setup` and `POST /account/password` — accepts 10
requests a minute per client, in its own counter separate from the general
limit. Exceeding it re-renders that page at `429` — the sign-in forms with
the same generic failure as any other refusal, the setup page with a message
saying to wait. Separately, a built-in username is suspended for 15 minutes after 100
consecutive wrong passwords, except for a browser presenting a valid
known-device cookie for it (issued on a successful sign-in, 90 days, path
`/login`).

### Paths reachable without a session

These stay open, because each has a live machine consumer that cannot present
credentials, or exists to create the session:

| Path | Why it is exempt |
|---|---|
| `GET /api/health` | The container's `HEALTHCHECK`. Gating it makes Docker restart a healthy container. |
| `/public/*` | Static assets, including the sign-in pages' own stylesheet. |
| `/login`, `/logout` | Exempt by definition. |
| `/login/local` | Break-glass sign-in for built-in Admins. Mounted only under LDAP or OIDC; 404 under built-in accounts, where `/login` is that form. |
| `/login/oidc`, `/login/oidc/callback` | Sign-in plumbing under OIDC, exempt in the same sense — a route that sends you to the provider, and the one the provider sends you back to, cannot require the session they exist to create. They are mounted only when the method is OIDC; otherwise they 404. |
| `/setup` | Claiming a monitor with no Admin. It exists for people who cannot have a session, and it is where the gate sends everyone while setup is pending. |
| `/api/worker/*` | The worker API, on a control plane only (404 on an all-in-one monitor). Exempt from the *session* gate because a worker is not a user, and never unauthenticated: `enroll` requires a join token and every other route the worker's own credential. See [Workers](#workers). |

These stay reachable while the monitor is in setup, so the health check is
unaffected by an unclaimed monitor.

`/account/password` is **not** exempt: it needs a session, and is the one page a
user holding a temporary password can reach.

Restricting the machine-consumed paths by source address is a separate,
network-layer control in `nginx/nginx.conf`.

### Paths answered with a session or an API token

The five routes Skylar One polls answer a signed-in session, or an
[API token](#api-tokens) of either reach. While the deployment does **not**
require API tokens they also answer a caller with neither, as every release
before API tokens did, and count each such call. A monitor installed new
requires tokens; one upgraded from an earlier release does not, until an Admin
turns it on. A session always wins: when one is valid, a token on the same
request is not read, so the UI's screenshot `<img>` works whatever the setting.
These routes follow the setting in the same way while the monitor is in setup.
The gate is `src/auth/machine-gate.ts`.

What each one shows a caller without a session is a recorded judgment, made
when these routes answered without credentials, and still in force while tokens
are not required:

| Path | What it exposes, and why that was accepted |
|---|---|
| `GET /api/results/latest` | The SL1 contract. Skylar One polls it, and sign-in must not require a Dynamic Application change. Since v0.17.0 its `(whole run)` rows also carry each test's Apdex score, target and below-target streak, so those are readable by anyone who can poll — a widening recorded as its own judgment, like the one below: the route is the contract, and the fields carry no credential, name or topology beyond what the step rows already expose (T is never sent). Since schema 19 they also carry `vitals_over_threshold`, a count that is `null` unless an Admin switched on the test's vitals alert, accepted on the same grounds; no page URL or vital value is sent. Since schema 33, on a control plane, a test at more than one location has a device per location, `<test> @ <location>`, and a multi-location test's event text names locations and what each did in the same slot, so location display names are readable by anyone who can poll — a recorded judgment: the names are the troubleshooting story and the device names already carry them. An added location's key appears in its step indexes and failure link. Never an address, worker name, credential name or resolver ([A test at more than one location](#a-test-at-more-than-one-location)). |
| `GET /api/runs/:runId/screenshot` | Also SL1-consumed (built from the `run_id` in the results payload), and used by the dashboard `<img>` and by external scripts. |
| `GET /api/monitor/status` | SL1-consumed by the Monitor Health DA, on the same basis as the results feed. The judgment is its own rather than inherited: this endpoint **widens** what a caller without a session sees, returning the container's full test inventory by name. That is accepted because a channel reporting "the monitor cannot test" is worthless if it can only be read by someone already signed in to the monitor. Since schema 33, on a control plane, it also lists the locations tests run from by display name, a row per added location, and accepts `?location=`: recorded on the same grounds as the results feed's location names. Since schema 34, for Skylar One's device tree, it also carries Application names (Admin-chosen labels, like group names, which already reach Skylar One), the all-in-one location name an Admin sets, and on a control plane each worker's id, its location's display name, when it last synced and the cap and build version it last reported: a recorded judgment, accepted because location names already reach Skylar One, a worker id means something only to this monitor, and the control plane's own build is public on `/api/health`. Never a worker's own name, a label string, an address or a credential name. |
| `GET /api/slos/latest` | SLO figures for SL1's SLO discovery and SLO Dynamic Applications (schema 22). A third recorded judgment beside the Apdex and by-name ones, not inherited by analogy: it returns every SLO by its Admin-chosen name, which may name a customer service, with its figures. Accepted because Skylar One polls it and the name is the device's own. It never carries the owner, the description, the objectives, a key transaction's name or any T, and it writes nothing. See [SLOs](#slos). |
| `GET /api/endpoints/latest` | Certificate and DNS figures for SL1's endpoint discovery and endpoint Dynamic Applications (schema 31). A fourth recorded judgment, not inherited: it returns every checked host name and port with its certificate state, expiry figures, issuer and fingerprint, DNS state and lookup time, and the *number* of tests reaching it. That is wider than before in two ways: an Admin-added endpoint can name an internal host no test result ever showed, and an issuer can name an internal CA. Accepted at the time over a machine credential, which would have been new setup for every deployment; API tokens now let a deployment close it. It never carries a resolved address, a CNAME, a test name, a location, a network, a worker or a resolver, and it writes nothing. See [Endpoints](#endpoints). |

None of them writes anything, except the results feed's recorded Skylar One
requests ([`GET /api/results/latest`](#get-apiresultslatest)).

**A Read token** reaches these five and every other API read a Viewer can make:
`GET /api/runs/latest`, `/api/tests`, `/api/tests/:name`,
`/api/tests/:name/status`, `/api/tests/:name/runs`,
`/api/tests/:name/runs/:runId/steps`, `/api/tests/:name/export.csv`,
`/api/logs` and `/api/slos/report.csv`. Without a session or a token these
answer as before: `401 {"error": "Authentication required"}`, or `Setup
required` while the monitor is in setup.

### API tokens

A deployment API token is how a machine reads the API without a session.
Admins create and revoke them on the Access page (System › Access), or with the
[routes below](#api-tokens--admin). The full reference, including what the
Access page shows, is
[Sign-in reference › API tokens](reference/authentication.md#api-tokens).

- **Format** `smk_<id>_<43 characters>`. Only a hash of the secret is stored; the
  token is shown once, when it is created.
- **Sent as** `Authorization: Bearer smk_…`, or as the password of HTTP Basic
  (the username is ignored, but Skylar One sends Basic only when it is set).
  Only a value starting `smk_` counts as a token; anything else is no token.
- **Reach**: *Skylar One polling* (`polling`) reaches the five routes above.
  *Read* (`read`) reaches those and the Viewer reads listed above. No reach
  includes traces, pages, or any Operator or Admin route, and only `GET` and
  `HEAD` are ever answered. A token never acts as a user.
- **Read only on `/api/*`.** A token on a page is ignored, and the request is
  treated as not signed in.

**Refusals** are JSON with a stable `reason`, and never carry `WWW-Authenticate`:

| Status | `reason` | `error` | When |
|---|---|---|---|
| `401` | `no_token` | `An API token is required` | A polling route, tokens required, no session and no token |
| `401` | `unknown_token` | `The API token is not recognised` | A `smk_` value that matches no token |
| `401` | `revoked` | `The API token has been revoked` | The secret matched; the token is revoked |
| `401` | `expired` | `The API token has expired` | The secret matched; the token has expired |
| `403` | `outside_reach` | `The API token does not reach this route` | A valid token, on a route or method outside its reach |

`revoked` and `expired` are given only when the secret matched, so a refusal
never confirms that a guessed id exists. Every refusal counts in the rate
limit: in the token's own bucket for a valid token outside its reach, and
against the caller's address otherwise.

### `GET /setup`, `POST /setup` — no session

The page that claims a monitor with no Admin. Rendered only while setup is
pending; otherwise `GET` redirects to `/login?setup=done`. Responses carry
`Cache-Control: no-store`.

`POST /setup` takes `application/x-www-form-urlencoded` fields `code` (the
one-time code from the log; case and dashes are not significant), `username`,
`password` and `confirm`. It refuses a `Sec-Fetch-Site` other than
`same-origin` (absent is allowed), is rate limited as above, and checks in
order: still pending (otherwise a redirect to `/login?setup=done`), the code,
then the password rules. On success it creates the Admin, burns the code,
records the event, signs the browser in and redirects to `/ui`. On failure it
re-renders the page with the code and username kept and every reason listed:

| Status | Meaning |
|---|---|
| 302 | Claimed: signed in, to `/ui`. Or setup was already completed: to `/login?setup=done` |
| 400 | Username or password refused; every reason is listed |
| 401 | Wrong setup code |
| 403 | Cross-site submission |
| 429 | Rate limited; the page says to wait |

The code is printed to the container log at start-up and whenever setup
recurs; it changes on every restart and stops working as soon as an Admin
exists by any route.

### `GET /account/password`, `POST /account/password` — signed in, built-in accounts

Change your own password. A directory or SSO user gets `403`. Two modes, read
from the account on every request:

- **Forced** — the user holds a temporary password. A page without the
  navigation shell asks for the temporary password again, then the new one
  twice. If the temporary password has expired, the page says so and offers
  only *Sign out*.
- **Voluntary** — anyone else: current password, then the new one twice.

`POST` takes `application/x-www-form-urlencoded` fields `current`, `password`,
`confirm` and optionally `next`. It refuses cross-site submissions like the
sign-in forms and is rate limited as above. A wrong current password is refused
and does not count toward the username's suspension. The new password must meet
the rules (15 characters or more, not a common password, not mostly the
username or the product's name) and differ from the current one. On success
every other session of that user ends, this browser is re-signed, and it is
redirected to `next` with `password_changed=1`.

| Status | Meaning |
|---|---|
| 302 | Changed. Or, if an Admin reset or disabled the account meanwhile, to `/login?ended=1` |
| 400 | New password refused, or the two new passwords differ |
| 401 | Wrong current (or temporary) password |
| 403 | Cross-site submission, a directory or SSO user, or an expired temporary password |
| 429 | Rate limited |

---

## SL1 integration

### `GET /api/results/latest`

The contract between this system and ScienceLogic SL1. Shaped for the REST
Toolkit Snippet Framework's jmespath step with `index: true`. **A session or an
API token** of either reach; while the deployment does not require tokens, no
credential ([Paths answered with a session or an API token](#paths-answered-with-a-session-or-an-api-token)).

| Parameter | In | Required | Notes |
|---|---|---|---|
| `group` | query | yes | Group name, or failing that a test name, matched leniently (below). Designed for SL1's `${silo_comp_name}`, the device's own name. |

**Lenient matching.** One Dynamic App can poll `?group=${silo_comp_name}` for
every synthetic device, because a readable device name finds its group:
`Skylar One Journey` → `skylar-one-journey`.
- **An exact group name always wins**, so existing Dynamic Apps are unaffected.
- **Otherwise both sides are normalised** (lower-case; each run of characters
  other than a-z and 0-9 becomes one hyphen) and the **single** group that
  matches is used.
- **The response's `group` is the canonical group (or test) that was used.**
- **A name that matches nothing, or that matches two different groups**
  (e.g. `a-b` and `a_b`), finds no steps rather than guessing.

**Test-name fallback.** A discovered test device is named after its test, and
asks with the same `?group=${silo_comp_name}`. When no group matches, the
value is tried as a test name, by the same rules. The full order is:

1. a group, exactly;
2. a group, normalised;
3. a test, exactly;
4. a test, normalised (two tests that normalise alike match neither);
5. a renamed test's old name, exactly;
6. an old name, normalised (two that normalise alike match neither);
7. on a control plane, a location added to a test: its device name
   `<test> @ <location>`, exactly, then normalised (see
   [A test at more than one location](#a-test-at-more-than-one-location)).

An old name therefore reaches its renamed test only while no group or test
holds that name: a device SL1 has not renamed yet keeps collecting, and once
another test takes the name, the device collects that test instead.

A group therefore always wins: a test named after a group that holds other
tests is answered with that group's rows (the Skylar One page warns about such
names). A test match returns that one test's rows, in the same shape. **A
disabled test returns no rows**, and so does **a group whose only test is
disabled**, so its device goes quiet rather than re-raising a failure; a group
with any enabled test is unchanged.

An unknown group or test is not an error — it returns an empty `steps` array
and `seconds_since_last_run: null`.

**A request for a group that exists is recorded**, at most once a minute per
group, so a test's page can say whether SL1 has asked for it yet ("Last
requested by SL1", or "Waiting for SL1" with the device name to create). **A
request that resolves to a test is recorded the same way**, in its own table
(`sl1_test_requests`) and keyed on the test name it resolved to, so every
spelling of one test writes one row; that test then shows "Requested by SL1"
whatever its groups. **A request that resolves through an old name** also
updates that old name's last-requested time, at most once a minute and only for
an old name that exists, so the test's Skylar One tab can say SL1 still polls it
by the old name. Nothing is recorded for a name that matches nothing. These are
the route's only writes, and it never fails the response. Because any token
holder can call the route, and anyone at all while tokens are not required,
a caller can make a group look requested: the record means *requested*, never
*collected*. Drafts and test
runs never appear in this response.

```json
{
  "container_id": "synth-monitor-01",
  "group": "production",
  "polled_at": "2026-09-01T14:32:10.412Z",
  "seconds_since_last_run": 47,
  "steps": [
    {
      "step_name": "checkout_transaction__verify_sales_tax",
      "display_name": "Checkout Transaction > Verify sales tax",
      "step_label": "Verify sales tax",
      "test_name": "Checkout Transaction",
      "run_id": 1842,
      "status": 1,
      "duration_s": 1.24,
      "error": null,
      "http_error_count": 0,
      "last_run": "2026-09-01T14:31:23.000Z",
      "consecutive_failures": 0,
      "failure_url": "https://synth.example.com/ui/t/12",
      "event_text": "Checkout Transaction > Verify sales tax - https://synth.example.com/ui/t/12"
    }
  ]
}
```

Field notes that matter when building thresholds:

- **`status` is numeric** — `1` = passed, `0` = failed. (The database stores the
  strings `passed`/`failed`; the conversion happens here so SL1 can threshold
  on it.)
- **`step_name`** is the SL1 collection object index, formatted
  `{test}__{step}` with a double underscore. Both halves are lowercased with
  `[^a-z0-9]+` collapsed to `_`. `{test}` is the test's fixed SL1 key, not its
  current name (schema 29): the name for a test that existed before the
  upgrade, so its indexes did not change, and `test-<id>` for a test created
  since (`test_42__log_in`). A rename never changes an index.
- **`seconds_since_last_run`** is computed at request time, so it climbs on its
  own — it is the value to threshold to notice the monitor has *stopped*. Every
  other field freezes at its last healthy value if Playwright dies, and looks
  fine forever. It is `null`, never `0`, when the group has no runs at all;
  `0` would read as "collected just now" and alert on nothing.
- **`run_id`** builds the screenshot URL: `/api/runs/{run_id}/screenshot`.
- **`duration_s`** is seconds, rounded to two decimals.
- **`error` is a bounded summary, not the raw Playwright message** (changed in
  v0.9.0 — see [#76](https://github.com/echambers1112/scilo-synth-monitor/issues/76)).
  It carries the assertion and its labelled lines (`Locator`, `Expected`,
  `Received`, `Timeout`), each bounded, with the call log removed — a few
  hundred bytes rather than the tens of kilobytes a failing assertion against a
  real page used to send on every poll. The type is unchanged (string or
  `null`), so no Dynamic Application change is needed. The full original text
  is kept in the database and shown in the web UI, and is deliberately not in
  this payload.

#### Event fields: `consecutive_failures`, `failure_url`, `event_text`

Added for the SL1 service kit. **Additive: no Dynamic Application change is
needed.** No existing key was renamed or retyped, so a Dynamic Application built
against the earlier shape collects unchanged and simply ignores the new keys.
All three are present on every step, passing or failing.

- **`consecutive_failures`** (number) — how many of the test's runs are newer
  than its latest passed run, or all of its runs if it has never passed. Any
  status other than `passed` counts (`failed`, `timedOut`, `interrupted`,
  `skipped`) -- the same "not passed" rule that makes `status` `0`. The two
  still measure different things: `status` is per **step**, the count is per
  **run**, and the `(whole run)` row below is what keeps them from disagreeing
  about a run that failed with no failing step. It is a property of the
  **test**: every row of that test, including its `(whole run)` row, carries
  the same value. A "failed twice in a row" alert is
  `status == 0` and `consecutive_failures >= 2`; it clears when `status == 1`.
- **`step_label`** (string) — what SL1 labels the step with: the step title
  alone when the request named one test (`?group=<test name>`, or a group whose
  only member is the test of that name), and `<Test> > <step>` for a group of
  tests. Apostrophes are backticks, as in `event_text`. Added in v0.28.0.
- **`failure_url`** (string or `null`) — a short per-test link,
  `<SYNTH_PUBLIC_URL>/ui/t/<test id>` (since v0.28.0; before, it carried the
  test's name), which, once signed in, redirects to the test's newest failed run that was not a monitor problem, an
  interrupted run included, the run the event text describes. It is keyed by
  the test's id, so it keeps working after the test is renamed, and it is the
  same on every poll. It is
  `null` — present, not omitted — when `SYNTH_PUBLIC_URL` is not configured.
- **`event_text`** (string) — `display_name`, plus ` - <failure_url>` when a
  public URL is configured. It is meant to be the event message (for example in
  a Label-class collection object read as `%L`), and it is **deliberately
  stable across runs**: it holds no count, run id, timestamp or error text. A
  step row's text is byte-identical on every poll until a test or step is
  renamed. The `(whole run)` row's also names a failed run's likely cause (see
  below), so it is byte-identical across runs that failed the same way and
  changes only when the cause, its detail, its host or its step changes. A message that changed per run would become a
  new event under SL1 message matching and break auto-clear. It is capped at
  128 characters, the length SL1 keeps of an event's `%L` label (observed on
  12.3 and 12.5); when over the cap, the test and step names are truncated with
  `...` and the link is never cut. Every apostrophe in a name becomes a
  backtick, because SL1 pastes the label into single-quoted alert formulas.

#### The `(whole run)` row

Every test in the group whose latest run exists gets **exactly one extra row,
always present**, after its step rows: `display_name` is
`<Test> > (whole run)`, so `step_name` is `<test>__whole_run` (for example
`checkout_transaction__whole_run`).

*Why it exists.* The alert reads `status` per step but `consecutive_failures`
per run. Two kinds of failed run slip between them:

- a run that fails **outside every `test.step()`** — an assertion after the
  last step, a runtime skip — has every step at `status: 1`, so no step row
  ever meets `status == 0`, and the alert never fires;
- a run that fails **before any top-level step exists** — a missing
  credential, a browser that did not launch — has no step rows at all, so the
  test would vanish from the payload and its open alert would expire instead
  of escalating.

*Its semantics.* It reports only the failures no step already reports, so one
failure is never two events:

- **`status`** is `0` when the latest run did not pass **and** none of its
  top-level steps has a failing status (including when it has none); otherwise
  `1`. A run that failed at a step leaves this row at `1` — the step row
  carries the event.
- **`duration_s`** is the whole run's duration (the transaction time).
- **`error`** is the run's bounded error when this row is the one failing,
  otherwise `null`.
- **`run_id`, `test_name`, `last_run`, `http_error_count`,
  `consecutive_failures`, `failure_url`** are built exactly as for any other
  row, with the same keys and types.
- **`event_text`** names the test alone (since v0.28.0; ` > (whole run)` is
  left out, because the index and the application already say it), plus
  ` - <failure_url>`, until the latest run failed with a stored likely cause.
  It then reads `<Test> - <cause> <detail> on <host> at <step> - <failure_url>`:

  ```text
  Checkout Transaction - dns ERR_NAME_NOT_RESOLVED on shop.example.com at Open page - https://synth.example.com/ui/t/12
  ```

  `<cause>` is one of `dns`, `connect`, `tls`, `http_status`, `js_error`,
  `element_not_found`, `assertion`, `timeout` or `unknown`; `<detail>` is a
  fixed code (a network code such as `ECONNREFUSED`, an HTTP status such as
  `503`, a script error class, or `TEST_TIMEOUT` / `ACTION_TIMEOUT` /
  `EXPECT_TIMEOUT`), omitted with its space when there is none; ` on <host>`
  is omitted when there is no host, and the host is only ever a plain name
  (an IP address, or anything with a path, query, port or user, is left out);
  `<step>` is the innermost failed step, or the words `outside a named step`
  replace ` at <step>`. Over the cap the step is cut first, then the host,
  then the name; the cause code, its detail and the link are never cut, and
  when the name is cut to nothing the text is the cause and the link. A
  passed run, and a failed run with no stored cause, read exactly as before.
  Skylar One rolls a changed message into the open event: the event keeps
  its id, its count rises and its message is replaced by the newest text,
  and the Healthy policy still clears it. Proven in the lab on 12.3 and 12.5
  for both Dynamic Applications that alert on this row.

*No Dynamic Application change is needed.* An existing Dynamic Application
discovers one additional index per test on its next discovery and applies the
same collection objects and alert to it. A step deliberately titled
`whole run` would normalise to the same `step_name`; `display_name` still tells
the two apart, but avoid that title.

#### Transaction fields on the `(whole run)` row

Added for transaction performance targets (v0.17.0). **Additive, and only on
the `(whole run)` row**: step rows are byte-identical to v0.16.0 and never
carry these keys, not even as `null`, so a Dynamic Application can select the
whole-run rows with a jmespath filter on the presence of `transaction_status`
(`steps[?transaction_status != `null`]`). The Steps Dynamic Application and its
alerts read none of them.

```json
{
  "step_name": "checkout_transaction__whole_run",
  "display_name": "Checkout Transaction > (whole run)",
  "step_label": "(whole run)",
  "test_name": "Checkout Transaction",
  "run_id": 1842,
  "status": 1,
  "duration_s": 6.81,
  "error": null,
  "http_error_count": 0,
  "last_run": "2026-09-01T14:31:23.000Z",
  "consecutive_failures": 0,
  "failure_url": "https://synth.example.com/ui/t/12",
  "event_text": "Checkout Transaction - https://synth.example.com/ui/t/12",
  "transaction_status": 1,
  "apdex": 0.8125,
  "apdex_target": 0.85,
  "runs_below_target": 3,
  "performance_event_text": "Checkout Transaction - https://synth.example.com/ui/t/12/performance",
  "vitals_over_threshold": null,
  "availability_24h_pct": 99.31
}
```

- **`transaction_status`** (number) — `1` when the latest run itself passed,
  else `0`. This is the run's **own** status, not this row's `status`: when a
  step already reports the failure, `status` stays `1` so one failure is one
  event under the Steps app, while `transaction_status` is `0` because the
  transaction did not complete. The "transaction failed" alert reads it beside
  `consecutive_failures`, with `event_text` as its message so the failure link
  stays.
- **`apdex`** (number or `null`) — the rolling Apdex score, in `[0, 1]`, as
  stored with the test's **newest scored event** (a scheduled run, or a
  scheduled attempt that produced no run). It is `null` — present, not omitted
  — when the test has no scored event or scoring is off (no deployment default
  T and target). Manual runs are never scored (KD7), so "Run now" cannot move
  it. The Apdex collection object filters `null` rows in its own jmespath and
  never collects one.
- **`apdex_target`** (number or `null`) — the target that event was judged
  against, `null` together with `apdex`. **T is not sent**: SL1 thresholds the
  score against the target, not durations against T.
- **`runs_below_target`** (number) — how many of the newest scored events,
  within the deployment's window N, scored below their **own** stored target,
  counting from the newest and stopping at the first that met it. `0` when
  unscored. A change to the target applies from the next event; it does not
  reach back. The "Apdex below target" alert is `runs_below_target >= K`, with
  K a threshold on that Dynamic Application (default 3). Slow is not failed
  (KD4): this count is independent of `consecutive_failures` and of `status`.
- **`performance_event_text`** (string) — the test name, plus
  ` - <SYNTH_PUBLIC_URL>/ui/t/<test id>/performance` (a short link to the
  test's Performance tab) when a public URL is configured. It is the message
  of the "Apdex below target" alert and follows the same rule as `event_text`:
  no score, count or time, and never the likely cause, so it is byte-identical
  on every poll whatever the score does, and a stable message is what lets the event auto-clear. Capped
  like `event_text`; the link is never cut. Without a public URL it is the
  test name alone.
- **`availability_24h_pct`** (number or `null`, since v0.28.0) — the test's
  availability over the last 24 hours, in percent to two decimals: passed
  scheduled attempts ÷ scheduled attempts, over the 24 UTC hours ending with
  the current one, counted exactly as SLO availability counts them (no trial,
  no monitor problem). `null` — present, not omitted — when nothing was
  counted; a Dynamic Application filters it in jmespath, as for `apdex`.
- **`vitals_over_threshold`** (number or `null`, schema 19) — how many of the
  newest **scheduled** runs in a row, counting from the newest and capped at
  the deployment's window N, were *over*: some top-level step's median value
  for some Web Vital was above that step's *poor* threshold. Each run's verdict
  is decided once, when the run is written, against the thresholds then in
  force, and never rescored. A run with no captured page load inside a step,
  or with capture off, ends the streak. It is `null` — present, not omitted —
  unless an Admin switched on the test's vitals alert
  ([`PATCH /api/tests/:name/vitals-alert`](#patch-apitestsnamevitals-alert--admin)),
  so a test whose alert is off sends no value. Independent of Apdex scoring:
  it counts with or without a deployment default T and target. The
  Transactions application filters `null` in its jmespath, and its "page
  vitals poor" alert is `vitals_over_threshold >= K` with the same K.

This widens what a caller without a session can read: a test's current score,
target and below-target streak are visible to anyone who can poll this
endpoint. That is accepted on the same basis as the endpoint itself — it is
the SL1 contract, and Skylar One polls it — and because the fields
carry no credential, no secret, and no name or topology beyond what the step
rows already expose. T is not sent, and a score is a ratio over the test's
own outcomes. `vitals_over_threshold` is a count of the same kind; no page URL
or vital value leaves the monitor. The judgment is recorded beside `/api/monitor/status` under
[Paths answered with a session or an API token](#paths-answered-with-a-session-or-an-api-token).

This endpoint needs no session, so the configured public URL is visible to
anyone who can poll it. That is accepted — it is the address users already
type — and it is why `event_text` carries nothing beyond names and that URL.

#### A test at more than one location

On a control plane (schema 33) an Admin can run one test from several
[locations](#locations-of-a-test--admin-control-plane-only). Nothing changes for a test
at one location, or on an all-in-one monitor: its rows, indexes and event text are
byte-identical to before.

- **The test's existing device stands for its home location** (the location it ran
  from before it gained another) and returns the home's runs only: its rows, streak,
  Apdex and vitals streak are the home's.
- **Each added location has its own device, `<test> @ <location>`**, named with the
  location's display name, such as `Checkout @ London / Outside`. A request for that
  name returns that location's runs only. It is matched last (step 7 above), exactly
  and then normalised, and is built from the test's current and old names and the
  location's current and former display names, so a device Skylar One has not renamed
  after a rename keeps collecting. The response's `group` is the device's current name.
- **An added location's rows** carry `display_name` `<test> @ <location> > <step>`
  (`test_name` stays the test's name), a `step_name` that ends with the location's key,
  normalised (`checkout__open_page__loc_1__net_3`), and a `failure_url`
  `/ui/t/<id>?location=<key>`, which opens that location's newest failure. The key, not the name,
  so a rename keeps the step's history and a link in an event already sent.
- **A group device** returns each open location of each of its tests as its own rows.
- **A removed home location's device** returns no rows: it collects nothing, and adding
  the location back revives it.
- **The `(whole run)` row's `event_text`** names the location and what the test's other
  locations did in the same scheduled slot:

  ```text
  Checkout from London / Inside - dns ERR_NAME_NOT_RESOLVED - passes from London / Outside - https://synth.example.com/ui/t/12
  connect ERR_CONNECTION_REFUSED - also fails from London / Inside - https://synth.example.com/ui/t/12?location=loc-1%2Fnet-3
  ```

  The home device's text says `from <home>` (an added location's device name already
  says where it is), on a passing run too. After the cause part, a failed run's text
  lists the other locations by state, in this order: `passes from`, `also fails from`,
  `could not test from` (the monitor failed there) and `no result from` (no run there
  within one of the test's intervals), several names joined by `, ` and the groups by
  `; `. A location whose run from the same slot is not stored yet is left out, so the
  text changes once when it arrives, and it carries no age. The comparison is recorded
  with the failed run when it is stored, so it never changes to today's state. Over
  128 characters the step is cut first, then the comparison shortens to counts
  (`passes from 1 of 2 other locations`) when that is shorter, then the host, then the
  name, which goes entirely when nothing of it fits (the device already carries it);
  the cause, its detail and the link are never cut. With two locations a text over
  128 is the usual case, so expect the step and the host to be left out, as in the
  second example.

Location display names therefore reach anyone who can poll this route, as device
names already did; addresses, worker names, credential names and resolvers never do.
The judgment is recorded under
[Paths answered with a session or an API token](#paths-answered-with-a-session-or-an-api-token).

### `GET /api/runs/:runId/screenshot`

The failure screenshot for a run, as `image/png`. **A session or an API token**
of either reach; while the deployment does not require tokens, no credential.
Requiring tokens is what closes it to an image tag on another site: the session
cookie is `SameSite=Lax`, which a cross-site image never carries. Returns
`404 {"error": "No screenshot for this run"}` when the run passed, does not
exist, or the file has been cleaned up. Cached for 24 hours (`immutable`).

Screenshots are captured only on failure, live on the mounted `/data` volume,
and are reconciled against the database during the daily 2 AM cleanup.

---

## Health

### `GET /api/health`

**No authentication.** Used by the Dockerfile `HEALTHCHECK`, and the fastest way
to confirm which build is answering.

```json
{
  "status": "ok",
  "container_id": "synth-monitor-01",
  "version": "0.7.1",
  "build_sha": "b682e11",
  "built_at": "2026-08-28T09:14:02Z",
  "schema_version": 16,
  "vault": "disabled",
  "auth": "local",
  "uptime": 84213.7,
  "timestamp": "2026-09-01T14:32:10.412Z"
}
```

`uptime` is seconds since process start.

`schema_version`, `vault` and `auth` are here because on an air-gapped box each
otherwise needs a log-grep, and startup logs rotate.

`vault` carries the **startup probe's verdict**, not a configured/not-configured
binary — the vault's likeliest wrong state is configured-but-silently-not-working,
and a binary cannot express it:

| Value | Meaning |
|---|---|
| `disabled` | No vault configured. The default |
| `configured` | Configured, but the probe has not finished or no test declares coordinates yet |
| `ok` | A real credential was retrieved. Network, TLS, AppID, Allowed Machines and safe permissions all work |
| `unreachable` | The CCP could not be contacted. Usually a firewall rule on a first deployment |
| `auth-rejected` | The CCP refused this application. Check `VAULT_APP_ID` and its Allowed Machines list |
| `misconfigured` | Reached and authenticated, but the safe or object is wrong or not permitted |

It is **posture only** and never the AppID, URL, Safe or Object — this endpoint
is auth-exempt, so anything here is readable by an unauthenticated caller. The
container log carries the full reason and the remediation.

`auth` answers the same question for authentication, and for the same reason: a
directory that is configured but unreachable is indistinguishable from a working
one once the startup log has rotated.

| Value | Meaning |
|---|---|
| `local` | Built-in accounts — no directory or provider configured. There is nothing external to probe, so this is also the working state |
| `configured` | Configured, but the startup check has not finished. Not a claim that sign-in works |
| `ok` | The identity source answered and everything the login path needs resolves |
| `unreachable` | It could not be contacted. Nobody can sign in until it answers |
| `auth-rejected` | It refused this application's own service credentials (LDAP) |
| `misconfigured` | Reached, but what was configured does not resolve — usually the gating group or the membership strategy |

**It deliberately does not say which directory METHOD is in use.** Naming the
directory or the provider on an auth-exempt endpoint tells an unauthenticated
caller what to attack, so the values above are method-agnostic between LDAP and
OIDC and the strings `ldap` and `oidc` never appear here. Nothing about accounts
appears either — no counts, and no flag for a monitor still in setup. The **Access** page in the web UI names the method, along
with the same verdict — a page is not an auth-exempt endpoint.

This is the intended first diagnostic on a deployment nobody can SSH into: one
`curl -k https://<host>/api/health` distinguishes "working" from "broken, and
here is which kind of broken".

---

### `GET /api/monitor/status`

**A session or an API token** of either reach; while the deployment does not
require tokens, no credential. Tester health, as distinct from target health:
whether the monitor could run each test at all. See
[Paths answered with a session or an API token](#paths-answered-with-a-session-or-an-api-token)
for what it deliberately exposes.

```json
{
  "container_id": "synth-monitor-01",
  "polled_at": "2026-09-02T15:05:57.246Z",
  "tests": [
    {
      "test_name": "Checkout Transaction",
      "test_key": "Checkout Transaction",
      "monitor_state": "stale",
      "detail": "overdue",
      "last_run": "2026-09-01 15:05:57",
      "seconds_since_last_run": 86400
    },
    {
      "test_name": "Vaulted Login",
      "test_key": "test-42",
      "monitor_state": "vault_unreachable",
      "detail": "vault_fetch_failed",
      "last_run": "2026-09-02 15:05:57",
      "seconds_since_last_run": 0
    }
  ]
}
```

**`test_key`** (schema 29) is the test's fixed SL1 key, the same one that
prefixes its `step_name`s: its name for a test that existed before the
upgrade, `test-<id>` for one created since. A rename never changes it. From
PowerPack v0.10, discovery identifies each test device by `test_key`, falling
back to `test_name` when it is absent (an older monitor), and Monitor Health
indexes on the same value, so a renamed test keeps its device. It tells a
caller without a session a row id, which identifies nothing outside this monitor.

**Takes no `?group=` parameter, deliberately.** The device is the container, and
a group filter would let a test go silent by being mislabelled — a test dropped
from every group would vanish from the health view, which is exactly the silence
this endpoint exists to break. It always reports every test the container owns.

`monitor_state` is one of:

| State | Meaning |
|---|---|
| `ok` | Running to its own cadence; nothing wrong with the tester |
| `stale` | Overdue against its own schedule — it should have run and did not |
| `vault_unreachable` | Credentials could not be retrieved, so the target was **never exercised**. Not a target failure, and no run row exists |
| `vault_cert_expiring` | The CyberArk client certificate is valid but close to expiry |
| `near_capacity` | A scheduled run was skipped in the last hour because the monitor was at its concurrency cap |
| `monitor_failure` | A run failed in the last hour because the monitor broke, not the application. `detail` names how. The run is kept out of the application's results, Apdex and SLOs |

`detail` says why, from a fixed vocabulary: `running_to_schedule`, `never_run`,
`manual_only`, `disabled`, `unknown_schedule`, `overdue`, `vault_fetch_failed`,
`cert_expires_soon`, `skipped_at_capacity`, and the monitor-fault codes
`browser_launch_failed`, `browser_crashed`, `browser_closed_early`, `worker_died`,
`out_of_threads`, `watchdog_killed`, `spawn_failed`, and on a control plane
`awaiting_worker`, `worker_lost`, `unplaceable`, `lease_lapsed`, `buffer_overflow`,
`vault_blocked_on_worker` and `location_removed`.

A `stale` test names its cause in `detail` when it has one: `skipped_at_capacity`, or a
monitor-fault code when a monitor problem is newer than its last application run, or
`worker_lost` on a control plane when the test's worker has stopped reporting, or
`lease_lapsed` / `buffer_overflow` when the gap that made it late was one of those.
Otherwise it reads `overdue`.

The other control-plane details:

| `detail` | `monitor_state` | Meaning |
|---|---|---|
| `unplaceable` | `stale` | No worker is eligible to run the test (none at its location, or none supplies a credential it declares), so nothing runs it. Reported at once, not after two intervals. A manual-only test keeps `manual_only` |
| `lease_lapsed` | `monitor_failure` | In the last hour, the test's worker lost contact with the control plane, let its lease lapse and stopped running the test for a while |
| `buffer_overflow` | `monitor_failure` | In the last hour, the test's worker dropped results it could not deliver (over 45 minutes or 1 GB of them), so runs from that stretch are lost |
| `vault_blocked_on_worker` | `vault_unreachable` | The test's latest attempt ran on a worker that could not retrieve its credentials from the vault. An all-in-one monitor reports `vault_fetch_failed` instead |

None of these carries a worker's name, label, zone, address or credential name.

**After a control plane starts**, for one worker lease (32 minutes), a test whose worker
has not synced since, or whose worker is still delivering the runs it kept while the
control plane was down, reads `ok` with `awaiting_worker` rather than `stale`. Its runs
are on their way, and they land in history by the time they ran; without this the
first poll after an outage would read every test stale. `last_run` and `seconds_since_last_run` are the test's last
**application** run: a run the monitor broke is not one.

Both vocabularies are fixed and never free text. This endpoint answers without
a session, so anything in `detail` is readable by any token holder, and by
anyone while tokens are not required — a raw
CyberArk error would disclose Safe and Object names, the client's vault
topology, to exactly that caller.

Staleness is measured at **two of each test's own intervals**, not one fixed
threshold: a five-minute test and a twelve-hour test are late at wildly
different absolute ages. Tests that cannot be late — manual-only, disabled,
never-run, or carrying a cron expression that cannot be parsed — report `ok`.
Reporting them stale would train operators to mute the channel, and then the
real signal is muted with it.

**On a control plane (schema 33)** the response also describes where tests run:

- **`locations[]`**: one entry per location a test row sits under, by display
  name: `{ "location_name": "London / Outside", "location_key": "location:loc-1/net-3" }`.
  The root's discovery makes one location device from each. It is absent on an
  all-in-one monitor, whose response is unchanged.
- **A `tests[]` row per location added to a test**, named its device,
  `<test> @ <location>`, with `test_key` `<test key>@<location key>`
  (`Checkout@loc-1/net-3`). Every row is judged from its own location's runs,
  worker, faults and gaps, so a lost worker at one location reads `stale` /
  `worker_lost` on that location's row while the test passes from another.
- **A removed home location** keeps its row, reading `ok` with detail
  `location_removed`, so its device stays discovered and keeps its history.
- **`?location=<display name>`** returns only that location's `tests[]` rows,
  with no `locations[]`. A location's former display name works too, because
  Skylar One may keep a renamed location device's old name. An unknown name,
  or any value on an all-in-one monitor that is not a location device's
  identity (below), returns an empty list.

Location keys appear only as these identities, because a display name can be
renamed. No row carries an address, worker name, credential name, resolver or
`location=`/`zone=` label string.

**The device tree (schema 34).** PowerPack v0.12 arranges Skylar One's devices
into a tree: containers under the root, tests by Application and then location,
and a device per worker. Every key and `tests[]` row above is unchanged, so
earlier PowerPacks read what they always read; the root answer adds, in both
roles:

```json
{
  "container_id": "synth-monitor-01",
  "polled_at": "2026-12-13T15:05:57.246Z",
  "locations": [ … ],
  "tests": [ … ],
  "containers": [
    { "container_name": "Tests", "container_key": "container:tests" },
    { "container_name": "SLOs", "container_key": "container:slos" },
    { "container_name": "Endpoints", "container_key": "container:endpoints" },
    { "container_name": "Workers", "container_key": "container:workers" }
  ],
  "applications": [
    { "application_name": "Shop", "application_key": "application:3" },
    { "application_name": "Undeclared", "application_key": "application:undeclared" }
  ],
  "workers": [
    {
      "device_name": "Ashburn / DMZ worker 7",
      "worker_key": "worker:7",
      "location_name": "Ashburn / DMZ",
      "last_seen": "2026-12-13T15:05:41.000Z",
      "seconds_since_last_seen": 16,
      "reported_cap": 4,
      "reported_version": "abc1234"
    }
  ]
}
```

- **`containers[]`**: the containers under the root. Workers only on a control
  plane.
- **`applications[]`**: each [Application](#applications) at least one test has,
  by current name, keyed by its id, so a rename keeps the key; and Undeclared,
  keyed `application:undeclared`, while any test has none.
- **`workers[]`**, on a control plane only: each enrolled worker that is not
  revoked. `device_name` is `<location> worker <id>` (`worker <id>` for a worker
  enrolled with no location), so it follows a location rename. `last_seen` and
  `seconds_since_last_seen` are null before its first sync; `reported_cap` and
  `reported_version` are null until it reports them (a worker on an earlier
  release never does).
- An all-in-one monitor's root answer still has no `locations[]`.

**`api_tokens_required`** (schema 35) is the last key of the root answer, in both
roles: `true` when the deployment requires [API tokens](#api-tokens) on the
polled routes, `false` while it answers them without one. It is deployment-wide,
never a per-test state, so it cannot hide `stale` or `monitor_failure` on a test.
The Monitor Health Dynamic Application reads it to raise an *API open* alert
(`docs/sl1-monitor-health-app.yml`). It is absent from the `?application=`,
`?location=` and `?worker=` answers, and from a monitor before schema 35.

Three queries answer the levels below:

| Query | Answers | Polled by |
|---|---|---|
| `?application=application:<id>` | `locations[]` only: one row per location where that Application's tests run, `location_key` `location:<location key>@application:<id>`, so one location under two Applications is two rows | each Application device, with its own unique identifier (`application:<id>`, or `application:undeclared`). An id with no Application answers an empty list. A name, a former name, or `Undeclared` (any case), works too, but a device asks by identifier: Skylar One can keep a renamed Application's device under its old name, which another Application may then take |
| `?location=location:<key>@application:<id>` | `tests[]` only: that Application's rows at that location, in the root's row shape with the same `test_key`s | each location device, with its own unique identifier |
| `?worker=worker:<id>` | `workers[]` with that worker's row only | each worker device, with its own unique identifier. A device name ending in `worker <id>` works too |

On an all-in-one monitor every test runs from one location, keyed `_local` and
named by the [location name setting](#put-apisettingslocation--admin-all-in-one-only),
else `This monitor`. On a control plane, a test whose home location is not known
yet (no location label and no default location) is listed under a `_local` row
named `This monitor` until it is. No location label can start with `_`, so a
location labelled `local` is a row of its own. A display name or former name on `?location=`
is tried first and answers as above. An unknown Application, location key or
worker answers an empty list, never an error.

Consumed by the Monitor Health Dynamic Application
(`docs/sl1-monitor-health-app.yml`) and the discovery applications
(`docs/sl1-discovery-app.yml`, and from PowerPack v0.12
`docs/sl1-applications-app.yml`, `docs/sl1-locations-app.yml`,
`docs/sl1-location-discovery-app.yml`, `docs/sl1-workers-app.yml`,
`docs/sl1-worker-discovery-app.yml` and `docs/sl1-worker-health-app.yml`).
Adoption is optional: nothing breaks if it is never imported.

---

## Tests

A *test* is a definition: a name, a Playwright spec file, its groups, its cron
schedule, and its flags. Runs are what the definition produces.

### `GET /api/tests` — Viewer

Every test definition. Returns an array of test rows.

A test row carries its performance-target overrides as **`apdex_t_ms`** (integer
milliseconds) and **`apdex_target`** (a score from 0 to 1). Either is `null`
when the test inherits the deployment default. **Read routes return T in
milliseconds, as stored; the write routes take seconds** — `apdex_t_s` on
[`POST /api/tests`](#post-apitests--admin), `t_s` on
[`PATCH /api/tests/:name/performance-target`](#patch-apitestsnameperformance-target--operator)
and `default_t_s` on [`PUT /api/settings/performance`](#put-apisettingsperformance--operator).

A test row also carries **`vitals_alert`** (schema 19): `1` when an Admin has
switched on its vitals alert, else `0`. It is set through
[`PATCH /api/tests/:name/vitals-alert`](#patch-apitestsnamevitals-alert--admin)
only; `POST /api/tests` and `npm run seed` never change it.

A row also carries the test's identity (schema 29): **`title`**, the title its
spec reports, set when the test is created and never changed by a rename;
**`sl1_key`**, its fixed SL1 key (see `step_name` above); and **`name_since`**,
when it took its current name.

### `GET /api/tests/:name` — Viewer

One test by name. `404` when it does not exist.

`:name` is the test's name, URL-encoded — names contain spaces (`Checkout%20Transaction`).
**Every `/api/tests/:name` route also accepts a renamed test's old name** and acts
on the renamed test, until another test takes that name. That includes
`DELETE`: deleting by an old name deletes the renamed test. A page under
`/ui/tests/<old name>` redirects to the test's current address.

### `GET /api/tests/:name/runs` — Viewer

Run history for a test, newest first.

| Parameter | In | Default | Max |
|---|---|---|---|
| `limit` | query | 20 | 100 |
| `offset` | query | 0 | — |

```json
{ "runs": [ ... ], "total": 1842, "limit": 20, "offset": 0 }
```

`total` is the unpaginated count, for building pagination.

#### Run rows

Besides its status, duration, timestamps and bounded `error` (the capped
original, `error_full`, is never in JSON), a run row carries:

- **`trigger`** — `cron` or `manual`; `null` on runs recorded before
  v0.17.0.
- **`apdex_t_ms`** and **`apdex_target`** — the T (integer milliseconds) and
  target the run was judged against when it was written, whether the test's own
  or the deployment default at the time. Both `null` when the run was not scored
  (scoring was off, or the run predates scoring).
- **`apdex_bucket`** — `satisfied`, `tolerating` or `frustrated`, decided once
  at write time; `null` when unscored.
- **`apdex_score`** — the test's rolling Apdex score after this run, in `[0, 1]`,
  never recomputed; `null` when unscored.
- **`page_loads_captured`** (schema 19) — how many page loads Web Vitals
  capture stored for the run. `null` means capture did not run (switched off,
  a spec not using the monitor's fixture, or a run from before schema 19); `0`
  means it ran and found none.
- **`vitals_over`** (schema 19) — `1` when some top-level step's median vital
  was above its *poor* threshold, `0` when none was, decided once at write time
  against the thresholds then in force. `null` for a manual run, when capture
  did not run, or when no load fell inside a step.

Milliseconds here, seconds on the write routes — see the note under
[`GET /api/tests`](#get-apitests--viewer).

### `GET /api/tests/:name/runs/:runId/steps` — Viewer

The steps of one run, plus any HTTP errors captured during it.

```json
{
  "steps": [ ... ],
  "httpErrors": [ ... ],
  "screenshotUrl": "/api/runs/1842/screenshot",
  "pageVitals": [ ... ]
}
```

`screenshotUrl` is `null` when the run has no screenshot.

`pageVitals` (schema 19, additive) lists each page load the run recorded, in
order: `load_index`, `step_id` and `step_title` (both `null` for a load that
started outside any step), `url`, `navigation_type`, and the five values
`ttfb_ms`, `fcp_ms`, `lcp_ms`, `inp_ms` (milliseconds) and `cls` (unitless),
each `null` when the browser did not report it. `inp_ms` is usually `null`: it
is reported only for a click that took over 40 ms. `url` is the origin and path
only — query string, fragment and `;`-parameters removed, the test's
credentials redacted, at most 512 characters; a non-web URL keeps only its
scheme. An empty array means no load was stored; whether capture ran is the
run row's `page_loads_captured`. Steps can nest —
each carries a `parent_step_id` that is `null` at the top level.

Each step's `error` is the bounded summary described under
[`/api/results/latest`](#get-apiresultslatest). The full original text is a web
UI affordance and is **not** in this payload, nor in
`GET /api/tests/:name/runs` or `GET /api/runs/latest` — it would add up to
16 KB per row to responses that return up to a hundred of them.

### `GET /api/tests/:name/status` — no tier required

Whether a run is currently in flight. Unrestricted deliberately: knowing whether
a test is running is not privileged information.

```json
{ "running": true }
```

`404` when the test does not exist. Returns `running: false` when no scheduler
is attached to the process.

### `GET /api/tests/:name/export.csv` — Viewer

The test's full run and step history as `text/csv`, streamed. Sends a
`Content-Disposition` filename including the test name and today's date, and
`Cache-Control: no-store` — an export is a point-in-time snapshot.

A test with no runs returns the header row alone, not an empty body.
Failures keep the JSON error shape; only success is CSV.

The `error` column carries the bounded summary, as the JSON routes do; nothing was added
for the full text. The last column, `monitor_fault`, is the run's monitor-fault code
(`browser_crashed`, `watchdog_killed`, …) when the monitor rather than the application
failed it, and empty otherwise and on step rows. Columns are only ever appended.

### `POST /api/tests/:name/run` — **Operator**

Trigger a run immediately, outside the schedule.

| Status | Body | Meaning |
|---|---|---|
| 200 | `{"ok": true, "status": "started"}` | Run started. |
| 409 | `{"error": "This test is already running.", "status": "already-running"}` | Normal answer, not a fault — poll `GET /api/tests/:name/status`. |
| 404 | `{"error": "Test not found"}` | |
| 422 | `{"error": "This test's definition does not name a runnable spec file."}` | |
| 503 | `{"error": "The scheduler is not available."}` | No scheduler attached to this process. |
| 503 | `{"error": "…", "status": "at-capacity"}` | The monitor is at its concurrency cap. Try again shortly. |
| 503 | `{"error": "…", "status": "stopping"}` | The monitor is shutting down: it has stopped starting runs and is letting the runs in progress finish (up to five minutes) before it exits. Nothing was started or recorded. Try again once it is back, after the restart. |
| 202 | `{"ok": true, "status": "dispatched"}` | **Control plane.** Sent to the worker that holds the test, which starts it on its next sync. The attempt is already on Activity. |
| 202 | `{"ok": true, "status": "dispatched-many", "message": "…", "dispatched": ["London / Inside"], "already_running": [], "not_run": [{"name": "London / Outside", "reason": "…"}]}` | **Control plane, a test at more than one location.** Sent to the worker at each location that could take it, home first. `message` names every location's outcome; `already_running` lists locations whose run was in progress, `not_run` those with no connected worker, each with the reason. A test at one location answers `dispatched`. |
| 503 | `{"error": "…", "status": "no-eligible-worker"}` | **Control plane.** No connected worker holds the test, so nothing was sent or queued. For a test at several locations, no location could take it, and `error` gives each location's reason. `error` says why: the worker holding it is not connected, the test is moving to another worker, no worker can run it (with placement's reason), or the test is disabled. A disabled test cannot be Run now on a control plane. |

On a control plane, Run now goes only to the test's own worker, never to another, so it
cannot overlap the test's scheduled run. A dispatched run no worker picks up within 30
seconds is closed with that reason on Activity and never runs later; one picked up and not
reported within 10 minutes is closed as unreported, and a result that arrives later
replaces that.

### `POST /api/tests` — **Admin**

Create a test definition. `201` on success.

```json
{
  "name": "Checkout Transaction",
  "file_path": "tests/example/checkout.spec.ts",
  "groups": ["production", "us-east"],
  "cron_schedule": "*/5 * * * *",
  "enabled": true,
  "ignore_https_errors": false,
  "env_scope": ["TARGET_URL", "TEST_USER_PASSWORD"],
  "apdex_t_s": 8,
  "apdex_target": 0.85
}
```

`name` and `file_path` are required; the rest have defaults.

`apdex_t_s` (seconds) and `apdex_target` (a score from 0 to 1) override the
deployment's performance defaults for this test; `null` or absent inherits them.
Stored in milliseconds, and read back as `apdex_t_ms` on the test row. The same
rules as [`PUT /api/settings/performance`](#put-apisettingsperformance--operator):
each value a number or `null` (a string `"8"` or a boolean is `400`, never
coerced), T at least 0.001 s (one millisecond, the smallest the column holds),
the target between 0 and 1; a T above 15 s is accepted. The name `(deployment)`
is refused: it is the reserved name under which the defaults' change history is
recorded.

**`file_path` must name a spec the service actually discovered** — a definition
pointing at nothing is unconstructible, not merely detectable. Upload the spec
first via `POST /api/specs` if it is not already on disk.

**This route skips the draft checklist**, and stays for scripts and deployment
repos. The web UI adds tests through [drafts](#drafts) instead, which read the
name from the file and require a passing test run. A `file_path` that a draft
or a test made from a draft already uses is refused with `409`: a second test
on that file would not have passed its checklist. So is a file used by a test
whose code was [edited in the browser](#editing-a-live-tests-code), or one with
an edit waiting: the monitor owns that file, and a second test on it would
lock the first out of its editor.

**`env_scope` is the list of environment variable names this test is allowed to
read**, and it is the only way a spec receives credentials. It cannot be
inferred from the spec — specs resolve `process.env[name]` dynamically — so it
has to be declared. A name listed here is passed whatever it is called, which
also means a variable outside the legacy `TEST_`/`TARGET_` prefixes is
delivered *only* if declared.

Omitting `env_scope` here defaults it to `[]` — "this test needs no
credentials" — never to unscoped. (Tests predating this field can be *unscoped*
in the database, which passes every `TEST_`/`TARGET_` variable in the
environment and logs a warning naming the test and the variables it exposed on
every run. A test created through this route is never in that state.)

Names are trimmed and de-duplicated. **Refused with `400`, nothing written:**
- a name that is not a valid environment variable (`[A-Za-z_][A-Za-z0-9_]*`);
- a name beginning `AUTH_` or `VAULT_`. Those families are the monitor's own secrets
  (directory and OIDC credentials, the session key, the CyberArk client key), and a spec
  is arbitrary code. The scheduler also withholds them at run time from a definition
  that reached the database another way, and logs that it did.

Other defaults: `groups` `[]`, `cron_schedule` `null` (manual), `enabled` true,
`ignore_https_errors` false.

```json
{
  "ok": true,
  "name": "Checkout Transaction",
  "nextRun": "14:35",
  "schedule": "Every 5 minutes",
  "env_not_set": [],
  "warnings": []
}
```

`warnings` is non-empty when the name equals no `test('…')` title in the spec file.
Runs are recorded under the Playwright title and SL1 reads them by the registered name,
so with a mismatch the file runs but neither the UI's test page nor SL1 ever shows a
result for this name. It is advisory, like `env_not_set`, because the file may be edited
next:

```json
"warnings": [{
  "code": "name-matches-no-title",
  "titles": ["Expenses Portal"],
  "message": "No test in tests/expenses/portal.spec.ts is titled \"Expenses portal\". …"
}]
```

No warning is given when there is nothing reliable to compare: a file that does not
parse, or whose titles are not plain string literals.

`env_not_set` lists declared names that are not set in this monitor's environment
(names only, never values). It is advisory: the test is registered anyway, because the
variable may be added to `.env` next. But it is usually a typo, which would otherwise
surface as `Required env var … is not set` in the first failed run.

`nextRun` is when it will first run — no restart is needed; the scheduler
re-reads definitions on its sync interval. It is `null` when the test is
disabled or has no schedule.

| Status | Meaning |
|---|---|
| 400 | Missing name or the reserved name `(deployment)`, unknown/undiscovered `file_path`, invalid cron expression (the expression is echoed back), an invalid or reserved `env_scope` name (the name is echoed back), or an `apdex_t_s`/`apdex_target` that is not a number or null, or outside its range. |
| 409 | `A test named "..." already exists.` |

### `DELETE /api/tests/:name` — **Admin**

Delete a test and its run history. **Terminal — no retirement window, no undo.**

Three things are true afterwards: SL1 stops seeing the test, its runs and steps
are destroyed, and its cron history in Activity remains. A waiting code change
and the test's kept code versions go with it. Consider
`GET /api/tests/:name/export.csv` and `GET /api/tests/:name/spec` first.

**The spec file** (`specFile` in the response):

| `outcome` | When |
|---|---|
| `removed` | An uploaded file (`uploads/...`) that no other test or draft uses. It is deleted, with its folder once empty, and audited on its path as `DELETE /api/specs` does. |
| `kept-shared` | An uploaded file another test or a draft still uses. It stays; `usedBy` names them. |
| `kept-host` | A `tests/` file. It belongs to the operator on the host and is never removed. |
| `not-found` | An uploaded file that was already gone. |
| `failed` | An uploaded file that could not be removed. The test is still deleted; the file then shows on Tests under the files no definition names, where it can be deleted. |

```json
{ "ok": true, "name": "Checkout Transaction", "runsDeleted": 1842, "screenshotsRemoved": 37, "tracesRemoved": 2,
  "specFile": { "path": "uploads/shop/checkout.spec.ts", "outcome": "removed" } }
```

The purge runs in one transaction. On failure it returns
`500 {"error": "Delete failed; nothing was removed."}` — the rollback means
exactly that, nothing was half-deleted.

### `GET /api/tests/:name/spec` — **Admin**

The test's spec file, as a `text/plain` attachment named after the test, never
cached. `404` for an unknown test or a file that is not there. The delete panel
offers it so the code can be kept before the test and its file go.

### `PATCH /api/tests/:name/enabled` — **Operator**

Pause or resume a test's schedule. Body `{"enabled": true}` (required boolean).
Returns `{"ok": true, "enabled": true}`.

### `PATCH /api/tests/:name/ignore-https-errors` — **Operator**

Body `{"ignore_https_errors": true}` (required boolean). Returns
`{"ok": true, "ignore_https_errors": true}`.

Useful against a target serving an incomplete certificate chain — a defect
browsers hide but containers and collectors do not.

### `PATCH /api/tests/:name/documentation-url` — **Operator**

Set or clear a runbook link shown on the test's page. Body
`{"documentation_url": "https://wiki.example.com/runbooks/checkout"}`.

`null` or `""` clears the link — that is a real answer, not a validation
failure. Only `http` and `https` are accepted, and the URL must have a hostname;
a rejected value returns `400` with the reason and the value echoed back, so it
does not have to be retyped. The stored value is the parsed, normalised form.
Returns `{"ok": true, "documentation_url": "..."}`.

Note that `npm run seed` does **not** overwrite this field: seed owns the
definition, the UI owns the annotation.

### `PATCH /api/tests/:name/schedule` — **Admin**

Change a test's cron schedule. Send **either** a preset id **or** a raw
expression, never both.

```json
{ "preset": "m5" }
```

```json
{ "expression": "0 */2 * * *" }
```

Preset ids: `m5`, `m10`, `m15`, `m20`, `m30`, `h1`, `h4`, `h12`, and `manual`
(which clears the schedule). An empty-string or `null` `expression` also sets
the test to manual.

```json
{
  "ok": true,
  "expression": "0 */2 * * *",
  "label": "Every 2 hours",
  "nextRun": "16:00",
  "nextRunRelative": "in 28 minutes"
}
```

| Status | Meaning |
|---|---|
| 400 | Both `preset` and `expression` sent, neither sent, unknown preset, or an invalid cron expression (echoed back rather than cleared). |
| 404 | Test not found. |

**Stored expressions are never rewritten.** Nothing parses a saved expression
and re-serialises it, and preset matching is exact — an equivalent spelling
deliberately does not match a preset. A schedule that matches no preset is shown
raw. **Five minutes is the most frequent interval offered**, not the fastest
representable: a synthetic transaction drives a real browser against a real
application, so the interval is load on the monitored system too. Anything
faster is still settable through a raw expression.

### `PATCH /api/tests/:name/env-scope` — **Admin**

Replace the variables a test may read. Same rules as `env_scope` on
[`POST /api/tests`](#post-apitests--admin): names are trimmed and de-duplicated,
and an invalid name or an `AUTH_*`/`VAULT_*` name is refused with nothing
written.

```json
{ "env_scope": ["SL1_URL", "SL1_USER", "SL1_PASSWORD"] }
```

```json
{ "ok": true, "env_scope": ["SL1_URL", "SL1_USER", "SL1_PASSWORD"], "env_not_set": [] }
```

`[]` means "needs no credentials". **`null` is refused**: it is the legacy
*unscoped* state, which passes every `TEST_`/`TARGET_` variable, and nothing
creates it on purpose. This is the route that scopes an old unscoped test.

| Status | Meaning |
|---|---|
| 400 | `env_scope` missing or not an array, an invalid name, or a reserved name. Nothing written. |
| 404 | Test not found. |

### `PATCH /api/tests/:name/groups` — **Admin**

Replace a test's groups — which `?group=` the SL1 endpoint finds it under.
Trimmed, blanks dropped, de-duplicated.

```json
{ "groups": ["skylar-one-journey"] }
```

Returns `{ "ok": true, "groups": [...] }`; `400` if `groups` is not an array,
`404` for an unknown test. **A group is part of the SL1 contract:** moving a test
to another group moves it to another Virtual Device's poll, and the old device
stops seeing it.

### `PATCH /api/tests/:name/application` — **Operator**

Set a test's [Application](#applications), which Skylar One arranges its devices
under (schema 34). JSON only, like the account actions; the tier check runs
first. Both roles.

```json
{ "application_id": 3 }
```

`null` leaves the test with none, so it appears under Undeclared. Returns
`{ "ok": true, "application": { "id": 3, "name": "Shop" } }` (`"application": null`
for none); `400` when `application_id` is neither a positive whole number nor
`null`, `403` below Operator, `404` for an unknown test or Application. A change is
recorded in the test's history; setting the Application it already has records
nothing. A test's groups are not touched, and `npm run seed` never changes a
test's Application.

### `PATCH /api/tests/:name/name` — **Admin**

Rename a test. JSON only, like the account actions (`415` for another content
type, `400` for a body that is not an object); the tier check runs first.

```json
{ "name": "Checkout Transaction (EU)" }
```

The test keeps its id, its spec title and its SL1 key, so its step indexes,
start time and SL1 device identity are unchanged. In one transaction its runs,
hourly and availability counts and SL1 request record move to the new name;
its attempts and change history move from when it took its current name, so a
deleted test that once had the same name keeps its own. The old name becomes an
alias of the test, and the rename is recorded in its history. SLOs, stored
values, step thresholds and placement are keyed by the test and need nothing.

```json
{ "ok": true, "name": "Checkout Transaction (EU)", "previousName": "Checkout Transaction",
  "url": "/ui/tests/Checkout%20Transaction%20(EU)", "orphanRunsRemoved": 0, "warnings": [] }
```

`orphanRunsRemoved` counts runs a hand-run had left under the new name while no
test had it; they are removed, as Go live removes them. `warnings` lists, without
refusing: a name that is also a group (SL1 asks for a group first), and an old
name SL1 asked for in the last day (a device still named after it will collect
this test).

`400` for a name that is empty, unchanged, `(deployment)`, over 128 characters,
or contains `&`, `#`, `%` or `+`; `403` below Admin; `404` for an unknown test;
`409` when another test has the name or a draft has chosen it, or (schema 33)
when one of the test's added-location device names, `<test> @ <location>`, would
pass 128 characters, or would be one that Skylar One would answer with a group or another test, because its lookup tries those first and ignores punctuation and case (`Checkout @ Paris` and a group `checkout-paris`).

### `PATCH /api/tests/:name/labels` — **Admin**, control plane only

Where a test runs: its location and, optionally, its network zone, in the
vocabulary of worker labels. Mounted only when `SYNTH_ROLE=control-plane`; an
all-in-one monitor runs every test itself and answers `404`.

```json
{ "labels": ["location=Paris", "zone=dmz"] }
```

At most one `location=` and one `zone=`; each value is 1 to 64 letters, digits,
spaces, dots, underscores or hyphens, starting with a letter or digit. An empty
array is no labels: the deployment's default location (the first location any
worker reported), any zone. Returns `{ "ok": true, "labels": [...] }`; `400`
for a body that is not an array (checked before validation, so `null` never
becomes `[]`), a label outside the vocabulary, or (schema 30) a key no
[location](#locations--admin-control-plane-only) has, `403` below Admin, `404` for
an unknown test, `409` (schema 33) for a change to the location while the test runs
from a second location, or while its home location is removed: the labels are the
home location's, and it can change only while it is the test's only location. Audited in the test's history. The change re-runs placement:
a test is never placed on a named worker, and a test already running elsewhere
is never moved in one step. In this version a running test is not moved at
all: it stays on its worker, and its placement says which worker could take it.

### Locations of a test — **Admin**, control plane only

Schema 33. A test runs at its **home location** (its labels') and at any location
added to it, each on a worker there, on the test's own schedule. Mounted only when
`SYNTH_ROLE=control-plane`; `404` on an all-in-one monitor. JSON only: the tier
check runs first, then a body that is not a JSON object is `400` and any
`Content-Type` but `application/json` is `415`. Each change is audited in the test's
history and re-runs placement.

`POST /api/tests/:name/locations` adds one: `{ "location_id": 7 }`, a
[location](#locations--admin-control-plane-only) that exists. `201`:

```json
{ "ok": true, "locations": [
  { "key": "loc-1/net-2", "name": "London / Inside", "home": true },
  { "key": "loc-1/net-3", "name": "London / Outside", "home": false }
] }
```

Refused with the reason in `error`: `400` for a missing `location_id` or one no
location has, or when the added location's Skylar One device name,
`<test> @ <location>`, would be over 128 characters or contain `&`, `#`, `%` or `+`;
`409` when the test already runs there, when its home location is not known yet (no
worker has reported a location), when the location overlaps one it holds, or when
the device name is one that Skylar One would answer with a group or another test, because its lookup tries those first and ignores punctuation and case (`Checkout @ Paris` and a group `checkout-paris`). A
geo-only location reaches every network at that geo, so a test cannot hold a geo and
a network there: a geo-only **home** must be narrowed to a network first (change its
labels while it is the test's only location), then the network added. Adding the
home location back after it was removed makes it the home again.

`DELETE /api/tests/:name/locations/:locationId` removes one, by the location's id,
with a `{}` body. `200`, with the same `locations` list. The test stops running
there and keeps the runs it made. `404` for an unknown location or one the test does
not run from; `409` for the test's last location. Removing the home location is
allowed while another remains: its Skylar One device stays discovered and collects
nothing, and a code change's test run then runs at the earliest-added location
left.

### `PATCH /api/tests/:name/file-path` — **Admin**

Point a test at a different spec file — the same check as on create: it must
be a file discovery found under the tests directory.

```json
{ "file_path": "tests/skylar-one/journey.spec.ts" }
```

Returns `{ "ok": true, "file_path": "...", "warnings": [] }`; `400` (path echoed)
for a file that is not there, `404` for an unknown test. `warnings` is the same
name-and-title check as on create: non-empty when the new file has no test titled
with this test's name.

**What these three have in common.** Each updates the row in place, so the
test's run history, its name, its SL1 indexes and its start offset are all
unchanged — the alternative was `DELETE` and re-create, which destroys history.
The scheduler reads the row when a run fires, so a change applies from the next
run with no reschedule. Each change is written to the audit history. There is no
rename: a new name is a new SL1 index and a new start slot, so it is a new test.

### `PATCH /api/tests/:name/performance-target` — **Operator**

Override the test's performance target: the T (seconds) a run must complete
within to be *satisfied*, and the Apdex score the test is held to. A test
definition file still wins: the next seed overwrites it with the definition's value, and an
override the seed omits resets to inherit.

```json
{ "t_s": 8, "target": 0.9 }
```

**`null` means inherit the deployment default; a key left out is unchanged.**
Seconds on the wire, milliseconds in the database; null is stored as NULL,
never 0. The body must be a JSON object (`415` otherwise, like the account
routes), and each value a number or null — a string `"8"` is `400`.

```json
{
  "ok": true,
  "t_s": 8,
  "target": 0.9,
  "notes": [],
  "effective": {
    "scoring": "on",
    "t_s": 8,
    "target": 0.9,
    "window_n": 24,
    "t_source": "test",
    "target_source": "test"
  }
}
```

`effective` is what the test is now judged against: each value and where it
came from (`test` or `default`). While the deployment has no default T or
target, it is `{ "scoring": "off", "window_n": 24 }` — an override alone does
not switch scoring on. `notes` carries the timeout note when T is above 15 s
(4T is past the 60 s test timeout, so such a run can only be frustrated by
failing). Each changed field is written to the audit history as `apdex_t_s`
or `apdex_target`, in seconds and score text.

| Status | Meaning |
|---|---|
| 400 | A value that is not a number or null, T below 0.001 s, or a target outside 0 to 1. Every reason at once. Nothing written. |
| 404 | Test not found. |
| 415 | Not `application/json`. |

### `PATCH /api/tests/:name/vitals-alert` — **Admin**

Switch the test's Web Vitals alert on or off. Off is the default for every
test. While it is on, the test's `(whole run)` row in
[`/api/results/latest`](#transaction-fields-on-the-whole-run-row) carries
`vitals_over_threshold` as a number; while it is off, as `null`.

```json
{ "enabled": true }
```

`enabled` must be a JSON boolean; `"true"` and `1` are refused. The switch is
UI/API-owned: `POST /api/tests` and `npm run seed` never change it, so a
re-seed cannot silently turn an alert off. Returns `{ "ok": true, "enabled":
true }`. A real change is written to the audit history as `vitals_alert`.

| Status | Meaning |
|---|---|
| 400 | `enabled` missing or not a boolean. Nothing written. |
| 403 | Not an Admin. |
| 404 | Test not found. |
| 415 | Not `application/json`. |

### `PUT /api/tests/:name/vitals-thresholds/:step` — **Admin**

Set one step's *good* and *poor* lines for one vital. `:step` is the step's
title, URL-encoded. Thresholds are stored against the step's normalised SL1
name (`{test}__{step}`), so a step renamed in its spec returns to the
defaults.

```json
{ "metric": "lcp", "good": 2, "poor": 3.5 }
```

`metric` is one of `ttfb`, `fcp`, `lcp`, `cls`, `inp`. `good` and `poor` are
seconds for the four time vitals and unitless for `cls`, non-negative, with
`good` no greater than `poor`. A value above `poor` is rated poor and counts
towards `vitals_over_threshold`. A change applies to runs written after it;
stored verdicts are never rescored. A real change is written to the audit
history as `vitals_threshold:<step_name>:<metric>`.

```json
{ "ok": true, "step_name": "checkout_transaction__log_in", "metric": "lcp", "good": 2, "poor": 3.5 }
```

A `400` carries `fields`, one message per bad field (`metric`, `good`,
`poor`), every reason at once, so the editor can mark each input.

The defaults are Google's:

| Metric | good | poor |
|---|---|---|
| `ttfb` | 0.8 s | 1.8 s |
| `fcp` | 1.8 s | 3 s |
| `lcp` | 2.5 s | 4 s |
| `cls` | 0.1 | 0.25 |
| `inp` | 0.2 s | 0.5 s |

| Status | Meaning |
|---|---|
| 400 | Unknown metric, a value that is not a non-negative number, or `good` above `poor`. Nothing written. |
| 403 | Not an Admin. |
| 404 | Test not found. |
| 415 | Not `application/json`. |

### `DELETE /api/tests/:name/vitals-thresholds/:step` — **Admin**

Reset the step to the defaults for every vital. Like the other write routes it
needs `Content-Type: application/json` and a JSON object body (`{}` will do;
`415` otherwise). Returns `{ "ok": true, "step_name": "…", "cleared": ["lcp"] }`,
the metrics whose overrides were removed, each written to the audit history.
`404` when the test does not exist; `403` below Admin.

### Tests that went live from a draft

A test made by [Go live](#post-apidraftsidgo-live--admin) keeps its checklist's
guarantees. `PATCH …/env-scope`, `…/groups` and `…/file-path` are refused with
`409` and change nothing if the result would not be the same test: the file
must list exactly one test titled with the test's name, no declared variable
may be left without a value, and a group may not be a near-duplicate of
another test's group. Tests created any other way are unaffected, except that
`PATCH …/file-path` refuses any test a file that a draft or a draft-made test
owns, as `POST /api/tests` does, and refuses a test whose code was edited in
the browser (see [Editing a live test's code](#editing-a-live-tests-code)).
`PUT /api/specs` on any live test's file makes a waiting change rather than
replacing it.
`npm run seed` refuses to rewrite such a test, or to use a file a draft or such
a test owns, and exits `1` after seeding everything else.

### `PUT /api/tests/:name/values/:variable` — **Admin**

Set one of a draft-made test's values. `{"kind": "setting", "value": "…"}` stores
a setting (one line, at most 4096 characters); `{"kind": "default"}` leaves the
variable undelivered, even when the monitor's environment sets it, so the spec
uses its own default. `"secret"` is refused with
`400`: the monitor cannot store a secret yet, so it comes from the environment.
No test run is needed, but the change is checked first and refused with `409`
if it would leave a variable without a value or change the title Playwright
reports. The history records the variable and `set`, `cleared` or
`uses the spec's default`, never the value.

### `DELETE /api/tests/:name/values/:variable` — **Admin**

Remove a stored value, with the same check. Body `{}`.

| Status | Meaning (both routes) |
|---|---|
| 200 | Written. |
| 400 | Not a variable this test may read, a secret, or a malformed value. |
| 404 | No such test. |
| 409 | The test was not made from a draft (it reads the monitor's environment), or the change would break it. |

### `GET /api/tests/:name/audit` — **Admin**

The definitional change history of one test: who changed what, when. The
reserved name `(deployment)` returns the deployment defaults' history
(see [`PUT /api/settings/performance`](#put-apisettingsperformance--operator)).

| Parameter | In | Default | Max |
|---|---|---|---|
| `limit` | query | 50 | 200 |

Returns an array. **Not `404` for an unknown test** — history outlives the
definition, so a deleted test still has a story to tell.

---

## Deployment settings

### `PUT /api/settings/performance` — **Operator**

Set the deployment's performance defaults: the T (seconds) every test is held
to unless it overrides it, the Apdex target score, and N, the number of recent
scored attempts the score is computed over.

```json
{ "default_t_s": 8, "default_target": 0.85, "window_n": 24 }
```

A PUT: the body replaces the record. `default_t_s` and `default_target` are a
number or `null`; **`null` clears the value, which turns scoring off for every
test**, and a key left out reads as null. `window_n` null keeps the stored
value, or 24 when none has been set. Seconds on the wire, milliseconds in the
database. The body must be a JSON object (`415` otherwise) and each value a
number or null (`400` for a string).

```json
{
  "ok": true,
  "settings": { "default_t_s": 8, "default_target": 0.85, "window_n": 24 },
  "notes": [],
  "affected": { "inherit_t": 11, "inherit_target": 12 }
}
```

`affected` counts the tests that inherit each value — how many monitors the
change reaches. `notes` carries the timeout note when T is above 15 s.

**Audited under `(deployment)`.** There is no test row to record against, so
each changed field is written to `test_audit` with `test_name` `(deployment)`,
action `defaults-updated`, the field (`default_t_s`, `default_target`,
`window_n`) and the old and new values as seconds, score and count text.
[`GET /api/tests/(deployment)/audit`](#get-apitestsnameaudit--admin) reads it.
Unchanged fields write no row.

| Status | Meaning |
|---|---|
| 400 | A value that is not a number or null, T below 0.001 s, a target outside 0 to 1, or N not a whole number from 1 to 1000. Every reason at once. Nothing written. |
| 415 | Not `application/json`. |

### `PUT /api/settings/location` — **Admin**, all-in-one only

Name an all-in-one monitor's one location, which every test runs from: the name
of its location devices in Skylar One (schema 34). JSON only.

```json
{ "location_name": "Ashburn / DMZ" }
```

An empty name or `null` unsets it, and the location reads `This monitor` again.
A name follows the rules for a location name: 1 to 64 characters after
trimming, no control characters, and none of `&`, `#`, `%` or `+`. Returns
`{ "ok": true, "location_name": "Ashburn / DMZ" }` (`null` when unset). `400` for
an invalid name, and on a control plane, where each location is named on its own
([Locations](#locations--admin-control-plane-only)); `403` below Admin. Audited
under `(deployment)`, field `location_name`, when it changes.

### Support bundles — **Admin**, all-in-one and control plane

The Support page's Support bundle button (System › Support), as an API. A bundle is the same
archive `node dist/cli/support.js bundle` writes, built by that CLI as a
background child of the server: about six minutes, most of it the performance
sample. See [the support bundle](reference/support-scripts.md#the-support-bundle).

- `POST /api/support-bundles` starts one. JSON body, every key optional:
  `{ "hideNames": false, "maskHosts": false }`; any other key is `400`. Returns
  `202 { "id": "…" }`. While one is building, `409` with the running job's id and
  progress. At most 3 starts an hour per Admin (`429` beyond); a `409` does not
  count. Audited as `support-bundle-requested`.
- `GET /api/support-bundles/:id` returns the job's state and latest progress line,
  from memory. It changes nothing. A failed job carries a fixed message: either
  `support bundle failed: <file> holds the value of <NAME>` when the self-check
  found a secret, or `support bundle failed (exit <code>)`.
- `POST /api/support-bundles/:id/download` (JSON body `{}`) sends the archive as
  an attachment with `Cache-Control: no-store`. It is a POST because every
  download is audited (`support-bundle-downloaded`). It can be repeated until the
  archive expires, 24 hours after it was built; then `404`. At most 20 downloads
  an hour per Admin.

Below Admin, each answers `403`; with no session, `401`. A worker serves none of them.

### API tokens — **Admin**

The Access page's **API tokens** section (System › Access), as an API. Mounted on an all-in-one
monitor and a control plane; a worker serves none of them. Each takes
`Content-Type: application/json` with a JSON object body, as the account actions
do. Below Admin, each answers `403`; with no session, `401`. A token cannot call
them. See [API tokens](#api-tokens) for how a token is sent and refused.

- `POST /api/api-tokens` creates one. Body
  `{ "name": "Skylar One production", "reach": "polling", "expiry": "never" }`.
  `name` is 1 to 80 characters with no control characters, unique among the
  tokens not revoked, ignoring case (`409` otherwise). `reach` is `polling` or
  `read`. `expiry` is `never`, `90d`, `1y` or `date`; with `date`, give
  `"date": "YYYY-MM-DD"`, a real date after today, meaning the end of that day in
  UTC. Anything else is `400`. Answers `201` with `Cache-Control: no-store`:

  ```json
  {
    "token": "smk_7_…",
    "id": 7,
    "name": "Skylar One production",
    "reach": "polling",
    "created_by_key": "local:admin",
    "created_by_username": "admin",
    "created_at": "2026-12-18T10:00:00.000Z",
    "expires_at": null,
    "revoked_at": null,
    "revoked_by_username": null
  }
  ```

  `token` appears in this response only, and is never logged. Audited as
  `api-token-created`.
- `POST /api/api-tokens/:id/revoke` (body `{}`) revokes one: `200
  { "id": 7, "revoked": true }`, `404` when there is no such token, `409` when it
  is already revoked. Its next call is refused. It cannot be undone. Audited as
  `api-token-revoked`.
- `POST /api/api-tokens/required` with `{ "required": true }` or
  `{ "required": false }` turns the requirement on or off, from the next call,
  with no restart. Answers `{ "required": true }`; any other body is `400`.
  Audited as `api-tokens-required` or `api-tokens-not-required`.

The token list, last use and refused calls are shown on the Access page only;
there is no API that reads them.

---

## Applications

Schema 34. Skylar One arranges a monitor's tests by **Application**, a list
Operators and Admins keep, on the web UI's Applications page (`/ui/applications`)
or with these routes. Each test has at most one ([`PATCH /api/tests/:name/application`](#patch-apitestsnameapplication--operator));
a test with none appears under **Undeclared**. Applications are separate from
groups, which keep their jobs. Every route is **Operator** except deleting an
Application that may still have tests, which is **Admin**; all are in both roles.
`POST` and `PATCH` take JSON only, and the tier check runs before anything is
read; a Viewer gets `403` on every one. Creating, renaming and deleting an
Application is logged, not audited; a test that moves is audited in its history.

`GET /api/applications` lists them by name, with how many tests have each:

```json
{ "applications": [ { "id": 3, "name": "Shop", "test_count": 12 } ] }
```

`POST /api/applications` creates one: `{ "name": "Shop" }`, `201 { "application": … }`.
`PATCH /api/applications/:id` renames one: `{ "name": "Web Shop" }`, `200
{ "application": … }`. The id never changes, so no test moves, and the former
name is kept, so the old name still finds the Application on
`/api/monitor/status?application=`. An Application device asks by its
identifier, `application:<id>`, so it keeps its own locations even when a new
Application is given the old name, which `POST` and `PATCH` allow.

A name is trimmed, and must be at most 128 characters with no control
characters and none of `&`, `#`, `%` or `+`, because it becomes a Skylar One
device name. `Undeclared` is reserved, in any case. `400` for a name that breaks
these, `409` for a name another Application has, ignoring case, and `404` for an
unknown id.

`POST /api/applications/move` moves several tests at once, to an Application or
to none (Undeclared): `{ "test_ids": [12, 15, 31], "application_id": 3 }`, with
`"application_id": null` for none. Test ids, not names, because a test can be
renamed while a page is open. All or nothing, in one transaction: `400` for an
empty or repeated id list or an id that is not a positive whole number, `404`
for an unknown test or Application, and then nothing moves. Each test that moves
gets a row in its history, as [`PATCH /api/tests/:name/application`](#patch-apitestsnameapplication--operator)
writes; one already there is skipped. Returns
`{ "ok": true, "moved": 3, "skipped": 0, "application": { "id": 3, "name": "Shop" } }`
(`"application": null` for Undeclared). In Skylar One the tests move under the
new Application's device at the next discovery.

`DELETE /api/applications/:id/empty` (**Operator**) deletes an Application that
no test has: `{ "ok": true }`. While any test has it the answer is `409`
`{ "error": "…", "test_count": 9 }` and nothing changes; the check and the
delete are one transaction, so a test moved into it meanwhile is never swept to
Undeclared. `404` for an unknown id.

`DELETE /api/applications/:id` (**Admin**) deletes one whatever it holds. Its
tests are left with none and appear under Undeclared, and its Skylar One device
goes: `{ "ok": true, "tests_undeclared": 4 }`. `404` for an unknown id, `403`
for an Operator.

---

## Specs

### `POST /api/specs` — **Admin**

Upload a Playwright spec file. JSON rather than multipart: a spec is UTF-8 text.

`filename` names exactly one folder and the file, and must end in `.spec.ts`:
`checkout/cart.spec.ts` is stored in `specs/` beside the database (in the
container, `/data/specs/checkout/cart.spec.ts`) and its stored path, the
`file_path` you register, is `uploads/checkout/cart.spec.ts`. Uploads never go
into the operator's `tests/` folder, which the container may not be able to
write; the data volume it always can, so no host step is needed. A spec in
either place runs the same, and imports the fixtures the same way with
`'@synth/fixtures/http-errors.js'`.

```json
{
  "filename": "checkout/cart.spec.ts",
  "content": "import { test, expect } from '@synth/fixtures/http-errors.js';\n...",
  "acknowledged": ["no-steps"]
}
```

A spec is code that runs inside the monitor with access to its database, so
uploading one is equivalent to Admin access — which is why the route is Admin.

Validation is layered, and the layers have different authority. **Structural
errors block** with `422` and nothing is written — the body carries an `errors`
array alongside `error`. **Quality findings never block**: the upload succeeds
and they come back in `findings`. Sending their ids in `acknowledged` does not
change the outcome; it records in the audit trail that they were seen and
accepted. Being wrong about a legitimate edge case is worse than a warning
someone clicks past.

The finding ids are `no-assertions`, `no-steps`, `fixed-sleep`,
`fragile-selector`, `hardcoded-secret` and `no-monitor-fixture`. The last is
raised when the spec imports `test` from `@playwright/test` rather than
`@synth/fixtures/http-errors.js`: it runs, but records no Web Vitals and no
HTTP errors.

```json
{
  "ok": true,
  "filePath": "uploads/checkout/cart.spec.ts",
  "testNames": ["Checkout Transaction"],
  "findings": [],
  "playwright": { ... }
}
```

`playwright` is what `playwright --list` reports for the stored file. It runs
*after* acceptance and is not validation — `--list` executes module-level code,
so it cannot gate anything.

Every upload, replacement and deletion is recorded in the change history
(`uploaded` / `replaced` / `deleted`, keyed on the stored path).

| Status | Meaning |
|---|---|
| 201 | Accepted and written. |
| 400 | Missing filename/content, an absolute path, a name without exactly one folder or not ending in `.spec.ts`, or one resolving outside the uploads folder. |
| 403 | Not an Admin. |
| 409 | That spec already exists. Use `PUT` to replace it. |
| 413 | Body over the size limit (the message names it in KB). |
| 422 | Not a usable Playwright spec. Body carries `errors` with the details; nothing was written. |
| 500 | The file could not be written. |
| 503 | Uploads are not set up on this monitor, or its uploads folder is not writable. Checked first, before the file is validated; the **Status** page's *Spec uploads* row says which. |

### `PUT /api/specs` — **Admin**

Replace an uploaded spec. The same body, validation and response as `POST`;
the file must already exist. A file no test uses is replaced in place.

**A file a live test uses is not replaced.** The new content becomes that
test's [waiting change](#editing-a-live-tests-code), held to the same checks
as a browser save, and its test run starts; the test keeps running its current
code until the change goes live. The body may carry `baseHash`, the SHA-256 hex
of the code being replaced. It is optional when no change is waiting, so
existing scripts keep working, and required when one is: send the waiting
change's hash to replace that change. `202`:

```json
{
  "ok": true, "filePath": "uploads/checkout/cart.spec.ts", "replaced": false,
  "testNames": ["Cart"], "findings": [],
  "pendingChange": {
    "test": "Cart", "changeId": 3, "codeHash": "…",
    "trial": { "outcome": "started", "logId": 41 },
    "importWarnings": [], "message": "…"
  }
}
```

When the test run could not start, `trial` is `{"outcome": "test-running"}`
(or `already-running`, `vault-unreachable`, `invalid-file-path`,
`unknown-change`, `not-started`): the change is saved, and `message` says to
run it again from the test's Source tab. Refusals change nothing and read
`{"error": "Not replaced: the test \"Cart\" uses this file. <reason>", "code": "…"}`.

| Status | Meaning |
|---|---|
| 200 | Accepted and replaced (no test uses the file). |
| 202 | A live test uses the file: its waiting change was saved. |
| 400, 403, 413, 422, 500, 503 | As for `POST`; `400` also for a `baseHash` that is not a string. |
| 404 | No uploaded spec at that path. Use `POST` to upload a new one. |
| 409 | A draft owns the file (replace it from the draft's page). For a live test's file, any refusal of a [save](#post-apitestsnamespec-change--admin): a change is waiting and no `baseHash` was sent, or the hash is stale; its test run is in progress; the content is the live code; the file is used by more than one test; or the content fails the name or variable check. |

### `DELETE /api/specs?path=uploads/<folder>/<name>.spec.ts` — **Admin**

Delete an uploaded spec. Only `uploads/` paths: a spec in `tests/` belongs to
the operator's folder and is removed there.

| Status | Meaning |
|---|---|
| 200 | Deleted. |
| 400 | A `tests/` path, or not a valid uploaded spec path. |
| 403 | Not an Admin. |
| 404 | No uploaded spec at that path. |
| 409 | A registered test uses it (delete the test, or point it at another file with `PATCH /api/tests/:name/file-path`, first), or a draft owns it (delete the draft, which removes its file). |
| 503 | As for `POST`. |

---

## Drafts

A draft is a test that does not exist yet: a spec file plus the checklist that
takes it to [Go live](#post-apidraftsidgo-live--admin). Every route is
**Admin**, because a test run executes the spec, and every write requires a
JSON object body. Nothing about a draft reaches `/api/results/latest`, the
Failures page or the test inventory.

**Every write carries `expectedRevision`**, the draft's `revision` as last read.
A stale one is `409` with *This draft changed since you loaded it*, and nothing
is written. A write whose checklist prerequisites are not done is `409` with
`incomplete`, the ids of the items still missing:

```json
{ "error": "Complete Spec file, Name, Values first.", "incomplete": ["file", "name", "values"] }
```

Item ids: `file`, `name`, `values`, `test-run`, `fault-run` (optional),
`group`, `schedule`. Their status is computed on every read, never stored, so
changing the file or a value reopens the test run.

### `GET /api/drafts` — **Admin**

`{ "drafts": [...], "registrable": [...] }`: each draft with its `id`,
`revision`, `file_path`, `chosen_name`, who started and last changed it, and
its `incomplete` items; and the spec files on disk that a draft could start
from.

### `GET /api/drafts/:id` — **Admin**

The draft's state: `draft` (its fields), `checklist` (each item's `id`,
`status` and `detail`), and `variables` (each declared variable's state:
`set`, `default`, `host` (provided by the monitor's environment) or
`missing`). A secret's value is never returned. `404` for no such draft.

### `POST /api/drafts/upload` — **Admin**

Upload a spec and start a draft from it, in one step. The body is
`{"filename": "<folder>/<name>.spec.ts", "content": "…"}`, stored as for
[`POST /api/specs`](#post-apispecs--admin), with the same `400`, `409`, `413`,
`422` and `503` refusals. It is also `422` when Playwright lists other than
exactly one test in the file; the file is removed again. `201` returns the
draft's state plus `findings` and `playwright`.

### `POST /api/drafts` — **Admin**

Start a draft from a spec already on the monitor: `{"file_path": "tests/…"}`.
`409` if a draft or a test already uses the file; `422` as for the upload.

### `PUT /api/drafts/:id/file` — **Admin**

Replace an uploaded draft's file: `{"content": "…", "expectedRevision": n}`.
`409` for a `tests/` file (fix it on the host) or while a test run is in
progress. A file that no longer lists exactly one test is refused and the old
content put back. If the reported title changed, the chosen name is cleared.

### `POST /api/drafts/:id/title` — **Admin**

Ask Playwright for the file's title, listing it with the draft's variables and
settings (never its secrets). Returns `{"title": "…", "clashesWith": null}`;
`clashesWith` names an existing test with that name. `422` when the file cannot
be listed or lists other than one test.

### `PUT /api/drafts/:id/name` — **Admin**

`{"name": "…", "expectedRevision": n}`. The name must be exactly the title the
file reports, case included (`400` names it); `409` if a test already has it.

### `PUT /api/drafts/:id/variables` — **Admin**

`{"names": ["…"], "expectedRevision": n}`: the variables the test may read, as
for `env_scope`. `AUTH_*` and `VAULT_*` are refused.

### `PUT /api/drafts/:id/values/:name`, `DELETE /api/drafts/:id/values/:name` — **Admin**

`PUT` with `{"kind": "setting", "value": "…"}` or `{"kind": "default"}` (never
delivered, even when the monitor's environment sets it), plus
`expectedRevision`; `"secret"` is refused with `400` until the monitor has a
secret store. The variable must be in the list. `DELETE` takes
`{"expectedRevision": n}`.

### `PATCH /api/drafts/:id` — **Admin**

Any of `groups` (an array; a near-duplicate of an existing group is `409` with
the existing spelling), `cron_schedule` (one of the offered intervals),
`ignore_https_errors` (boolean), and `fault_name` with `fault_value` (a
variable with a stored setting, and a value different from it), plus
`expectedRevision`. On a control plane, also `labels` (as for
`PATCH /api/tests/:name/labels`), copied to the test at Go live; elsewhere
`labels` is `400`, and the draft's state carries `labels` (`{ location, zone }`)
on a control plane only.

### `POST /api/drafts/:id/trials` — **Admin**

Start a test run: `{"kind": "normal" | "fault", "expectedRevision": n}`.
`202 {"logId": n}`. A test run is a real run with the draft's values that
nothing counts: it is excluded from the test's history, Failures, Activity and
SL1, and removed when the draft goes live or is deleted. `409` while one is in
progress; a `fault` run needs a fault switch and a passing normal run on the
current file and values. `503` when this monitor cannot start runs, with
`"status": "at-capacity"` at the concurrency cap, or with `"status": "stopping"` while
the monitor shuts down (try again once it is back).

On a control plane the run is sent to a worker that the draft's labels and declared
credentials make eligible (the checklist's own answer), and the response is the same
`202 {"logId": n}`. With no such worker connected it is
`503 {"error": "…", "status": "no-eligible-worker"}`, with the reason, and nothing is
queued.

### `GET /api/drafts/:id/trials/:logId` — **Admin**

The test run: `status` (`running`, `passed`, `failed`, `interrupted`), the
title it reported, its error, steps, output and `screenshotUrl`.

### `GET /api/drafts/:id/trials/:logId/screenshot` — **Admin**

The failure screenshot, as PNG. Unlike a live run's screenshot it is never
served without a session, and no API token reaches it.

### `POST /api/drafts/:id/trials/:logId/override` — **Admin**

Accept a failed normal test run: `{"reason": "…", "expectedRevision": n}`, one
line of at most 200 characters. Only the latest failed normal run on the
current file and values, whose title matches the name; a fault switch run can
never be overridden. The reason is recorded, and the test shows *Never passed*
after it goes live until a run passes.

### `POST /api/drafts/:id/go-live` — **Admin**

`{"expectedRevision": n}`. Re-checks every required item inside one
transaction, then creates the test, enabled on its schedule (the scheduler
picks it up within a minute), moves its values to it,
removes the draft's test runs and any earlier runs recorded under the name,
records the history and deletes the draft. `201`:

```json
{ "ok": true, "name": "Expenses Portal", "orphanRunsRemoved": 0, "message": null, "sl1": { ... } }
```

`409` with `incomplete` when an item is not done.

### `DELETE /api/drafts/:id` — **Admin**

`{"expectedRevision": n}`. Deletes the draft, its values and its test runs, and
an uploaded file unless something else now uses it. A `tests/` file is never
touched. `409` while a test run is in progress.

---

## Editing a live test's code

An Admin can change a live test's spec from the browser. A save creates the
test's **waiting change**, at most one per test, and starts a test run of it
with the live test's own variables, values and vault coordinates; the live
test keeps running its current code on schedule. The change goes live when its
test run passes, or when an Admin accepts a failed run with a reason. Every
route is **Admin**, because a spec is arbitrary code running as the monitor;
every write requires a JSON object body; and every route answers `503` when
spec uploads are not set up or not writable, before the body is read, since a
change waits for its test run under the uploads root. A test run is never
counted by SL1, run history, Failures, Activity or tester health.

The first edit of a `tests/` file **takes it over**: the monitor keeps its own
copy under `uploads/` from then on, and the host file is left as it is.

Each save, restore, discard, accepted failure, go-live and takeover is recorded
in the test's change history (`GET /api/tests/:name/audit`) under the test's
name, with the actor.

### `GET /api/tests/:name/spec-change` — **Admin**

What the editor opens:

```json
{
  "name": "Checkout", "filePath": "tests/shop/checkout.spec.ts",
  "code": "…", "baseHash": "…", "liveHash": "…",
  "change": { "id": 3, "state": "failed", "detail": "…", "accepted": false, "acceptedReason": null,
              "author": "admin", "updatedAt": "…", "takeoverPath": "uploads/shop/checkout.spec.ts", "trialLogId": 41 },
  "takeover": { "from": "tests/shop/checkout.spec.ts", "target": "uploads/shop/checkout.spec.ts", "notice": "…" },
  "imports": [{ "line": 3, "column": 1, "specifier": "./helper.js", "message": "…" }],
  "refusals": []
}
```

`code` is the waiting change's code when there is one, otherwise the whole
live file (not the Source tab's shortened view), and `baseHash` is its hash,
which a save sends back. `change.state` is `running`, `passed`, `failed`,
`interrupted` or `stale`; `change` is null when nothing waits, `takeover` null
for an uploaded test. `imports` lists relative imports that will stay as
written (the relative fixture import is rewritten to `@synth/fixtures/…` on
save). `refusals` says why editing is not possible now: a file more than one
test uses, a file over the 256 KB limit or a missing file with no earlier
version (`code` is then null), or a test run in progress. `404` for no such
test.

### `POST /api/tests/:name/spec-change` — **Admin**

Save: `{"code": "…", "baseHash": "…"}`. `201`:

```json
{ "changeId": 3, "code": "…", "warnings": [], "takeoverPath": null,
  "trial": { "outcome": "started", "logId": 41 } }
```

`code` is what was stored, after the fixture import rewrite. On a control plane a
started test run reads `{"outcome": "dispatched", "logId": 41}`: it was sent to the worker
that holds the live test. When the test run could not start, `trial` is
`{"outcome": "test-running" | "vault-unreachable" | "no-eligible-worker" | …, "message": "…"}`
and the change is saved: run it again later. `no-eligible-worker` (control plane only)
means the worker holding the test is not connected or none holds it; `message` gives the
reason. `stopping` means the monitor was shutting down; run it again once it is back.

| Status | Meaning |
|---|---|
| 400 | `code` or `baseHash` missing or not a string. |
| 409 | `baseHash` is not the hash of the code there now (another save, a go-live or a restore landed: reload); the change's test run is in progress; the code is the live code (discard instead); the file no longer declares exactly one test titled as the test's name; it reads a variable the test does not declare, or one with no value; the file is used by more than one test; the live file is missing. `code` in the body names the reason. |
| 413 | Over 256 KB. |
| 503 | Uploads unavailable, or this monitor cannot start test runs. Nothing is saved. |

### `POST /api/tests/:name/spec-change/restore` — **Admin**

`{"version": n, "baseHash": "…"}`. Saves version `n`'s code as the waiting
change and starts its test run, exactly as a save does, with the same
responses; the history row says `spec-restored`. `404` for no such version.

### `POST /api/tests/:name/spec-change/run` — **Admin**

Run the waiting change's test again without editing it, for a run that was
interrupted or failed for reasons outside the code. `{}`. `202 {"logId": n}`.
`409` while its test run is in progress, while a scheduled run of the test
holds its slot, or when the live code changed since the change was saved
(open the editor again); `404` when nothing waits; `503` when this monitor
cannot start test runs, while it shuts down, and on a control plane when no connected
worker holds the test, with the reason in `error`. On a control plane a started run is sent to the
test's worker and answers the same `202 {"logId": n}`.

### `POST /api/tests/:name/spec-change/accept` — **Admin**

Accept the waiting change's failed test run and make it live:
`{"logId": n, "reason": "…"}`, one line of at most 200 characters (`400`
otherwise). Only the change's current run, once it has failed under the test's
own name (`409` otherwise). `200 {"outcome": "live", "version": n}`; the
version records the reason. `409` with the reason when the go-live re-checks
refuse it.

### `DELETE /api/tests/:name/spec-change` — **Admin**

Discard the waiting change: `{}`. `200 {"ok": true}`. Allowed while its test
run is in progress; the run's result is then ignored. `404` when nothing
waits.

### `GET /api/tests/:name/spec-change/:changeId/trial` — **Admin**

The change's current test run: `state`, `detail`, `reportedTitle`, `error`,
`durationMs`, `steps` and `screenshotUrl`. `404` for a change that is not this
test's, or one with no test run yet.

### `GET /api/tests/:name/spec-change/:changeId/screenshot` — **Admin**

That run's failure screenshot, as PNG. Never served without a session, and
`404` for a change that is not this test's.

### `GET /api/tests/:name/spec-versions/:version` — **Admin**

A version's code: `{"version", "code", "codeHash", "savedBy", "wentLiveAt",
"overrideReason"}`. `savedBy` is null for version 1 of a host file. Admin only,
so a password pasted into a fix and later removed is not readable below Admin.

---

## SLOs

An SLO is a named, owned objective over one or more tests (its key transactions): an
availability objective, an optional speed objective, and a period of rolling 30 days or
calendar month. Its figures are computed when read, from the per-test hourly counts, and
never stored. Reading SLOs is any tier's (the pages under `/ui/slos`); every write is
**Admin**. The manual explains the measures: [Chapter 6 › SLOs and error
budgets](manual/06-operating.md#slos-and-error-budgets).

### `GET /api/slos/latest` — no session

Needs no session: a session or an [API token](#api-tokens) of either reach, and
no credential while the deployment does not require tokens.

The SL1 feed. With no query string, every SLO; with `?slo=<name>`, that SLO only, matched
exactly. An unknown name, or a repeated `?slo=`, returns an empty `slos` list with 200.
Shaped for jmespath with `index: true`, indexed by `slo_name`.

```json
{
  "container_id": "synth-monitor-01",
  "polled_at": "2026-11-08T15:05:57.246Z",
  "slos": [
    {
      "slo_name": "Online store",
      "availability": 0.9981,
      "speed": null,
      "budget_left": 0.62,
      "burn_rate_short": 0,
      "burn_rate_long": 0.4,
      "bad_runs_long": 1,
      "coverage": 1,
      "key_transactions": 2,
      "period": "rolling",
      "event_text": "Online store - https://synth.example.com/ui/slos/3",
      "availability_pct": 99.81,
      "speed_pct": null,
      "budget_left_pct": 62,
      "coverage_pct": 100
    }
  ]
}
```

`event_text` (since v0.28.0) is the SLO's name and a link to its page, the event message
SL1's SLO policies carry through `%L`. It follows the rules of the other event texts: at
most 128 characters, the name shortened before the link is cut, apostrophes as backticks,
and the name alone without `SYNTH_PUBLIC_URL`. The `_pct` fields (since v0.28.0) are the
fractions times 100 to two decimals, null where the fraction is null.

Fractions are 0 to 1, except `budget_left`, which goes below 0 when overspent. The burn
rates are multiples of the rate that would spend the budget exactly over the period, over
the current and previous hour (short) and the current and previous six (long), the worse of
the two measures; `bad_runs_long` counts the long window's bad runs. A null figure is
unmeasured: `speed` with no speed objective or with scoring off, a burn rate when runs were
expected in its window but none were counted (a window with none expected reads 0),
`coverage` when nothing was expected yet. Field table: [Chapter 8 › The SLO
payload](manual/08-reference.md#the-slo-payload). Consumed by
`docs/sl1-slo-discovery-app.yml` and `docs/sl1-slo-app.yml`.

Unlike `GET /api/results/latest`, this route records nothing: SL1's requests for an SLO
are not written anywhere.

### `POST /api/slos` — **Operator**

Create an SLO. `Content-Type: application/json` and a JSON-object body are required (`415`
/ `400`), checked after the tier, as for the account routes.

```json
{
  "name": "Online store",
  "owner": "Commerce team",
  "description": "Browse and check out",
  "availability_objective": 99.5,
  "speed_objective": 95,
  "period": "month",
  "key_transactions": ["Checkout Transaction", "Product Search"]
}
```

Objectives are **percentages**, strictly between 0 and 100 with at most three decimals,
and must be JSON numbers (`"99.5"` is refused, not coerced). `speed_objective` and
`description` may be omitted or null. `period` is `rolling` (the default when omitted) or
`month`. `key_transactions` lists at least one existing test by name.

The name is fixed for the SLO's life and must work as an SL1 device name: unique among
SLOs, at most 128 characters, and none of `& # % +`. A speed objective needs the
deployment's default T ([`PUT /api/settings/performance`](#put-apisettingsperformance--operator)).

`201 { "ok": true, "slo": { … } }`, with the stored SLO: objectives as fractions
(`0.995`) and its key transactions. One `created` row is written to the SLO's audit
history in the same transaction.

### `PUT /api/slos/:id` — **Operator**

Replace an SLO's whole definition; the body is the same as `POST`. `name` may be left out
or repeated unchanged, never changed (`400`: delete and re-create instead). Last write
wins. Each changed field writes one `updated` row to the audit history; a PUT that
changes nothing writes nothing. A speed objective equal to the stored one is accepted
while scoring is off, so an unrelated edit never drops it.

### `DELETE /api/slos/:id` — **Operator**

Delete an SLO, with a JSON-object body (`{}`). Its tests are untouched, and its audit
history is kept, with a `deleted` row holding the last definition.

| Status | Meaning (all three write routes) |
|---|---|
| 400 | A body that fails validation. `error` holds every reason, `reasons` lists them, and `fields` maps each field name to its reasons (the editor uses it to place each message beside its field) |
| 404 | No SLO with that id |
| 409 | A name taken by a concurrent create, or a key transaction deleted while saving |
| 415 | Not `application/json` |

Deleting a test removes it from every SLO it belonged to and writes a
`key-transaction-removed` row to each of those SLOs' history, against the person who deleted it.

### `GET /api/slos/report.csv?month=YYYY-MM` — Viewer

A calendar month's SLO report as CSV, one row per SLO (narrowed by `?group=` like the
pages). Without `month`, the last complete month. Columns: `slo`, `owner`,
`period_type`, `month`, `availability_objective_pct`, `availability_pct`,
`speed_objective_pct`, `speed_pct`, `speed_note`, `budget_left_pct`, `coverage_pct`,
`coverage_flagged`, `state`, `key_transactions`, `definition_changes`. A rolling SLO's
row carries that month's own figures. `definition_changes` names the dates of the edits
that recomputed the month. `Cache-Control: no-store`: an edit recomputes every month it
touches. `400 { error }` for a malformed month.

---

## Endpoints

An endpoint is a host, a port and a protocol whose certificate and DNS the monitor checks
on its own schedule, beside the test runs (schema 31). Every `https` host a scheduled run
or Run now reaches is **found** by itself; an Admin **adds** others. A check never fails a
test. Reading endpoints is any tier's (the pages under `/ui/endpoints`); every write is
**Admin**, and every write route is mounted in both roles. The states, intervals and
retirement rules are in the [endpoint checks reference](reference/endpoint-checks.md).

### `GET /api/endpoints/latest` — no session

Needs no session: a session or an [API token](#api-tokens) of either reach, and
no credential while the deployment does not require tokens.

The SL1 feed. With no query string, every endpoint not retired whose name fits in 128
characters; with `?endpoint=<name>`, that endpoint only, matched exactly and then in its
normalised form (lower-cased host, punycode, no trailing dot). An unknown name, or a
repeated `?endpoint=`, returns an empty `endpoints` list with 200. Shaped for jmespath
with `index: true`, indexed by `endpoint_key`.

```json
{
  "container_id": "synth-monitor-01",
  "polled_at": "2026-11-28T09:10:00.000Z",
  "endpoints": [
    {
      "endpoint_name": "shop.example.com:443",
      "endpoint_key": "endpoint:shop.example.com:443",
      "days_remaining": 41,
      "lifetime_left_percent": 46,
      "cert_state": "ok",
      "cert_detail": "none",
      "cert_expiring": "leaf",
      "cert_issuer": "C=US, O=Let's Encrypt, CN=R11",
      "cert_fingerprint": "3f9a…(64 hex digits)",
      "days_since_cert_change": 49,
      "dns_state": "ok",
      "dns_lookup_ms": 12,
      "minutes_since_check": 3,
      "interval_minutes": 15,
      "tests_using": 2,
      "ignores_https_errors": 0,
      "event_text": "shop.example.com:443 - https://synth.example.com/ui/endpoints/4"
    }
  ]
}
```

No value is ever empty: before a first check a state is `not_checked`, a number is `-1`
and a string `none`. `event_text` (since v0.28.0) is the endpoint's name and a link to its
page, built like every other event text (at most 128 characters, the link never cut), and
the name alone without `SYNTH_PUBLIC_URL`. Checked from several locations, the certificate fields come from
the location whose certificate is worst, the DNS fields from the one whose DNS is worst,
and `minutes_since_check` from the one checked longest ago. `tests_using` counts the tests
that reached the endpoint in the last 7 days, never naming them. A resolved address, a
CNAME, a test name, a location, a network, a worker or a resolver is never sent. Consumed
by `docs/sl1-endpoint-discovery-app.yml` and `docs/sl1-endpoint-app.yml`.

Like `GET /api/slos/latest`, this route records nothing.

### `POST /api/endpoints` — **Admin**

Add an endpoint. `Content-Type: application/json` and a JSON-object body are required
(`415` / `400`), checked after the tier, as for the account routes. Fields are validated
as sent, never coerced (`"443"` is refused).

```json
{
  "host": "mail.example.com",
  "port": 587,
  "protocol": "smtp",
  "interval_minutes": 15,
  "backups": ["10.0.0.53"]
}
```

`protocol` is `tls` (direct TLS) or one of `smtp`, `ldap`, `imap`, `pop3`, `postgres`,
`ftp`, `xmpp` (STARTTLS). `port` is 1 to 65535. `interval_minutes` is a whole number, at
least 5 (default 15). `backups` is at most two IP addresses with optional ports, `[]` for
none; omitted or `null`, the location's apply. On a control plane, `location` (a location
key) and optionally `zone` (a network key there) name where it is checked from; with
neither, the default location. On all-in-one, naming a location is `400`.

`201 { "ok": true, "outcome": "created", "endpoint": { … } }`. An endpoint with the same
host, port and protocol that was found converts to added, with the given settings:
`200`, `"outcome": "converted"`. One already added is `409`, with its `id`. The answer's
`endpoint`:

```json
{
  "id": 12, "host": "mail.example.com", "port": 587, "protocol": "smtp",
  "sl1_name": "endpoint:mail.example.com:587/smtp", "origin": "added",
  "interval_minutes": 15, "accepted_fingerprint": null, "backups": ["10.0.0.53"],
  "location": null, "zone": null, "retired_at": null, "created_at": "2026-11-28T09:00:00.000Z"
}
```

`backups` is `null` when the location's apply and `[]` when none are asked. `location`
and `zone` are `null` for the default location. `sl1_name` is fixed at creation. A host
whose name would make it longer than 128 characters is refused.

### `PATCH /api/endpoints/:id` — **Admin**

Change any of `interval_minutes`, `backups` (`null` goes back to the location's, `[]`
asks none) and `accept_fingerprint`. `accept_fingerprint` is the SHA-256 fingerprint of a
self-signed certificate the endpoint's page shows (any case, with or without colons);
`null` stops accepting it. An acceptance is stored only when a location's latest check saw
exactly that certificate; otherwise `409` and nothing changes. A value equal to the stored
one writes nothing. `200 { "ok": true, "endpoint": { … } }`. `400` with none of the three
fields.

### `POST /api/endpoints/:id/convert` — **Admin**

Keep a found endpoint as an added one, so it never retires. Body `{}`.
`200 { "ok": true, "outcome": "converted", "endpoint": { … } }`; `409` when it is
already added.

### `DELETE /api/endpoints/:id` — **Admin**

Remove an endpoint, with a JSON-object body (`{}`). `200 { "ok": true, "outcome": … }`:

| `outcome` | When |
|---|---|
| `deleted` | No test reached it in the last 7 days. It is deleted with its results and history; its audit stays |
| `found` | A test did reach it. It goes back to being a found endpoint, and retires on its own from then on |

| Status | Meaning (all four endpoint routes) |
|---|---|
| 400 | A field that fails validation; `error` says which |
| 404 | No endpoint with that id, or it is retired |
| 409 | Already added, or a fingerprint the latest check did not see |
| 415 | Not `application/json` |

### `PUT /api/settings/endpoints` — **Admin**

The deployment-wide endpoint settings. Give `trusted_cas`, `backup_resolvers`, or both
(`400` with neither).

```json
{
  "trusted_cas": "-----BEGIN CERTIFICATE-----\n…\n-----END CERTIFICATE-----\n",
  "backup_resolvers": ["10.0.0.53", "10.0.0.54"]
}
```

`trusted_cas` is a PEM bundle of the private CAs every check trusts, in both roles,
holding certificates and nothing else (`400` for a key or any other text); `null` or an
empty string trusts none. `backup_resolvers` sets the all-in-one backups (at most two,
as above; `null` for none). On a control plane `backup_resolvers` is `400`: backups are
set per location there ([Locations](#locations--admin-control-plane-only)). Each change
is audited.

```json
{
  "ok": true,
  "trusted_cas": [{ "subject": "CN=Example Internal CA", "issuer": "CN=Example Internal CA",
                    "not_after": "2031-01-01T00:00:00.000Z", "fingerprint": "…(64 hex digits)" }],
  "backup_resolvers": ["10.0.0.53", "10.0.0.54"]
}
```

---

## Users

Every route here is **Admin** except `GET /api/users/me`, and every deployment
has them. The Users page (`/ui/admin/users`) is built on them.

**Account actions are JSON-only.** `POST /api/users`,
`POST /api/users/:guid/reset-password`, `…/disable`, `…/enable` and
`DELETE /api/users/:guid` refuse any `Content-Type` but `application/json`
(`415`) and any body that is not a JSON object (`400`; send `{}` when there are
no fields). A cross-site form cannot send `application/json` without a
preflight, so this is their cross-site request defense. The tier check runs
first, so a non-Admin gets `403` whatever they send — an unparseable body
(an unknown `Content-Type`, empty or malformed JSON) included. Every `4xx` from
`/api/users*` has the `{"error": "…"}` shape.

**Common refusals** on the account actions: `401` without a session, `403
{"error": "Insufficient permissions"}` below Admin, `404 {"error": "User not
found"}` for an unknown `:guid`, `409` when the action would leave no Admin who
can sign in under the current identity source. Acting on yourself is refused
with `403` for disable, delete, reset and role changes.

Every change is recorded in the account history (who, to whom, what, when),
which data retention never prunes.

### `GET /api/users` — **Admin**

Every known user.

```json
[
  {
    "ad_guid": "a3f1...9c",
    "username": "jdoe",
    "role": "operator",
    "kind": "directory",
    "state": "active",
    "disabled": false,
    "must_change_password": false,
    "temp_password_expires_at": null,
    "created_at": "2026-06-14 09:22:41",
    "last_sign_in_at": "2026-09-01 08:03:12"
  }
]
```

`kind` is where the person signs in: `local` (a built-in account),
`directory` (LDAP) or `oidc`. `state` is what the Users page shows, most
consequential first: `disabled`, then — for built-in accounts only —
`suspended` (too many failed sign-ins), `expired` (the temporary password
lapsed unused), `awaiting` (holds a temporary password), else `active`. A
directory or SSO user is only ever `active` or `disabled`.
`temp_password_expires_at` is a UTC SQLite timestamp, or `null`.

`ad_guid` is the stable identity key, namespaced by the source that produced it:
`local:<username>` for a built-in account, the hex-encoded `objectGUID` for an
Active Directory user (as above), `<attr>:<value>` for another LDAP identity
attribute, and `oidc:<issuer>:<sub>` for an OIDC user — for Salesforce,
roughly `oidc:https://acme.my.salesforce.com:https://login.salesforce.com/id/00D…/005…`,
about 113 characters. A directory key is never the username or email: those are
renameable, and keying on them would silently make a renamed user a brand-new
Viewer. Built-in usernames cannot be renamed. Under OIDC `username` is the
email address the provider returned. Use `ad_guid` as `:guid` below,
**percent-encoded** — keys contain `:` and, under OIDC, `/`.

Records persist when a user loses directory access, so this list accumulates
people who can no longer sign in; `last_sign_in_at` is how you tell a current
colleague from a record left behind. No response ever carries a password hash.

### `GET /api/users/audit` — **Admin**

The account history, newest first: setup, every create, role change, reset, password
change, disable, enable, delete, break-glass sign-in and CLI action.

```json
{
  "entries": [
    {
      "id": 42,
      "event": "role-changed",
      "actor_key": "local:admin",
      "actor_username": "admin",
      "target_key": "local:eric",
      "target_username": "eric",
      "detail": "viewer → operator",
      "created_at": "2026-10-08 14:05:11"
    }
  ],
  "next_before": 42
}
```

`limit` (1–200, default 50) and `before` (an `id`) page it: pass `next_before`
as `before` for the next page. `next_before` is `null` once a page comes back
short. Anything else in either parameter is `400`. `actor_key` is `null` for
the recovery CLI (`actor_username` `cli`), and `target_key` is `null` for an
event with no target.

### `POST /api/users` — **Admin**, built-in accounts only

Create a built-in account with a temporary password.

```json
{ "username": "alice", "role": "operator" }
```

`username` is trimmed, lower-cased and normalized; it must then be 1–64 of
`a-z`, `0-9`, `.`, `_`, `-`, and `cli` is reserved. Returns `201`:

```json
{
  "ad_guid": "local:alice",
  "username": "alice",
  "role": "operator",
  "temporaryPassword": "k7m2-9xqd-…",
  "expiresAt": "2026-10-09T14:32:00.000Z"
}
```

with `Cache-Control: no-store`. **This response is the only copy of the
temporary password**; it is never logged. It expires after 24 hours, and the
user must choose their own password at first sign-in.

| Status | Meaning |
|---|---|
| 201 | Created; the body above |
| 400 | Username or role refused. The body carries `field` (`username` or `role`) beside `error` |
| 403 | Under LDAP or OIDC: people sign in through the directory, and break-glass Admins are created from the container (the message gives the command) |
| 409 | A built-in account with that username exists (`field: "username"`) |
| 415 | Not `application/json` |

### `POST /api/users/:guid/reset-password` — **Admin**

A new temporary password for a built-in account. Body `{}`. It also enables a
disabled account, clears its failed sign-ins (lifting a suspension), and ends
every session it holds. Returns `200` with the same shape and `Cache-Control:
no-store` as create.

| Status | Meaning |
|---|---|
| 200 | Reset; the temporary password is in the body |
| 400 | Not a built-in account: its password lives in the directory or provider |
| 403 | Your own account (use `/account/password`), or any built-in account under LDAP or OIDC — under a directory a built-in account is break-glass, reset from the container, and the message gives the command |

### `POST /api/users/:guid/disable`, `POST /api/users/:guid/enable` — **Admin**

Body `{}`. Any kind of account. Disabling ends the account's sessions on their
next request and refuses sign-in until it is enabled; for a directory or SSO
user it is the revocation. Disabling or enabling an account already in that
state changes and records nothing. Returns
`{"ad_guid": "…", "username": "…", "disabled": true|false}`.

| Status | Meaning |
|---|---|
| 403 | Disabling yourself; or enabling any built-in account under LDAP or OIDC, which is done from the container (the message gives the command) |
| 409 | Disabling the last Admin who can sign in |

### `DELETE /api/users/:guid` — **Admin**

Body `{}`. Removes the record, and with it the account's sessions. A deleted
built-in account is gone. **A deleted directory or SSO user can sign in again,
as a Viewer**, while their directory still admits them — disable them to
revoke access. Returns `{"ad_guid": "…", "username": "…", "deleted": true}`.

| Status | Meaning |
|---|---|
| 403 | Deleting yourself |
| 409 | Deleting the last Admin who can sign in |

### `PATCH /api/users/:guid/role` — **Admin**

```json
{ "role": "operator" }
```

Valid roles: `viewer`, `operator`, `admin`. Returns the updated record. A real
change is recorded in the account history.

| Status | Meaning |
|---|---|
| 400 | Invalid role (the message lists the valid ones). |
| 403 | You cannot change your own role — prevents self-lockout and removes self-elevation as a path. Or, under LDAP or OIDC, raising a built-in account's role: break-glass Admins are created from the container (the message gives the command), and lowering one is allowed. |
| 404 | User not found. |
| 409 | Cannot demote the last remaining administrator who can sign in. |

**Takes effect on that user's next request**: the role is read from the
database on every request, never carried on the session cookie. Under LDAP or
OIDC, demoting a built-in Admin also ends their session, since only Admins may
sign in as break-glass.

**`:guid` must be percent-encoded.** A bare-hex AD key is unaffected, but an
OIDC key contains `:` and `/`; sent raw it is split into path segments and the
route answers 404. The Users page encodes it already; a script must too
(`encodeURIComponent` in JavaScript, `--data-urlencode` or `jq -sRr @uri` in a
shell). Keys up to 500 decoded characters are accepted.

From a browser already signed in as an Admin:

```js
await fetch(`/api/users/${encodeURIComponent(adGuid)}/role`, {
  method: 'PATCH',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ role: 'operator' }),
});
```

### `GET /api/users/me` — **Viewer**

```json
{ "guid": "a3f1...9c", "username": "jdoe", "role": "operator", "kind": "directory", "must_change_password": false }
```

Answers during a forced password change too, so a script told `403 Password
change required` elsewhere can confirm why.

---

## Workers

These routes exist only on a control plane (`SYNTH_ROLE=control-plane`). On an
all-in-one monitor every one of them answers `404`.

### For Admins: join tokens and workers

JSON-only, like the account actions: any `Content-Type` but `application/json`
is `415`, a body that is not a JSON object is `400` (send `{}` when there are no
fields), and the tier check runs first, so a non-Admin gets `403` whatever they
send. Each change writes a `worker_audit` row naming the Admin.

#### Locations — **Admin**, control plane only

A location (schema 30) is a geo location and, optionally, a network there. Its
identity is a fixed key pair, which is exactly the `location=` and `zone=`
label values that join tokens, workers, tests and placements carry; renaming a
location changes only its names, so nothing that carries its keys moves. A
location is shown as `geo` or `geo / network`. There is no delete. These routes
log each change; they write no audit row.

`GET /api/locations` lists every location:

```json
{ "locations": [
  { "id": 4, "name": "Frankfurt / DMZ", "geo_name": "Frankfurt", "network_name": "DMZ",
    "key_location": "frankfurt", "key_zone": "dmz", "backup_resolvers": null }
] }
```

`POST /api/locations` creates one: `{ "geo_name": "Paris", "network_name": "Core" }`
for a new geo (`network_name` optional; keyed `loc-<id>` and `net-<id>`), or
`{ "geo_key": "frankfurt", "network_name": "Lab" }` for a network at an existing
geo, which shares that geo's key, so a test labelled with the geo alone runs at
any of its networks. `201 { "location": … }`. Names are 1 to 64 characters
after trimming, with no control characters, and (schema 33) none of `&`, `#`, `%`
or `+`, which a Skylar One device name `<test> @ <location>` cannot carry. `400` for a missing or invalid
name or an unknown `geo_key`; `409` for a geo name another geo has, or a
network name the geo already has (compared ignoring case).

`PATCH /api/locations/:id` renames: `{ "geo_name": "…" }` renames the geo (every
location with its key), `{ "network_name": "…" }` the network (`400` on a geo
with no network). `200 { "location": … }`; `404` for an unknown id; `409` as
above, or (schema 33) when the new name would make a test's added-location device
name, `<test> @ <location>`, longer than 128 characters, or one that a group or
another test would answer first. A rename keeps the former
display name, so a Skylar One device still named after it keeps collecting.

The same route sets the location's endpoint **backup resolvers** (schema 31):
`{ "backup_resolvers": ["10.0.0.53", "10.0.0.54:5353"] }`, at most two IP
addresses, each with an optional port (an IPv6 address with a port is
bracketed, `[2001:db8::53]:53`). `[]` means none here; `null` unsets them, so
a network row goes back to its geo row's. A network row's list replaces its
geo's. `400` for more than two, or for an entry that is not an IP address with
an optional port. Every location in the list and in the answer carries
`backup_resolvers` (`null` when none is set on that row). An endpoint's own
`backups` override both ([`PATCH /api/endpoints/:id`](#patch-apiendpointsid--admin)).
Logged, not audited, like the renames. The Workers & locations page's location editor
sends this field.

#### `POST /api/worker-tokens` — **Admin**

Issue a join token for a location that exists.

```json
{ "location_id": 4 }
```

or the location's keys, `{ "location": "frankfurt", "zone": "dmz" }`. The
token's labels are that location's keys, `location=frankfurt` and `zone=dmz`,
which every worker that enrolls with the token keeps. `400` for an unknown
location: create it first.

`201`, with `Cache-Control: no-store`:

```json
{
  "id": 3,
  "token": "sjt_3_…",
  "labels": ["location=frankfurt", "zone=dmz"],
  "location": "Frankfurt / DMZ",
  "fingerprint": null,
  "fingerprintCommand": "openssl s_client -connect <control-plane-host>:443 …"
}
```

`token` is shown this once. Only its SHA-256 is stored, so it cannot be shown
again. `fingerprint` is the SHA-256 fingerprint of the certificate the public
address (`SYNTH_PUBLIC_URL`) presents, for a worker to pin as
`SYNTH_CONTROL_PLANE_FINGERPRINT`; it is `null` when that address is not set,
is not https or did not answer, and `fingerprintCommand` is then the command
for reading it.

#### `POST /api/worker-tokens/:id/revoke` — **Admin**

No new worker can enroll with the token. Workers it already enrolled are not
affected. `200 {"id": 3, "revoked": true}`; `404` for an unknown id; `409` if it
is already revoked.

#### `POST /api/workers/:id/revoke` — **Admin**

The worker's next request is refused with `403`. Its tests stay assigned to it
until its lease runs out, so drain a worker before revoking it. `200`, `404` and
`409` as above.

### For workers

A worker is not a user. These routes take no session, and a session cookie sent
to them is ignored. Every JSON body carries `protocol`, the worker protocol
version (currently `2`); a control plane serves its own version and the one
before it, and answers anything else `426` with `{"error": "…", "protocol": N}`,
where `N` is the version the worker needs.

#### `POST /api/worker/enroll` — a join token

```json
{ "protocol": 2, "join_token": "sjt_3_…", "name": "worker-london-1" }
```

`name` is what the worker calls itself (1 to 128 printable ASCII characters); it
is shown to Admins and is not an identity. `201`, with `Cache-Control: no-store`:

```json
{ "protocol": 2, "worker_id": 12, "credential": "swc_12_…", "labels": ["location=London", "zone=dmz"] }
```

`credential` is shown this once. `401 {"error": "The join token was not accepted."}`
for a token that is wrong, unknown, malformed, revoked or expired, with no
difference between them. Limited to 10 requests a minute per source address.

Every route below needs `Authorization: Bearer <credential>`: `401` without a
valid one, `403` once the worker is revoked. Each is limited to 300 requests a
minute per worker.

#### `POST /api/worker/sync`

```json
{ "protocol": 2, "credential_names": ["SHOP_USER", "SHOP_PASSWORD"], "vault_capable": false }
```

`credential_names` are the names of the environment variables the worker can
supply to a test, never their values. An optional `labels` array may repeat the
worker's labels; a label its join token did not carry is `403` and is audited.

Every accepted sync renews the worker's lease. A worker holds its assignments
for 30 minutes after its last acknowledged sync (counted from when it sent it)
and stops scheduling them a minute before that; the control plane moves a
silent worker's tests only 32 minutes after the last sync it received,
counting from its own start when it has restarted since. Three optional fields
carry the rest of the lease's conversation:

```json
{
  "protocol": 2, "credential_names": [], "vault_capable": false,
  "released": [{ "test_id": 41, "location": "London", "epoch": 7 }],
  "gaps": [{ "test_id": 41, "location": "London", "epoch": 7,
             "from": "2026-11-17T10:29:00.000Z", "to": "2026-11-17T10:41:15.000Z", "reason": "lease-lapsed" }],
  "departing": false
}
```

`released` acknowledges `releasing` assignments the worker has let go of: it
stopped scheduling them, their runs in flight ended, and their results were
delivered. Only the epoch the worker holds counts; the test is then assigned
afresh, with a new epoch. `gaps` reports the times it stopped running a test
because its lease lapsed (`lease-lapsed`), or the results it dropped from a full buffer
(`buffer-overflow`); the control plane keeps each once, and only for a test that worker
held under that epoch at the time. `departing: true` is a
worker's last sync before it shuts down on purpose: every test it holds is
released at once, with no gap, and it is given none until it syncs again.

```json
{
  "protocol": 2,
  "revision": "9f2c41d0a7b3e685",
  "timezone": "Europe/London",
  "assignments": [{
    "test_id": 41,
    "location": "London",
    "epoch": 7,
    "state": "assigned",
    "test": {
      "name": "Checkout",
      "title": "Checkout",
      "step_prefix": "Checkout",
      "cron_schedule": "*/5 * * * *",
      "spec_hash": "3f9a…(64 hex digits)",
      "ignore_https_errors": false,
      "env_scope": ["SHOP_USER", "SHOP_PASSWORD"],
      "vault_coordinates": null,
      "values": { "SHOP_USER": "monitor@example.com" },
      "apdex": { "scoring": "on", "tMs": 8000, "target": 0.85, "windowN": 20 },
      "vitals_thresholds": [{ "step_name": "checkout__open_basket", "metric": "lcp", "good": 2500, "poor": 4000 }]
    }
  }],
  "commands": []
}
```

Protocol 2 added `title`, the title the test's spec reports, which the worker
matches results on, and `step_prefix`, the test's fixed SL1 key, which keys its
step thresholds and start offset; neither changes when the test is renamed. A
worker on protocol 1 is sent the title as `name` and thresholds keyed by it,
and is never given two tests with the same title: such a test is left to a
protocol-2 worker, or waits unplaceable with that reason. Upgrade the control
plane before its workers.

`timezone` is the control plane's cron time zone (an IANA name): the worker
schedules every assigned test in it, whatever its own `TZ`. Each assignment's
`test` carries everything a run of it reads: `spec_hash` is the SHA-256 of the
spec's current code, fetched with `GET /api/worker/specs/:hash` (`null` when the
control plane cannot read the file); `env_scope` is the declared variable list
(`null` is unscoped, which a worker refuses to run); `values` holds stored
settings by name, with `null` meaning "use the spec's default" (a stored secret
is never sent); `apdex` is `{"scoring": "off"}` or the effective target as shown;
`vitals_thresholds` lists the test's per-step Web Vitals thresholds.

`revision` is a hash of `timezone` and `assignments`, so it changes whenever
either does, including any field of an assignment's `test`. `state` is
`assigned` or `releasing` (stop scheduling it).

`commands` lists what the worker is asked to do outside its schedule, each
`{"id": n, "type": "…", "payload": {…}}`. Each command is handed over once, on one sync,
and never to a worker whose sync says `departing: true`. A worker ignores a type it does
not know. Two types exist:

- **`run`**: Run now, a draft's test run, or a live test's change trial, dispatched by the
  control plane. The attempt is already claimed; the worker runs it under the identity
  given and ships one bundle however it ends.

  ```json
  {
    "id": 88, "type": "run",
    "payload": {
      "kind": "manual",
      "run_uuid": "6f1c…",
      "test_id": 41,
      "change_id": null,
      "location": "London",
      "assignment": { "epoch": 7, "location": "London" },
      "test": { "name": "Checkout", "spec_hash": "…", "…": "as an assignment's test" }
    }
  }
  ```

  `kind` is `manual`, `draft-trial` or `change-trial`. `test_id` and `assignment` are set
  for `manual` only (its bundle is filed under the test and carries the owner's epoch);
  `change_id` for `change-trial`. `test` has an assignment's `test` shape, and
  `spec_hash` names the code to run, fetched with `GET /api/worker/specs/:hash`. A trial's
  `apdex` is `{"scoring": "off"}`. A `run` not taken within 30 seconds expires and is
  never handed over.
- **`trace-request`**: `{"run_uuid": "…"}`. An Operator asked for the failure trace this
  worker kept for that run. The worker answers with
  `POST /api/worker/traces/:runUuid` or `…/missing`.

The first location any worker reports on a sync becomes the deployment's
default location, where every unlabelled test runs; it is set once and never
moved by a later location. A sync that changes what the worker reports, or
that brings it back after more than 60 seconds without one, re-runs placement
before the assignments are read, so the response already carries what it was
given. A test is placed only on a worker that is not revoked, has synced in the
last 60 seconds, carries the test's location (and zone, if the test has one),
and reports every declared credential name nothing else supplies: a stored
value needs no worker, and a name with a vault coordinate needs
`vault_capable: true`. A test that declares no credential list is never placed
(declare its credentials).

**Endpoint checks** (schema 31; no protocol change). A worker that checks
endpoints says so on every sync with `"endpoint_checks": true` (any value but a
boolean is `400`); one that omits it is given no endpoint work. Such a worker's
answer may carry `endpoints`, the checks it is to run, which counts toward
`revision`:

```json
"endpoints": {
  "trusted_cas": ["-----BEGIN CERTIFICATE-----\n…"],
  "checks": [{
    "endpoint_id": 12, "location": "frankfurt", "sl1_name": "endpoint:shop.example.com:443",
    "host": "shop.example.com", "port": 443, "protocol": "tls",
    "interval_minutes": 15, "slot_offset_ms": 412000, "created_at": "2026-11-28T09:00:00.000Z",
    "accepted_fingerprint": null, "backups": ["10.0.0.53"]
  }]
}
```

An endpoint is given, at each location a test reached it from (an added one
at its own location), to the lowest-numbered present worker there that sends
`endpoint_checks: true`, in the endpoint's network when the location is one.
`backups` are the resolvers that apply at that location; `[]` for none. A
departing worker is given none. The results go back on
[`POST /api/worker/endpoint-results`](#post-apiworkerendpoint-results).

**Cap and build** (schema 34; no protocol change). A worker sends its
concurrency cap and build version on every sync, for its device in Skylar One:

```json
{ "protocol": 2, "credential_names": [], "vault_capable": false, "cap": 4, "build_version": "abc1234" }
```

Both are optional. `cap` is a positive whole number; `build_version` is 1 to 64
printable ASCII characters (`unknown` from an image built without a commit).
A value that breaks these is ignored rather than refused, and one left out keeps
the value last stored. Placement does not read either. They appear in
[`/api/monitor/status`](#get-apimonitorstatus)'s `workers[]`.

#### `POST /api/worker/results`

`{ "bundles": [ … ] }`, up to 8 MiB and at most 50 bundles; more than 50 is
`400` and none of them is read. The response has one receipt per bundle, in
order:

```json
{ "results": [
  { "id": "…", "ack": true,  "outcome": "stored" },
  { "id": "…", "ack": true,  "outcome": "duplicate" },
  { "id": "…", "ack": true,  "outcome": "refused", "reason": "not-owned" },
  { "id": "…", "ack": false, "outcome": "held", "reason": "unsupported-version", "needs": 1 },
  { "id": "…", "ack": false, "outcome": "retry" }
] }
```

`ack: true` means the worker deletes the bundle; `ack: false` means it keeps it.
Each bundle carries the assignment it ran under, `"assignment": {"epoch": 7,
"location": "London"}`. A bundle is stored only when the calling worker held
that test under that epoch when the run started (within a minute either side),
filed under that test's current name (whatever name the bundle carries), from a scheduled run, or from a run the control plane
dispatched to that worker under that identity; a run buffered before its test moved is
therefore still stored. Anything else is refused and recorded as
a monitor problem (`not-owned`). A stored run and attempt record the worker,
location and epoch.

#### `POST /api/worker/endpoint-results`

The endpoint checks a worker ran (schema 31), as `{ "results": [ … ] }`, at
most 100 results and 2 MiB. More than 100, or no `results` array, is `400`;
not `application/json` is `415`.

```json
{ "results": [{
  "endpoint_id": 12, "location": "frankfurt", "checked_at": "2026-11-28T09:06:52.000Z",
  "dns": { "…": "the DNS result" }, "cert": { "…": "the certificate result" },
  "first_expiry": { "notBefore": "2026-09-01T00:00:00.000Z", "notAfter": "2026-11-30T23:59:59.000Z" }
}] }
```

A result needs `dns`, `cert` or both: one without `cert` (the name did not
resolve) keeps the last certificate stored there. The answer has one receipt
per result, in order:

```json
{ "results": [
  { "endpoint_id": 12, "location": "frankfurt", "ack": true,  "outcome": "stored" },
  { "endpoint_id": 13, "location": "frankfurt", "ack": true,  "outcome": "dropped", "reason": "not-given" },
  { "endpoint_id": 12, "location": "frankfurt", "ack": true,  "outcome": "dropped", "reason": "stale" },
  { "endpoint_id": 14, "location": "frankfurt", "ack": false, "outcome": "retry" }
] }
```

`ack: true` means the worker forgets the result: it was stored, or dropped for
good. A result is stored only for an endpoint and location this control plane
gives this worker now (else `not-given`), and only when it is newer than the
one stored there (else `stale`, so stored state never goes back in time); a
`checked_at` ahead of the control plane's clock is stored as now. A result
that does not parse is dropped as `malformed`. `ack: false` (`retry`) means it
could not be stored this time and the worker sends it again. A control plane
older than endpoint checks answers `404`, and the worker drops what it holds.

#### `POST /api/worker/artifacts/:bundleId/screenshot`

The failure screenshot of the run in bundle `:bundleId`, sent before that bundle
as `Content-Type: image/png`, up to 5 MiB. `201 {"stored": true}`; `400` for a
body that is not a PNG; `415` for another content type; `429` when 200 uploads
from this worker are already waiting for their results. The bundle then carries
`"screenshot": {"uploaded": true}` and never a path.

A bundle's run may carry `"trace_on_worker": true`: the worker kept that failed run's
trace on its own volume. The control plane then offers the trace for download and fetches
it on request ([`GET /api/runs/:runId/trace`](#get-apirunsrunidtrace--operator)). It is
refused on a trial's run and on a run with no `run_uuid`.

#### `POST /api/worker/traces/:runUuid`

The trace a `trace-request` command asked for, as `Content-Type: application/zip`, at most
64 MiB. Accepted only for a request handed to the calling worker and not yet answered. The
trace is held in memory for the Operator's download and never written to the control
plane's volume. `201 {"stored": true}`; `400` for an empty body; `404` when nothing asked
this worker for that run's trace; `413` when it is too large; `415` for another content
type.

#### `POST /api/worker/traces/:runUuid/missing`

The worker no longer has that run's trace. The run then offers no trace. Accepted only for
a request handed to the calling worker: `200 {"cleared": true}`, otherwise `404`.

#### `GET /api/worker/specs/:hash`

The code of the test whose current spec file has this SHA-256, as `text/plain`.
`404` unless that test is assigned to the calling worker or is being handed to
it. It also serves the code of a `run` command dispatched to the calling worker (a
draft's file, or a waiting change's code) while that run's attempt is open, and to no
other worker.

---

## Runs and logs

### `GET /api/runs/latest` — Viewer

The most recent run of every test — what the Overview page is built from.
Returns an array of [run rows](#run-rows), including `trigger` and the four
`apdex_*` fields.

### `GET /api/runs/:runId/trace` — **Operator**

The kept Playwright trace for a failed run, as `application/zip`, for opening
with `npx playwright show-trace <file>`. Served with
`Content-Disposition: attachment; filename="<test-slug>-run-<id>-trace.zip"`
and `Cache-Control: private, no-store`.

**A trace is credential-bearing and unredacted** — it holds the values the test
typed, request and response bodies, and the monitored application's cookies and
`Authorization` headers — so unlike the screenshot it always needs a session,
no API token of any reach is accepted, and it also refuses cross-site initiators:

| Caller | Response |
|---|---|
| No session | `401` JSON, or a `302` to `/login?next=` for an HTML request |
| Viewer | `403 {"error": "Insufficient permissions"}` |
| Operator session whose **current** database role is below Operator | `403` — as on every route, the role is read on each request |
| `Sec-Fetch-Site: cross-site` | `403` (an absent header is allowed, for non-browser clients) |
| Operator or Admin | `200` |

Returns `404 {"error": "No trace for this run"}` when the run does not exist,
kept no trace, or the file is gone. Only two traces per test are kept: the
first and the latest failure of its most recent outage. Every served download
is logged at `warn` with `user`, `runId` and `test` fields.

**On a control plane** a run's trace stays on the worker that ran it; the control
plane never writes one to its volume. Ask for it with
`POST /api/runs/:runId/trace/request` (**Operator**, a JSON object body such as `{}`,
`Sec-Fetch-Site: cross-site` refused): the worker sends it on its next sync. That POST
answers `202 {"status": "fetching"}`, `200 {"status": "ready"}` when it has already
arrived, or the `503` and `410` below. The GET itself never asks: it writes nothing, so a
link to it is safe to follow.

| Response | Meaning |
|---|---|
| `202 {"status": "not-requested", "message": "…"}` | Nobody has asked for it yet (or the last request went unanswered). POST the request first |
| `202 {"status": "fetching", "message": "…"}` | The worker has been asked. Ask again in a few seconds |
| `200` `application/zip` | The trace has arrived. It is **served once**: the copy is dropped as it is sent |
| `503 {"status": "worker-offline", "error": "…"}` | The worker keeping the trace is not connected. Try again when it is |
| `410 {"status": "gone", "error": "…"}` | The worker was revoked or its lease ran out, so the trace is no longer available |
| `404 {"error": "No trace for this run"}` | The worker reported it no longer has the file |

`?status=1` reports `200 {"status": "ready"}` once the trace has arrived without serving
it, and otherwise answers as above; the page polls it and then downloads. An arrived trace
is held in memory until it is downloaded or for an hour, whichever comes first (at most 16
traces, 256 MiB in all; the oldest goes first).

### `GET /api/logs` — Viewer

The cron execution audit trail, newest first.

| Parameter | In | Default | Max |
|---|---|---|---|
| `limit` | query | 50 | 100 |
| `offset` | query | 0 | — |

Returns an array.

---

## Web UI

Server-rendered HTML, not part of the machine-consumable API. Listed so the
route surface is complete.

| Path | Page |
|---|---|
| `GET /ui` | Overview — what needs attention |
| `GET /ui/tests` | The full test inventory; for Admins, drafts and **Add a test from a spec file** |
| `GET /ui/drafts/:id` | A draft's checklist (Admin) |
| `GET /ui/failures` | Failures across all tests |
| `GET /ui/activity` | The cron audit trail |
| `GET /ui/admin/users` | People › Users: search, sort and filter by role, status and sign-in source; create, reset, disable, enable, delete, roles (Admin) |
| `GET /ui/applications` | Organise › Applications: every Application with its tests, Undeclared pinned first; search, filters, create, rename, delete and **Move to…** (every tier reads; the controls for Operator and Admin) |
| `GET /ui/admin/performance-targets` | Organise › Performance targets: the deployment defaults and every test's effective values (Operator) |
| `GET /ui/slos` | SLOs: every SLO, at-risk first, and the monthly report control |
| `GET /ui/slos/:id` | An SLO's detail: key transactions, budget across the period, burn rates, coverage, definition history |
| `GET /ui/slos/new`, `GET /ui/slos/:id/edit` | The SLO editor (Operator) |
| `GET /ui/slos/report?month=YYYY-MM` | The printable monthly SLO report |
| `GET /ui/endpoints` | Endpoints: every endpoint not retired, worst first; for Admins, **Add endpoint** and the endpoint settings (trusted CAs, and in all-in-one the backup resolvers) |
| `GET /ui/endpoints/:id` | An endpoint's page: the chain as served, DNS by location and resolver, the tests that reach it, its changes and what Skylar One receives |
| `GET /ui/endpoints/new`, `GET /ui/endpoints/:id/edit` | The endpoint editor: add one, or change its interval and backups (Admin) |
| `GET /ui/system/status` | System › Status: the deployment diagram, a health card per topic, the optional features and the variable that turns each on, and this build (every tier; a card links to its page for Admins only) |
| `GET /ui/system/access` | System › Access: sign-in and its break-glass Admins, break-glass activity, API tokens and refused calls, token expiry, and a Secrets section (vault, credential scoping, TLS verification) (Admin) |
| `GET /ui/system/skylar-one` | System › Skylar One: the Skylar One API row, event links and the SL1 naming rows (Admin) |
| `GET /ui/system/workers` | System › Workers & locations: on an all-in-one the location name and readiness to split; on a control plane workers, placement, locations, join tokens and enrolled workers; endpoint-check problems (Admin) |
| `GET /ui/system/load` | System › Load: the concurrency cap and load, the start spread and the retention periods (Admin) |
| `GET /ui/system/updates` | System › Updates: this build and where the backup and upgrade steps are (Admin) |
| `GET /ui/system/support` | System › Support: the support bundle, the host support script, the `create-admin` command and the manuals (Admin) |
| `GET /ui/posture` | The old Deployment page's address: redirects to `/ui/system/status`, keeping `?group=`. Writes nothing |
| `GET /ui/tests/:name` | Test detail |
| `GET /ui/tests/:name/:tab` | Test detail tab — `runs`, `steps`, `failures`, `performance`, `source`, `schedule`, `skylar`, `endpoints` |
| `GET /login`, `GET /logout`, `POST /logout` | Session (every method). Sign-out ends the session in that browser only |
| `POST /login` | Built-in or LDAP sign-in (404 under OIDC) |
| `POST /login/local` | Break-glass sign-in for built-in Admins (LDAP and OIDC only; 404 under built-in accounts) |
| `GET /login/oidc`, `GET /login/oidc/callback` | OIDC sign-in: start, and the provider's return (404 otherwise) |
| `GET /setup`, `POST /setup` | Claim a monitor that has no Admin, with the one-time code from its log |
| `GET /account/password`, `POST /account/password` | Change your own password; forced while you hold a temporary one (built-in accounts) |

All UI pages accept `?group=` to filter to one group. The filter lives only in
the URL, never in the session, so a filtered view is bookmarkable. An unknown
group renders all groups with a notice rather than an empty table.

---

## Quick reference

| Method | Path | Tier |
|---|---|---|
| GET | `/api/health` | none |
| GET | `/api/results/latest?group=` | API token, or none while tokens are not required |
| GET | `/api/runs/:runId/screenshot` | API token, or none while tokens are not required |
| GET | `/api/runs/:runId/trace` | **Operator** |
| POST | `/api/runs/:runId/trace/request` | **Operator** (control plane: ask a worker for a kept trace) |
| GET | `/api/monitor/status` | API token, or none while tokens are not required |
| GET | `/api/tests` | Viewer, or a Read token |
| GET | `/api/tests/:name` | Viewer, or a Read token |
| GET | `/api/tests/:name/runs` | Viewer, or a Read token |
| GET | `/api/tests/:name/runs/:runId/steps` | Viewer, or a Read token |
| GET | `/api/tests/:name/status` | none, or a Read token |
| GET | `/api/tests/:name/export.csv` | Viewer, or a Read token |
| GET | `/api/tests/:name/audit` | **Admin** |
| POST | `/api/tests` | **Admin** |
| POST | `/api/tests/:name/run` | **Operator** |
| DELETE | `/api/tests/:name` | **Admin** |
| PATCH | `/api/tests/:name/enabled` | **Operator** |
| PATCH | `/api/tests/:name/ignore-https-errors` | **Operator** |
| PATCH | `/api/tests/:name/documentation-url` | **Operator** |
| PATCH | `/api/tests/:name/schedule` | **Admin** |
| PATCH | `/api/tests/:name/env-scope` | **Admin** |
| PATCH | `/api/tests/:name/groups` | **Admin** |
| PATCH | `/api/tests/:name/labels` | **Admin** (control plane) |
| POST | `/api/tests/:name/locations` | **Admin** (control plane) |
| DELETE | `/api/tests/:name/locations/:locationId` | **Admin** (control plane) |
| PATCH | `/api/tests/:name/name` | **Admin** |
| PATCH | `/api/tests/:name/file-path` | **Admin** |
| PATCH | `/api/tests/:name/performance-target` | **Operator** |
| PATCH | `/api/tests/:name/vitals-alert` | **Admin** |
| PUT, DELETE | `/api/tests/:name/vitals-thresholds/:step` | **Admin** |
| PUT | `/api/settings/performance` | **Operator** |
| GET, POST | `/api/applications` | **Operator** |
| PATCH | `/api/applications/:id` | **Operator** |
| POST | `/api/applications/move` | **Operator** |
| DELETE | `/api/applications/:id/empty` | **Operator** |
| DELETE | `/api/applications/:id` | **Admin** |
| PATCH | `/api/tests/:name/application` | **Operator** |
| POST | `/api/api-tokens`, `/api/api-tokens/:id/revoke`, `/api/api-tokens/required` | **Admin** |
| POST | `/api/support-bundles` | **Admin** |
| GET | `/api/support-bundles/:id` | **Admin** |
| POST | `/api/support-bundles/:id/download` | **Admin** |
| POST | `/api/specs` | **Admin** |
| PUT | `/api/specs` | **Admin** |
| DELETE | `/api/specs` | **Admin** |
| PUT, DELETE | `/api/tests/:name/values/:variable` | **Admin** |
| GET | `/api/drafts`, `/api/drafts/:id` | **Admin** |
| POST | `/api/drafts`, `/api/drafts/upload` | **Admin** |
| PUT | `/api/drafts/:id/file`, `/api/drafts/:id/name`, `/api/drafts/:id/variables`, `/api/drafts/:id/values/:name` | **Admin** |
| POST | `/api/drafts/:id/title`, `/api/drafts/:id/trials`, `/api/drafts/:id/trials/:logId/override`, `/api/drafts/:id/go-live` | **Admin** |
| GET | `/api/drafts/:id/trials/:logId`, `…/screenshot` | **Admin** |
| PATCH | `/api/drafts/:id` | **Admin** |
| DELETE | `/api/drafts/:id`, `/api/drafts/:id/values/:name` | **Admin** |
| GET | `/api/tests/:name/spec-change`, `…/spec-change/:changeId/trial`, `…/spec-change/:changeId/screenshot`, `/api/tests/:name/spec-versions/:version` | **Admin** |
| POST | `/api/tests/:name/spec-change`, `…/spec-change/restore`, `…/spec-change/run`, `…/spec-change/accept` | **Admin** |
| DELETE | `/api/tests/:name/spec-change` | **Admin** |
| GET | `/api/users` | **Admin** |
| GET | `/api/users/audit` | **Admin** |
| POST | `/api/users` | **Admin** |
| PATCH | `/api/users/:guid/role` | **Admin** |
| POST | `/api/users/:guid/reset-password` | **Admin** |
| POST | `/api/users/:guid/disable` | **Admin** |
| POST | `/api/users/:guid/enable` | **Admin** |
| DELETE | `/api/users/:guid` | **Admin** |
| GET | `/api/users/me` | Viewer |
| GET | `/api/runs/latest` | Viewer, or a Read token |
| GET | `/api/logs` | Viewer, or a Read token |
| GET | `/api/slos/latest` | API token, or none while tokens are not required |
| GET | `/api/slos/report.csv` | Viewer, or a Read token |
| POST | `/api/slos` | **Operator** |
| PUT | `/api/slos/:id` | **Operator** |
| DELETE | `/api/slos/:id` | **Operator** |
| GET | `/api/endpoints/latest` | API token, or none while tokens are not required |
| POST | `/api/endpoints`, `/api/endpoints/:id/convert` | **Admin** |
| PATCH | `/api/endpoints/:id` | **Admin** |
| DELETE | `/api/endpoints/:id` | **Admin** |
| PUT | `/api/settings/endpoints` | **Admin** |
| GET, POST | `/api/locations` | **Admin** (control plane) |
| PATCH | `/api/locations/:id` | **Admin** (control plane) |
| POST | `/api/worker-tokens` | **Admin** (control plane) |
| POST | `/api/worker-tokens/:id/revoke` | **Admin** (control plane) |
| POST | `/api/workers/:id/revoke` | **Admin** (control plane) |
| POST | `/api/worker/enroll` | a join token |
| POST | `/api/worker/sync`, `/api/worker/results`, `/api/worker/endpoint-results`, `/api/worker/artifacts/:bundleId/screenshot` | a worker credential |
| GET | `/api/worker/specs/:hash` | a worker credential |
| POST | `/api/worker/traces/:runUuid`, `/api/worker/traces/:runUuid/missing` | a worker credential |

"Viewer" means any signed-in user. Every deployment requires sign-in: only the
paths listed under [Paths reachable without a session](#paths-reachable-without-a-session)
answer without one, and the five polled routes while the deployment does not
require [API tokens](#api-tokens). "API token" means a token of either reach;
"Read token" a token with the *Read* reach. `GET /api/tests/:name/status` is marked "none" because any
signed-in user may call it, but it still needs a session.

---

## Examples

```bash
# Health, and which build is answering
curl -s https://monitor.example.com/api/health | jq

# What SL1 sees for a group
curl -s 'https://monitor.example.com/api/results/latest?group=production' | jq

# Sign in and keep the session cookie (built-in accounts or LDAP; OIDC is a
# browser flow with no password endpoint — sign in through the browser instead)
curl -s -c jar.txt -X POST https://monitor.example.com/login \
  --data-urlencode 'username=jdoe' --data-urlencode 'password=...'

# List tests using that session
curl -s -b jar.txt https://monitor.example.com/api/tests | jq

# Run a test now (Operator)
curl -s -b jar.txt -X POST \
  'https://monitor.example.com/api/tests/Checkout%20Transaction/run' | jq

# Pause a test (Operator)
curl -s -b jar.txt -X PATCH \
  'https://monitor.example.com/api/tests/Checkout%20Transaction/enabled' \
  -H 'Content-Type: application/json' -d '{"enabled": false}' | jq

# Create a built-in account (Admin); the temporary password is in the response, once
curl -s -b jar.txt -X POST https://monitor.example.com/api/users \
  -H 'Content-Type: application/json' -d '{"username": "alice", "role": "viewer"}' | jq

# Disable it (Admin); its sessions end on their next request
curl -s -b jar.txt -X POST https://monitor.example.com/api/users/local%3Aalice/disable \
  -H 'Content-Type: application/json' -d '{}' | jq

# Export a test's history before deleting it
curl -s -b jar.txt -OJ \
  'https://monitor.example.com/api/tests/Checkout%20Transaction/export.csv'
```
