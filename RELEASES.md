# Releases

Newest first. Each release's files are on the **Releases** page. After upgrading, check
that `https://<monitor-host>/api/health` reports the new `version`; see
[Upgrading from an earlier bundle](PODMAN-DEPLOY.md#upgrading-from-an-earlier-bundle).

## v0.31.0

**PowerPack 0.12 stays the current PowerPack**, and nothing has to change in Skylar One. The
upgrade migrates the database to schema 36.

**Before you upgrade: Operators can do more in this release.** They can now create, rename
and move tests between Applications, delete an Application that holds no tests, set
performance targets (each test's and the deployment's default), and create, edit and delete
SLOs. Only Admins could do these before. Review who has the Operator role on the **Users**
page, and make anyone who should not do these a Viewer.

What changed in the monitor:

- **The menu is grouped by task:** Monitoring, Organise, System and People.
- **System pages replace the Deployment page.** Status, Access, Skylar One, Workers &
  locations, Load, Updates and Support each hold one part of it. API tokens are on
  **Access**, and the support bundle is on **Support**. The old address opens **Status**.
  Every role can read Status, which shows whether the monitor itself is healthy; the other
  System pages are for Admins only.
- **An Applications page**, under Organise. Every role can open it. Search, filter and sort
  Applications, see the tests in each, and move several tests at once. Tests in no
  Application are listed first, as *Undeclared*.
- **Cards or List on the Overview** (schema 36). Each person can switch their own Overview
  to a list, one row per test, which sorts by any column and can be searched. The monitor
  remembers the choice. Everyone starts on cards, as before.
- **The Users page** can be searched, filtered and sorted.
- **Capacity guidance is now based on measurements** (Chapter 6, *Capacity*, and
  `docs/reference/sizing.md`). With the shipped settings, a 2 vCPU / 4 GB host holds about
  40 five-minute tests that take 30 seconds each, or about 20 that take 60 seconds. Pages
  heavier than the ones measured use more memory. The monitor's own limits have not changed.

**Rolling back to v0.30.0** needs nothing: it ignores the stored Overview choice and shows
cards. Operators lose the new permissions again.

After starting, check that `/api/health` reports `"version":"v0.31.0"` and
`"schema_version":36`.

Base images:
- `nginx:alpine@sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8`
- `node:24-trixie-slim@sha256:dba4ec110a0d6a2f5c030319586a231e634325e344b80577e25f9cbf303aa6f7`

## v0.30.0

**PowerPack 0.12 stays the current PowerPack**, and nothing has to change in Skylar One on
the day you upgrade. The upgrade migrates the database to schema 35. On a control plane,
upgrade the workers in the same window (see *Start spread* below).

What changed in the monitor:

- **API tokens** (schema 35). Admins create deployment API tokens on the **Deployment**
  page, and a new setting, **Require API tokens**, closes the five routes Skylar One polls
  (the results feed, monitor status, SLOs, endpoints and run screenshots) to anyone without
  a token or a session.
  - **An upgraded monitor keeps answering Skylar One as before.** The setting starts off,
    and the Deployment page's *Skylar One API* row warns until it is on. Move each monitor
    across in this order (Chapter 4, *Moving an existing monitor to API tokens*): create a
    token, put it in the password of the credential Skylar One uses for the monitor, check
    the Deployment page, then turn the setting on.
  - **The credential needs a username.** Skylar One sends the token only when the
    credential's username is set too; any text will do.
  - **A new install requires tokens from the start**, and so does a monitor whose data
    volume is lost or recreated. Skylar One's polls are refused until an Admin creates a
    token and puts it in the credential. A refused poll raises no event in Skylar One:
    collection just stops, so check the Deployment page's *Refused calls* list after any
    change to tokens or the setting.
  - A later release will require tokens on every monitor. Move your monitors before then.
- **Start spread: wide by default.** Each test's scheduled start is now spread over its
  interval, at most 5 minutes after its time, instead of within 2 minutes. At 700
  five-minute tests this lowered the peak from 188 runs at once to 78. Each test's start
  second moves once at the upgrade, so the first run after it comes sooner or later than
  one interval after the last. Set `START_SPREAD=narrow` to keep the old behaviour. **On a
  control plane**, upgrade the workers in the same window, or set `START_SPREAD=narrow` on
  the control plane until they are upgraded.
- **A gentler nightly cleanup.** The 2 AM cleanup deletes in smaller pieces when the
  database is busy and finds orphaned screenshots and traces without reading every run.
  It refreshes the database's planner statistics in full only on Sunday nights. On a large
  monitor the cleanup takes longer, and Skylar One's polls are answered promptly throughout.
- **Support bundle.** `scripts/support/synth-support-bundle.sh` gathers what Support needs
  into one file, with secrets removed (Chapter 6, *Reporting a problem*). On a monitor
  that requires API tokens, give it a token so it can time the status route.
- **Container logs are capped** at five files of 10 MB per container, and the monitor
  repeats its configuration in one log line every hour.
- **Images are built from base images pinned by digest** (listed below).
- **Redaction** no longer lets one secret's marker split another's lower-cased spelling
  inside a host name.
- **OpenShift:** a Helm chart for an all-in-one monitor or a control plane with workers,
  in `charts/synth-monitor/`, with sizing in `docs/reference/sizing.md` and
  `docs/manual/scaling.md`.
- **The manual** has a step-by-step install on Ubuntu with Docker, and pictures.

The LDAP and CyberArk questionnaires and the CyberArk integration notes are no longer in
this repository. Your account team sends them when you need one. The rollout guides stay.

**Rolling back below schema 35** reopens the five routes: an older build has no tokens and
answers them to anyone who can reach them. Skylar One keeps collecting.

After starting, check that `/api/health` reports `"version":"v0.30.0"` and
`"schema_version":35`, and that the log's configuration line reads `Start spread: wide`
(or `narrow`, if you set it).

Base images:
- `nginx:alpine@sha256:25a0ee122bb000ec1286aa01f6dd34c8e01fb1a2c730e723398c513093cdc2c8`
- `node:24-trixie-slim@sha256:dba4ec110a0d6a2f5c030319586a231e634325e344b80577e25f9cbf303aa6f7`

## v0.29.0

**PowerPack 0.12 is the new current PowerPack.** It arranges the monitor's Skylar One devices
into a tree:
- the monitor's root device holds Tests, SLOs and Endpoints containers, plus Workers on a
  control plane;
- under Tests, tests are arranged by Application, then by location.

Like 0.10, it is built on Skylar One 12.3 and installs on 12.3 and 12.5. Version 0.11 was
never released, and its changes ship in 0.12:
- event messages carry a short link keyed by the test's number and fit Skylar One's
  128-character label;
- the applications collect the fields monitor v0.28.0 added.

**Upgrade every monitor first, then install PowerPack 0.12 over the installed PowerPack.**
Installing over it keeps every Dynamic Application, alignment and the collected history.
Each existing test, SLO and endpoint device then moves once under its new parent and keeps
its device id. Open events stay open, and Business Services keep their devices. Deleting
the PowerPack and reinstalling it loses the history collected before the delete. On a
control plane whose root device was made before 0.12, align *Synth Monitor: Workers* on
the root by hand. The steps are in Chapter 4, *Moving to v0.12 from the flat tree*.

What changed in the monitor:

- **Applications** (schema 34). Each test belongs to at most one Application, which
  Admins keep on the **Deployment** page. The upgrade gives each test an Application
  named after its first group; review the list afterwards. A test with no Application
  sits under *Undeclared* in Skylar One. A test's groups are unchanged.
- **Name the monitor's location** on the Deployment page. Until you do, Skylar One calls
  it *This monitor*.
- **A test at more than one location** (schema 33). On a control plane, a test can run
  from several locations, and each location's runs are kept and counted apart. An
  all-in-one monitor is unchanged.
- **Workers report their concurrency cap and build** for their Skylar One device. There
  is no protocol change: a worker on the previous release keeps working.

**The database migrates from schema 32 to 34** on the first start. Nothing is rescored,
and no history is rewritten. On a copy of a 1.1 GB, 42-test database, the monitor was
healthy about three seconds after starting. Back up `data/` first.

**Rolling back** to v0.28.1 means choosing its tag (`SYNTH_VERSION=v0.28.1` in `.env`),
**but only before PowerPack 0.12 is installed**. The older build doesn't send the fields
the tree is built from, so under 0.12 every device below the root stops being discovered.

**The image archive is for x86-64 hosts**, as in earlier releases.

## v0.28.1

This release also carries v0.26.2, v0.27.0 and v0.28.0, which were not released on their
own. If you are upgrading from v0.26.1, everything below is new to you.

**PowerPack 0.10 is still the current PowerPack.** It is the same file as in v0.26.1
(the checksum is unchanged) and keeps collecting this release unchanged: every change to
what Skylar One reads is additive.

What changed in the monitor:

- **No more slow pages or nightly stalls on a busy monitor** (v0.26.2). Status pages and
  Skylar One's polls no longer scan whole tables, and the nightly cleanup no longer pauses
  the monitor for minutes. The two missing indexes are built on the first start, which
  takes seconds; on a large database the first start is a little slower than usual.
- **Diagnostics in the box** (v0.26.2, v0.27.0). `scripts/support/synth-diag.sh` collects
  what support needs into one archive, and the monitor writes a one-line summary of its
  own timings every minute (*My monitor is slow, why?* in Chapter 6). Set
  `SYNTH_TELEMETRY=off` to turn the lines off.
- **Event links survive a rename** (v0.28.0). Links in Skylar One events now carry the
  test's number, `https://<monitor>/ui/t/12`, instead of its name. Links in events raised
  before still open.
- **Event texts fit Skylar One's 128-character label** with the link whole, and an
  apostrophe in a name reaches Skylar One as a backtick, because an apostrophe stops an
  alert raising or clearing. An open event takes the new text at the first poll after the
  upgrade: same event, its count rises, message replaced. No event opens twice.
- **New fields for the next PowerPack** (v0.28.0): a step label, 24-hour availability per
  test, event texts and percentages for SLOs and endpoints (Chapter 8, *The SL1 payload*).
  PowerPack 0.10 ignores them.
- **Endpoint devices are named host first** (v0.28.1): `shop.example.com:443` instead of
  `endpoint:shop.example.com:443`. Existing endpoint devices keep their name and keep
  collecting; turn *Preserve Hostname* off on one, or rename it, to change it.

**The database stays at schema 32**, as in v0.26.1: nothing migrates. Back up `data/`
first all the same. Rolling back to v0.26.1 is choosing its tag (`SYNTH_VERSION=v0.26.1`
in `.env`); an endpoint device already renamed host first then stops collecting until it
is renamed back.

**The image archive is for x86-64 hosts**, as in earlier releases.

## v0.26.1

This release also carries v0.26.0, which was not released on its own. If you are upgrading
from v0.25.2, everything below is new to you.

**PowerPack 0.10 ships with this release.** It adds one SL1 device per endpoint the
monitor checks (*Synth Monitor: Endpoint Discovery* and *Synth Monitor: Endpoint*, with
fourteen certificate and DNS event policies), and identifies each test device by a key
fixed when the test was created, so a renamed test keeps its device. Like 0.9.1 it is
built on SL1 12.3.1 and installs on 12.3 and later; it installs over 0.9 or 0.9.1 in place.
On a root device made by hand (SL1 12.3, where the card is not shown), align *Endpoint
Discovery* to it yourself: see *Endpoint devices* in Chapter 4.

What changed in the monitor:

- **Certificate and DNS checks for every endpoint.** Each `https` host a test reaches
  becomes an endpoint, checked every 15 minutes beside the test runs; an Admin adds other
  hosts and ports, STARTTLS included, on the new **Endpoints** page. A check never fails a
  test. Checks make new outbound DNS lookups and TLS handshakes.
- **A likely cause for every failed run**, from the evidence the monitor already
  collects: certificate, DNS, HTTP status, page or script error, a missing element, a
  timeout. The failure page shows it, and the SL1 event text names it.
- **Renaming tests and locations** keeps their history, scores and SLOs. Before renaming
  a test, turn SL1's *Preserve Hostname* off on its device: SL1 turns it on for every
  device discovery creates.
- **API tests**: a test may call APIs with no browser, and failed API calls are recorded.
- **Upgrades no longer lose runs.** On a stop or recreate the monitor lets runs in progress
  finish, for up to five minutes, so **a stop can take up to five and a half minutes**.
- **Releases sit side by side.** Each release's images carry its version tag beside
  `:latest`, `docker-compose.prebuilt.yml` names this release's, and a rollback is
  `SYNTH_VERSION=<earlier version>` in `.env`. When upgrading from a bundle older than
  version tags, tag the images you run now first (step 0 of *Upgrading from an earlier
  bundle*).
- **A bare `up` starts only `monitor` and `nginx`.** The maintenance services `debug` and
  `shell` are behind a profile, so they no longer start a second scheduler by accident.
- **The *Skylar One Edge* starter lost its certificate steps**: the endpoint check does
  that job. SL1 history for those two steps stops.

**Two known limits, to be fixed in a later release:**

- A host that contains a value the test declares in `.env` is never recorded as an
  endpoint, in case the value is a secret. Tests that take their URL from `.env`, the
  Skylar One starters among them, do not find their own host: add it on the Endpoints page.
- **Use Docker Compose 2.22 or newer as Podman's compose provider.** podman-compose
  cannot read `docker-compose.prebuilt.yml` (it stops on the `!reset` tag), in this and
  every earlier bundle. `PODMAN-DEPLOY.md` now says how to set Docker Compose up.

**The database migrates from schema 28 (v0.25.2) or 22 (v0.24.1) to 32** on first start,
keeping every run, test, account and SLO; each existing test's fixed key is its current
name. Back up `data/` first. Rolling back to v0.25.2 or v0.24.1 is choosing its tag; after
rolling back below v0.25.0, delete `data/outbox/` by hand. Rename no test while you may
still roll back.

**The image archive is for x86-64 hosts**, as in earlier releases.

v0.26.1 itself changes **documentation only**: the manual names PowerPack 0.10 and what it
was proven on, and the Podman guide names the compose provider that works.

After starting, `/api/health` should report `"version":"v0.26.1"` and
`"schema_version":32`.

## v0.25.2

This release also carries v0.25.1 and v0.25.0, which were not released on their own. If
you are upgrading from v0.24.1, everything below is new to you.

**PowerPack 0.9.1 ships with this release.** It has the same content as 0.9, built on SL1
12.3.1, so it installs on SL1 12.3 and later (0.9 refused to install below 12.5). It also
corrects the four SLO event policies' descriptions, which in 0.9 carried the Transactions
text. If 0.9 is already installed and working, you do not need to reinstall. On SL1 12.3
the *Synthetic Monitor* card is not offered under *Add Devices*; Chapter 4 shows how to
make the root device by hand.

What changed in the monitor:

- **Concurrent runs are capped.** The monitor limits how many runs it starts at once and
  derives the limit from the container's `pids_limit`. The supplied `docker-compose.yml`
  now sets 1024 (about 9 runs at once). **If you keep your own compose file with a lower
  `pids_limit`, raise it or set `MAX_CONCURRENT_RUNS` before upgrading**: 400 gives a cap of
  3, which skips runs on a monitor whose tests overlap more than that. The Deployment page's
  *Concurrent runs* row shows the cap and how close the monitor came to it.
- **Skipped ticks are recorded.** A scheduled tick that starts no run (the previous run is
  still going, or the cap is full) appears on Activity as *skipped*, and
  `/api/monitor/status` can report `near_capacity`. A skip is never a failure.
- **Failures the monitor caused are told apart.** A browser that failed to launch or
  crashed, thread exhaustion, or a run the watchdog had to stop is labelled *Monitor
  problem* and reported as tester health (`monitor_failure` on `/api/monitor/status`),
  not as an application failure: it counts against neither Apdex nor SLO availability.
- **Runs reach the database through an outbox.** Each run is written to
  `data/outbox/` first and then stored by the server. Nothing changes in day-to-day use.
- **Control plane and workers (optional).** With `SYNTH_ROLE` unset the monitor runs
  every test itself, exactly as before. Setting it splits the monitor into a control plane
  and workers that run tests in other places; see *Control plane and workers* in
  [Chapter 6](docs/manual/06-operating.md#control-plane-and-workers).
- **Smaller image.** The monitor image carries only Playwright's headless browser. The
  image archive is about 610 MB, down from about 920 MB.
- **Licence.** The monitor is MIT-licensed. `LICENSE` and `NOTICE.md` (where the
  third-party notices are) are in the deploy zip and in the image.

v0.25.2 itself changes **documentation only**: Chapter 0 step 6 now reads the setup code
with `grep -A5` (`-A4` stopped one line short of the code), and the manual names PowerPack
0.9.1.

**The database migrates from schema 22 to 28** on first start, keeping every run, test,
account and SLO. Back up `data/` first, as for every upgrade. If you roll back to v0.24.1
or earlier afterwards, delete `data/outbox/` by hand: the older image never reads it.

**The image archive is for x86-64 hosts**, as in earlier releases.

After starting, `/api/health` should report `"version":"v0.25.2"` and
`"schema_version":28`. Then open the Deployment page and check the *Concurrent runs* row.

## v0.24.1

This release also carries v0.24.0, v0.23.0, v0.22.0, v0.21.1 and v0.21.0, which were not
released on their own. Their notes follow this one. If you are upgrading from v0.20.0 or
earlier, read them all.

**PowerPack 0.9 ships with this release**, the first new PowerPack since 0.6. It installs
over 0.6, and devices you connected by group keep collecting with no change. It adds:

- **Synth Monitor: Transactions**: one pass or fail per run, the Apdex score against its
  target and the page-vitals streak, with *transaction failed* (Major) and *Apdex below
  target* and *page vitals poor* (Minor). Align it beside Steps on a group device, or use
  discovery. The two Minors stay silent until an Admin turns scoring on, or switches on a
  test's vitals alert.
- **Discovery** and the **Synthetic Monitor** card under *Devices › Add Devices*: one SL1
  device per test, kept in step as tests are added. Optional; Chapter 4 shows how to move
  an existing monitor to it.
- **SLO devices**: one per SLO, with *burning fast* (Major) and *budget exhausted*
  (Critical).

Every part was proven on SL1 12.5.5, each alert raised and cleared on live data, and the
exported file deleted and reinstalled. [Chapter 4](docs/manual/04-connecting-skylar-one.md)
lists what is still unproven.

v0.24.1 itself changes **documentation only**: the manual now covers PowerPack 0.9. The
monitor is the same as v0.24.0.

**The image archive is for x86-64 hosts**, as in earlier releases.

After starting, `/api/health` should report `"version":"v0.24.1"` and
`"schema_version":22`.

## v0.24.0 (not released on its own; included in v0.24.1)

**SLOs and error budgets.** An Admin defines an SLO over a few key tests on the new
**SLOs** page: an availability objective, an optional speed objective, and a rolling 30
days or a calendar month. Everyone sees the error budget left, how fast it is being spent,
and a monthly report. Planned downtime spends budget. See
[Chapter 6](docs/manual/06-operating.md#slos-and-error-budgets).

- **New, no sign-in:** `GET /api/slos/latest` lists every SLO's name and figures for
  Skylar One (never its owner, description, objectives or tests' names). Like
  `/api/results/latest`, anyone who can reach the monitor can read it, so choose SLO names
  you are content for that audience to see.
- **Re-running the seed** now records a schedule it changes in the test's history, as the
  web UI always did. SLO coverage depends on that history.

**Database migration to schema 22.** It runs on first start. Back up `data/` first. It adds
four tables and one column, and fills the SLO availability history from the Apdex hourly
counts the monitor already kept, which exist only for time when scoring was on. On a
monitor that never scored, SLO history starts at the upgrade, and a calendar-month SLO
shows *Low coverage* for its first month. Rolling back works:
[Chapter 6 › Upgrading](docs/manual/06-operating.md#upgrading) says what the older build
ignores.

## v0.23.0 (not released on its own; included in v0.24.1)

**The Performance tab** shows each run against T as a strip of Satisfied, Tolerating and
Frustrated zones beside the score, and each Web Vitals cell has a small trend of that
step's value per run.

## v0.22.0 (not released on its own; included in v0.24.1)

**A results request finds a test by name.** `GET /api/results/latest?group=` now tries
the value as a test name when no group matches. That is how a device discovered by
PowerPack 0.8 or later finds its test. A request for a disabled test returns no rows, and
so does a group whose only test is disabled. The **Deployment** page warns about a test
whose name cannot work as an SL1 device name.

**Database migration to schema 21**: one table, recording which tests SL1 has asked for.

## v0.21.1 and v0.21.0 (not released on their own; included in v0.24.1)

**A Skylar One tab on every test** says what to do in Skylar One to collect that test (the
device to create and the applications to align, with copy buttons) and whether Skylar One
has requested it yet. "Requested" means it asked for the results; it does not prove it
stored them.

## v0.20.0

This release also carries v0.19.0 and v0.18.0, which were not released on their own. Their
notes follow this one. If you are upgrading from v0.17.0 or earlier, read all three.

**Edit a test's code from the browser.** An Admin can now fix a live test without a shell on
the host. On a test's **Source** tab, **Edit** opens its code. **Save and test** runs the
new code once with the test's own values, and the test keeps running its current code
until the change passes. When the run passes, the change goes live. When it fails, the tab
shows the error and the screenshot, and you can run it again, discard the change, or accept
it with a one-line reason. Every version that went live is kept and can be restored.
[Chapter 5](docs/manual/05-playwright-and-writing-tests.md#editing-a-live-tests-code) walks through it. Editing is
Admin only, because a spec is code that runs inside the monitor.

- **A test that runs from `tests/` moves onto the monitor's own copy** the first time an
  edit to it goes live. The copy is stored under `data/specs/`, and the file in `tests/` on
  the host is left as it was and is no longer used. The Source tab says so. From then on
  the monitor owns that test's code: re-running the seed keeps the monitor's copy and
  prints a warning.
- **A change's test run takes the test's place in the schedule.** A scheduled run that
  falls inside a test run is skipped, at most once per save.

**Deleting a test now also deletes its uploaded spec file**, unless another test or a
draft uses it. Before, the file stayed in `data/specs/` with nothing pointing at it. The
delete panel says what will happen to the file before you confirm, and offers the test's
code as a download first. A file in the host's `tests/` folder is never removed. The panel
names it so you can remove it on the host yourself.

**Two API changes for scripts.** Both are additions, except the first for a script that
replaces a live test's file:

- `PUT /api/specs` on a file a live test uses now answers `202` and creates a waiting change
  that has to pass a test run, instead of replacing the file at once. Any other file is
  replaced as before.
- `DELETE /api/tests/:name` responses add a `specFile` field saying what happened to the
  file. A new Admin route, `GET /api/tests/:name/spec`, downloads a test's code.

See [docs/api.md](docs/api.md).

**Database migration to schema 20.** It runs on first start. Back up `data/` before
upgrading. The migration only adds two tables and one column on `tests`, and no existing row
is rewritten. Rolling back to an earlier image works, with one catch for edited tests:
[Chapter 6 › Upgrading](docs/manual/06-operating.md#upgrading) explains it.

**No `.env` or compose change**, and Skylar One needs no change. **PowerPack 0.6 ships with
this release**, the same file and checksum as v0.16.0 and v0.17.0.

**The image archive is for x86-64 hosts**, as in earlier releases.

After starting, `/api/health` should report `"version":"v0.20.0"` and
`"schema_version":20`. Sign in as an Admin and open **Deployment**: *Spec uploads* should
read *ok*. On any test's **Source** tab, **Edit** should be available.

## v0.19.0 (not released on its own; included in v0.20.0)

**Web Vitals by step.** Every run now records how each page it loads performs: time to first
byte, first and largest contentful paint, layout shift, and interaction delay. The values
are recorded for each step, with no change to your specs, as long as they import `test` from
the monitor's fixture as the starters do. A test's **Performance** tab shows them by step,
and each page load is listed under its run.
[Chapter 6 › Web Vitals](docs/manual/06-operating.md#web-vitals) explains what the values
mean and what they cannot see.

- **An optional vitals alert, per test.** An Admin can switch it on from a test's
  Performance tab and set the *poor* line per step. Skylar One then receives
  `vitals_over_threshold` on the test's whole-run row. It is off by default, and nothing
  reaches Skylar One for a test that leaves it off. The alert that reads it, *Synth: page
  vitals poor*, is defined for PowerPack 0.7 and is not in 0.6.
- **Capture can be switched off** for the whole deployment with `SYNTH_WEB_VITALS=off` in
  `.env`. The **Deployment** page has a new *Web Vitals capture* row.
- **Capture never changes a run's result.** If it cannot start, the test runs without it.
- **Page addresses are stored without their query string or fragment**, because those can
  carry tokens.

**Database migration to schema 19.** It runs on first start, only adds tables and columns,
and needs nothing to roll back.

## v0.18.0 (not released on its own; included in v0.20.0)

**Add a test from the browser.** An Admin can now add a test without a shell on the host:
on **Tests**, **Add a test from a spec file** uploads one, and **Start a draft** next to a
file already in `tests/` starts from that.

- **Every new test starts as a draft.** Its page is a checklist: the file, its name, its
  values, a passing test run, an optional check that the test can fail, its group and its
  schedule, then **Go live**. Nothing is scheduled before that. Chapter 0 and
  [Chapter 5](docs/manual/05-playwright-and-writing-tests.md#getting-a-test-onto-the-monitor)
  walk through it.
- **The name is never typed.** It is the test title Playwright reads from the file, so the
  name Skylar One receives always matches the test.
- **A test run is not a result.** Draft runs are never sent to Skylar One and never appear
  in run history, Failures or Activity.
- **The test page shows each group's Skylar One device name** and whether Skylar One has
  requested that group yet. *Requested* means it asked, not that it stored anything.
- **Passwords still come from `.env`.** A draft refuses a value marked secret until the
  monitor has a secret store.

**Uploads now work on every documented install.** Uploaded specs are stored in
`data/specs/`, beside the database, instead of the `tests/` folder, which the container
cannot write on a rootless Podman install. No change is needed. Include `data/specs/` in
your backups of `data/`. The **Deployment** page has a new *Spec uploads* row: *ok*, or
*broken* with the folder named. Uploading, replacing and deleting specs are Admin only.

**Database migration to schema 18.** It runs on first start. Back up `data/` before
upgrading. The migration only adds four tables and two columns on `tests`; no existing row is
rewritten. A v0.16.0 or v0.17.0 image can still open the migrated database if you roll
back, but a test whose spec was uploaded fails on v0.16.0 or v0.17.0, which do not read
`data/specs/`.

**No `.env` or compose change**, and Skylar One needs no change. **PowerPack 0.6 ships with
this release**, the same file and checksum as v0.16.0 and v0.17.0.

**The image archive is for x86-64 hosts**, as in earlier releases.

After starting, `/api/health` should report `"version":"v0.18.0"` and
`"schema_version":18`. Sign in as an Admin and open **Deployment**: *Spec uploads* should
read *ok*.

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
