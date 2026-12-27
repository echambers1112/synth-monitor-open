# 8. Reference

## Configuration variables

All of these are set in `.env` on the monitor host. Recreate the monitor after a change
(`docker compose up -d --force-recreate monitor nginx`; nginx must be recreated with it to follow the monitor to its new container).
A recreate deletes the containers' logs; [save them first](06-operating.md#where-logs-live-and-how-long-they-are-kept) if you need them.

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
| `START_SPREAD` | `wide` | How far past its cron tick each scheduled run starts. `wide`: anywhere in the test's interval, at most 5 minutes. `narrow`: within 2 minutes (and half the interval), the only behaviour before this setting's default changed. Each test keeps the same second every time either way. On a control plane its workers follow it, and their own value is ignored with a warning. Any other value is logged and ignored. See [Capacity](06-operating.md#capacity) |
| `SYNTH_WEB_VITALS` | unset (capture on) | `off` turns Web Vitals capture off for every test. Any other value is logged at start and leaves capture on. Delivered to every test whatever its `env_scope` ([Chapter 6 › Web Vitals](06-operating.md#web-vitals)) |
| `SYNTH_TELEMETRY` | unset (on) | `off` turns runtime telemetry off in every role: nothing is measured and no `synth_telemetry` line is written, and the start-up line says `Telemetry: off`. Any other value is logged and leaves it on ([Chapter 6 › My monitor is slow, why?](06-operating.md#my-monitor-is-slow-why), [Telemetry reference](../reference/telemetry.md)) |
| `SYNTH_TELEMETRY_EVENT_MS` | `1000` | A database operation, job or event-loop stall this long, in milliseconds, gets its own telemetry line at once. A value that is not a positive whole number is logged and ignored |
| `SYNTH_TELEMETRY_SLOW_MS` | `100` | A database operation this long, in milliseconds, counts as `slow` in the minute line. A value that is not a positive whole number is logged and ignored |
| `TRUSTED_PROXY_ADDRS` | the address `nginx` resolves to | Proxy addresses whose `X-Real-IP` header names the client for rate limiting and sign-in throttling. Set it only when the reverse proxy is not the bundled `nginx` service; entries that are not IP addresses are logged and ignored |

### Control plane and workers

Unset, the monitor runs as one container, as it always has. See
[Scaling out: a control plane and workers](scaling.md).

| Variable | Default | Purpose |
|---|---|---|
| `SYNTH_ROLE` | unset (`all-in-one`) | `all-in-one`, `control-plane` or `worker`. Unset or empty is `all-in-one`. Any other value stops the container at start-up |
| `SYNTH_CONTROL_PLANE_URL` | unset | **Worker, required.** The control plane's address. Must be `https://`, with no username or password in it |
| `SYNTH_JOIN_TOKEN` | unset | **Worker.** The join token issued on the control plane's Workers & locations page (System › Workers & locations), exchanged once for the worker's own credential. Required until that credential is stored as `worker-credential.json` beside the worker's database; ignored, with a warning, once it is |
| `SYNTH_CONTROL_PLANE_CA` | unset | **Worker.** Path to a PEM CA bundle the control plane's certificate must chain to |
| `SYNTH_CONTROL_PLANE_FINGERPRINT` | unset | **Worker.** The control plane certificate's SHA-256 fingerprint: 64 hexadecimal digits, with or without a colon between each pair. A worker needs this or `SYNTH_CONTROL_PLANE_CA` (or both); no setting turns the check off |

On a control plane, `SYNTH_PUBLIC_URL` (above) is also where the Workers & locations page reads the
certificate fingerprint it shows when an Admin issues a join token. Without it, or when it
is not `https://` or does not answer, the page shows the `openssl` command for reading the
fingerprint instead. On a worker, `MAX_CONCURRENT_RUNS` and the container limits set that
worker's own cap; a control plane runs no test.

### Starter tests

| Variable | Used by | Purpose |
|---|---|---|
| `SL1_URL` | Login Page, Edge, Journey | Base URL of the SL1 UI |
| `SL1_USER`, `SL1_PASSWORD` | Journey | A **local** SL1 account (not SSO) |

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

`GET /api/results/latest?group=<group or device name>`, with an API token and no sign-in
([Chapter 7](07-security.md#api-tokens)). One row per step
of each test in the group, plus one whole-run row per test.

| Field | Type | Meaning |
|---|---|---|
| `step_name` | string | The SL1 index: `{test}__{step}`, lower-case, with runs of other characters collapsed to `_`. `{test}` is the test's fixed key, not its current name: the name for a test that existed before renaming was added, `test-<id>` for one created since, so a rename never changes an index |
| `display_name` | string | `Test > Step` |
| `step_label` | string | What SL1 labels the step with: the step title alone when the request named one test (or a group whose only member is that test), `Test > Step` for a group of tests. Apostrophes are backticks. Since v0.28.0 |
| `test_name` | string | The test |
| `run_id` | number | The run this row comes from. Screenshot: `/api/runs/{run_id}/screenshot` |
| `status` | number | `1` passed, `0` failed. On the whole-run row, `0` only when no step shows the failure |
| `duration_s` | number | Seconds, two decimals. On the whole-run row, the whole run |
| `error` | string or null | Bounded error summary. The full text stays in the UI |
| `http_error_count` | number | HTTP 4xx/5xx responses the page received during the run |
| `last_run` | string | When the run started (ISO 8601, UTC) |
| `consecutive_failures` | number | Runs in a row this **test** has not passed. Same on every row of the test |
| `failure_url` | string or null | `<SYNTH_PUBLIC_URL>/ui/t/<test id>`, a short link that opens the test's latest failure once signed in and still works after a rename (before v0.28.0 it carried the test's name). Null without a public URL |
| `event_text` | string | `display_name`, plus ` - <failure_url>` when configured; on the whole-run row, the test name alone instead of `display_name`. On the whole-run row of a failed run with a stored likely cause, the cause follows the name: `<test> - <cause> <detail> on <host> at <step> - <failure_url>`, where `<step>` is the innermost failed step, with no detail or host part when there is none and *outside a named step* when no step failed. Step rows never carry it. No count, run id, time or error text, so a step row's text is byte-stable across polls and a whole-run row's changes only when the cause, its detail, its host or its step changes. At most 128 characters, the length SL1 keeps of an event label: over that the step is cut first, then the host, then the name; the cause code, its detail and the link are never cut. Apostrophes in names are backticks, because SL1 pastes the text into quoted alert formulas |
| `transaction_status` | number | **Whole-run row only.** `1` when the latest run itself passed, else `0`. The run's own status, unlike `status`, which stays `1` when a step already shows the failure |
| `apdex` | number or null | **Whole-run row only.** The rolling Apdex score, 0 to 1, stored with the test's newest scored scheduled run. Null until an Operator or Admin sets performance defaults, and for a test that has no scored run yet |
| `apdex_target` | number or null | **Whole-run row only.** The target that score was judged against. Null together with `apdex`. T is never sent |
| `runs_below_target` | number | **Whole-run row only.** How many of the newest scored runs in a row scored below their own target. `0` when unscored |
| `performance_event_text` | string | **Whole-run row only.** The test name, plus ` - <SYNTH_PUBLIC_URL>/ui/t/<test id>/performance` when configured. Never carries the likely cause, so it is byte-stable on every poll |
| `vitals_over_threshold` | number or null | **Whole-run row only.** How many of the newest scheduled runs in a row, within the window N, had some step's page vital above its *poor* line. Null unless an Admin switched on the test's vitals alert. Independent of Apdex scoring |
| `availability_24h_pct` | number or null | **Whole-run row only.** The test's availability over the last 24 hours, in percent: passed scheduled attempts over all scheduled attempts, counted as an SLO counts them (no test run from a draft, no monitor problem). Null when nothing was counted. Since v0.28.0 |

Step rows never carry the seven whole-run fields, not even as null, so a Dynamic
Application selects whole-run rows by the presence of `transaction_status`. The
Transactions application does exactly that.

The likely cause codes in `event_text` are `dns`, `connect`, `tls`, `http_status`,
`js_error`, `element_not_found`, `assertion`, `timeout` and `unknown`. A detail code is a
browser or Node network code (`ERR_NAME_NOT_RESOLVED`, `ECONNREFUSED`, `ERR_CERT_…`), an
HTTP status (`503`), a script error class (`TypeError`), or which limit ran out
(`TEST_TIMEOUT`, `ACTION_TIMEOUT`, `EXPECT_TIMEOUT`); `assertion` and `unknown` carry none.
The host appears only as a plain name: never an IP address, port, path or query.

Top level: `container_id`, `group` (the canonical group actually used),
`polled_at`, and `seconds_since_last_run` (null if the group has never run).

Group matching: an exact name wins. Otherwise both sides are lower-cased, with runs of
non-alphanumerics turned into `-`, and the **single** matching group is used. With no
group, the value is tried the same way as a test's name, and then as a renamed test's old
name. No match, or two matches, returns no steps.

**A test at more than one location** (a control plane, schema 33). The test's own device
stands for its home location and returns the home's runs only. Each added location has a
device named `<test> @ <location>`, tried after every other match, which returns that
location's runs only; its rows' `display_name` starts with that device name, its
`step_name` ends with the location's key (`checkout__open_page__loc_1__net_3`) and its
`failure_url` ends `?location=<key>`. A group device returns each location of a test as
its own rows. On the whole-run row of such a test, `event_text` says `from <home>` on the
home device, and after a failed run's cause it lists what the other locations' runs from
the same slot did: `passes from`, `also fails from`, `could not test from` or `no result
from`, by display name, leaving out a location whose run has not arrived yet. Over the cap
the step is cut first, then the comparison shortens to counts (`passes from 1 of 2 other
locations`). A test at one location reads exactly as before. Examples:
[`api.md`](../api.md#a-test-at-more-than-one-location).

`GET /api/monitor/status` (an API token, no sign-in, no group) returns one entry per test:
`test_name`, `test_key` (the test's fixed key, as in `step_name`; discovery identifies
each test device by it from PowerPack v0.10), `monitor_state` (`ok` · `stale` · `vault_unreachable` ·
`vault_cert_expiring` · `near_capacity` · `monitor_failure`), `detail` (`running_to_schedule` ·
`never_run` · `manual_only` · `disabled` · `unknown_schedule` · `overdue` · `vault_fetch_failed` ·
`cert_expires_soon` · `skipped_at_capacity` · `browser_launch_failed` · `browser_crashed` ·
`browser_closed_early` · `worker_died` · `out_of_threads` · `watchdog_killed` · `spawn_failed`,
and on a control plane `awaiting_worker` · `worker_lost` · `unplaceable` · `lease_lapsed` ·
`buffer_overflow` · `vault_blocked_on_worker`),
`last_run` and `seconds_since_last_run` (the last application run; a monitor problem is not one).
On a control plane it also returns `locations[]` (`location_name`, and `location_key` as
`location:<key>`), one entry per location a test runs from, and a row per location added
to a test, named `<test> @ <location>` with `test_key` `<test key>@<location key>`. A
removed home location reads `ok` with detail `location_removed`.
`?location=<location name>` returns that location's rows only.

Since schema 34, for PowerPack v0.12's device tree, every field above is unchanged and
the answer adds, in both roles, `containers[]` (`container_name`, and `container_key`
`container:tests`, `container:slos`, `container:endpoints`, plus `container:workers` on a
control plane) and `applications[]` (`application_name`, and `application_key`
`application:<id>`, one per Application a test has, plus `application:undeclared`, named
Undeclared, while a test has none), and on a control plane `workers[]` (`device_name`
`<location> worker <id>`, `worker_key` `worker:<id>`, `location_name`, `last_seen`,
`seconds_since_last_seen`, `reported_cap`, `reported_version`; null where not known). An
all-in-one monitor still sends no `locations[]` at the root.
`?application=<application:<id> or application:undeclared>` returns that Application's
`locations[]` (a name, former name or Undeclared also answers), keyed
`location:<location key>@application:<id>` (on an all-in-one monitor, one row keyed with
`_local` and named the Admin-set location name, else *This monitor*).
`?location=` with such a key returns that Application's `tests[]` rows at that location.
`?worker=<worker:<id> or device name>` returns that worker's row. An unknown value returns
an empty list.

Full detail: [`api.md`](../api.md#sl1-integration).

## The SLO payload

`GET /api/slos/latest`, with an API token and no sign-in. With no query string it lists every SLO (the SLO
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
| `event_text` | string | The SLO's name, plus ` - <SYNTH_PUBLIC_URL>/ui/slos/<id>` when configured: the event message the SLO policies carry. At most 128 characters, apostrophes as backticks. Since v0.28.0 |
| `availability_pct`, `speed_pct`, `budget_left_pct`, `coverage_pct` | number or null | The same figures in percent, two decimals; null where the fraction is null. Since v0.28.0 |

Top level: `container_id`, `polled_at`, `slos`. The owner, the description, the
objectives, the key transactions' names and any T are never sent.

**What the monitor stores** (schema 22): `slos` (each definition), `slo_key_transactions`
(which tests each SLO covers; a deleted test leaves every SLO), `slo_audit` (every
definition change, kept after its SLO is deleted) and `run_availability_counts` (per test
and hour: scheduled attempts, passed and failed; 400 days, deleted with the test). No SLO
figure is stored: each is computed from the counts when it is read.

## PowerPack contents (v0.12)

v0.12 is the current file, `Synthetic_Monitor_Version-0_12.em7pp`, with 16 Dynamic
Applications. It contains everything in the tables below: what v0.6 and v0.7 added, then
discovery (v0.8), then SLO devices (v0.9), then endpoint devices and discovery by the
test's fixed key (v0.10), then the device tree (v0.12). v0.9.1 had the same content as
v0.9, built on SL1 12.3. v0.11 was never released: the changes prepared for it ship in
v0.12, and the tables show them.

| Type | Name | Notes |
|---|---|---|
| Dynamic Application | Synth Monitor: Steps | Snippet Performance, 5 min, step rows only (from v0.12; earlier versions also had a `whole_run` index). Objects: Duration, Step Name (`step_label` from v0.12), Status, Consecutive Failures (group 1), Event Text (group 2). Definition: [`sl1-dynamic-app.yml`](../sl1-dynamic-app.yml) |
| Dynamic Application | Synth Monitor: Monitor Health | Snippet Configuration, 5 min. Objects: Test Name, Monitor State, Monitor Detail, Seconds Since Last Run. Definition: [`sl1-monitor-health-app.yml`](../sl1-monitor-health-app.yml) |
| Dynamic Application | Synth Monitor: Transactions | Snippet Performance, 5 min, whole-run rows only. Objects: Transaction Status, Apdex, Apdex Target, Runs Below Target, Consecutive Failures, Vitals Over Threshold, Transaction Duration and Availability (24h) (both from v0.12) (group 1), Event Text (group 2), Performance Event Text (group 3). Definition: [`sl1-transactions-app.yml`](../sl1-transactions-app.yml) |
| Threshold | Slow step (s) | On *Synth Monitor: Steps*. Decimal, default **10**, overridable per device |
| Threshold | Runs below target (K) | On *Synth Monitor: Transactions*. Integer, default **3**, overridable per device |
| Alerts | 14 | Step failed (2 in a row) / recovered · step slow / back under threshold · test stale / back on schedule · vault unreachable / reachable again · transaction failed (2 in a row) / recovered · Apdex below target (K in a row, not while failing) / back on target · page vitals poor (K in a row, not while failing; tests with the vitals alert on) / recovered |
| Event policies | Synth: step failed (Major) · Synth: step recovered (Healthy) · Synth: step slow (Minor) · Synth: step back under threshold (Healthy) · Synth tester: test stale (Major) · Synth tester: test back on schedule (Healthy) · Synth tester: vault unreachable (Major) · Synth tester: vault reachable again (Healthy) · Synth: transaction failed (Major) · Synth: transaction recovered (Healthy) · Synth: Apdex below target (Minor) · Synth: Apdex back on target (Healthy) · Synth: page vitals poor (Minor) · Synth: page vitals recovered (Healthy) | Each Healthy policy auto-clears its Major or Minor. Majors and Minors expire 30 minutes after their index stops reporting. Each carries a write-up |
| Dashboard | Synthetic Monitoring | Five widgets: two service tiles, active events, checks, step duration |
| Service template | Synthetic Monitor: Skylar One | Business → IT → Edge, Journey, Synthetic Monitor health Device Services. Edge and Journey select their device by name; Synthetic Monitor health selects the *Synthetic Monitor \| Monitor* class or a device named *Synthetic Tester* |
| Execution environment | Low-code Tools v104 | Carried in the PowerPack. Accounts for most of its 19 MB |
| Licence | Administrative (embedded) | Installed content is editable and exportable. No credential is carried: create one, with the monitor's API token as its password (Chapter 4, Step 2) |

v0.8 adds discovery: *Synth Monitor: Discovery*, the *Synthetic Monitor \| Monitor* and
*Synthetic Monitor \| Test* device classes and the *Synthetic Monitor* Guided Discovery
card ([Chapter 4, Step 1](04-connecting-skylar-one.md#step-1-import-the-powerpack)).

v0.9 adds SLO devices, and changes nothing above:

| Type | Name | Notes |
|---|---|---|
| Dynamic Application | Synth Monitor: SLO Discovery | Snippet Configuration, 15 min, on the root device. Objects: SLO Name (Device Name), SLO ID (Unique Identifier, `slo:<name>`). Definition: [`sl1-slo-discovery-app.yml`](../sl1-slo-discovery-app.yml) |
| Dynamic Application | Synth Monitor: SLO | Snippet Performance, 5 min, on each SLO device. Objects: Availability, Speed, Budget Left, Burn Rate (Short), Burn Rate (Long), Bad Runs (Long), Coverage, Key Transactions, and from v0.12 Availability %, Speed %, Budget Left %, Coverage % (group 1), Period (group 2), Event Text (group 3, from v0.12). Definition: [`sl1-slo-app.yml`](../sl1-slo-app.yml) |
| Device class | Synthetic Monitor \| SLO | One per SLO, aligned *Synth Monitor: SLO*. *Synthetic Monitor \| Monitor* also aligns *SLO Discovery* |
| Threshold | Burn rate multiple (K) | On *Synth Monitor: SLO*. Integer, default **6**, overridable per device |
| Threshold | Minimum bad runs (M) | On *Synth Monitor: SLO*. Integer, default **3**, overridable per device |
| Alerts | 4 | Burning fast (both burn rates ≥ K and bad runs in the long window ≥ M) / burn rate back to normal · budget exhausted (budget left ≤ 0) / budget restored |
| Event policies | Synth SLO: burning fast (Major) · Synth SLO: burn rate back to normal (Healthy) · Synth SLO: budget exhausted (Critical) · Synth SLO: budget restored (Healthy) | Each Healthy policy auto-clears its pair. The Major and Critical expire after 30 minutes |

v0.10 adds endpoint devices and identifies test devices by the test's fixed key, and
changes nothing else above. It is built on SL1 12.3.1, so it installs on 12.3 and 12.5:

| Type | Name | Notes |
|---|---|---|
| Dynamic Application | Synth Monitor: Endpoint Discovery | Snippet Configuration, 15 min, on the root device. Objects: Endpoint Name (Device Name), Endpoint ID (Unique Identifier, the endpoint's SL1 name). Definition: [`sl1-endpoint-discovery-app.yml`](../sl1-endpoint-discovery-app.yml) |
| Dynamic Application | Synth Monitor: Endpoint | Snippet Performance, 5 min, on each endpoint device. Gauges: Days Remaining, Lifetime Left (%), Days Since Change, Lookup Time (ms), Minutes Since Check, Check Interval (min), Tests Using, Ignores HTTPS Errors. Labels: Certificate State, Certificate Detail, Expiring Certificate, Issuer, Fingerprint, DNS State, and from v0.12 Event Text. Definition: [`sl1-endpoint-app.yml`](../sl1-endpoint-app.yml) |
| Device class | Synthetic Monitor \| Endpoint | One per endpoint, aligned *Synth Monitor: Endpoint*. *Synthetic Monitor \| Monitor* also aligns *Endpoint Discovery* |
| Thresholds | Minor expiry days (30) · Minor lifetime percent (33) · Major expiry days (14) · Major lifetime percent (20) · Critical expiry days (7) · Slow lookup ms (500) · Missed intervals (3) | On *Synth Monitor: Endpoint*. Integer, overridable per device |
| Alerts | 14 | Certificate expiring Minor / Major / Critical (exclusive bands) / back to normal · certificate problem / cleared · name not found / found again · DNS lookup failing / recovered · DNS lookup slow / fast again · not being checked / being checked again |
| Event policies | Synth endpoint: certificate expiring (Minor) · (Major) · (Critical) · certificate expiry back to normal (Healthy) · certificate problem (Critical) · certificate problem cleared (Healthy) · name not found (Critical) · name found again (Healthy) · DNS lookup failing (Major) · DNS lookup recovered (Healthy) · DNS lookup slow (Minor) · DNS lookup fast again (Healthy) · not being checked (Major) · being checked again (Healthy) | Each Healthy policy auto-clears its pair; a higher expiry band auto-clears the lower ones. Problems expire after 30 minutes |
| Change | Synth Monitor: Discovery, Synth Monitor: Monitor Health | Identify each test by `test_key` (falling back to `test_name` for an older monitor), so a renamed test keeps its device |

### PowerPack v0.12: the device tree

PowerPack v0.12 arranges the devices into a tree: containers under the root, tests by
Application and then location, and a device per worker
([Chapter 4](04-connecting-skylar-one.md#the-device-tree)). Its definitions ship with the
monitor. It needs every monitor it polls on schema 34: upgrade them before installing it,
and install it over the earlier PowerPack rather than deleting that first
([Chapter 4](04-connecting-skylar-one.md#moving-to-v012-from-the-flat-tree)). Built on SL1
12.3, it installs on 12.3 and 12.5, and was proven on 12.3.1 and 12.5.5. Every application
polls with the root's Basic/Snippet credential and makes one device class.

| Type | Name | Notes |
|---|---|---|
| Change | Synth Monitor: Discovery | Changed in place (same application, same alignments): on the root, it now makes the **Tests** container from `containers[]`, and no test devices. Objects: Container Name (Device Name), Container ID (Unique Identifier: `container:tests`). Component tab: *Applications*. Definition: [`sl1-discovery-app.yml`](../sl1-discovery-app.yml) |
| Change | Synth Monitor: SLO Discovery | Changed in place: makes the **SLOs** container (`container:slos`), and no SLO devices. Component tab: *SLO Devices*. Definition: [`sl1-slo-discovery-app.yml`](../sl1-slo-discovery-app.yml) |
| Change | Synth Monitor: Endpoint Discovery | Changed in place: makes the **Endpoints** container (`container:endpoints`), and no endpoint devices. Component tab: *Endpoint Devices*. Definition: [`sl1-endpoint-discovery-app.yml`](../sl1-endpoint-discovery-app.yml) |
| Dynamic Application | Synth Monitor: Workers | Snippet Configuration, 15 min, on the root. Makes the **Workers** container (`container:workers`) on a control plane, nothing on an all-in-one monitor. Component tab: *Worker Discovery*. Aligned by the card on a new root, by hand on an older one. Definition: [`sl1-workers-app.yml`](../sl1-workers-app.yml) |
| Dynamic Application | Synth Monitor: Applications | Snippet Configuration, 15 min, on Tests. Polls `/api/monitor/status`. Objects: Application Name (Device Name), Application ID (Unique Identifier: `application:<id>`, or `application:undeclared`). Component tab: *Application Locations*. Definition: [`sl1-applications-app.yml`](../sl1-applications-app.yml) |
| Dynamic Application | Synth Monitor: Application Locations | Snippet Configuration, 15 min, on each Application device. Polls `/api/monitor/status?application=<device's unique identifier>`. Objects: Location Name (Device Name), Location ID (Unique Identifier: `location:<location key>@application:<id>`). Component tab: *Location Discovery*. Definition: [`sl1-locations-app.yml`](../sl1-locations-app.yml) |
| Dynamic Application | Synth Monitor: Location Discovery | Snippet Configuration, 15 min, on each location device. Polls `/api/monitor/status?location=<the device's unique identifier>`. Objects: Test Name (Device Name), Test ID (Unique Identifier: `test_key`, or `<test key>@<location key>` at an added location, as before). Component tab: Steps and Transactions. Definition: [`sl1-location-discovery-app.yml`](../sl1-location-discovery-app.yml) |
| Dynamic Application | Synth Monitor: SLO Devices | Snippet Configuration, 15 min, on SLOs. Polls `/api/slos/latest`. Objects: SLO Name (Device Name), SLO ID (Unique Identifier: `slo:<name>`, as before). Component tab: *SLO*. Definition: [`sl1-slo-devices-app.yml`](../sl1-slo-devices-app.yml) |
| Dynamic Application | Synth Monitor: Endpoint Devices | Snippet Configuration, 15 min, on Endpoints. Polls `/api/endpoints/latest`. Objects: Endpoint Name (Device Name, host first), Endpoint ID (Unique Identifier: the endpoint's SL1 name, as before). Component tab: *Endpoint*. Definition: [`sl1-endpoint-devices-app.yml`](../sl1-endpoint-devices-app.yml) |
| Dynamic Application | Synth Monitor: Worker Discovery | Snippet Configuration, 15 min, on Workers. Polls `/api/monitor/status`. Objects: Worker Name (Device Name: `<location> worker <id>`), Worker ID (Unique Identifier: `worker:<id>`). Component tab: *Worker Health*. Definition: [`sl1-worker-discovery-app.yml`](../sl1-worker-discovery-app.yml) |
| Dynamic Application | Synth Monitor: Worker Health | Snippet Configuration, 5 min, on each worker device. Polls `/api/monitor/status?worker=<the device's unique identifier>`. Objects: Last Seen, Seconds Since Last Seen, Reported Cap, Reported Version. No alerts. Definition: [`sl1-worker-health-app.yml`](../sl1-worker-health-app.yml) |
| Device class | Synthetic Monitor \| Container | Tests, SLOs, Endpoints and Workers. Collects nothing, raises no event. Each new class has its own icon |
| Device class | Synthetic Monitor \| Application | One per Application a test has, and Undeclared. Collects nothing, raises no event |
| Device class | Synthetic Monitor \| Location | One per Application and location. Collects nothing, raises no event |
| Device class | Synthetic Monitor \| Worker | One per enrolled, unrevoked worker of a control plane. Carries *Worker Health* |
| Change | Guided Discovery card | Aligns *Synth Monitor: Workers* to the root too |

*Monitor Health* stays on the root and reads every test, as before. Beside the changes
prepared as v0.11 and shown in the tables above (step rows only, the step label, the new
Transactions and SLO objects, Event Text on SLOs and endpoints, and every event message
carrying its link through Event Text), the *Steps*, *Transactions*, *SLO* and *Endpoint*
applications are unchanged, and no event policy is added or removed.

## Explained failures

How many failures the monitor explains is one query over its database: of the failed runs
with a stored likely cause, the share whose cause is not `unknown`. Trials are left out,
as every run reader leaves them out. Monitor problems and interrupted runs are left out
because they never get a cause, and so are runs stored without one (*not recorded*: from
before causes were recorded, from a worker one release behind, or whose classification
failed).

```sql
SELECT COUNT(*)                                             AS failed_with_cause,
       SUM(cause <> 'unknown')                              AS explained,
       ROUND(100.0 * SUM(cause <> 'unknown') / COUNT(*), 1) AS explained_pct
FROM runs
WHERE cause IS NOT NULL
  AND status IN ('failed', 'timedOut')
  AND monitor_fault IS NULL
  AND trigger IS NOT 'trial'
  AND started_at >= strftime('%Y-%m-%dT%H:%M:%fZ', 'now', '-7 days');
```

The last line sets the window; `started_at` is an ISO time in UTC, so the cutoff is built
in the same form. Runs are kept for 30 days, which bounds any window. `explained_pct` is
null when the window holds no failed run with a cause. Run it against a backup copy
([Chapter 6 › Retention and storage](06-operating.md#retention-and-storage) shows how to make one), with
any SQLite client, or inside the container with the query saved as `explained.sql`
(change `/data/backup.db` to your backup's name):

```bash
docker compose exec -T monitor node -e "const db=require('better-sqlite3')('/data/backup.db',{readonly:true});console.log(db.prepare(require('fs').readFileSync(0,'utf8')).get())" < explained.sql
```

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
| PATCH | `/api/tests/:name/schedule`, `…/env-scope`, `…/groups`, `…/file-path`, `…/vitals-alert` | **Admin** |
| PATCH | `/api/tests/:name/performance-target` | **Operator** |
| PATCH | `/api/tests/:name/name` (rename) | **Admin** |
| PATCH | `/api/tests/:name/labels` (control plane only) | **Admin** |
| POST / DELETE | `/api/tests/:name/locations`, `…/locations/:locationId` (add or remove a test's location; control plane only) | **Admin** |
| GET / POST | `/api/locations` (control plane only) | **Admin** |
| PATCH | `/api/locations/:id` (rename; control plane only) | **Admin** |
| PUT / DELETE | `/api/tests/:name/vitals-thresholds/:step` (set, or reset to the defaults) | **Admin** |
| PUT | `/api/settings/performance` | **Operator** |
| GET / POST | `/api/applications` | **Operator** |
| PATCH | `/api/applications/:id` (rename) | **Operator** |
| POST | `/api/applications/move` (move several tests to an Application, or to Undeclared) | **Operator** |
| DELETE | `/api/applications/:id/empty` (delete an Application with no tests) | **Operator** |
| DELETE | `/api/applications/:id` (delete an Application that may have tests; they move to Undeclared) | **Admin** |
| PATCH | `/api/tests/:name/application` | **Operator** |
| PUT | `/api/settings/location` (all-in-one only) | **Admin** |
| DELETE | `/api/tests/:name` | **Admin** |
| POST / PUT / DELETE | `/api/specs` (upload, replace, delete an uploaded spec) | **Admin** |
| GET / PATCH | `/api/users`, `/api/users/:guid/role` | **Admin** |
| POST | `/api/users`, `/api/users/:guid/reset-password`, `…/disable`, `…/enable` | **Admin** |
| DELETE | `/api/users/:guid` | **Admin** |
| GET | `/api/slos/latest`, `/api/slos/latest?slo=` | none |
| GET | `/api/slos/report.csv?month=YYYY-MM` | Viewer |
| POST | `/api/slos` | **Operator** |
| PUT / DELETE | `/api/slos/:id` | **Operator** |

"Viewer" means any signed-in user; every monitor requires sign-in. Every
`/api/tests/:name` route also accepts a renamed test's old name and acts on the renamed
test, `DELETE` included. Full reference:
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
| Event links point at the wrong host | `SYNTH_PUBLIC_URL` unset or stale | Set it to the address people use. The **Skylar One** page's *Event links* row confirms it |
| Sign-in shows "Invalid username or password" for everyone | Gating group or directory configuration | Check the startup probe lines in the log. See [Sign-in reference › Recovering from a lockout](../reference/authentication.md#recovering-from-a-lockout) |
| **Performance** tab says *No Web Vitals: capture off or unavailable* | `SYNTH_WEB_VITALS=off`, or the spec imports `test` from `@playwright/test` rather than the monitor's fixture | The *Web Vitals capture* row on the **Status** page; the spec's imports |
| One built-in user keeps failing with the right password | Someone guessed at the account 100 times; it is suspended for 15 minutes | Wait, use a browser that has signed in to it before, or have an Admin reset it |

For SL1-side problems, see [Chapter 4 › Troubleshooting](04-connecting-skylar-one.md#troubleshooting).
