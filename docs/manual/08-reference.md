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
| `MAX_CONCURRENT_RUNS` | from the container limits | Most runs in flight at once. Unset, it is `(pids_limit − 50) ÷ 100` or `(memory − 256 MB) ÷ 450 MB`, whichever is smaller, where memory is the container's limit or, without one, the host's. A value that is not a positive whole number is logged and ignored ([Chapter 6 › Capacity](06-operating.md#capacity)) |
| `SYNTH_WEB_VITALS` | unset (capture on) | `off` turns Web Vitals capture off for every test. Any other value is logged at start and leaves capture on. Delivered to every test whatever its `env_scope` ([Chapter 6 › Web Vitals](06-operating.md#web-vitals)) |
| `TRUSTED_PROXY_ADDRS` | the address `nginx` resolves to | Proxy addresses whose `X-Real-IP` header names the client for rate limiting and sign-in throttling. Set it only when the reverse proxy is not the bundled `nginx` service; entries that are not IP addresses are logged and ignored |

### Control plane and workers

Unset, the monitor runs as one container, as it always has. See
[Chapter 6 › Control plane and workers](06-operating.md#control-plane-and-workers).

| Variable | Default | Purpose |
|---|---|---|
| `SYNTH_ROLE` | unset (`all-in-one`) | `all-in-one`, `control-plane` or `worker`. Unset or empty is `all-in-one`. Any other value stops the container at start-up |
| `SYNTH_CONTROL_PLANE_URL` | unset | **Worker, required.** The control plane's address. Must be `https://`, with no username or password in it |
| `SYNTH_JOIN_TOKEN` | unset | **Worker.** The join token issued on the control plane's Deployment page, exchanged once for the worker's own credential. Required until that credential is stored as `worker-credential.json` beside the worker's database; ignored, with a warning, once it is |
| `SYNTH_CONTROL_PLANE_CA` | unset | **Worker.** Path to a PEM CA bundle the control plane's certificate must chain to |
| `SYNTH_CONTROL_PLANE_FINGERPRINT` | unset | **Worker.** The control plane certificate's SHA-256 fingerprint: 64 hexadecimal digits, with or without a colon between each pair. A worker needs this or `SYNTH_CONTROL_PLANE_CA` (or both); no setting turns the check off |

On a control plane, `SYNTH_PUBLIC_URL` (above) is also where the Deployment page reads the
certificate fingerprint it shows when an Admin issues a join token. Without it, or when it
is not `https://` or does not answer, the page shows the `openssl` command for reading the
fingerprint instead. On a worker, `MAX_CONCURRENT_RUNS` and the container limits set that
worker's own cap; a control plane runs no test.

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
`vault_cert_expiring` · `near_capacity` · `monitor_failure`), `detail` (`running_to_schedule` ·
`never_run` · `manual_only` · `disabled` · `unknown_schedule` · `overdue` · `vault_fetch_failed` ·
`cert_expires_soon` · `skipped_at_capacity` · `browser_launch_failed` · `browser_crashed` ·
`browser_closed_early` · `worker_died` · `out_of_threads` · `watchdog_killed` · `spawn_failed`,
and on a control plane `awaiting_worker` · `worker_lost` · `unplaceable` · `lease_lapsed` ·
`buffer_overflow` · `vault_blocked_on_worker`),
`last_run` and `seconds_since_last_run` (the last application run; a monitor problem is not one).

Full detail: [`api.md`](../api.md#sl1-integration).

## The SLO payload

`GET /api/slos/latest`, with no sign-in. With no query string it lists every SLO (the SLO
discovery application reads it); `?slo=<name>` returns that one SLO, matched exactly (the
SLO application polls it as the device's name). An unknown name returns an empty list.
It writes nothing.

| Field | Type | Meaning |
|---|---|---|
| `slo_name` | string | The SLO's name, fixed at creation. The SL1 index and device name |
| `availability` | number or null | Share of the period's scheduled attempts on the key transactions that passed, 0 to 1. Null before any attempt |
| `speed` | number or null | Share of passed runs within their own T, 0 to 1. Null with no speed objective, with Apdex scoring off, or before any scored run |
| `budget_left` | number or null | `1 − bad runs ÷ allowed`, the worse of the two measures. Below 0 when overspent. Null until the period has data |
| `burn_rate_short` | number or null | Burn rate over the current and previous hour, as a multiple of the sustainable rate. Null when runs were expected in the window but none were counted; 0 when none were expected |
| `burn_rate_long` | number or null | The same over the current and previous six hours |
| `bad_runs_long` | number | Bad runs in the long window |
| `coverage` | number or null | Share of expected runs so far in the period that ran, capped at 1. Null when nothing was expected yet |
| `key_transactions` | number | How many key transactions the SLO has |
| `period` | string | `rolling` (30 days) or `month` (calendar month, in the monitor's timezone) |

Top level: `container_id`, `polled_at`, `slos`. The owner, the description, the
objectives, the key transactions' names and any T are never sent.

**What the monitor stores** (schema 22): `slos` (each definition), `slo_key_transactions`
(which tests each SLO covers; a deleted test leaves every SLO), `slo_audit` (every
definition change, kept after its SLO is deleted) and `run_availability_counts` (per test
and hour: scheduled attempts, passed and failed; 400 days, deleted with the test). No SLO
figure is stored: each is computed from the counts when it is read.

## PowerPack contents (v0.9.1)

v0.9.1 is the current file, with the same content as v0.9. It contains everything in the three tables below: what v0.6 and
v0.7 added, then discovery (v0.8), then SLO devices (v0.9).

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
| Service template | Synthetic Monitor: Skylar One | Business → IT → Edge, Journey, Synthetic Monitor health Device Services. Edge and Journey select their device by name; Synthetic Monitor health selects the *Synthetic Monitor \| Monitor* class or a device named *Synthetic Tester* |
| Execution environment | Low-code Tools v104 | Carried in the PowerPack. Accounts for most of its 19 MB |
| Licence | Administrative (embedded) | Installed content is editable and exportable. No credential is carried: create one (Chapter 4, Step 2) |

v0.8 adds discovery: *Synth Monitor: Discovery*, the *Synthetic Monitor \| Monitor* and
*Synthetic Monitor \| Test* device classes and the *Synthetic Monitor* Guided Discovery
card ([Chapter 4, Step 1](04-connecting-skylar-one.md#step-1-import-the-powerpack)).

v0.9 adds SLO devices, and changes nothing above:

| Type | Name | Notes |
|---|---|---|
| Dynamic Application | Synth Monitor: SLO Discovery | Snippet Configuration, 15 min, on the root device. Objects: SLO Name (Device Name), SLO ID (Unique Identifier, `slo:<name>`). Definition: [`sl1-slo-discovery-app.yml`](../sl1-slo-discovery-app.yml) |
| Dynamic Application | Synth Monitor: SLO | Snippet Performance, 5 min, on each SLO device. Objects: Availability, Speed, Budget Left, Burn Rate (Short), Burn Rate (Long), Bad Runs (Long), Coverage, Key Transactions (group 1), Period (group 2). Definition: [`sl1-slo-app.yml`](../sl1-slo-app.yml) |
| Device class | Synthetic Monitor \| SLO | One per SLO, aligned *Synth Monitor: SLO*. *Synthetic Monitor \| Monitor* also aligns *SLO Discovery* |
| Threshold | Burn rate multiple (K) | On *Synth Monitor: SLO*. Integer, default **6**, overridable per device |
| Threshold | Minimum bad runs (M) | On *Synth Monitor: SLO*. Integer, default **3**, overridable per device |
| Alerts | 4 | Burning fast (both burn rates ≥ K and bad runs in the long window ≥ M) / burn rate back to normal · budget exhausted (budget left ≤ 0) / budget restored |
| Event policies | Synth SLO: burning fast (Major) · Synth SLO: burn rate back to normal (Healthy) · Synth SLO: budget exhausted (Critical) · Synth SLO: budget restored (Healthy) | Each Healthy policy auto-clears its pair. The Major and Critical expire after 30 minutes |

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
| GET | `/api/slos/latest`, `/api/slos/latest?slo=` | none |
| GET | `/api/slos/report.csv?month=YYYY-MM` | Viewer |
| POST | `/api/slos` | **Admin** |
| PUT / DELETE | `/api/slos/:id` | **Admin** |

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

## Split command

Converts an all-in-one monitor into a control plane
([Chapter 6 › Converting an all-in-one monitor](06-operating.md#converting-an-all-in-one-monitor)).
Run it inside the monitor container, with the same prefix as the account command.

| Command | Does |
|---|---|
| `node dist/cli/split.js preflight [--workers <file.json>]` | Lists everything that would stop this monitor working as a control plane with workers, by test or draft. With `--workers`, checks each test's location and credentials against the planned workers. Exits 1 while anything blocks |
| `node dist/cli/split.js convert [--workers <file.json>]` | Runs the pre-flight and refuses if anything blocks. Otherwise backs up the database beside it as `backup-before-split-<time>.db` and prints the steps to finish. Changes no row |

The workers file is a JSON array of
`{ "name": …, "labels": ["location=…", "zone=…"], "credentials": ["NAME", …], "vault": false }`;
every worker needs a `location=` label. Like the account command, it refuses to run as root
and refuses a database at a different schema version from its own build.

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
