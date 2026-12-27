# 6. Operating the monitor

## The web UI

Open `https://<monitor>/ui`. The left-hand navigation has four groups. A role sees only
the pages it may use, and a page hidden from a role is refused to it when called directly.

| Group | Destination | Answers |
|---|---|---|
| Monitoring | **Overview** | *How is everything doing?* Every test as a tile or, if you prefer, a list, broken ones first, with the last six hours of durations. Refreshes itself every minute |
| Monitoring | **Tests** | The full inventory: every test with its schedule, a twelve-run trend strip and its last result. Admins add tests here, each starting as a draft |
| Monitoring | **Failures** | What is broken across all tests: each failure's likely cause, the error, the failure screenshot and, for Operators, trace downloads. Click a cause to see only the failures that share it |
| Monitoring | **Activity** | The scheduler's audit trail: what ran, when, and how it ended, including skipped ticks and monitor problems |
| Monitoring | **SLOs** | *Is each service keeping its promise this period?* Every SLO with its objectives, error budget left, burn rates and coverage, at-risk ones first, and the monthly report. Operators and Admins create and edit them here ([SLOs and error budgets](#slos-and-error-budgets)) |
| Monitoring | **Endpoints** | *Will a certificate lapse, or a name stop resolving?* Every host the tests reach, and every one an Admin added, with its certificate and DNS state, worst first. Admins add endpoints and set the trusted CAs here ([Endpoint checks](#endpoint-checks)) |
| Organise | **Applications** | How tests are sorted into Applications, with the tests that have none (*Undeclared*) pinned first. Every tier reads; Operators and Admins create, rename and delete Applications and move tests between them, several at a time |
| Organise | **Performance targets** | The deployment's default T, Apdex target and window, and every test's effective values. Operators and Admins |
| System | **Status** | *Is the monitor itself healthy?* A diagram of the deployment, one health card per topic, the optional features with the variable that turns each on, and this build. Every tier reads |
| System | **Access** | Sign-in: the identity source and its break-glass Admins, break-glass activity, API tokens and refused calls, and a *Secrets* section (the vault, credential scoping, TLS verification). Admin only |
| System | **Skylar One** | Whether Skylar One is hooked up: the *Skylar One API* row, event links (the public URL), and the device names Skylar One will see. Admin only |
| System | **Workers & locations** | Where tests run: the location name and readiness to split on an all-in-one monitor; locations, join tokens, workers and placement on a control plane; endpoint-check problems. Admin only |
| System | **Load** | The concurrency cap and current load, the start spread, and how long history is kept. Admin only |
| System | **Updates** | This build, and how to back up and upgrade. Admin only |
| System | **Support** | The support bundle, the host support script, the command that creates an Admin, and the manuals. Admin only |
| People | **Users** | Who can do what: accounts, temporary passwords, disable and enable, roles. Admin only |

The old **Deployment** page is gone: its address, `/ui/posture`, opens **Status**, and each
part of it is on the page listed above.

Opening a test gives eight tabs: **Runs**, **Steps**, **Failures**, **Source**,
**Performance**, **Schedule**, **Skylar One** and **Endpoints**. Each has its own URL, so any of them can be bookmarked or pasted into a ticket.

![A test's page: its file, schedule, groups and Skylar One state, the Run now button, and its tabs, here the recent runs](images/test-detail.png)

**The group selector** in the top bar filters every view to one group. It lives in the URL
(`?group=expenses`), so a filtered view can be shared. A group that no longer exists shows
everything, with a notice saying so. It never shows an empty table that would read as
"nothing is failing".

![The Activity page for the demo-shop group: each run the scheduler started, how it ended, when, how long it took, and its run number or error](images/activity.png)

### Reading the Overview tiles

![The Overview page filtered to the demo-shop group: one tile per test, the failing one first, each with its status and the last six hours of durations](images/overview.png)

Each test is one tile, sorted **Down** first, then **No runs yet**, **Up** and **Disabled**.
The status is written on the tile as well as shown by its colour.

- **The chart** covers the last six hours. The line is the duration of each run that
  passed; a red tick marks a run that failed. Runs are placed at the time they ran, so a
  test on an hourly schedule shows a few points with gaps between them, which is expected.
- **Avg (passed)** is the average duration of the passed runs in those six hours. Failed
  runs are left out because they are usually timeouts, which would inflate it.
- **A red tile names the likely cause and the step that failed**, the innermost one when
  steps are nested: *HTTP 503 at Open survey*, *DNS at Log in*. The cause is a short fixed
  label, never the error text: open the tile, which lands on the test's **Performance**
  tab, and switch to **Failures** for that. A run stored without a cause keeps
  *Failed at: Open survey*. *Outside a named step* means the run broke before its first
  step or in setup.
- **No runs in the last 6 hours** means exactly that. Check the schedule on **Tests**.
- **Worst vital** appears on an Up tile whose Apdex score is below its target: the page
  vital furthest past its *good* line over the scoring window, and the step it was on
  (*LCP 4.8 s on Log in*). It is a hint at why the score is low. A tile below target whose
  vitals are all good shows none.

The header counts double as a filter: click **Down** to see only broken tests (the URL
changes, so the view can be bookmarked), and click it again to clear it. **Last 6 hours**
counts failed runs and marks when they happened. The search box narrows the tiles as you
type. The page updates itself every minute while it is open; if your session expires it
stops and says *updates paused*, and reloading the page signs you back in.

**Cards or List.** The **View** switch at the top of the page shows the same tests as a
list instead: one row per test, with its state, groups, locations, Apdex, average duration,
failed runs in the last six hours and, for a broken or slow test, why. Click a column
heading to sort by it; search and the **Status** filter apply when you click **Apply**,
and a long list is split into pages of 100. The page remembers your choice for you alone,
on any browser you sign in from, and everyone else keeps the view they chose. Cards are
the default. Adding `?view=list` or `?view=cards` to the page's address opens that view
for whoever follows the link, without changing what they chose.

When at least one SLO exists, the header also carries an **SLO budget strip**: each SLO's
budget left, worst first, each linking to its page. With a group selected it shows the
SLOs that have a key transaction in that group.

### Reading the trend strip

The strip on **Tests** shows a test's last twelve runs, oldest first. It separates two situations a
single status cannot:

![The Tests page: each test with its status, twelve-run trend strip, duration, schedule, next and last run, and the spec files not yet added](images/tests.png)

- **Just broke**: a run of green, then red. Something changed; look at what changed
  around that time.
- **Flapping**: green and red alternating. Look for timing, capacity or an intermittent
  dependency; the step durations usually show which.

## Everyday tasks

| Task | Where | Who |
|---|---|---|
| Add a test | **Tests › Add a test from a spec file** (upload), or **Start a draft** beside a file in `tests/`. The draft's checklist takes it through its name, its values and a passing test run to **Go live**; nothing is scheduled before that. Drafts are listed at the top of **Tests** until they go live or are deleted ([Chapter 5](05-playwright-and-writing-tests.md#getting-a-test-onto-the-monitor)) | Admin |
| Change a test's settings | Test page › **Schedule** tab › *Settings*, for a test that went live from a draft. Each change is checked first: it cannot leave a variable without a value or change the name Playwright reports | Admin |
| Rename a test | Test page header › **Rename**. History, schedule, SLOs, values and step thresholds follow the test, and the old name keeps reaching it until another test takes it ([Renaming a test](#renaming-a-test)) | Admin |
| Run a test now | Test page › **Run now**. Refused while that test is already running; never queued | Operator |
| Pause or resume a test | Test page › enable toggle. Pausing stops the schedule; *Run now* still works | Operator |
| Change a schedule | Test page › **Schedule** tab: nine intervals from 5 minutes to 12 hours, or *Manual only*, or a raw cron expression under **Advanced**. Takes effect within 60 seconds | Admin |
| Ignore a target's certificate errors | Test page › TLS toggle, for targets with self-signed certificates. Not for the *Edge* starter, which checks certificates on purpose | Operator |
| Link a runbook | Test header › **Documentation URL**. One click from any tab when the test goes red | Operator |
| Keep the list of Applications | **Organise › Applications**: create one at the top, rename it in place, and tick tests anywhere on the page, *Undeclared* included, then **Move to…** another Application. Skylar One arranges tests by Application ([Chapter 4](04-connecting-skylar-one.md#applications)) and moves them at its next discovery. An Operator deletes only an Application with no tests; an Admin can delete one that has tests, which moves them to *Undeclared* and removes its Skylar One device | Operator (delete with tests: Admin) |
| Set a test's Application | Test page header › *Application* › **Edit**, or **Organise › Applications** for several at once. A new test has none, and sits under *Undeclared* in Skylar One until it gets one | Operator |
| Name an all-in-one monitor's location | **System › Workers & locations** › *Location*, on an all-in-one monitor only. Skylar One calls it *This monitor* until it is named ([Chapter 4](04-connecting-skylar-one.md#locations)) | Admin |
| Set performance targets | **Performance targets** page: the deployment's default T (seconds a run should complete in), Apdex target and window N. A test's own override is on its **Performance** tab | Operator |
| Alert on slow pages | Test page › **Performance** tab › vitals alert switch, and per-step thresholds beside it. Off by default ([Web Vitals](#web-vitals)) | Admin |
| Set an SLO for a service | **SLOs › New SLO**: name, owner, key transactions, objectives and period ([SLOs and error budgets](#slos-and-error-budgets)) | Operator |
| Export a month's SLO report | **SLOs › Monthly report**: a printable page or CSV | Viewer |
| Export history | `GET /api/tests/<name>/export.csv` | Viewer |
| Delete a test | `DELETE /api/tests/<name>`: removes its runs, screenshots and traces, a waiting code change and its kept versions, and its uploaded spec file unless another test or draft uses it. A `tests/` file is never removed: delete it on the host. There is no undo, so export first (the delete panel offers the history and the spec). An old name reaches a renamed test, so `DELETE` by an old name deletes the renamed test: check the name the panel shows | Admin |
| Edit a live test's code | Test page › **Source** tab › **Edit**, then **Save and test**. The change waits for a test run and goes live when it passes; the test keeps running its current code until then ([Chapter 5](05-playwright-and-writing-tests.md#editing-a-live-tests-code)) | Admin |
| Deal with a failed test run of a change | **Source** tab: read the run's error and screenshot, then edit again, **Run the test again**, **Discard the change**, or **Accept and go live** with a one-line reason | Admin |
| See or restore an earlier version | **Source** tab › *Versions*: every tier sees who saved each version and when; the code of a version other than the live one is shown to Admins only. **Restore into the editor** loads it for a save, which goes through a test run like any edit | Viewer (list), Admin (code, restore) |
| Replace or delete an uploaded spec | On a draft, **Replace with a fixed file**. For a live test, `PUT /api/specs` with the same body as the upload does not replace the file: it saves the test's waiting change, which goes live only after its test run, as a browser edit does. `DELETE /api/specs?path=uploads/…` deletes a file, refused while a test uses it. Both are recorded in the change history | Admin |

Schedules are shown in plain language ("Every 10 minutes", "Weekdays at 09:00"), with the
cron expression beside them. The UI never rewrites a schedule it did not set: an unusual
expression shows as itself, with a note, so saving an unrelated change cannot silently slow
a monitor.

### Renaming a test

A test's name is how people and SL1 know it, and an Admin can change it: **Rename** in the
test page's header, or `PATCH /api/tests/<name>/name` with `{"name": "…"}`. The test
keeps its identity, so everything follows it at once: its run history, attempts and change
history, its SLO membership, stored values, schedule, placement and step thresholds. Its
spec file and the title Playwright reports are unchanged, so its code needs no edit.

- **The old name keeps working.** Bookmarks and links to `/ui/tests/<old name>` redirect
  to the new address, API calls by the old name act on the renamed test, and SL1 can keep
  asking for it by the old name. The test's header lists its old names. An old name stays
  the test's until another test takes it, and then belongs to the new test.
- **Refused:** a name over 128 characters or holding `&`, `#`, `%` or `+` (SL1 cannot use
  it), `(deployment)`, another test's name, or a name a draft has chosen.
- **Warned, not refused:** a name that is also a group (SL1 asks for a group first, so a
  device of that name would collect the group), and an old name SL1 asked for in the last
  day (a device still named after it will collect this test instead). Creating a test, by
  draft, API or seed, warns about the second too.
- **SL1** renames the test's device in place with PowerPack v0.10 or later, when the device's
  Preserve Hostname setting is off (SL1 turns it on for discovered devices). See
  [Renaming a test](04-connecting-skylar-one.md#renaming-a-test) in Chapter 4.
- **Seed** skips a definition whose file now belongs to a renamed test, with a warning:
  rename the definition to match, or it would re-create the old name.

### Performance targets

A transaction can pass and still be too slow for its owners. The monitor scores each
scheduled run against a response time T with Apdex: a run within T is satisfied, within 4T
tolerating, slower or failed frustrated, and the score over the last N scored runs is
compared with the target. **Scoring is off until an Operator or Admin sets a deployment default T and
target** on the **Performance targets** page. Until then the **Performance** tab, the
Performance targets page's scoring row and the SL1 payload all say so, and nothing else about the
monitor changes. A test can override T or the target on its Performance tab; a change
applies from the next scheduled run and does not reach back. Manual runs (*Run now*) never
count towards the score, and an attempt the monitor could not make (credentials
unavailable) is not scored either. SL1 raises the *Apdex below target* event from these
values; the threshold K, how many runs in a row below target are worth an event, lives in
SL1 (Chapter 4).

The Performance tab draws the window as three zones, **Satisfied**, **Tolerating** and
**Frustrated**, with T as the line between the first two. Each run is a marker placed by
its duration against the T it was scored with, so runs crowding just past the line show
at a glance why a score dipped. A failed run sits in Frustrated whatever its duration, and
the newest run is ringed. Hover a marker for its time.

### Web Vitals

When a score drops, the step durations say which step was slow; Web Vitals say why that
step's page was slow. Every run records, for each page the browser loads, five values:

| Vital | Measures | Good / poor |
|---|---|---|
| **TTFB** | Time to first byte: how long the server took to start answering | 0.8 s / 1.8 s |
| **FCP** | First contentful paint: when anything first appeared | 1.8 s / 3 s |
| **LCP** | Largest contentful paint: when the main content appeared | 2.5 s / 4 s |
| **CLS** | Cumulative layout shift: how much the page jumped about (no unit) | 0.1 / 0.25 |
| **INP** | Interaction to next paint: how long the page took to respond to a click | 200 ms / 500 ms |

A value at or under *good* is rated **good**, one above *poor* is **poor**, and anything
between **needs improvement**. These are Google's thresholds.

**Where they show.** The **Performance** tab has *Web Vitals by step*: for each top-level
step, each vital's median over the scoring window's scheduled runs and the latest run's
value, both rated, and a small line of that vital run by run (oldest left, dashed at the
*good* threshold, the last dot coloured by its rating). It shows whether or not Apdex scoring is on. A run's page lists *Page
loads*: every load in order, with its step, its URL and its five values. A load that
started outside any step is listed as such and counts towards no step. An empty table says
why: *capture off or unavailable* (the run did not capture), *no page loads* (it captured
and found none), or *not yet run*.

**Capture is always on**, for every spec that imports `test` from the monitor's fixture
(`@synth/fixtures/http-errors.js`), which is every spec that records HTTP errors. A spec
that imports `test` from `@playwright/test` records neither; the upload check says so. No
spec change is needed. Capture never changes a run's outcome: if it cannot start, the
test runs without it and the log says `Web Vitals capture is off for this test`.

What capture does **not** see:

- **Pages a spec opens in its own `browser.newContext()`.** Only the test's own browser
  context is measured, popups and `context.newPage()` pages included.
- **Pages built with `page.setContent()`.** They are not page loads.
- **Most INP.** INP is reported only for a click that took longer than 40 ms to answer;
  `fill()` and `selectOption()` produce none. An empty INP reads *no interaction over
  40 ms*, never 0.
- **LCP after the first scripted click.** The browser stops looking for the largest
  element once the user interacts, so LCP describes the page up to the first click.
- **The last moments before a navigation.** A layout shift still queued, or an INP the
  browser holds for up to a second, can be lost when the test moves on.
- **Real users.** These are lab measurements from one headless Chromium on the monitor's
  network, repeated on a schedule. They show change over time, not what customers see.

**Page URLs** are stored as the origin and path only (`https://shop.example.com/cart`):
query strings and fragments are dropped, because they can carry sign-in codes and reset
tokens. The test's declared credentials are redacted from what is left.

**Turning capture off.** Set `SYNTH_WEB_VITALS=off` in `.env` and recreate the monitor.
It applies to every test. Only `off` turns capture off; any other value is logged at start
and capture stays on. The *Web Vitals capture* row on the **Status** page says which: *off*,
*on*, *on, but no recent run captured* (a warning: capture is on but no run in the last
24 hours recorded it), or pending when nothing has run in that time.

**The vitals alert** (optional, Admin). On the **Performance** tab an Admin can switch on a
vitals alert for one test. A scheduled run then counts as *over* when any top-level step's
median value for any vital is above that step's *poor* line. SL1 receives how many
scheduled runs in a row were over and raises *Synth: page vitals poor* (a Minor) after K
of them, K being the same threshold the Apdex alert uses (Chapter 4). With the switch off,
which is the default, SL1 receives nothing about vitals. Beside the switch, an Admin can
set a step's *good* and *poor* lines per vital (seconds, or no unit for CLS) or reset the
step to the defaults. A run is judged against the thresholds in force when it was written,
and a change applies from the next scheduled run. Thresholds belong to the step's name, so
renaming a step in its spec returns it to the defaults. Manual runs never count.

## SLOs and error budgets

An **SLO** (service level objective) says what a service promises, and the monitor
checks it against the runs it already makes. Each SLO has a name, an owner (free text: the
person or team answerable for the service, who need not have an account), an optional
description, and:

- **Key transactions**: one or more tests whose runs define the service. Only their runs
  count. Other tests, even in the same group, cannot move the SLO, and a test can be a
  key transaction of any number of SLOs. Defining SLOs changes nothing about groups or
  SL1's test and group devices.
- **An availability objective**, such as 99.5%: the share of the key transactions'
  scheduled attempts that passed.
- **An optional speed objective**, such as 95%: the share of the *passed* runs that
  finished within their own test's T, the T in force when each ran. Failed runs are left
  out, so an outage is not counted twice. It can be set only while the deployment has a
  default T ([Performance targets](#performance-targets)). If scoring is later turned off,
  speed reads *not measured* with a link to that page, and availability carries on.
- **A period**: **rolling 30 days** (the default, the last 720 hours including the current
  one) or **calendar month**, midnight on the 1st to midnight on the 1st in the monitor's
  timezone (`TZ`, `America/New_York` unless you set it).

**Operators and Admins** create, edit and delete SLOs (**SLOs › New SLO**, or **Edit** on an SLO's
page); every tier reads them. Every change is recorded with who made it and when, and is
shown as the SLO's definition history. `npm run seed` never reads or writes SLOs.

**An SLO's name is fixed** once it is created, because SL1 finds the SLO's device by it
(see [Chapter 4](04-connecting-skylar-one.md#slo-devices)). It must be unique among SLOs,
at most 128 characters, and contain none of `&`, `#`, `%` and `+`. To rename one, delete it
and create it again; SL1 then makes a new device.

### How the figures are counted

- **Only scheduled runs count.** *Run now* and test runs of drafts and code changes never
  do.
- **Counts are pooled across key transactions**, never averaged: a five-minute test
  carries three times the weight of a fifteen-minute one, because it makes three times
  the runs.
- **Every location of a key transaction counts.** A test that runs from two locations
  makes twice the runs, and the SLO counts both, with both expected while the test ran
  there: the SLO measures the service from everywhere it is measured. A failure at one
  location spends budget even while the other passes. The SLO's page lists, under
  *Location changes*, each location a key transaction gained or lost in the period.
- **Every scheduled attempt counts, planned downtime included.** There are no maintenance
  windows: a target taken down for maintenance while its test keeps running spends budget,
  as SRE practice charges planned downtime.
- **Failures the monitor itself causes do not count.** A run the browser could not start
  for, a crash, a run the watchdog killed after five minutes, or one that could not start
  at all is a [monitor problem](#monitor-problems): it spends no budget and lowers
  coverage instead, like a skipped tick. Runs interrupted by the monitor's own shutdown
  are not counted either.
- **The error budget** is the number of bad runs the objective allows over the **whole
  period**: `(1 − objective)` of the runs the key transactions' schedules expect in it.
  *Budget left* is `1 − bad runs so far ÷ allowed`, per measure, and the SLO shows the
  worse of availability and speed. An overspent budget shows as a negative figure
  (−40%), not as zero. Because the allowance is the whole period's, one failure early in
  a month does not empty the budget: a calendar-month SLO at 99.5% over one five-minute
  test allows about 43 failures, so the first failure leaves about 98%.
- **Burn rate** is how fast the budget is being spent, as a multiple of the rate that
  would spend exactly all of it over the period: 1× is sustainable, 10× empties a 30-day
  budget in three days. It is shown over a **short window** (the current hour and the
  previous one) and a **long window** (the current hour and the previous six), worse
  measure first, with the long window's count of bad runs. A window in which runs were
  expected but none were counted has no burn rate; a window in which nothing was expected
  (every key transaction paused or deleted) reads 0.
- **Coverage** is the share of the runs the key transactions' schedules expected so far
  in the period that actually ran, capped at 100%. It is shown beside every figure and
  flagged below **90%**, so a quiet period is never read as a good one. A stopped
  monitor, a paused key transaction, a tick skipped because the previous run was still
  going, an attempt whose credentials could not be fetched from the vault, and a monitor
  problem all lower **coverage, not availability**. Pausing a key transaction therefore cannot protect a
  budget quietly: the gap shows in coverage, and in the report. Expected runs come from
  each test's schedule history, so a schedule change (in the UI, or by a re-seed) is
  counted from the moment it was made.

### Reading the SLOs pages

**SLOs** lists one row per SLO, worst first: *Budget overspent*, then *Low budget* (under
25% left), *Low coverage*, *No data* and *No key transactions*. SLOs meeting their
objectives are collapsed behind a count. Each row has the objectives against their
actuals, budget left, both burn rates, the trend against the previous period and
coverage. With a group selected, the list shows SLOs that have a key transaction in that
group.

An SLO's page shows each key transaction's contribution (runs, failures, slow runs) with a
link to its test, the budget day by day across the period, the burn rates, coverage and
the definition history.

**Figures are computed when you look, from the counts already kept.** Creating an SLO
therefore shows its whole period at once, and editing one recomputes every period it
touches, closed months included. Each affected period says *definition changed* with the
date, so a report exported earlier still explains why it differs.

**History reaches back only as far as counts exist.** Availability counts are kept for
every scheduled run from the release that added SLOs (schema 22), whether or not Apdex
scoring is on. On upgrade, the history before it is filled from the hourly counts the
monitor already kept, which exist only for time when scoring was on; nothing older is
estimated. An SLO whose period starts before its history does shows that as low coverage,
not as a gap or an error. Counts are kept for 400 days.

**Deleting a test** that is a key transaction removes it from every SLO it belonged to.
The delete panel names those SLOs before you confirm, and each SLO's history records the
removal. An SLO left with no key transactions says so everywhere it appears.

### The monthly report

**SLOs › Monthly report**: pick a completed month (the last one is preselected), then **View report** for a printable page or
**Download CSV**. Any signed-in user can export. The report always covers a calendar
month, so a rolling SLO's row carries that month's own figures. Each row holds the SLO's
owner, objectives and actuals, budget left, coverage and whether it was flagged, its state,
its key transactions and the definition changes that recomputed that month. The group selector narrows it as it does the list.

## Endpoint checks

The monitor checks the **certificate** and the **DNS** of every endpoint it knows of, on
each endpoint's own schedule (every 15 minutes unless an Admin changes it), beside the test
runs. **A check never fails a test**, and no test result, Apdex score or SLO figure changes
because of one. The full reference, every state included, is
[Endpoint checks reference](../reference/endpoint-checks.md).

- **Where endpoints come from.** Each `https` host a scheduled run or Run now reaches
  through the monitor's fixture is found by itself. An Admin adds any other host, port and
  protocol (direct TLS, or SMTP, LDAP, IMAP, POP3, PostgreSQL, FTP or XMPP with STARTTLS)
  with **Endpoints › Add endpoint**. A host reached from a browser context the spec makes
  itself, through `page.request`, or by a spec that does not import the monitor's fixture
  is never found; add it.
- **Reading them.** **Endpoints** lists every endpoint worst first. An endpoint's page shows
  the chain as served, DNS by location and resolver, the tests that reach it, its changes
  and exactly what Skylar One receives. A test's **Endpoints** tab lists what that test
  reaches. DNS is **the monitor's own resolver view**, not what the browser saw.
- **Internal certificates.** An internal certificate reads *Untrusted* or *Self-signed*
  until an Admin adds its CA under **Endpoint settings › Trusted private CAs** on the
  Endpoints page, or presses **Accept this certificate** on the endpoint's page. An
  acceptance is pinned to that certificate: a new one has to be accepted again.
- **Backup resolvers** are internal resolvers asked only when the main lookup fails. On
  all-in-one they are set under **Endpoint settings** on the Endpoints page; on a control
  plane per location, with **Set backup resolvers** under **Locations** on the Workers
  & locations page (or `PATCH /api/locations/:id`); an endpoint can override them on its edit page.
- **Retirement.** A found endpoint no test has reached for 7 days of the monitor running
  retires: it is no longer checked or sent to Skylar One. **Keep as an added endpoint** on
  its page stops that.
- **Skylar One.** Each endpoint becomes its own device with PowerPack v0.10 or later:
  [Chapter 4 › Endpoint devices](04-connecting-skylar-one.md#endpoint-devices).

The **Endpoint checks** row on the Workers & locations page counts endpoints by severity and lists the
trusted CAs and every location's backup resolvers. It reads *off* until the first
endpoint exists, and warns when a location has no worker that checks endpoints or an
endpoint's name is too long for Skylar One.

## Failures, screenshots and traces

When a test fails, the **Failures** views and the run page show:

![The Failures page for the demo-shop group: each failed run with its likely cause, its error and its failure screenshot](images/failures.png)

- **The likely cause**, on the run page, each **Failures** card and the test's **Runs**
  tab (see [The likely cause](#the-likely-cause) below).
- **The error.** This is a bounded summary: the assertion, what was expected and what was
  received, without the full call log. The complete original text is kept and expandable.
- **The failure screenshot**, taken by the browser at the moment of failure.
- **HTTP errors** the page received during the run (4xx/5xx), often the real cause behind
  a step that "could not find" something.
- **The Playwright trace**, for **Operators and Admins**: a `.zip` that replays the run
  action by action, with DOM snapshots, network requests and console output. Open it with:
  ```bash
  npx playwright show-trace trace.zip
  ```
  or drop it onto [trace.playwright.dev](https://trace.playwright.dev). It is processed
  entirely in your browser.

Each test keeps two traces at most, at each of its locations: the **first** failure of the
current outage (what broke) and the **latest** (what it looks like now). Earlier ones are deleted as new ones
arrive. A trace is about 0.5–1 MB.

![A test's latest failure: the likely cause with each check behind it, the error, and the steps with the one that failed](images/latest-failure.png)

> Traces contain what the test typed, which can include credentials, and they are not
> redacted. That is why downloading needs an Operator: a Viewer sees the button disabled,
> with a note saying who can download it.

The link in an SL1 event (`…/ui/t/<id>`, the test's latest failure) always lands on the test's newest failed run
that was not a monitor problem, an interrupted run included: the run the event describes.
On an added location's device the link ends `?location=…` and lands on that location's
newest failure.

### The likely cause

Every failed run that is not a monitor problem is given one likely cause when it is
stored: the earliest layer that broke, in the order a request crosses them. It is decided
once and never revised.

| Cause | Reads | Detail |
|---|---|---|
| `dns` | The name lookup failed | `ERR_NAME_NOT_RESOLVED`, `ENOTFOUND`, … |
| `connect` | The connection failed | `ERR_CONNECTION_REFUSED`, `ECONNRESET`, … |
| `tls` | The certificate was rejected | `ERR_CERT_…`, `ERR_SSL_…`, or Node's certificate code |
| `http_status` | The server answered with an error status | The status, such as `503` |
| `js_error` | A script on the site's own page threw an error | The error class, such as `TypeError` |
| `element_not_found` | An element never appeared | Which time limit ran out |
| `assertion` | A check on the page failed | None |
| `timeout` | The test's time limit ran out | Which time limit ran out |
| `unknown` | No known cause | None |

Only the site's own evidence can be the cause: the page's own document (whatever its
domain), script, fetch and XHR requests in the failing step to the site's own hosts (the
same registered domain as a page the test opened or an API it called), and every call an
API test makes. A failing advert or analytics request is shown, never blamed. A script
error is the cause only when one of the site's own scripts threw in the failing step and
an element then never appeared. The cause is read from the first lines of Playwright's
error and from what the browser reported, never from text the page showed. A locator
that never appears is *element not found* whichever time limit ran out.

The run page shows the cause in one line, *Likely cause: the name lookup failed on
shop.example.com (ERR_NAME_NOT_RESOLVED), in the step "Open page"*, and under it the
**ladder**: every layer in order with its state in words and the evidence it rests on.

| State | Means |
|---|---|
| **passed** | The run got past this layer, with evidence |
| **failed, the likely cause** | The first layer that broke |
| **failed, as a consequence** | It broke too, because of an earlier layer |
| **not reached** | After the cause, and did not itself fail |
| **not checked** | The monitor never saw this layer: TLS on plain `http` or with HTTPS errors ignored, or no evidence recorded |

An API test's ladder has no *Page scripts* or *Page element* layer. Below the ladder,
**Also seen** lists the other failures in the failing step that are not the cause (a
failed request, an error response, a failed API call, a script or console error), each
marked *own site* or *third party*. At most 20 are listed, and the rest are counted.

A failed run stored without a cause reads **not recorded**: it ran before the monitor
recorded causes, on a worker that does not record them, or its classification failed. None is guessed after the
fact. An interrupted run reads **interrupted** and has none. Every tier sees the same
section.

On the **Failures** page each card carries its cause as a chip; clicking it shows only
the failures with that cause (`?cause=dns`, or `?cause=not_recorded`), keeping the group.
An unknown value shows every failure with a notice, as an unknown group does.

The cause is evidence, not a verdict on the run: it never changes availability, Apdex or
SLO figures. The whole-run row sends it to SL1
([Chapter 8 › The SL1 payload](08-reference.md#the-sl1-payload)), and the share of failures
it explains is one query ([Chapter 8 › Explained failures](08-reference.md#explained-failures)).
The browser evidence comes from the monitor's fixture: a spec that imports `test` from
`@playwright/test` gets a cause from the error text alone.

### Monitor problems

Some failed runs are the monitor's fault, not the application's. The monitor recognises a
short, fixed list from the evidence each run already produces, and labels the run
**Monitor problem** with the reason:

| Reason | What happened | What to check |
|---|---|---|
| The browser did not start | Playwright could not launch the browser | The image's browser install; the PID limit |
| The browser crashed | The browser or a page crashed | Memory: the container's limit and how many runs share it. Not shared memory: Chromium does not use `/dev/shm` here ([Capacity](#capacity)) |
| The browser closed before the first step | The browser went away before the test's first step started | Memory; the container logs |
| The test runner's worker stopped | Playwright's worker process died | Memory; the PID limit |
| The monitor ran out of threads | Creating a thread failed (`uv_thread_create`, `pthread_create`) | Raise `pids_limit`, or lower `MAX_CONCURRENT_RUNS` ([Capacity](#capacity)) |
| Stopped by the watchdog | The run was still going after five minutes. Playwright already fails a hung page at 60 seconds, so the test runner itself was stuck | The container logs |
| The run could not be started | The scheduler could not start Playwright at all | The container logs |

Anything else stays an application failure, including timeouts, a page that never
loads and a browser that closes after a step has started. Hiding a real outage costs more
than a false alarm. The reason is read from the first line of Playwright's error, never from text
the page showed, so an application that displays "Page crashed" cannot hide its own
outage.

A monitor problem is still stored and shown: on **Activity**, the test's **Runs** and
**Failures** tabs, the **Failures** page and the run page, in the accent colour rather
than failure red. It is kept out of everything that judges the application:

- no Apdex score, and no SLO availability or budget (it lowers coverage instead);
- SL1 keeps reporting the test's last application result, so no step goes failed and
  `consecutive_failures` neither counts it nor resets;
- Overview, the Tests page and their trends keep showing the last application result;
- no trace is kept for it;
- no likely cause: it keeps its *Monitor problem* label instead.

The person who runs the monitor hears about it through tester health instead. A test
with a monitor problem in the last hour reports **`monitor_failure`** on
`/api/monitor/status`, with the reason as the detail (`browser_crashed`,
`out_of_threads`, …). A test that has had nothing but monitor problems long enough to
fall two intervals behind reports **stale**, with the reason as the detail, and
`last_run` there is its last application run. SL1 receives the new state with no change,
but no alert acts on it until the PowerPack adds one. The run is not retried: when the
cause is overload, a retry adds load at the worst moment.

Runs recorded before this version keep their classification as application failures.

## Accounts and users

Everyone signs in. Unless a directory or single sign-on is configured
([Chapter 7](07-security.md#sign-in)), accounts are the monitor's own **built-in
accounts**, managed by Admins on **Users**:

| Task | How |
|---|---|
| Add a person | **Users › Create**: a username and a role. The monitor shows a **temporary password once**; copy it and hand it over yourself. It expires after 24 hours, and they choose their own at first sign-in |
| Someone forgot their password | **Reset** on their row: a new temporary password, under the same rules. It also signs them out everywhere |
| Someone leaves, or must lose access now | **Disable**. Their sessions end on their next click. **Enable** restores them |
| Remove an account | **Delete**. For a directory or SSO user this only removes the record — while the directory admits them they can sign in again as a Viewer — so disable them instead |
| Change what someone may do | **Role**. Takes effect on their next click, not their next sign-in |
| Change your own password | **Change password** beside *Sign out* in the top bar. Your other browsers are signed out |

Passwords are at least 15 characters, with no rules about digits or symbols, and are
refused if they are common or mostly your username or the product's name. After 100 wrong
passwords in a row an account's sign-in is suspended for 15 minutes, except from browsers
that have signed in to it before. Nobody can disable, delete, demote or reset themselves,
and the last Admin who can sign in is protected. Every account change is recorded with who
made it, and that history is never pruned.

**Signing out signs out only the browser you are using.** To sign everyone out — after a
suspected leak, say — delete the session key file and restart:

```bash
rm data/session.key && docker compose restart monitor
```

(If `AUTH_SESSION_KEY` is set in `.env`, change that instead.)

### If nobody can sign in as an Admin

A forgotten password on the last Admin, or an Admin who has left, is fixed from a shell on
the monitor host, not by switching sign-in off. The **account command** runs inside the
container:

```bash
docker compose exec monitor node dist/cli/accounts.js list-admins
docker compose exec monitor node dist/cli/accounts.js reset <username>          # new temporary password, also re-enables
docker compose exec monitor node dist/cli/accounts.js create-admin <username>   # a new built-in Admin
docker compose exec monitor node dist/cli/accounts.js enable <username>
```

On the Podman bundle, use `podman compose -f docker-compose.yml -f
docker-compose.prebuilt.yml exec monitor node dist/cli/accounts.js …`. The temporary
password is printed once, to your terminal only. The command refuses to run as root and
refuses a database from a different build than its own, so run it in the monitor container
you are recovering. Full reference:
[Sign-in reference › The account command](../reference/authentication.md#the-account-command).

Under a directory or single sign-on, `create-admin` makes a **break-glass Admin**: a
built-in account that can sign in from the collapsed *built-in account* form on the
sign-in page when the directory is unreachable. Create one when you set up a directory, and
keep its password with your other emergency credentials. The **Access** page, and its
card on **Status**, warn when none exists.

## Watching a test run (debug mode)

To see the browser, for example while writing a test or diagnosing a failure that will not
reproduce by hand, start the `debug` service:

```bash
docker compose up debug
```

It serves the app on port 8000 and a browser desktop (noVNC) on 6080, both bound to
**127.0.0.1** only. From your workstation, tunnel to them:

```bash
ssh -L 8000:localhost:8000 -L 6080:localhost:6080 <monitor-host>
# then open http://localhost:6080/vnc.html
```

Debug mode is plain HTTP, bypasses nginx, and uses a static VNC password. Do not expose it
on a monitor holding real credentials.

## Logs

```bash
docker compose logs -f monitor          # scheduler, runs, sign-in, probes
docker compose logs -f nginx            # access log
```

Useful things to search for:
- a test name;
- `Skipping`: a tick was skipped because the previous run was still going;
- `Watchdog:`: a run was killed for exceeding five minutes;
- `has no declared env_scope`: a test is receiving every legacy credential variable, which
  you should fix;
- a sign-in failure reference shown to a user, such as `K3F9QA`;
- `Web Vitals capture is off for this test`: capture could not start for one run, which
  still ran and kept its result.

### Where logs live and how long they are kept

The monitor, nginx and a worker write their logs to the container's output, and the
container runtime stores them. The compose files cap each container's log at **five files
of 10 MB**: when the newest file reaches 10 MB a new one starts, and the oldest of the five
is deleted. `docker compose logs` reads all of them. So no container's log takes more than
about 50 MB on the host.

Under Podman the setting reads differently: Podman stores the log as `k8s-file`, and keeps
older files only with conmon 2.2.0 or newer (`podman info` shows the conmon version). With an
older conmon the log is a single file that is emptied each time it reaches 10 MB, so right
after that it holds almost nothing. Save the log before an upgrade either way, and consider
the journald override below on such a host. This is from Podman's documentation; it has not
been tried with this product.

How many days that holds depends on how busy the monitor is: every request is logged, the
health check alone makes one every 30 seconds, and telemetry writes a line a minute. To see
how far back the log goes now, read its first line:

```bash
docker compose logs --no-color --timestamps monitor | head -n 1
```

The support scripts read the last 48 hours of the log by default
([Support scripts reference](../reference/support-scripts.md)); when the log starts later
than that, they read what there is.

**The configuration line.** The lines a process writes as it starts (its start spread,
concurrency cap, sign-in method, vault and telemetry settings) are written once, so on a
monitor that has run long enough they have rotated out of the log. Each process (all-in-one,
control plane and worker) therefore also writes its configuration in one line, when it starts
and again every hour:

```
[config] Configuration: role: all-in-one | version: v1.2.3 (1a2b3c4) | schema: 34 | auth: built-in accounts | vault: off | Start spread: wide | Concurrency cap: 9 (from pids; pids.max 1024, memory 3904 MB) | Telemetry: on (event ≥ 1000 ms, slow ≥ 100 ms)
```

A control plane's line has no concurrency cap, because it runs no tests; a worker's has no
schema, sign-in or start spread. The line names settings only, never an address, AppID,
token or password, so it is safe to send to support. To read the current configuration:

```bash
docker compose logs monitor | grep -F '[config] Configuration:' | tail -n 1
```

**A container's log is deleted with the container.** Restarting a container (`restart`, a
crash, a host reboot) keeps it. Recreating one does not: `--force-recreate`, `down`, and
an `up` after `.env`, the image or a compose file changed all start a new container with an
empty log. Every upgrade recreates the containers, so the upgrade steps save the log first.

The cap takes effect only when a container is recreated. A monitor upgraded from a release
without it keeps its old, uncapped log until the upgrade recreates it.

**Saving the logs.** Before anything that recreates the containers, write their logs to a
file:

```bash
mkdir -p logs
docker compose logs --no-color --timestamps monitor nginx > "logs/before-$(date -u +%Y%m%dT%H%M%SZ).log"
```

Under Podman with the bundle, use
`podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml logs --no-color --timestamps monitor nginx`;
for a worker, `docker compose -p synth-worker -f docker-compose.worker.yml logs --no-color --timestamps worker`.
Saved files are never rotated or deleted, so remove old ones yourself. They hold what the
log holds, including the setup code of an unclaimed monitor, so keep them where only the
monitor's administrators can read them.

**Keeping logs across a recreate with journald.** On a Linux host running systemd, the
runtime can send the logs to the system journal instead, where they outlive the container.
Put this in a file beside the compose files, for example `docker-compose.journald.yml`:

```yaml
services:
  monitor:
    logging:
      driver: journald
  nginx:
    logging:
      driver: journald
```

Add `-f docker-compose.journald.yml` after the other `-f` options of every compose command
(from the repository: `docker compose -f docker-compose.yml -f docker-compose.journald.yml ...`),
then recreate the containers. From then on:

- `docker compose logs` shows only the current container's log. Read earlier ones from the
  journal, which needs root or membership of the `systemd-journal` or `adm` group:
  `journalctl CONTAINER_NAME=<container> --since "2 days ago"`, where `<container>` is
  the name `docker compose ps` shows, such as `synth-monitor-monitor-1`. Rootless Podman
  writes to the user's own journal instead: `journalctl --user CONTAINER_NAME=<container>`.
- The journal outlives a reboot only when it is stored on disk: `Storage=persistent` in
  `/etc/systemd/journald.conf`, or the default `auto` with a `/var/log/journal` directory.
- The journal's limits apply instead of the 50 MB cap. By default it keeps up to 10% of
  its file system, at most 4 GB, for all of the host's logs together; `SystemMaxUse=` in
  `/etc/systemd/journald.conf` changes that.
- A host without a systemd journal cannot start the containers with this file.

Podman, when it is given no driver, uses journald where the journal is available. The
compose files name json-file, which replaces that default; the file above restores it.

**On Kubernetes or OpenShift** (the Helm chart), the kubelet stores and rotates container
logs under the cluster's settings, and the chart sets none. `oc logs --previous` reads a
restarted container's last log; a pod replaced by an upgrade takes its log with it unless
the cluster forwards logs to a log store.

## Reporting a problem

Support's first request is always the same: the logs, the versions and the configuration.
Send them as one **support bundle**: an archive with every known secret removed, checked for
them before it is written.

**Start with the Support page.** An Admin finds a *Support bundle* section on
**System › Support**, on an all-in-one monitor or a control plane. Choose whether to
replace test names and host names, press **Build support bundle**, and download the archive
when it is ready, about 6 minutes later. Monitoring carries on meanwhile. The archive is kept
for 24 hours, and the start and every download are recorded in the account history.
Operators and Viewers do not see the section.

**Use the host script when the page is not enough.** The page's bundle holds what the
monitor itself can see, and only the log lines the server has kept in memory since it last
started. It cannot hold container state, image digests, the compose files or the full
container log. Sign-in, directory and vault problems need that log, because the start-up
lines and the directory and vault clients' lines are printed straight to the container's
output and never reach the page's buffer. For those, and when the web UI is down, run
`synth-support-bundle.sh` on the host. It ships in the deploy zip under `scripts/support/`:

```bash
./synth-support-bundle.sh                    # Docker or Podman, from the compose directory
./synth-support-bundle.sh --worker           # on a worker's host
./synth-support-bundle.sh --kube --release <release> --namespace <namespace>   # the Helm chart
```

It prints the archive's path when it is done. On a monitor image older than the support
bundle it writes nothing and stops: upgrade first, and until then send what `synth-diag.sh`
collects. **Read the files before you send them.** The
bundle removes secrets, not names: test names, host names, addresses and email addresses
stay unless you ask for them to be hidden. What each file holds, every option, what is never
included and what can still be there are in the
[Support scripts reference](../reference/support-scripts.md#the-support-bundle).

**On a monitor that requires API tokens**, the bundle's performance sample cannot time
`/api/monitor/status` without one, and records it as *not sampled*. Run from the host,
`synth-support-bundle.sh` and `synth-diag.sh` take a token from the `SYNTH_API_TOKEN`
environment variable, never as an argument, which other users on the host could read.
On Kubernetes and OpenShift (`--kube`) the bundle cannot pass the token into the pod, so
it records monitor status as *not sampled* there.
A bundle started from the Support page always records *not sampled* for that route.

```bash
read -rs SYNTH_API_TOKEN && export SYNTH_API_TOKEN   # paste the token; it is not echoed
./synth-support-bundle.sh
```

A *Skylar One polling* token is enough. The token is sent only to the monitor and written
to no file, and the bundle removes anything shaped like a token from every file it holds.

## My monitor is slow, why?

If pages load slowly, the Skylar One Monitor Health app times out, gaps appear in the
Skylar One series at the same moments, or the monitor stalls at a regular time, the monitor's own
log usually says why. Every process (all-in-one, control plane and each worker) writes a
summary line a minute, and an extra line at once for anything that takes a second or more.
Telemetry is on by default; the line format is in the
[Telemetry reference](../reference/telemetry.md).

### When the monitor is slow

The quickest way to read it is the diagnostics script. Run `synth-diag.sh` on the host
and open `summary.txt` in what it collects: its telemetry section lists the five worst
minutes, the slowest database operations and jobs, every missed cron tick and every event
line. Send the whole archive to support. The support scripts ship in the deploy zip under
`scripts/support/`; see the [Support scripts reference](../reference/support-scripts.md). On
an image before v0.26.2, `synth-db-tune.sh` fixes the two known database stalls with the
monitor running. To read the log yourself, pick out the lines that hold `synth_telemetry`.

### What each figure means

| Figure | What it is | A bad value points to |
|---|---|---|
| `loop` (`mean_ms`, `p99_ms`, `max_ms`) | How late the monitor ran its own work | A high `max_ms` is a stall: for that long the monitor did nothing else, and every page and poll waited. Look for a `db` or `job` event at the same time. A high `mean_ms` or `p99_ms` means it is busy all the time |
| `db.ops` | Time per named database operation, with how many took 100 ms or more (`slow`) | An operation with a high `max_ms` or `total_ms` is what held the monitor. A `queries.<method>` name is a database query; `outbox.` and `workerState.` are a worker's or runner's own files. The name says which part of the code to ask support about |
| `db.files` | Size of each database file and its write-ahead log | A `wal_bytes` that keeps growing means the log is not being checkpointed, which usually means a long read or write is holding it open |
| `jobs` | The nightly retention delete, its pieces and the statistics refresh, and on a control plane the 30-second placement and dispatch sweep | A long `retention.delete` is normal: the nightly cleanup works in small pieces with a pause after each, and can take an hour or more on a large monitor. Each `retention.chunk` should stay well under 100 ms; a slow one writes a `db` event naming the kind of history it was deleting (`queries.deleteOldRuns`, `queries.deleteOldLogsInRange` and so on). A slow `placement` or `dispatch.sweep` delays assigning tests to workers |
| `sched.late_start`, `sched.queue_wait` | How late scheduled runs started, and how long they waited for a slot | Late starts after a stall are the stall's cost. Long queue waits with `skipped_at_capacity` above 0 mean the concurrency cap is full ([Capacity](#capacity)) |
| `sched.missed_ticks` | Scheduled runs the cron library dropped because the monitor woke a second or more late | Any value above 0 is a run that never happened and left no run record. Each has a `missed_tick` event naming the test and the time. It follows a stall |
| `sched.skipped_*`, `in_flight`, `queued` | Runs skipped, running and waiting | Skips at capacity mean the cap is too low for the schedule; `queued` that stays above 0 means runs wait for a slot |
| `ingest.outbox_pending`, `outbox_oldest_s` | Results waiting to be stored, and how long the oldest has waited (`null` when none) | A count that grows, or an oldest that keeps rising, means results are produced faster than they are stored, or storing is blocked. On a worker it means results are not reaching the control plane |
| `ingest.bundle` | Time to store one run's result | Slow bundles mean a slow database operation underneath; look at `db.ops` |
| `sync` (a worker) | The round trip and total time of each sync with the control plane, and failed syncs | A slow round trip is the network or the control plane; `failed` above 0 means the worker could not reach it or was refused, and the worker keeps running its last assignment |
| `http.routes` | Response time per route pattern | A route with a high `p95_ms` is the slow page or API call. If every route is slow at the same moment, it is a stall, not the routes |

### Reading the lines together

Read the lines together. A stall caused by a database operation or job writes two event lines
at the same moment, one naming the operation and one saying the loop was blocked; they are
one incident. After a stall, the next minute line covers the whole time since the last one, so
its `window_s` is longer than 60.

When a line is missing, the script says why: `telemetry off`, `telemetry absent` (an image from
before telemetry, or a log that was not collected) or `telemetry on, but no telemetry lines`.

### Turning it off, and the thresholds

Telemetry costs little, but you can turn it off by
setting `SYNTH_TELEMETRY=off` and restarting; the monitor then measures nothing and writes no
telemetry lines, and its startup line and hourly configuration line say `Telemetry: off`. `SYNTH_TELEMETRY_EVENT_MS` (default
1000) is how long a database operation, job or stall must last to get its own line, and
`SYNTH_TELEMETRY_SLOW_MS` (default 100) is what counts as `slow` in the minute line. Each
process logs the values in force when it starts. See [Chapter 8](08-reference.md).

Telemetry lines name database operations, jobs, route patterns and test names only. They
carry no statement values, URLs, credentials or run output, so they are safe to send to support.

## Capacity

Each run is its own Playwright process and Chromium, and runs of different tests overlap.
The constraint is how many run at once, times what each costs. Measured with 700 browser
tests (December 2026, about 1.3 million samples), a run cost about **85 tasks (threads)
and 221 MiB**, and each container about 11 tasks and 107 MiB more however many runs it
held. A run's CPU comes in a burst as it starts. Heavier pages than the load test's use
more memory. Playwright's `workers` setting has no effect here, because every run holds
one test.

The monitor caps how many runs it starts at once. By default the cap comes from the
container's limits: `(pids_limit − 50) ÷ 100`, or `(memory − 256 MB) ÷ 450 MB`, whichever
is smaller. The memory is the container's limit, or the host's total memory when the
container has none. The shipped `pids_limit: 1024` gives 9. Set `MAX_CONCURRENT_RUNS` to choose the number yourself; the monitor warns at start
if it is more than the limits hold. The formula's figures (100 tasks and 450 MB a run)
are higher than the measured cost on purpose: they come from a capture of real sites, which
used more memory than the load test's pages, and they leave room for heavy pages. They are
unchanged for now. In the load test, a container of 2 CPU and 4 GiB held **15 runs** at
once before it ran out of memory (4,013 MiB), and 14 with no failures and no slower runs.

**Shared memory** (`/dev/shm`) does not limit runs. Playwright starts Chromium with
`--disable-dev-shm-usage`, so Chromium keeps that data in `/tmp` instead, and the load test
measured 0 MiB of shared memory at every load. The worker compose file and the Helm chart
still give 1 GB; it is unused and harmless, and no setting is needed in `docker-compose.yml`.

An **API test** ([Chapter 5](05-playwright-and-writing-tests.md#api-tests)) starts no
browser, so it costs much less. Measured side by side on one host, with each run's whole
process tree sampled every 50 ms, the shipped API example peaked at about 22 tasks,
315 MB and 1 CPU-second, and the shipped browser example at about 86 tasks, 735 MB and
1.8 CPU-seconds. No Chromium process appeared during the API runs, and five of each at
once cost about five times one. (Summed process memory counts shared pages more than
once, so treat the two figures as a comparison rather than as limits.) The cap still
counts an API run as one full place, so a monitor running mostly API tests has headroom
the derived cap does not use; raise `MAX_CONCURRENT_RUNS` if you need it.

The *Concurrent runs* row on **System › Load** shows the cap, where it came from, how many
runs are going and waiting now, and how many scheduled runs were skipped in the last day.

**Spreading starts.** Schedules fire on clock boundaries, so the monitor moves each test's
start a fixed number of seconds past its tick, worked out from the test and the same every
time. By default (`START_SPREAD=wide`) starts are spread over each test's whole interval,
at most 5 minutes. Measured with 700 five-minute tests of about 30 s each, the monitor ran
about 67 runs at once on average and peaked at 78. With `START_SPREAD=narrow` every start
is within 2 minutes of its tick (and half the interval), so every five-minute test starts in
the first 2 minutes of each 5: the same tests peaked at 188, and runs waited for a free
place. So with `wide` the cap (or the number of workers) can be much lower. Choose `narrow`
only if something reads a run's start time as the schedule's time and cannot allow a few
minutes. What `wide` means:

- A test on a longer schedule starts up to 5 minutes after its time instead of 2.
- SLO coverage waits 10 minutes, not 7, before it expects a tick's run.
- Changing the setting moves every test's start second once. The run after the change
  comes sooner or later than one interval after the last; after that the gap is exactly the
  interval again. Upgrading from a release before `wide` was the default, with
  `START_SPREAD` unset, is such a change.
- On a control plane, set it on the control plane only and restart it; each worker picks it
  up at its next check-in and reschedules its tests. A worker from a release before the
  setting existed keeps the narrow spread, and failed runs from it are then paired with the
  wrong slot in *Where else it passes*: upgrade the workers in the same window as the
  control plane, or set `START_SPREAD=narrow` on the control plane until they are.

| Typical test | Duration |
|---|---|
| Front-door check (*Skylar One Edge*) | 2–5 s |
| Real site, 2–4 steps | 10–20 s |
| Complex journey, 6–8 steps | 30–60 s |
| Slow site, SSO or MFA | 60–120 s |

**How many tests one monitor holds.** Work out the average number of runs in flight:
tests × run length ÷ interval, adding each schedule's share. Keep it at about **half the
cap**. Starts are spread, but a few tests always start close together, and the extra half is
what those moments use. With the shipped cap of 9 on a 2 vCPU / 4 GB host, that is about
**40 tests** on five-minute schedules taking 30 s each, or about 20 taking 60 s. In a
simulation calibrated on the measured run, 40 such tests never waited for a place; at 60,
one run in eight waited a few seconds; none was skipped. Past that, raise the cap with the
limits (above), add workers ([Scaling out](scaling.md)), or add a second monitor and split
the groups: Skylar One takes several monitors without change
([Chapter 4](04-connecting-skylar-one.md#more-than-one-monitor)). To size a larger
deployment, pods and all, see [Sizing a deployment](../reference/sizing.md).

Web Vitals capture adds work to every page load: a script in each page and a call back to
the monitor whenever a value changes. Measured on a 2 vCPU / 4 GB container, with each spec
run on its own five times with capture on and five with it off, it added no measurable time
(−5 ms per page load overall, inside run-to-run noise) and raised a test's peak memory by
at most about 5%, so the figures above stand. The measurement did not cover many tests
overlapping at once. A monitor near capacity can still turn capture off with
`SYNTH_WEB_VITALS=off` ([Web Vitals](#web-vitals)).

At capacity nothing crashes:

- A scheduled run that comes due while the cap is full waits in a queue, first in, first
  out. If it cannot start within half its interval (150 s for a five-minute test), it is
  skipped. It is never started late into its next slot.
- **Run now**, a draft's test run and a code change's test run are refused while the cap is
  full, with a message saying so. Try again a minute later.
- A tick is still skipped while that test's own previous run is going, or while a code
  change to it is being tested.

Every skipped tick is on record. The **Activity** page lists it as **Skipped**, with why:
the previous run was still going, a code change was being tested, or the monitor was at
capacity and how long the run waited. A skip never counts as a run, a failure or an SLO
availability event, but it does lower SLO coverage, because the test was not measured.

The Load page's *Concurrent runs* row reads the last 24 hours from those records, so
the counts survive a restart. Besides the cap and what is running now, it shows the peak in
flight and **utilization**: each test's 95th-percentile time holding a place, divided by its
interval, summed. That is how many runs are going at once on average. A test with fewer
than five completed scheduled runs is listed as not yet measured. The row warns in two
steps:

- **Near capacity:** no run was skipped, but runs waited for a place or the peak reached
  the cap. This is the early warning.
- **At capacity:** a scheduled run was skipped because no place freed in time.

Tester health names the tests that lost a slot. A test with a run dropped for capacity in
the last hour reports **`near_capacity`** (detail `skipped_at_capacity`). If it has also
fallen two intervals behind, it reports **stale** with the same detail instead of
`overdue`, so the lateness carries its cause. Treat either as "this monitor is
overloaded", not "the application is down": raise the cap and the limits together, or move
tests to another monitor. SL1 receives the new state with no change, but no alert acts on
it until the PowerPack adds one. An overloaded monitor that runs out of threads anyway
shows it as a [monitor problem](#monitor-problems), not as an application failure.

## Control plane and workers

One monitor runs every test itself, and this guide assumes that shape. A larger deployment
can split the work between a **control plane** (the web UI, history and everything SL1
polls) and **workers** that run the tests, for more tests than one server carries or to
test from several places under one web UI. SL1 sees no difference. How to enrol workers,
place tests, read their health and convert an existing monitor is in
[Scaling out: a control plane and workers](scaling.md).

## Retention and storage

| Data | Kept for |
|---|---|
| Runs (with their likely cause), steps, HTTP errors, failed requests, page and console errors, page loads (Web Vitals), screenshots | 30 days. Page loads, failed requests and page errors go with their run |
| Scheduler activity log | 90 days |
| Endpoints | The latest check only, per endpoint and location, and the newest 50 certificate and DNS changes per endpoint. A found endpoint retires after 7 days unreached |
| Hourly run counts (the Performance tab's history) and availability counts (SLOs) | 400 days. Deleted with their test |
| SLO definitions and their history | Until deleted. An SLO's history outlives it |
| Traces | At most two per test (see above) |
| Test definitions, drafts and their values, users, audit history | Until deleted. A draft's test runs go when it goes live or is deleted |
| A test's kept code versions and waiting change | For the life of the test; deleted with it |

Cleanup starts daily at **02:00** in the monitor's timezone. It deletes in small pieces with a pause after each, so the monitor keeps answering Skylar One and its workers throughout; on a large monitor it can run for an hour or more. A backlog (after retention was off, or the monitor was down) is worked off at the same pace, over more than one night if need be, and a night's cleanup skips while the previous one is still running. Everything lives under `./data`
on the host: the database `synth-monitor.db` plus `screenshots/`, `traces/`, `specs/`
(uploaded spec files, stored as `uploads/<folder>/<name>.spec.ts`, and in `specs/_pending/`
the code of a change waiting for its test run; cleanup never touches them) and `session.key`, the key that encrypts sign-in sessions. Uploaded specs
are therefore in a backup of `./data`, but not in the database backup below, and not in
your `tests/` folder.

**Backup:** copy the database while the monitor runs, using SQLite's online backup, not `cp`:

```bash
docker compose exec monitor node -e "require('better-sqlite3')('/data/synth-monitor.db').backup('/data/backup-$(date +%F).db').then(()=>console.log('ok'))"
```

Two things to know about backups:

- **A backup of the whole `./data` directory is a secret.** With `session.key` beside the
  database it is enough to forge a session for this monitor. Store it as you would a
  password. The database file alone does not carry the key.
- **Restoring a backup restores its accounts.** Users, roles and password hashes go back
  to the moment of the backup: a deleted account returns, and a password changed since
  works again in its old form. Review **Users** after a restore.

Run **one monitor per database**. Two processes on one `./data` would both run the
scheduler, and the setup code lives in one process's memory. Before this release, an `up`
that named no service also started `debug`, a second one; now it starts only `monitor` and
`nginx`. If `docker compose ps` lists a `debug` container you did not mean to run, remove it
with `docker compose rm -sf debug`.

## Upgrading

1. Back up the database (above), and save the logs
   ([Saving the logs](#where-logs-live-and-how-long-they-are-kept)). The upgrade recreates
   the containers, which deletes their logs; the saved copy is the only record of the
   monitor just before it.
2. Get the new version:
   - **Docker, from the repository:** `git pull`, then `docker compose up -d --build monitor nginx`.
   - **Podman bundle:** follow
     [Upgrading from an earlier bundle](../../PODMAN-DEPLOY.md#upgrading-from-an-earlier-bundle):
     on the first upgrade from a bundle older than version tags, tag the images your
     containers run now (its step 0, before loading), then verify, load the new images,
     unzip the new companion files, and
     `podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx`.
     `restart` is not enough: it restarts the old container from the old image, so only a
     recreate picks up the new one. Each bundle tags its images with its version, and
     [rolling back](../../PODMAN-DEPLOY.md#rolling-back-to-the-previous-release) is pinning
     the earlier tag with `SYNTH_VERSION` in `.env`.

   The stop takes up to five and a half minutes: the monitor lets runs in progress finish
   first (up to the watchdog's five minutes), so an upgrade loses none. A run still going at
   the limit shows as **Interrupted** on Activity and is not counted.
3. Check `curl -k https://<monitor>/api/health` reports the **new `version`**. Database
   migrations run automatically at start-up, and `schema_version` shows the result.
4. Read the release notes for anything SL1-side. Payload changes so far have been additive,
   so existing Dynamic Applications keep collecting.

**Concurrency cap (from the release that adds `MAX_CONCURRENT_RUNS`).** The monitor now
limits how many runs it starts at once and derives the limit from the container's
`pids_limit` ([Capacity](#capacity)). A deployment whose own compose file sets a lower
`pids_limit` gets a lower cap: 400 gives 3, which skips runs on a monitor whose tests
overlap more than that. Before upgrading, raise `pids_limit` (1024 gives 9, about 100 tasks
per run) or set `MAX_CONCURRENT_RUNS`, and check the Load page's *Concurrent runs*
row afterwards. The watchdog also stops any run that passes five minutes within a minute,
whatever its schedule, where before a run on a long schedule went on until its next tick.

**Skipped ticks (schema 23).** From this release every scheduled tick that starts no run is
recorded. If you roll back to an earlier image, those rows stay in the scheduler log and
that image's Activity page shows them as **Error** until the log's 90-day retention removes
them. They are not counted as failures. A script reading `/api/logs` sees a new status,
`skipped`, which is not a failure.

**Control plane and workers (schema 25 to 28).** The release that adds workers brings
schema 25 (the outbox and run identity), 26 (roles, workers and placement) and 27 (a worker
that leaves on purpose); v0.25.1 adds 28 (a worker confirms each on-demand run it was sent). An all-in-one monitor upgrades in place and behaves as before:
with `SYNTH_ROLE` unset it runs every test itself, and the worker and placement tables stay
empty. A worker keeps its own state in `worker/state.db` on its volume, at version 3,
separate from any monitor database. Upgrade a control plane before its workers: it accepts
its own worker protocol version and the one before it. To split a monitor after upgrading, see
[Converting an all-in-one monitor](scaling.md#converting-an-all-in-one-monitor).

**Renaming and locations (schema 29 and 30).** This release makes test names renameable
(schema 29) and locations managed (schema 30). The upgrade keeps every existing test's name
as its fixed key, so its SL1 step indexes and devices are unchanged; tests created
afterwards get a key of their own. It creates a location for each location already in use
and rewrites no label. On a split deployment, **upgrade the control plane before its
workers**: workers move to worker protocol 2, which an older control plane refuses. A
control plane on this release keeps serving workers still on protocol 1 during the rolling
upgrade; it never gives one of them two tests whose specs report the same title, and such a
test waits, unplaceable, for an upgraded worker. To keep SL1 devices through renames,
install PowerPack v0.10 ([Chapter 4](04-connecting-skylar-one.md#renaming-a-test)); it is
safe to install before upgrading the monitor.

**Endpoint checks (schema 31).** This release adds endpoint checks. The upgrade creates
their tables empty, with no backfill, and **checks start at once**: from the first
scheduled run or Run now after the upgrade, every `https` host a test reaches becomes an
endpoint, checked every 15 minutes. Read these before upgrading:

- **New outbound traffic.** Each check makes a DNS lookup and opens a TLS handshake, or a
  protocol greeting and its upgrade, to the endpoint's host and port. Hosts the tests
  reach are already allowed; an endpoint an Admin adds on another port may need an egress
  rule from the monitor, or on a control plane from the worker at that location.
- **The Edge starter lost its certificate steps.** *Skylar One Edge* now has two steps,
  *Origin responds* and *Reaches the SL1 login page*. Its SL1's certificate is now an
  endpoint like any other, but one the monitor does not find by itself: Edge takes its URL
  from `SL1_URL`, and a host that contains a declared value is never recorded. **Add the
  SL1's host on the Endpoints page after upgrading.** A deployment whose Edge target has a
  self-signed or private-CA certificate reads *Self-signed* or *Untrusted* on that endpoint from the first check:
  after upgrading, an Admin accepts the certificate on the endpoint's page or adds the CA
  under **Endpoint settings**. `SL1_ALLOW_SELF_SIGNED` no longer changes anything.
  SL1 history for the two removed steps stops.
- **Workers.** On a split deployment, upgrade the control plane before its workers, as
  always. A worker on this release checks the endpoints at its location; an older worker
  checks none, and the Workers & locations page lists its location as not checked. A worker on this
  release under an older control plane is given nothing to check. A worker's own state
  (`worker/state.db`) moves to version 4.
- **Skylar One** gains a device per endpoint once PowerPack v0.10 is installed, and
  keeps a retired endpoint's device until its vanish timeouts are set
  ([Chapter 4](04-connecting-skylar-one.md#endpoint-devices)).

Rolling back a monitor or control plane below schema 31 needs nothing: the older build
ignores the endpoint tables and settings, checks nothing, and its reporter records no
hosts. Endpoint devices in SL1 then collect nothing. A **worker** rolled back to an older
image refuses to start on its version-4 state, because a build reads only the state
versions it knows.

**The likely cause (schema 32).** This release gives each failed run a likely cause and
records failed requests and page errors on every run. The upgrade adds the columns and
tables empty, with no backfill: failures stored before it read *not recorded*, and none is
classified after the fact. Read these before upgrading:

- **The whole-run event text changes.** From the first failed run after the upgrade, the
  `(whole run)` row's `event_text` names the cause, its detail code and its host
  ([Chapter 8 › The SL1 payload](08-reference.md#the-sl1-payload)); step rows are
  unchanged. Skylar One keeps an open *transaction failed* event, replaces its message
  with the newest text, and still clears it on recovery (proven on 12.3 and 12.5).
- **A host is readable on the results feed.** The host a failed run was trying to reach
  is now readable on `/api/results/latest`, which answers without a session
  ([Chapter 7](07-security.md#what-is-exposed-and-to-whom)).
- **Workers.** Upgrade the control plane before its workers, as always. A worker one
  release behind sends no cause, so its failures read *not recorded* until it is upgraded.

Rolling back below schema 32 needs nothing: the older build ignores the cause columns and
the evidence tables, its reporter records neither, and the whole-run event text reads as
it did before.

**Shorter event links and new SL1 fields (v0.28.0, no schema change).** This release
prepares the monitor for the PowerPack's next changes, planned as v0.11 and shipped in
PowerPack v0.12. Every change to the SL1 payload is additive, so PowerPack v0.10 keeps
collecting unchanged. Read these before upgrading:

- **Event links change shape.** Links in SL1 events now carry the test's id,
  `https://<monitor>/ui/t/12` for the latest failure and `…/ui/t/12/performance` for the
  Performance tab, instead of its name, so a renamed test's links keep working. The old
  `/ui/tests/<name>/latest-failure` links in closed events still open.
- **Open events update in place.** Every event text now fits Skylar One's 128-character
  label with its link whole, and the whole-run text names the test without
  ` > (whole run)`. On the first scheduled poll after the upgrade, an open event takes the
  new text: it keeps its id and first-seen time, its count rises and its message is
  replaced, as the lab proved for a changed likely cause on Skylar One 12.3 and 12.5. It
  still clears on recovery. No event is opened twice.
- **Apostrophes become backticks.** An apostrophe in a test, step, SLO or endpoint name
  reaches Skylar One as `` ` ``, because an apostrophe in a label stops the alert raising
  or clearing.
- **New fields.** `step_label` on every row, `availability_24h_pct` on each whole-run
  row, `event_text` and the figures in percent on each SLO row, and `event_text` on each
  endpoint row ([Chapter 8 › The SL1 payload](08-reference.md#the-sl1-payload)).
  PowerPack v0.12 collects them. Ids are readable on the polled routes, which answer
  without a session ([Chapter 7](07-security.md#what-is-exposed-and-to-whom)).

Rolling back below v0.28.0 needs nothing: the older build sends name-keyed links again,
and SL1 updates open events to them in the same way. A `/ui/t/<id>` link in an event
raised in between opens a *not found* page on the older build.

**Endpoint devices named host first (v0.28.1, no schema change).** Endpoint discovery now
names a device `shop.example.com:443` instead of `endpoint:shop.example.com:443`; its unique
identifier keeps the `endpoint:` form, so no device is duplicated. A device discovered
before keeps its name while its Preserve Hostname is on (the default) and keeps collecting,
because the monitor accepts either spelling. To rename one, edit its name, or turn Preserve
Hostname off and let the next discovery rename it. Endpoint event messages start with the
host-first name.

Rolling back below v0.28.1: v0.28.0 finds an endpoint only by its `endpoint:` name, so a
device already renamed host first stops collecting until it is renamed back.

**v0.29.0** migrates the database twice, to schema 33 and then 34, and brings PowerPack
v0.12. Read both notes below; from v0.26.x, read the v0.28.0 and v0.28.1 notes above as
well. Upgrade every monitor before PowerPack v0.12 goes on the SL1 that polls it.

**A test at more than one location (v0.29.0, schema 33).** This release lets a test on a control
plane run from several locations. The upgrade adds a location column to runs, attempts
and monitor gaps, a comparison column to runs, and four tables, all empty, with no
backfill: every existing run, count and placement is the home location's, as it was. An
all-in-one monitor is unchanged. Nothing about any test changes until an Admin adds a
second location to it:

- **Workers need no upgrade for it.** There is no worker protocol or bundle change, and a
  worker on the previous release runs an added location's tests. Upgrade the control
  plane before its workers, as always.
- **Skylar One.** A test at one location keeps its device, its step indexes and its event
  text byte for byte. Once a test gains a location, PowerPack v0.10 makes that location's
  `<test> @ <location>` device directly under the root; PowerPack v0.12 nests the devices
  under location devices
  ([Chapter 4](04-connecting-skylar-one.md#a-test-at-more-than-one-location)).
- **Location names** may no longer contain `&`, `#`, `%` or `+`. The Skylar One page lists
  any existing location whose name does; rename it before adding a test there.

**Rolling back below schema 33** starts the older build, which ignores the location
tables and columns. Before you do, know what it does with a test at more than one
location:

- **Added locations stop running.** The older build does not know their placements and
  releases them; only the home location runs.
- **Their runs fold into the home's history.** The older build reads a test's runs by name,
  so the runs the added locations already made appear as the test's own: on its Runs tab,
  in its failure streak and Apdex window, and on its Skylar One device. This lasts until
  they age out of retention (30 days for runs, 90 for the scheduler log).
- **The counts stay apart.** The added locations' hourly and availability counts are in
  their own tables, which the older build never reads, so its SLOs count the home only.
- **The `<test> @ <location>` devices collect nothing.**

Upgrading again places the added locations again; the runs made while rolled back are the
home's.

**Applications and the device tree (v0.29.0, schema 34).** This release prepares the
monitor for PowerPack v0.12, which arranges Skylar One's devices into a tree: containers under the
root, tests by Application and then location, and a device per worker
([Chapter 4](04-connecting-skylar-one.md#the-device-tree)). The upgrade adds a table of
Applications and their former names, a test's Application, the figures a worker reports and
the all-in-one location name. Every change to the SL1 payload is additive, so PowerPack
v0.10 keeps collecting unchanged. Read these before upgrading:

- **Each test's first group becomes its Application.** The upgrade creates one Application
  for each distinct first group among the tests, ignoring case and spelled as the oldest
  test has it, and gives each test its first group's Application. Groups in other
  positions are never read, and no test's groups change. A test with no groups starts with
  no Application, and so does a test whose first group could not name a Skylar One device
  (over 128 characters, or holding `&`, `#`, `%` or `+`) or is *Undeclared*: in Skylar One
  those tests sit under *Undeclared*. Review the list on the Applications page afterwards,
  and rename, delete or assign as you see fit. A new test always starts with none.
- **Upgrade every monitor before PowerPack v0.12 goes on the SL1 that polls it.** v0.12's
  root applications read only what this release sends: against a monitor still below
  schema 34 they create nothing new and leave its existing devices where they are,
  collecting, and once that monitor is upgraded its devices move into the tree with their
  ids. Install v0.12 **over** the installed PowerPack, which keeps every application id,
  alignment and the collected history, and moves each existing test, SLO and endpoint
  device once under its new parent, keeping its id. Deleting the PowerPack and
  reinstalling it instead loses the history collected before the delete, and the devices
  of a root whose monitor is below schema 34 must then be re-aligned by hand. The steps
  are in [Chapter 4](04-connecting-skylar-one.md#moving-to-v012-from-the-flat-tree): raise
  a short *Component Purge Timeout* during the move, and on a control plane align *Synth
  Monitor: Workers* on the root by hand.
- **Workers report their cap and build.** A worker on this release sends its concurrency
  cap and build version with each sync, for its Skylar One device. There is no protocol
  change: a worker on the previous release keeps working, and its figures read blank until
  it is upgraded. Upgrade the control plane before its workers, as always.
- **The all-in-one location name** starts unset, and Skylar One calls the location *This
  monitor* until an Admin names it on the Workers & locations page.

**Rolling back below schema 34** starts the older build, which ignores the Applications,
the reported figures and the location name; they are kept, and used again after upgrading,
which does not repeat the first-group step. The older build sends none of the tree's
fields, so under PowerPack v0.12 every device below the root stops being discovered, and
stays only while the vanish timeouts are off. Do not roll back a monitor that v0.12 polls.

**v0.30.0** migrates the database to schema 35 and keeps PowerPack v0.12. Read the three
notes below. Nothing has to change in Skylar One on the day you upgrade.

**Scheduled starts spread across each test's interval (v0.30.0, no schema change).**
`START_SPREAD` now defaults to `wide`: each test's start is spread over its interval, at
most 5 minutes after its tick, instead of within 2 minutes. At 700 five-minute tests this
lowered the peak from 188 runs at once to 78 ([Capacity](#capacity)). If you never set
`START_SPREAD`, every test's start second moves once at the upgrade: the first run after
it comes sooner or later than one interval after the last, and the interval is regular
again from then on. A test on a longer schedule may start up to 5 minutes after its time.
To keep the old behaviour, set `START_SPREAD=narrow`. **On a control plane**, upgrade the
workers in the same window as the control plane, or set `START_SPREAD=narrow` on the
control plane until they are upgraded: a worker from v0.29.0 or earlier keeps the narrow
spread, and *Where else it passes* can pair its failed runs with the wrong slot.

**A gentler nightly cleanup (v0.30.0, no schema change).** The 2 AM cleanup deletes in
smaller pieces when the database is busy, finds orphaned screenshots and traces without
reading every run, and refreshes the database's planner statistics in full only on Sunday
nights (on other nights, only for tables whose size has changed a lot). On a large monitor
the cleanup takes longer than before, and Skylar One's polls are answered promptly
throughout.

**API tokens (v0.30.0, schema 35).** This release adds deployment API tokens and a setting,
**Require API tokens**, that closes the five routes Skylar One polls (the results feed,
monitor status, SLOs, endpoints and run screenshots) to anyone without a session or a
token ([Chapter 7](07-security.md#api-tokens)). It is switched on in stages:

- **An upgraded monitor keeps answering Skylar One as before.** The upgrade adds the
  tokens table empty and leaves the setting off, so nothing changes for Skylar One until an
  Admin switches it on. The Skylar One page's *Skylar One API* row warns meanwhile, with a
  count of the calls answered without a token, and `/api/monitor/status` reports
  `"api_tokens_required": false`. Move each monitor across in the order in
  [Chapter 4](04-connecting-skylar-one.md#moving-an-existing-monitor-to-api-tokens):
  token, credential, check, then require.
- **A new install requires tokens from the start.** A monitor whose database is first
  created on this release has the setting on. **So does a monitor whose data volume is
  lost or recreated**: it starts on a new database, with the setting on and no tokens, and
  Skylar One's polls are refused until an Admin creates a token and puts it in the
  credential. Restoring the database from a backup brings back the setting and the tokens
  as they were.
- **A refused poll raises no event in Skylar One**: collection just stops. After any change
  to tokens or the setting, check the Access page's *Refused calls* list.
- **Skylar One's credential needs a username.** Skylar One sends the token only when the
  credential's username is set too; any text will do
  ([Chapter 4](04-connecting-skylar-one.md#step-2-point-a-credential-at-the-monitor)).
- **The support bundle and `synth-diag.sh`** need a token to time `/api/monitor/status` on
  a monitor that requires them ([Reporting a problem](#reporting-a-problem)).
- **Workers need no upgrade for it.** Workers serve none of these routes, and there is no
  worker protocol change.

A later release will require API tokens on every monitor, and its upgrade notes will say
so. Move your monitors to tokens before then.

**Rolling back below schema 35 reopens the five routes.** An older build has no tokens: it
ignores the tokens table and the setting, and answers the polled routes to anyone who can
reach them, whatever the setting said. Skylar One keeps collecting, because an older build
ignores the credential's username and password. Upgrading again brings back the tokens and
the setting as they were.

**v0.31.0** migrates the database to schema 36 and keeps PowerPack v0.12. Nothing has to
change in Skylar One. Read the two notes below, and tell your Operators about the first.

**Admin pages by task, and more for Operators (v0.31.0, no schema change).** The menu is now
in four groups: Monitoring, Organise, System and People. The Deployment page is gone. Its
parts are on the **System** pages (Status, Access, Skylar One, Workers & locations, Load,
Updates and Support), and its old address opens **Status**. Every role can read Status; the
other System pages are for Admins only.

**Operators can now change things that only Admins could before**: create, rename and move
tests between Applications, delete an Application that holds no tests, set performance
targets (each test's and the deployment's default), and create, edit and delete SLOs. Before
you upgrade, review who has the Operator role on the **Users** page, and make anyone who
should not do these a Viewer.

**Cards or List on the Overview (v0.31.0, schema 36).** Each person can switch their own
Overview between cards and a list, and the monitor remembers it. Everyone starts on cards, as
before. **Rolling back below schema 36** needs nothing: the older build ignores the stored
choice and shows cards.

**Rolling back below schema 19** (the release that added Web Vitals) needs nothing: the
older build ignores the page-load tables and columns, and the vitals alert simply stops
reaching SL1.

**Rolling back below schema 20** (the release that added editing a live test's code): the
older build ignores the waiting changes, the kept versions and the marker that says the
monitor owns an edited test's file. Edited tests keep running their last live code, but a
re-seed there points a taken-over test back at its host file in `tests/`, which still holds
the code from before the first edit. Before re-seeding on the older build, copy the code you
want back to the host file, or update its definition. Delete `data/specs/_pending/` by hand:
the older build lists the waiting changes' files there as unregistered specs.

**Rolling back below schema 22** (the release that added SLOs): the older build ignores
the SLO tables and the availability counts, and SLO devices in SL1 collect nothing. While
it runs, no availability is counted (the upgrade's fill from the hourly counts runs only
once), and a re-seed that changes a schedule is not recorded. After upgrading again, the
SLOs show the rolled-back time as lost coverage.

**Rolling back below schema 25** (the release that added the outbox): the older build
ignores the run-identity columns and the record of what was stored, and its reporter writes
results straight to the database again, so nothing is lost while it runs. It never reads
`data/outbox/`. Delete that folder by hand: a run still waiting in it is never stored, and a
failure trace waiting there is an unredacted file nothing will clean up.

**Rolling back below schema 29** (the release that made tests renameable): the older build
ignores old names, test keys and locations, and files results under the title the spec
reports. **Before rolling back, rename every renamed test back to its original name** (the
title its spec reports). Otherwise its new runs are filed under that title, a name no test
has, and do not appear in its history. A test created on this release keeps working, but
its SL1 step indexes change to its name, so its SL1 history restarts. Locations are simply
ignored: the labels they are keyed by were never changed.

**Rolling back below schema 26** (the release that added roles): the older build ignores
the worker and placement tables and the labels on tests, which hold nothing unless the
monitor was started as a control plane, and it ignores `SYNTH_ROLE`: it always starts as a
complete monitor that runs every enabled test. Do not roll back a container that was
started with `SYNTH_ROLE=control-plane` unless you want it to start running tests. A
container started with `SYNTH_ROLE=worker` and rolled back starts as an empty monitor of
its own: it runs nothing for the control plane, and the results it had not yet delivered
stay in its `outbox/` folder, never sent.

Monitoring stops only for the few seconds the container takes to restart. SL1 sees at most
one missed poll. To confirm SL1 is collecting again, check that
`/api/results/latest?group=<group>` returns steps, not only that `/api/health` answers. On
a monitor that requires API tokens, send the token as Skylar One does
(`curl -k -u skylar:<token> …`), and check that the Access page's *Refused calls* list
holds nothing new from your collectors.

### Upgrading to built-in accounts

The release that introduced built-in accounts (schema **16**) changes how every monitor is
reached. Read this before upgrading one that ran without sign-in, or with a directory.

- **Every deployment now requires sign-in.** A monitor that ran open comes up in setup:
  every page sends you to `/setup`. Read the setup code from the log
  (`docker compose logs monitor`) and claim it as in
  [Chapter 3](03-installing-the-monitor.md#claim-the-monitor), then create accounts for
  the people who used it. The code changes on every restart, and until the monitor is
  claimed anyone who can read its logs can claim it, so do this straight after the upgrade.
- **Skylar One needs no change.** The results feed, monitor status, screenshots and the
  health check stay reachable without credentials. Dynamic Applications keep collecting.
  From schema 35 the polled routes can require an API token instead: see the API tokens
  note above.
- **Everyone is signed out once**, including on a directory deployment: sessions from
  older builds are not accepted.
- **A leftover `AUTH_DISABLED` is ignored.** The monitor starts with sign-in anyway and
  prints a boxed warning; remove the variable. The lockout recovery path is now the
  account command ([above](#if-nobody-can-sign-in-as-an-admin)).
- **`AUTH_SESSION_KEY` is optional.** Without it the monitor generates `data/session.key`.
  An existing value keeps working.
- **Directory and SSO deployments** sign in exactly as before. Create a break-glass Admin
  now, so a directory outage does not lock everyone out:
  ```bash
  docker compose exec monitor node dist/cli/accounts.js create-admin <username>
  ```
- **Role changes now take effect immediately**, on the person's next click, rather than at
  their next sign-in.

`/api/health` then reads `"schema_version": 16` and, without a directory, `"auth": "local"`.

**Rolling back** below this release: the older build refuses to start on a monitor with no
directory, because this one recorded that sign-in is in use, and it will not silently
reopen. To run the older build anyway, set `AUTH_DISABLED=true` in `.env` **for that older
build** — it runs without sign-in, as it used to. Remove the variable again when you
upgrade. The schema 16 columns are additive, so the older build reads the database
unchanged; built-in accounts simply do nothing there.

**Under a directory, the older build starts without that variable, but it cannot see the
account state this release added**, so a rollback quietly undoes three things:

- A directory user you **disabled** on this release signs in again on the older build.
  It knows nothing of the disabled flag, and the directory still vouches for them.
- Your **break-glass Admin cannot sign in at all**: the older build has no built-in
  sign-in. A directory outage during the rollback locks everyone out, as it did before.
- The older build's **last-Admin check counts every Admin row**, break-glass and disabled
  included, so it can let you demote the only directory Admin who can still sign in.

Treat a rollback under a directory as reopening the monitor to everyone in the gating group,
and re-check who is an Admin when you upgrade again.
