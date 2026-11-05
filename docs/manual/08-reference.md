# 8. Reference

## Configuration variables

All of these are set in `.env` on the monitor host. Recreate the monitor after a change
(`docker compose up -d --force-recreate monitor nginx`; nginx must be recreated with it to follow the monitor to its new container).

### Core

| Variable | Default | Purpose |
|---|---|---|
| `TZ` | `America/New_York` | Timezone for cron schedules and the 02:00 cleanup |
| `CONTAINER_ID` | cloud availability zone, else `local-dev` | This monitor's name in the UI and the SL1 payload |
| `SYNTH_PUBLIC_URL` | unset | The UI's public address, used as the base of event links. `http(s)` only, with no query, fragment or credentials. An invalid value is logged and ignored |
| `LOG_LEVEL` | `info` | `debug` · `info` · `warn` · `error` |
| `DB_PATH` | `/data/synth-monitor.db` | Database file. Screenshots, traces and the generated `session.key` live beside it |
| `TESTS_DIR` | `/app/tests` | Where specs are discovered. Must match the `tests` volume mount |
| `PLAYWRIGHT_IGNORE_HTTPS_ERRORS` | `false` | Global target-certificate bypass. Prefer the per-test TLS toggle |
| `DEBUG_BIND_ADDRESS` | `127.0.0.1` | Interface the `debug` service publishes on |
| `SYNTH_WEB_VITALS` | unset (capture on) | `off` turns Web Vitals capture off for every test. Any other value is logged at start and leaves capture on. Delivered to every test whatever its `env_scope` ([Chapter 6 › Web Vitals](06-operating.md#web-vitals)) |
| `TRUSTED_PROXY_ADDRS` | the address `nginx` resolves to | Proxy addresses whose `X-Real-IP` header names the client for rate limiting and sign-in throttling. Set it only when the reverse proxy is not the bundled `nginx` service; entries that are not IP addresses are logged and ignored |

### Starter tests

| Variable | Used by | Purpose |
|---|---|---|
| `SL1_URL` | Login Page, Edge, Journey | Base URL of the SL1 UI |
| `SL1_USER`, `SL1_PASSWORD` | Journey | A **local** SL1 account (not SSO) |
| `SL1_ALLOW_SELF_SIGNED` | Edge | `true` lets the chain step pass for a deliberately self-signed SL1. A missing intermediate still fails |

Your own tests' variables can have any name. A test receives only the names in its
`env_scope`.

### Sign-in, roles and vault

With none of these set, sign-in uses the monitor's built-in accounts. No variable is needed
for that.

| Group | Variables | Reference |
|---|---|---|
| LDAP / AD | `AUTH_LDAP_URL` (on-switch), `AUTH_LDAP_BIND_DN`, `AUTH_LDAP_BIND_PASSWORD`, `AUTH_LDAP_SEARCH_BASE`, `AUTH_LDAP_GATING_GROUP_DN`, plus optional filter, suffix, ID attribute, membership mode and TLS CA | [Sign-in reference › Configuration (LDAP)](../reference/authentication.md#configuration-ldap) |
| OpenID Connect | `AUTH_OIDC_ISSUER_URL` (on-switch), `AUTH_OIDC_CLIENT_ID`, `AUTH_OIDC_CLIENT_SECRET`, `AUTH_OIDC_REDIRECT_URI`, plus optional scopes, display name, verified-email and allowed domains | [Sign-in reference › OpenID Connect](../reference/authentication.md#openid-connect) |
| Shared | `AUTH_SESSION_KEY` (optional; 64 hex characters from `openssl rand -hex 32`, otherwise generated into `session.key`), `AUTH_BOOTSTRAP_ADMINS` (directory and SSO users only). `AUTH_DISABLED` is retired and ignored | [Sign-in reference › Session key](../reference/authentication.md#session-key) |
| CyberArk | `VAULT_CCP_URL` (on-switch), `VAULT_APP_ID`, `VAULT_CLIENT_CERT`, `VAULT_CLIENT_KEY`, `VAULT_CLIENT_KEY_PASSPHRASE`, `VAULT_CA` | [CyberArk reference](../reference/cyberark.md#cyberark-credential-retrieval) |

`.env.example` documents every variable in place.

## The SL1 payload

`GET /api/results/latest?group=<group or device name>`, with no sign-in. One row per step
of each test in the group, plus one whole-run row per test.

| Field | Type | Meaning |
|---|---|---|
| `step_name` | string | The SL1 index: `{test}__{step}`, lower-case, with runs of other characters collapsed to `_` |
| `display_name` | string | `Test > Step` |
| `test_name` | string | The test |
| `run_id` | number | The run this row comes from. Screenshot: `/api/runs/{run_id}/screenshot` |
| `status` | number | `1` passed, `0` failed. On the whole-run row, `0` only when no step shows the failure |
| `duration_s` | number | Seconds, two decimals. On the whole-run row, the whole run |
| `error` | string or null | Bounded error summary. The full text stays in the UI |
| `http_error_count` | number | HTTP 4xx/5xx responses the page received during the run |
| `last_run` | string | When the run started (ISO 8601, UTC) |
| `consecutive_failures` | number | Runs in a row this **test** has not passed. Same on every row of the test |
| `failure_url` | string or null | `<SYNTH_PUBLIC_URL>/ui/tests/<test>/latest-failure`. Null without a public URL |
| `event_text` | string | `display_name`, plus ` - <failure_url>` when configured. Byte-stable across polls, at most 240 characters |
| `transaction_status` | number | **Whole-run row only.** `1` when the latest run itself passed, else `0`. The run's own status, unlike `status`, which stays `1` when a step already shows the failure |
| `apdex` | number or null | **Whole-run row only.** The rolling Apdex score, 0 to 1, stored with the test's newest scored scheduled run. Null until an Admin sets performance defaults, and for a test that has no scored run yet |
| `apdex_target` | number or null | **Whole-run row only.** The target that score was judged against. Null together with `apdex`. T is never sent |
| `runs_below_target` | number | **Whole-run row only.** How many of the newest scored runs in a row scored below their own target. `0` when unscored |
| `performance_event_text` | string | **Whole-run row only.** `display_name`, plus ` - <SYNTH_PUBLIC_URL>/ui/tests/<test>/performance` when configured. Byte-stable like `event_text` |
| `vitals_over_threshold` | number or null | **Whole-run row only.** How many of the newest scheduled runs in a row, within the window N, had some step's page vital above its *poor* line. Null unless an Admin switched on the test's vitals alert. Independent of Apdex scoring |

Step rows never carry the six whole-run fields, not even as null, so a Dynamic
Application selects whole-run rows by the presence of `transaction_status`. The
Transactions application does exactly that.

Top level: `container_id`, `group` (the canonical group actually used),
`polled_at`, and `seconds_since_last_run` (null if the group has never run).

Group matching: an exact name wins. Otherwise both sides are lower-cased, with runs of
non-alphanumerics turned into `-`, and the **single** matching group is used. No match,
or two matches, returns no steps.

`GET /api/monitor/status` (no sign-in, no group) returns one entry per test:
`test_name`, `monitor_state` (`ok` · `stale` · `vault_unreachable` ·
`vault_cert_expiring`), `detail` (`running_to_schedule` · `never_run` · `manual_only` ·
`disabled` · `unknown_schedule` · `overdue` · `vault_fetch_failed` · `cert_expires_soon`),
`last_run` and `seconds_since_last_run`.

Full detail: [`api.md`](../api.md#sl1-integration).

## PowerPack contents (v0.7)

v0.7 is in preparation: it is built in the SL1 lab and attached to a release once proven by
delete-and-reinstall. v0.6, the current file, contains everything below except the
*Transactions* application, its threshold, its six alerts and its six event policies.

| Type | Name | Notes |
|---|---|---|
| Dynamic Application | Synth Monitor: Steps | Snippet Performance, 5 min. Objects: Duration, Step Name, Status, Consecutive Failures (group 1), Event Text (group 2). Definition: [`sl1-dynamic-app.yml`](../sl1-dynamic-app.yml) |
| Dynamic Application | Synth Monitor: Monitor Health | Snippet Configuration, 5 min. Objects: Test Name, Monitor State, Monitor Detail, Seconds Since Last Run. Definition: [`sl1-monitor-health-app.yml`](../sl1-monitor-health-app.yml) |
| Dynamic Application | Synth Monitor: Transactions | Snippet Performance, 5 min, whole-run rows only. Objects: Transaction Status, Apdex, Apdex Target, Runs Below Target, Consecutive Failures, Vitals Over Threshold (group 1), Event Text (group 2), Performance Event Text (group 3). Definition: [`sl1-transactions-app.yml`](../sl1-transactions-app.yml) |
| Threshold | Slow step (s) | On *Synth Monitor: Steps*. Decimal, default **10**, overridable per device |
| Threshold | Runs below target (K) | On *Synth Monitor: Transactions*. Integer, default **3**, overridable per device |
| Alerts | 14 | Step failed (2 in a row) / recovered · step slow / back under threshold · test stale / back on schedule · vault unreachable / reachable again · transaction failed (2 in a row) / recovered · Apdex below target (K in a row, not while failing) / back on target · page vitals poor (K in a row, not while failing; tests with the vitals alert on) / recovered |
| Event policies | Synth: step failed (Major) · Synth: step recovered (Healthy) · Synth: step slow (Minor) · Synth: step back under threshold (Healthy) · Synth tester: test stale (Major) · Synth tester: test back on schedule (Healthy) · Synth tester: vault unreachable (Major) · Synth tester: vault reachable again (Healthy) · Synth: transaction failed (Major) · Synth: transaction recovered (Healthy) · Synth: Apdex below target (Minor) · Synth: Apdex back on target (Healthy) · Synth: page vitals poor (Minor) · Synth: page vitals recovered (Healthy) | Each Healthy policy auto-clears its Major or Minor. Majors and Minors expire 30 minutes after their index stops reporting. Each carries a write-up |
| Dashboard | Synthetic Monitoring | Five widgets: two service tiles, active events, checks, step duration |
| Service template | Synthetic Monitor: Skylar One | Business → IT → Edge, Journey, Synthetic Tester Device Services, selecting devices by name |
| Execution environment | Low-code Tools v104 | Carried in the PowerPack. Accounts for most of its 19 MB |
| Licence | Administrative (embedded) | Installed content is editable and exportable. No credential is carried: create one (Chapter 4, Step 2) |

## API quick reference

| Method | Path | Tier |
|---|---|---|
| GET | `/api/health` | none |
| GET | `/api/results/latest?group=` | none |
| GET | `/api/monitor/status` | none |
| GET | `/api/runs/:runId/screenshot` | none |
| GET | `/api/runs/:runId/trace` | **Operator** |
| GET | `/api/tests`, `/api/tests/:name`, `…/runs`, `…/runs/:runId/steps`, `…/export.csv` | Viewer |
| GET | `/api/tests/:name/status` | none |
| POST | `/api/tests` | **Admin** |
| POST | `/api/tests/:name/run` | **Operator** |
| PATCH | `/api/tests/:name/enabled`, `…/ignore-https-errors`, `…/documentation-url` | **Operator** |
| PATCH | `/api/tests/:name/schedule`, `…/env-scope`, `…/groups`, `…/file-path`, `…/performance-target`, `…/vitals-alert` | **Admin** |
| PUT / DELETE | `/api/tests/:name/vitals-thresholds/:step` (set, or reset to the defaults) | **Admin** |
| PUT | `/api/settings/performance` | **Admin** |
| DELETE | `/api/tests/:name` | **Admin** |
| POST / PUT / DELETE | `/api/specs` (upload, replace, delete an uploaded spec) | **Admin** |
| GET / PATCH | `/api/users`, `/api/users/:guid/role` | **Admin** |
| POST | `/api/users`, `/api/users/:guid/reset-password`, `…/disable`, `…/enable` | **Admin** |
| DELETE | `/api/users/:guid` | **Admin** |

"Viewer" means any signed-in user; every monitor requires sign-in. Full reference:
[`api.md`](../api.md).

## Account command

Run inside the monitor container; it manages built-in accounts when nobody can sign in as
an Admin. Prefix each with `docker compose exec monitor` (Podman bundle:
`podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml exec monitor`).

| Command | Does |
|---|---|
| `node dist/cli/accounts.js create-admin <username>` | A new built-in Admin with a temporary password, printed once. Under a directory, a break-glass Admin |
| `node dist/cli/accounts.js reset <username>` | A new temporary password for a built-in account; also enables it, lifts a suspension and ends its sessions |
| `node dist/cli/accounts.js enable <username>` | Enables a disabled built-in account |
| `node dist/cli/accounts.js list-admins` | Built-in Admins with state and last sign-in; a count of directory/SSO Admins |

It refuses to run as root, and refuses a database at a different schema version from its
own build. Details: [Sign-in reference › The account command](../reference/authentication.md#the-account-command).

## Troubleshooting the monitor

| Symptom | Likely cause | What to do |
|---|---|---|
| nginx answers **502 Bad Gateway**; the monitor restarts repeatedly | `data/` not writable by UID 1000 (`SQLITE_CANTOPEN` in the log) | `chown -R 1000:1000 data tests` (Podman: `podman unshare chown …`), then restart |
| Monitor refuses to start, naming variables | Partial directory, SSO or vault configuration (deliberate) | Set the named variables, or remove the on-switch |
| Every page redirects to `/setup` | No Admin yet: a new or upgraded monitor | Read the setup code from `docker compose logs monitor` ([Chapter 3](03-installing-the-monitor.md#claim-the-monitor)) |
| The setup page refuses the code | The monitor restarted, so the code changed | Use the newest code in the log |
| Nobody can sign in as an Admin | Forgotten password, or the Admin left | `docker compose exec monitor node dist/cli/accounts.js reset <username>`, or `create-admin` ([Chapter 6](06-operating.md#if-nobody-can-sign-in-as-an-admin)) |
| Boxed **AUTH_DISABLED IS IGNORED** in the log | A leftover `AUTH_DISABLED` | Remove it from `.env`; sign-in is always on |
| An older build refuses to start after a rollback: "auth was configured before" | This release recorded that sign-in is in use | On the older build only, set `AUTH_DISABLED=true` ([Chapter 6](06-operating.md#upgrading-to-built-in-accounts)) |
| A test fails immediately: `Required env var X is not set` | X missing from `.env`, or not in the test's `env_scope` | Add X to `.env` and recreate the monitor; add it to `env_scope` with `PATCH /api/tests/:name/env-scope` (no recreate needed) |
| Every test is **stale** | Scheduler stalled, or the host is overloaded | **Activity** page; `docker compose logs monitor`; check capacity |
| One test is **stale** | Its runs take longer than its interval, or it hangs (watchdog kills it at 5 minutes) | Lengthen its interval; look at its step durations |
| Passes by hand, fails on schedule | Different network path, timing, or a session limit from leaked sessions | Compare the screenshot and trace; add `afterEach` logout |
| `/ui/` gives 404 | The route is `/ui` with no trailing slash | Use `https://<host>/ui` |
| Event links point at the wrong host | `SYNTH_PUBLIC_URL` unset or stale | Set it to the address people use. The **Deployment** page confirms it |
| Sign-in shows "Invalid username or password" for everyone | Gating group or directory configuration | Check the startup probe lines in the log. See [Sign-in reference › Recovering from a lockout](../reference/authentication.md#recovering-from-a-lockout) |
| **Performance** tab says *No Web Vitals: capture off or unavailable* | `SYNTH_WEB_VITALS=off`, or the spec imports `test` from `@playwright/test` rather than the monitor's fixture | The **Deployment** page's *Web Vitals capture* row; the spec's imports |
| One built-in user keeps failing with the right password | Someone guessed at the account 100 times; it is suspended for 15 minutes | Wait, use a browser that has signed in to it before, or have an Admin reset it |

For SL1-side problems, see [Chapter 4 › Troubleshooting](04-connecting-skylar-one.md#troubleshooting).
