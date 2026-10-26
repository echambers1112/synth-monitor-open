# Releases

Newest first. Each release's files are on the **Releases** page. After upgrading, check
that `https://<monitor-host>/api/health` reports the new `version`; see
[Upgrading from an earlier bundle](PODMAN-DEPLOY.md#upgrading-from-an-earlier-bundle).

## v0.17.0

**Transaction performance targets.** Each scheduled run is now scored with
[Apdex](docs/manual/06-operating.md#performance-targets) against a response time T and a
target score, so Skylar One can tell you a transaction is getting slow before it fails.

- **Off until an Admin turns it on.** With no default set, the monitor behaves as before
  this release: the new payload fields are sent as null, the new pages say scoring is off,
  and nothing new alerts. Setting a default T and target on the new **Performance targets**
  page (Admin) turns it on for every test; a test's own override is on its new
  **Performance** tab.
- **Where the score shows.** The Overview tile, the test's Runs tab (each run's bucket and
  the T it was scored against), the Performance tab (score, window and hourly history) and
  a scoring row on the Deployment page.
- **What is scored.** Scheduled runs, and scheduled attempts the monitor could make. A run
  started with *Run now* is never scored. An attempt the watchdog killed or that crashed
  counts as frustrated; an attempt blocked by the vault is not counted at all.
- **Skylar One payload.** The `(whole run)` row of `/api/results/latest` carries five new
  fields: `transaction_status`, `apdex`, `apdex_target`, `runs_below_target` and
  `performance_event_text`. Step rows are byte-identical to v0.16.0, and the installed
  Dynamic Applications read none of the new fields, so **PowerPack v0.6 keeps collecting
  unchanged**.
- **Two Admin API routes**, `PUT /api/settings/performance` and
  `PATCH /api/tests/:name/performance-target`, documented in [`docs/api.md`](docs/api.md).

**Database migration to schema 17.** It runs on first start. Back up `data/` before
upgrading. The migration is additive: new columns on `tests`, `runs` and `schedule_log`, and
two new tables, `deployment_settings` and `run_hourly_counts`. No existing row is rewritten
and nothing is backfilled. Hourly run counts, the Performance tab's long history, are kept
for 400 days and deleted with their test. A v0.16.0 image can still open the migrated
database if you roll back; it ignores the new columns and tables.

**PowerPack 0.6 ships with this release**, unchanged from v0.16.0 (same file, same
checksum). PowerPack 0.7, which adds the *Synth Monitor: Transactions* Dynamic Application
with the *transaction failed* and *Apdex below target* alerts, is in preparation and will be
attached to a later release once it has been proven on a live Skylar One. The manual's
[Chapter 4](docs/manual/04-connecting-skylar-one.md) describes what it will add; its readable
definition is [`docs/sl1-transactions-app.yml`](docs/sl1-transactions-app.yml).

**The image archive is for x86-64 hosts.** As in v0.16.0, it contains images for that
architecture only.

After starting, `/api/health` should report `"version":"v0.17.0"` and `"schema_version":17`.
Sign in and open **Deployment**: the scoring row reads *off* until an Admin sets a default.
That is the expected state after an upgrade, not a fault. In Skylar One, confirm *Synth
Monitor: Steps* and *Synth Monitor: Monitor Health* are still collecting on their devices.

## v0.16.0

The first public release. Everything below is new to anyone installing from a release.

**Sign-in is always required.** The monitor has its own built-in accounts; there is no
longer a way to run it open.

- A new install comes up in **setup**: every page sends you to `/setup`, and the one-time
  code to claim it is printed in the monitor's log. Chapter 0 walks through it.
- A monitor upgraded from an earlier bundle also comes up in setup. Read
  [Upgrading to built-in accounts](docs/manual/06-operating.md#upgrading-to-built-in-accounts)
  first: everyone is signed out once, a leftover `AUTH_DISABLED` is ignored, and a
  directory deployment should create a break-glass Admin straight after.
- **Database migration to schema 16.** It runs on first start. Back up `data/` before
  upgrading. Rolling back to an older bundle is covered in the same section.
- Skylar One needs no change: the results feed, monitor status, screenshots and the
  health check stay reachable without credentials.

**A guided start.** [Chapter 0](docs/manual/00-getting-started.md) takes a Skylar One
administrator from the download to their own pages monitored in Skylar One, in three
sessions, with a check after every step.

- **A new starter, Skylar One Login Page.** It opens your Skylar One and passes when the
  sign-in page appears. It needs no account, and it is the template for your first test of
  your own application.
- **A warning when a test's registered name does not match the name inside its file.**
  Before, the test ran but Skylar One silently received nothing.
- **Writing tests with an AI assistant.** [Chapter 9](docs/manual/09-writing-tests-with-an-ai-assistant.md)
  has a prompt to paste and a checklist for reviewing what the assistant writes.
- **A bare `up -d` no longer starts the maintenance services.** Always naming
  `monitor nginx`, as the manual does, is unchanged.
- **The rollout guides moved** from the top of the zip to `docs/rollout/`, and the
  sign-in and CyberArk reference now lives in `docs/reference/`.

**PowerPack 0.6** ships with this release. It adds a Minor event when a step is slow, and
carries its own licence, so it imports on any Skylar One 12.5 or later.

**The image archive is for x86-64 hosts.** It contains images for that architecture only.
An ARM64 host (Apple Silicon under Docker Desktop, AWS Graviton) needs a native image,
which a later release will provide from a container registry.

After starting, `/api/health` should report `"version":"v0.16.0"`, `"schema_version":16`
and, without a directory, `"auth":"local"`.
