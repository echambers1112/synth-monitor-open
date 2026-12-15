# 6. Operating the monitor

## The web UI

Open `https://<monitor>/ui`. Nine destinations sit in the left-hand navigation:

| Destination | Answers |
|---|---|
| **Overview** | *How is everything doing?* Every test as a tile, broken ones first, with the last six hours of durations. Refreshes itself every minute |
| **Tests** | The full inventory: every test with its schedule, a twelve-run trend strip and its last result. Admins add tests here, each starting as a draft |
| **Failures** | What is broken across all tests: each failure's likely cause, the error, the failure screenshot and, for Operators, trace downloads. Click a cause to see only the failures that share it |
| **Activity** | The scheduler's audit trail: what ran, when, and how it ended, including skipped ticks and monitor problems |
| **SLOs** | *Is each service keeping its promise this period?* Every SLO with its objectives, error budget left, burn rates and coverage, at-risk ones first, and the monthly report. Admins create and edit them here ([SLOs and error budgets](#slos-and-error-budgets)) |
| **Endpoints** | *Will a certificate lapse, or a name stop resolving?* Every host the tests reach, and every one an Admin added, with its certificate and DNS state, worst first. Admins add endpoints and set the trusted CAs here ([Endpoint checks](#endpoint-checks)) |
| **Users** | Who can do what: accounts, temporary passwords, disable and enable, roles. Admin only |
| **Performance targets** | The deployment's default T, Apdex target and window, and every test's effective values. Admin only |
| **Deployment** | What this monitor is configured to do, and whether each part works: the identity source and its break-glass Admins, the vault, credential scoping, the public URL, endpoint checks, the build |

Opening a test gives eight tabs: **Runs**, **Steps**, **Failures**, **Source**,
**Performance**, **Schedule**, **Skylar One** and **Endpoints**. Each has its own URL, so any of them can be bookmarked or pasted into a ticket.

**The group selector** in the top bar filters every view to one group. It lives in the URL
(`?group=expenses`), so a filtered view can be shared. A group that no longer exists shows
everything, with a notice saying so. It never shows an empty table that would read as
"nothing is failing".

### Reading the Overview tiles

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

When at least one SLO exists, the header also carries an **SLO budget strip**: each SLO's
budget left, worst first, each linking to its page. With a group selected it shows the
SLOs that have a key transaction in that group.

### Reading the trend strip

The strip on **Tests** shows a test's last twelve runs, oldest first. It separates two situations a
single status cannot:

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
| Keep the list of Applications | **Deployment** page › *Applications*: create, rename or delete. Skylar One arranges tests by Application ([Chapter 4](04-connecting-skylar-one.md#applications)); deleting one moves its tests to *Undeclared* | Admin |
| Set a test's Application | Test page header › *Application* › **Edit**. A new test has none, and sits under *Undeclared* in Skylar One until it gets one | Admin |
| Name an all-in-one monitor's location | **Deployment** page › *Location*, on an all-in-one monitor only. Skylar One calls it *This monitor* until it is named ([Chapter 4](04-connecting-skylar-one.md#locations)) | Admin |
| Set performance targets | **Performance targets** page: the deployment's default T (seconds a run should complete in), Apdex target and window N. A test's own override is on its **Performance** tab | Admin |
| Alert on slow pages | Test page › **Performance** tab › vitals alert switch, and per-step thresholds beside it. Off by default ([Web Vitals](#web-vitals)) | Admin |
| Set an SLO for a service | **SLOs › New SLO**: name, owner, key transactions, objectives and period ([SLOs and error budgets](#slos-and-error-budgets)) | Admin |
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
compared with the target. **Scoring is off until an Admin sets a deployment default T and
target** on the **Performance targets** page. Until then the **Performance** tab, the
Deployment page's scoring row and the SL1 payload all say so, and nothing else about the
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
and capture stays on. The **Deployment** page's *Web Vitals capture* row says which: *off*,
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

**Only Admins** create, edit and delete SLOs (**SLOs › New SLO**, or **Edit** on an SLO's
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
  plane per location, with **Set backup resolvers** under **Locations** on the Deployment
  page (or `PATCH /api/locations/:id`); an endpoint can override them on its edit page.
- **Retirement.** A found endpoint no test has reached for 7 days of the monitor running
  retires: it is no longer checked or sent to Skylar One. **Keep as an added endpoint** on
  its page stops that.
- **Skylar One.** Each endpoint becomes its own device with PowerPack v0.10 or later:
  [Chapter 4 › Endpoint devices](04-connecting-skylar-one.md#endpoint-devices).

The Deployment page's **Endpoint checks** row counts endpoints by severity and lists the
trusted CAs and every location's backup resolvers. It reads *off* until the first
endpoint exists, and warns when a location has no worker that checks endpoints or an
endpoint's name is too long for Skylar One.

## Failures, screenshots and traces

When a test fails, the **Failures** views and the run page show:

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
| The browser crashed | The browser or a page crashed | Shared memory (`shm_size`) and memory |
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
keep its password with your other emergency credentials. The **Deployment** page warns
when none exists.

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

## My monitor is slow, why?

If pages load slowly, the Skylar One Monitor Health app times out, gaps appear in the
Skylar One series at the same moments, or the monitor stalls around 02:00, the monitor's own
log usually says why. Every process (all-in-one, control plane and each worker) writes a
summary line a minute, and an extra line at once for anything that takes a second or more.
Telemetry is on by default; the line format is in the
[Telemetry reference](../reference/telemetry.md).

### When the monitor is slow

The quickest way to read it is the diagnostics script. Run `synth-diag.sh` on the host
and open `summary.txt` in what it collects: its telemetry section lists the five worst
minutes, the slowest database operations and jobs, every missed cron tick and every event
line. Send the whole archive to support. Both support scripts ship in the deploy zip under
`scripts/support/`; see the [Support scripts reference](../reference/support-scripts.md). On
an image before v0.26.2, `synth-db-tune.sh` fixes the two known database stalls with the
monitor running. To read the log yourself, pick out the lines that hold `synth_telemetry`.

### What each figure means

| Figure | What it is | A bad value points to |
|---|---|---|
| `loop` (`mean_ms`, `p99_ms`, `max_ms`) | How late the monitor ran its own work | A high `max_ms` is a stall: for that long the monitor did nothing else, and every page and poll waited. Look for a `db` or `job` event at the same time. A high `mean_ms` or `p99_ms` means it is busy all the time |
| `db.ops` | Time per named database operation, with how many took 100 ms or more (`slow`) | An operation with a high `max_ms` or `total_ms` is what held the monitor. A `queries.<method>` name is a database query; `outbox.` and `workerState.` are a worker's or runner's own files. The name says which part of the code to ask support about |
| `db.files` | Size of each database file and its write-ahead log | A `wal_bytes` that keeps growing means the log is not being checkpointed, which usually means a long read or write is holding it open |
| `jobs` | The nightly retention delete, its chunks and the statistics refresh, and on a control plane the 30-second placement and dispatch sweep | A long `retention.delete` is the nightly cleanup holding the database; the `db` event for `queries.cleanupOldData` names the chunk. A slow `placement` or `dispatch.sweep` delays assigning tests to workers |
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
telemetry lines, and its startup line says `Telemetry: off`. `SYNTH_TELEMETRY_EVENT_MS` (default
1000) is how long a database operation, job or stall must last to get its own line, and
`SYNTH_TELEMETRY_SLOW_MS` (default 100) is what counts as `slow` in the minute line. Each
process logs the values in force when it starts. See [Chapter 8](08-reference.md).

Telemetry lines name database operations, jobs, route patterns and test names only. They
carry no statement values, URLs, credentials or run output, so they are safe to send to support.

## Capacity

Each run is its own Playwright process and Chromium, and runs of different tests overlap.
The constraint is how many run at once, times what each costs: about 100 tasks (threads)
and 450 MB at peak. Playwright's `workers` setting has no effect here, because every run
holds one test.

The monitor caps how many runs it starts at once. By default the cap comes from the
container's limits: `(pids_limit − 50) ÷ 100`, or `(memory − 256 MB) ÷ 450 MB`, whichever
is smaller. The memory is the container's limit, or the host's total memory when the
container has none. The shipped `pids_limit: 1024` gives 9. Set `MAX_CONCURRENT_RUNS` to choose the number yourself; the monitor warns at start
if it is more than the limits hold. The per-run figures are estimates from one client
measurement, so treat the derived number as a starting point.

An **API test** ([Chapter 5](05-playwright-and-writing-tests.md#api-tests)) starts no
browser, so it costs much less. Measured side by side on one host, with each run's whole
process tree sampled every 50 ms, the shipped API example peaked at about 22 tasks,
315 MB and 1 CPU-second, and the shipped browser example at about 86 tasks, 735 MB and
1.8 CPU-seconds. No Chromium process appeared during the API runs, and five of each at
once cost about five times one. (Summed process memory counts shared pages more than
once, so treat the two figures as a comparison rather than as limits.) The cap still
counts an API run as one full place, so a monitor running mostly API tests has headroom
the derived cap does not use; raise `MAX_CONCURRENT_RUNS` if you need it.

The **Deployment** page's *Concurrent runs* row shows the cap, where it came from, how many
runs are going and waiting now, and how many scheduled runs were skipped in the last day.

| Typical test | Duration |
|---|---|
| Front-door check (*Skylar One Edge*) | 2–5 s |
| Real site, 2–4 steps | 10–20 s |
| Complex journey, 6–8 steps | 30–60 s |
| Slow site, SSO or MFA | 60–120 s |

On a 2 vCPU / 4 GB host, **10–15 tests** at mixed intervals is comfortable, and 20–25 is
feasible with staggered schedules. Beyond that, add a second monitor and split the groups.
SL1 takes several monitors without change ([Chapter 4](04-connecting-skylar-one.md#more-than-one-monitor)).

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

The Deployment page's *Concurrent runs* row reads the last 24 hours from those records, so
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

One monitor runs every test itself. A larger deployment can split the work: a **control
plane** keeps the web UI, sign-in, test definitions, history and everything SL1 polls, and
runs no test; **workers** run the tests and send their results to it. SL1 polls only the
control plane, so its devices, Dynamic Applications and alerts are the same as for a single
monitor.

Workers also let one test run from more than one place. To tell a broken application from
a broken network path, run it from inside your network and from outside: see
[Is it the application, or our network path?](#is-it-the-application-or-our-network-path).

### The three roles

One image serves all three. `SYNTH_ROLE` chooses which one a container is:

| `SYNTH_ROLE` | What the container does |
|---|---|
| unset, empty or `all-in-one` | The monitor as it has always been: UI, scheduler and tests in one container |
| `control-plane` | UI, sign-in, definitions, history, the SL1 endpoints and the worker API. It runs no test. The 02:00 cleanup runs here |
| `worker` | Runs the tests its control plane assigns it. It has no UI and no sign-in, answers only a health check on its port, and never opens the control plane's database |

An unknown role, or a worker missing a required setting, stops the container at start-up
with every reason listed.

### Enrolling a worker

1. On the control plane's **Deployment** page, an Admin issues a **join token** for the
   location the worker runs at, picked from the locations listed there (see
   [Locations](#locations)). Its labels are that location's keys, which every worker
   enrolled with the token keeps. The token is shown once. The page also shows the fingerprint of the control plane's
   certificate, or the `openssl` command for reading it.
2. Start the worker with these variables, plus the credential variables its tests read
   (and the `VAULT_*` settings if its tests fetch credentials from CyberArk):

   | Variable | Value |
   |---|---|
   | `SYNTH_ROLE` | `worker` |
   | `SYNTH_CONTROL_PLANE_URL` | The control plane's `https://` address. Plain HTTP is refused |
   | `SYNTH_JOIN_TOKEN` | The join token |
   | `SYNTH_CONTROL_PLANE_CA` or `SYNTH_CONTROL_PLANE_FINGERPRINT` | A PEM CA bundle the control plane's certificate chains to, or that certificate's SHA-256 fingerprint. One of them is required; no setting turns the check off |

3. The worker exchanges the token once for a credential of its own, kept as
   `worker-credential.json` on its volume, and then reports every 15 seconds. It restarts
   without the token. Every replica of one worker deployment can share a token. Revoking a
   token stops new enrollments with it and does not affect workers already enrolled.

A worker tells the control plane the **names** of the credential variables it holds, and
whether it has a vault client, never their values. The Deployment page shows them.

**Where a test runs.** A test is placed on a worker that:

- is at the test's location. That is the test's `location=` label, which an Admin sets on
  the test's page beside its groups (or on the draft before it goes live), or the
  **default location** when the test has none. The default location is the first location
  any worker reports, and it never moves on its own, so a worker at a second location runs
  only tests labelled for it. A test at more than one location is placed at each of them
  on its own ([A test at more than one location](#a-test-at-more-than-one-location));
- is in the test's zone, when the test has a `zone=` label;
- supplies every credential the test declares that has no stored value. A name fetched
  from the vault needs a worker with a vault client.

**A test must declare its credentials to be placed**: its variable list, or `[]` when it
reads none. A test with no declared list is never placed on a control plane. A test no
worker can run is **unplaceable**: nothing runs it, nothing is recorded as a failure, and
the Deployment page's *Placement* row lists it with the reason. Tests are spread over the
eligible workers by how many each holds. A test moves from one connected worker to another
only after its run in flight has ended and its results are delivered.

### Locations

On a control plane, a **location** is a geo location and, optionally, a network there,
such as *Frankfurt* or *Frankfurt / DMZ*. Admins manage them on the **Deployment** page:

- **Create** a new geo (with a network, or without), or a network at an existing geo.
- **Rename** a geo (every network there shows the new name) or a network. A location cannot
  be deleted.

Each location has a fixed key, which is what join tokens, workers, tests and placements
carry. A rename changes only the name shown everywhere, so no worker re-enrolls and no
test moves. A test runs at one network, or at **any network** at a geo. The join-token
form and the test's location editor offer only locations that exist; the API refuses a key
no location has.

The upgrade that adds locations creates one for each location and zone already in use,
named after its own value. Rename them to something readable afterwards.

A location's name becomes part of a Skylar One device name when a test is added there
([A test at more than one location](#a-test-at-more-than-one-location)), so a name may not
contain `&`, `#`, `%` or `+`, and a rename that would make such a device name longer than
128 characters is refused. The Deployment page lists older names that hold one of those
characters. A rename keeps the former name, so a Skylar One device that still carries it
keeps collecting.

### A test at more than one location

A test runs from one location, its **home location**: the location in its labels, or the
default location. On a control plane an Admin can add more, and the test then runs at each
of them, on a worker there, on its own schedule. The locations' runs of one scheduled slot
start within seconds of each other.

**Adding and removing.** On the test's page, the **Locations** panel lists each location
the test runs from, home first, with its state (*Passing*, *Failing*, *Worker lost*,
*Stale*, *Unplaceable*, or *No runs yet*), which worker holds it and its newest run.
Admins choose a location and press **Add location**, or **Remove** beside one (also
`POST`/`DELETE /api/tests/:name/locations`). A new location reads *No runs yet* until a
worker there takes the test. The rules:

- **A test cannot hold a geo-only location and a network at the same geo.** A geo-only
  location, such as *London*, runs at any network there, so it would overlap *London /
  Outside*. When the home is the geo, the refusal asks you to **narrow the home to a
  network first**.
- **The home's location can change only while it is the test's only location**, with the
  location editor beside its groups. Its Skylar One device stays where its history is.
- **A test's last location cannot be removed.**
- **Removing the home location** is allowed while another remains. The panel asks first:
  the home's Skylar One device stays and collects nothing, and the home stays listed as
  *Removed* with **Add back**. While it is removed, a code change's test run runs at the
  earliest-added location left. Adding it back makes it the home again.
- **Removing a location** stops the test's runs there and keeps the runs it already made.
- **The name `<test> @ <location>` must fit in 128 characters**, because it becomes that
  location's Skylar One device name. The refusal names the limit. It must also differ
  from every group and test name by more than punctuation and case, or Skylar One would
  collect that group or test instead; the refusal names which.

**Each location is placed on its own.** A location needs a worker there that supplies
every credential the test declares; one that has none reads *Unplaceable* with the reason
and the other locations keep running. One worker never holds two locations of the same
test. A lost worker opens a monitor gap at its location only.

**Where else it passes.** When a run fails, the monitor records what each of the test's
other locations' runs from the **same scheduled slot** did: **passed**, **failed**,
**could not test** (the monitor itself failed there), **waiting** (its run is not stored
yet) or **no result** (none within one of the test's intervals). A Run now failure is
compared with the other locations' runs from the same press. The failure's run page shows
this under *At the test's other locations*, beside the likely cause, with each location's
current name and its run, linked while the run is kept. It is recorded when the failure
is stored, so an old failure still shows what the other locations did at the time, not
what they do today. Waiting changes to the real result as soon as it arrives, and to *no
result* once the interval has passed; after that it never changes. It is a fact beside
the likely cause and never changes it, or any figure.

**Where the monitor shows it:**

- **Overview tiles and the Tests list** show the worst location, and how many locations
  are in that state: *failing from 1 of 2 locations*.
- **The Runs tab** has a *Location* column and a filter by location.
- **The Failures list** names each failure's location.
- **The Performance tab's** Apdex and Web Vitals figures are the home location's; a line
  under them names the other locations.
- **Traces** are kept two per test **at each location**: a failure at one location never
  replaces another's.
- **SLOs** count every location ([How the figures are counted](#how-the-figures-are-counted)).
- **Skylar One** has a device per location
  ([Chapter 4](04-connecting-skylar-one.md#a-test-at-more-than-one-location)).

An all-in-one monitor offers no extra locations, and a test at one location looks as it
always did.

### Run now, test runs and change trials

On a control plane these are sent to a worker, which starts them on its next report
(within 15 seconds). The attempt is on **Activity** from the moment it is sent.

- **Run now** and a code change's test run go to the worker that holds the test, never to
  another, so they cannot overlap its scheduled run.
- **Run now of a test at more than one location** goes to the worker at each location,
  and the message says where it was sent, where a run was already in progress, and where
  no worker could take it and why. A code change's test run goes only to the home
  location's worker (while the home is removed, the earliest-added location's).
- A draft's test run goes to a worker that the draft's labels and declared credentials
  make eligible.

When no worker can take it, the request is refused with the reason, for example that the
worker holding the test is not connected. Nothing is queued: try again once a worker is
connected. A **disabled test** is held by no worker, so it cannot be Run now on a control
plane; enable it first. A run that no worker picks up within **30 seconds** is closed with
that reason and never runs later. A run a worker took and did not report within 10 minutes
is closed as unreported; if its result arrives later, it replaces that. If the worker
itself cannot start it, because its own run of the test is in progress or it is at its
concurrency cap, the attempt is closed with that reason.

A code change whose test run passes goes live, as on a single monitor.

### Failure traces from a worker

A worker keeps its failure traces on its own volume, two per test as described in
[Failures, screenshots and traces](#failures-screenshots-and-traces). The control plane
never stores one. **Download trace** asks the worker for it: the page says it is fetching
the trace, the worker sends it on its next report, and the download then starts. The
control plane holds it in memory only until it is downloaded, **once**, or for an hour,
whichever comes first; to get a second copy, ask again. Two other answers end the wait:

- **The worker is offline**: the worker keeping the trace is not connected. Try again
  when it is.
- **No longer available**: the worker was revoked, its lease ran out, or it no longer
  has the file.

### Reading the Deployment page

On a control plane the Deployment page adds a *Workers* row, a *Placement* row (with the
default location and every unplaceable test) and a **Worker status** table, visible to
every signed-in user: each worker's name, state, location, how many tests it holds, how many
it still holds results for, the credential names it reported (and `vault client`), and its
last report. Its *Endpoint checks* row lists every location's backup resolvers and warns,
under *Not checked at*, about each location where an endpoint is due a check and no present
worker checks endpoints (a worker on an older release, or none there).

| State | Meaning |
|---|---|
| connected | Reported in the last minute |
| buffering | Connected, and still delivering results it kept while it could not |
| quiet | No report in the last minute. Its tests stay with it until its lease runs out |
| lost | Its lease ran out. Its tests move to another worker, or wait for one |
| never synced | Enrolled, and has not reported yet |
| departed | Shut down on purpose and released its tests |
| revoked | Revoked by an Admin |

Admins also see the locations ([Locations](#locations)), the join-token form, the tokens issued, and the enrolled workers with a
**Revoke** button. A *Location names Skylar One cannot take* row lists any location whose
name holds `&`, `#`, `%` or `+`.

Tester health (`/api/monitor/status`) has seven more details on a control plane. None
of them carries a worker's name, labels, zone, address or credential names; those appear
only on the Deployment page.

| Detail | State | Meaning |
|---|---|---|
| `unplaceable` | `stale` | No worker can run the test. Reported at once, not after two intervals. The *Placement* row says why |
| `worker_lost` | `stale` | The test is late because its worker stopped reporting |
| `awaiting_worker` | `ok` | For 32 minutes after the control plane starts, the test's worker has not reported yet, or is still delivering what it kept. Not late yet |
| `lease_lapsed` | `monitor_failure`, or `stale` when it is why the test is late | The worker lost contact with the control plane long enough to stop running the test for a while |
| `buffer_overflow` | `monitor_failure`, or `stale` | The worker dropped results it could not deliver (more than 45 minutes or 1 GB of them), so runs from that stretch are lost |
| `vault_blocked_on_worker` | `vault_unreachable` | The test's latest attempt ran on a worker that could not get its credentials from the vault. Check that worker's vault client. The vault alert fires on it as before |
| `location_removed` | `ok` | The test's home location was removed while it runs from others. Its row stays so its Skylar One device keeps its history |

For a test at more than one location, each location has its own row, judged from that
location's runs and worker: the home's row under the test's name, and each added
location's as `<test> @ <location>`.

The full meanings are in the Monitor Health application's definition,
[`sl1-monitor-health-app.yml`](../sl1-monitor-health-app.yml).

### When a worker or the control plane is lost

**A worker stops reporting.** Its tests stay with it for its lease: 30 minutes from its
last report, plus a 2-minute margin, so **about 32 minutes**. Meanwhile it shows as quiet,
and a test that falls two intervals behind reads `stale` with `worker_lost`. If the worker
reports again within the lease, it keeps its tests. Otherwise they move to another
eligible worker, or wait until there is one. The time from the worker's last report until
the test is given to another worker is recorded as a **monitor gap**: it is listed on **Activity** and the
test's **Runs** tab, lowers SLO coverage but never availability, and raises no application
alert.

**The control plane stops.** SL1's polls fail while it is down, as they would for a single
monitor. The workers keep running their tests on the assignments they last received and
keep the results, for up to 30 minutes: a worker stops a minute before its lease runs out
and records the rest as a gap (`lease_lapsed`). When the control plane is back, the workers
deliver what they kept, and each run lands in history at the time it ran. For up to 32
minutes after the control plane starts, a test whose worker has not caught up reads `ok`
with `awaiting_worker`, never `stale` for that reason. A worker keeps at most 45 minutes or
1 GB of undelivered results; beyond that it drops the oldest (`buffer_overflow`).

**Retiring a worker: drain it, then revoke it.**

1. Stop the worker gracefully, with a stop timeout long enough for a run to finish, about
   6 minutes (for example `docker stop -t 360 <worker container>`). It stops scheduling,
   lets its runs in flight end (at most 5 minutes), delivers its results for up to 30
   seconds and then tells the control plane it is leaving. Every test it held moves at
   once, with no gap, and the Deployment page shows it as departed. If it could not deliver
   everything, it does not announce that it is leaving, and its tests wait out its lease.
2. Then **Revoke** it on the Deployment page, so its credential can never be used again.

Revoking a worker that is still running refuses its next request, but its tests still
wait out its lease, and that time is a monitor gap. A worker restarted gracefully for an
upgrade releases its tests in the same way and is given tests again when it reports.

### Converting an all-in-one monitor

A monitor that runs everything itself can become a control plane. Its database is kept,
so its URLs, accounts, tests, history and SL1 devices are unchanged.

1. Describe the workers you plan to enroll in a file the container can read, for example
   `data/plan.json` on the host, which is `/data/plan.json` inside the container. Each
   worker has the labels its join token will carry, the credential variable names it will
   hold (names, never values) and whether it will have a vault client:

   ```json
   [
     { "name": "london-1", "labels": ["location=London", "zone=a"],
       "credentials": ["SHOP_USER", "SHOP_PASSWORD"], "vault": false }
   ]
   ```

2. Run the pre-flight:

   ```bash
   docker compose exec monitor node dist/cli/split.js preflight --workers /data/plan.json
   ```

   It lists, by test or draft, everything that would stop the split working: a test with
   no declared credentials; a test with no location label when the planned workers are at
   more than one location; no planned worker at a test's location and zone, or none that
   supplies its credentials; a spec that cannot be read, or that imports a file beside it
   other than the monitor's fixtures (a worker receives only the spec file); a code change
   waiting for its test run; a draft test run in progress. It also notes the specs read
   from the host's `tests/` folder, which are sent to workers as code from then on.
   Without `--workers`, it lists the credential names each test needs a worker to supply.
   It exits 1 while anything blocks.
3. Fix what it lists, and run it again until nothing blocks.
4. Convert:

   ```bash
   docker compose exec monitor node dist/cli/split.js convert --workers /data/plan.json
   ```

   It runs the pre-flight again and refuses if anything blocks. Otherwise it backs up the
   database beside it, as `backup-before-split-<time>.db`, and prints the remaining steps.
   **It changes no row.**
5. Set `SYNTH_ROLE=control-plane` in `.env` and recreate the monitor
   (`docker compose up -d --force-recreate monitor nginx`). Every test reads unplaceable
   until a worker can run it.
6. On the Deployment page, issue a join token for each location (and zone) you planned.
7. Start the workers ([Enrolling a worker](#enrolling-a-worker)).
8. Check the Deployment page: every worker connected, and no unplaceable test left.

On the Podman bundle, use `podman compose -f docker-compose.yml -f
docker-compose.prebuilt.yml exec monitor node dist/cli/split.js …`. Like the account
command, it refuses to run as root and refuses a database from a different build than its
own.

**To roll back**, stop the workers and the monitor, put the backup back as
`data/synth-monitor.db`, remove `SYNTH_ROLE` (or leave it unset) and start the monitor. It
runs every test itself again. Runs recorded since the conversion are not in the backup.

**Skylar One with PowerPack v0.12.** On an all-in-one monitor every test sits under the one
location its Admin named (or *This monitor*). After the conversion each test sits under its
real location on the control plane, so its device moves once more. It keeps its unique
identifier, so SL1 moves it rather than making another. The old location devices are left
empty ([Devices left behind](04-connecting-skylar-one.md#devices-left-behind)). The all-in-one
location name is not carried across: on a control plane each location is named on its
own. Until a test's location is known (no location label, and no default location before
the first worker reports), it sits under a location device named *This monitor*.

Before you start, an all-in-one monitor's Deployment page has a **Ready for workers** row.
It says whether anything stored in the database would block the split. It does not read the
spec files or know your planned workers, so run the pre-flight as well.

### Packaging a split deployment

- **Control plane:** one replica only (on Kubernetes or OpenShift, the Recreate
  strategy), with its database on block storage, not NFS, and backed up with SQLite's
  `VACUUM INTO` or the online backup in [Retention and storage](#retention-and-storage).
- **Workers:** one volume each (a StatefulSet on Kubernetes or OpenShift), holding the
  worker's credential, its state and the results it has not yet delivered. Give each a
  termination grace period of about 6 minutes, so a run in flight can finish and its
  results be delivered before the worker leaves.
- **Every container:** shared memory for Chromium, and the PID and memory limits the
  concurrency cap is derived from ([Capacity](#capacity)).
- **A worker on a plain Docker or Podman host:** `docker-compose.worker.yml`, beside the
  other compose files, defines one `worker` service with all of the above: its own volume,
  `init`, a PID limit, shared memory and a stop grace period longer than a run. It has no
  nginx and no ports. Start it as its own compose project, so it can share a host with a
  control plane started from `docker-compose.yml`:

  ```bash
  docker compose -p synth-worker -f docker-compose.worker.yml up -d worker
  ```

  It reads `SYNTH_CONTROL_PLANE_URL`, `SYNTH_JOIN_TOKEN` and
  `SYNTH_CONTROL_PLANE_FINGERPRINT` (or `SYNTH_CONTROL_PLANE_CA`, a path inside the
  container to a CA bundle you mount with an override) from the shell or a `.env` beside
  it, and runs the same image as the control plane: build it from a clone of the
  repository, or load the release's images first. With Podman, use `podman compose` with
  Docker Compose as the provider, as for the monitor (`PODMAN-DEPLOY.md`). Add the
  credential variables its tests read to the file's `environment`, or with an override.

### Is it the application, or our network path?

A test fails. Is the application down, or is something between your users and the
application broken: public DNS, a firewall, the load balancer, the certificate the
internet is served? Run the same test from inside your network and from outside it. When
it fails from one and passes from the other, the application is up and the path is
broken, and the Skylar One event says so before anyone opens a trace.

This walkthrough sets that up with a control plane and two workers, and one test,
*Checkout*, at both locations.

```mermaid
flowchart LR
  subgraph inside["Your network"]
    CP["Control plane<br/>(UI, history, SL1 endpoints)"]
    WI["Worker: London / Inside"]
    COL["SL1 collector"]
  end
  subgraph outside["Outside: a small cloud host"]
    WO["Worker: London / Outside"]
  end
  APP["The application"]
  WI -->|outbound 443| CP
  WO -->|"outbound 443, through a rule<br/>for this address only"| CP
  COL -->|polls 443| CP
  WI --> APP
  WO --> APP
```

**Before you start:**

- [ ] A control plane: a monitor started with `SYNTH_ROLE=control-plane`, either new or
      [converted](#converting-an-all-in-one-monitor), with `SYNTH_PUBLIC_URL` set.
- [ ] Two worker hosts with Docker, or Podman with Docker Compose as its provider: one
      inside your network, one outside it (a small cloud host is enough). Each needs the
      monitor's image: a clone of the repository, which builds it, or the release's images
      loaded, plus `docker-compose.worker.yml`.
- [ ] The credential variables *Checkout* declares, for both workers. Both locations sign
      in with the same credentials (see the usual mistakes below).

**1. Create the two locations.** On the **Deployment** page, create the geo *London* with
the network *Inside*, then the network *Outside* at *London*. Use your own names: they
appear in Skylar One device names and events.

**2. Narrow the test's home to a network.** On *Checkout*'s page, set its location to
*London / Inside* while it is the test's only location. A test with no location runs at
the default location, which is a geo, and a geo-only home cannot be joined by a network at
the same geo. *London / Inside* is now its **home location**: the test's existing Skylar
One device stands for it.

**3. Start the inside worker.** On the Deployment page, issue a join token for *London /
Inside*, and note the fingerprint shown with it. On the inside host, beside
`docker-compose.worker.yml`, write a `.env`:

```bash
SYNTH_CONTROL_PLANE_URL=https://synth.example.internal
SYNTH_JOIN_TOKEN=sjt_…
SYNTH_CONTROL_PLANE_FINGERPRINT=…
SHOP_USER=…
SHOP_PASSWORD=…
```

and an override that hands the test's credentials to the container, `worker-credentials.yml`:

```yaml
services:
  worker:
    environment:
      - SHOP_USER=${SHOP_USER}
      - SHOP_PASSWORD=${SHOP_PASSWORD}
```

Then start it:

```bash
docker compose -p synth-worker -f docker-compose.worker.yml -f worker-credentials.yml up -d worker
```

The Deployment page lists it as *connected* within 15 seconds, with the credential names
it holds.

**4. Open a path for the outside worker, and only for it.** A worker only ever connects
**outbound** to its control plane, on 443; nothing connects to a worker. So the outside
worker needs one rule: the control plane's 443 **open to that worker's source address
only**, on your firewall or security group. In the same change, set the **collector
allowlist** in `nginx/nginx.conf` (the `geo $sl1_allowed` block: your collectors' CIDRs,
then `default 0`; [Chapter 7](07-security.md#what-is-exposed-and-to-whom)), so the new
address can reach the worker API and sign-in, but not the SL1 results feed.

**5. Start the outside worker.** Issue a join token for *London / Outside* and start the
worker exactly as in step 3, with `SYNTH_CONTROL_PLANE_URL` set to the address the outside
host reaches the control plane by.

**6. Add the location.** On *Checkout*'s page, in the **Locations** panel, choose *London
/ Outside* and press **Add location**. It reads *No runs yet* until the outside worker
takes the test, within about 15 seconds, and runs from the next scheduled slot, in step
with the inside run.

**What success looks like.**

- **In the monitor:** the Locations panel lists *London / Inside* (home) and *London /
  Outside*, each *Passing*, with its worker and its latest run. The Runs tab's *Location*
  column shows both. The Overview tile reads as before: nothing is wrong.
- **In Skylar One**, after the next discovery: *Checkout* (the home location) and
  *Checkout @ London / Outside*, each collecting its own steps, and a Monitor Health row
  for each. With PowerPack v0.12 they sit under *London / Inside* and *London / Outside*
  location devices ([Chapter 4](04-connecting-skylar-one.md#a-test-at-more-than-one-location)).

**What a failure at one location looks like.** Say the public DNS record breaks. The
outside run fails; the inside run, which resolves through your own DNS, passes.

- **In the monitor:** the *Checkout* tile reads *failing from 1 of 2 locations*, and the
  Locations panel shows *London / Outside* as *Failing*. The failure's run page shows the
  likely cause, *the name lookup failed on shop.example.com*, and under *At the test's
  other locations*, *London / Inside — passed*, with the time of its run from the same
  slot.
- **In Skylar One:** after its second failure in a row, *Checkout @ London / Outside*
  raises *transaction failed*:

  ```text
  Checkout... - dns ERR_NAME_NOT_RESOLVED - passes from London / Inside - https://synth.example.com/ui/t/12?location=loc-1%2Fnet-3
  ```

  *Checkout*, the inside device, stays clear.

**Reading the comparison:**

| The other location | What it points at |
|---|---|
| **passes from** | The application is up. The path from the failing location is broken: for the outside location, public DNS, the internet-facing firewall, load balancer or CDN, or the certificate served outside; for the inside location, internal DNS, a proxy or an internal firewall |
| **also fails from** | The application, or something both paths share. Each failing location raises its own event; correlate them in Skylar One |
| **could not test from** | The monitor failed at that location, so it says nothing about the application there. See [Monitor problems](#monitor-problems) |
| **no result from** | That location made no run within one interval: its worker is lost or late. Its Monitor Health row and the Deployment page say why |

For a moment after a failure, the other location can be *waiting*: its run from the same
slot is not stored yet. The event leaves it out, and the message gains it a few seconds
later, when it arrives.

**The usual mistakes:**

- **A geo-only home.** Adding *London / Outside* to a test whose home is *London* is
  refused: narrow the home to *London / Inside* first (step 2). Every test that never had
  a location has the default location, a geo, as its home.
- **Forgetting that both locations sign in with the same credentials.** There is one set
  per test, not one per location, and both runs sign in at about the same moment. An
  application that allows one session per account can end one of them, which reads as a
  failure at one location, and repeated failed sign-ins from either location can lock the
  account for both. Use an account that allows concurrent sessions. And give **both**
  workers the credential variables: a location whose worker lacks one reads *Unplaceable*,
  naming the variable, and never runs.
- **Publishing the control plane to the internet to reach the outside worker.** It is not
  needed: the worker connects outbound. Open the control plane's 443 to that worker's
  source address only, never to everyone, and set the collector allowlist in the same
  change (step 4).
- **Expecting one event for an outage seen from both places.** Each location's device
  raises its own; the monitor never merges them.
- **Reading the Performance tab as both locations.** Its Apdex and Web Vitals figures are
  the home location's; the line under them names the others. SLOs count both.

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

Cleanup runs daily at **02:00** in the monitor's timezone. Everything lives under `./data`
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

1. Back up the database (above).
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
per run) or set `MAX_CONCURRENT_RUNS`, and check the Deployment page's *Concurrent runs*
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
[Converting an all-in-one monitor](#converting-an-all-in-one-monitor).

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
  checks none, and the Deployment page lists its location as not checked. A worker on this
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
- **A host can reach an unauthenticated route.** The host a failed run was trying to reach
  is now readable on `/api/results/latest` ([Chapter 7](07-security.md#what-is-exposed-and-to-whom)).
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
  PowerPack v0.12 collects them. Ids are readable without a session
  ([Chapter 7](07-security.md#what-is-exposed-and-to-whom)).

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
- **Location names** may no longer contain `&`, `#`, `%` or `+`. The Deployment page lists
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
  those tests sit under *Undeclared*. Review the list on the Deployment page afterwards,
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
  monitor* until an Admin names it on the Deployment page.

**Rolling back below schema 34** starts the older build, which ignores the Applications,
the reported figures and the location name; they are kept, and used again after upgrading,
which does not repeat the first-group step. The older build sends none of the tree's
fields, so under PowerPack v0.12 every device below the root stops being discovered, and
stays only while the vanish timeouts are off. Do not roll back a monitor that v0.12 polls.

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
`/api/results/latest?group=<group>` returns steps, not only that `/api/health` answers.

### Upgrading to built-in accounts

The release that introduced built-in accounts (schema **16**) changes how every monitor is
reached. Read this before upgrading one that ran without sign-in, or with a directory.

- **Every deployment now requires sign-in.** A monitor that ran open comes up in setup:
  every page sends you to `/setup`. Read the setup code from the log
  (`docker compose logs monitor`) and claim it as in
  [Chapter 3](03-installing-the-monitor.md#claim-the-monitor), then create accounts for
  the people who used it. The code changes on every restart, and until the monitor is
  claimed anyone who can read its logs can claim it, so do this straight after the upgrade.
- **SL1 needs no change.** The results feed, monitor status, screenshots and the health
  check stay reachable without credentials. Dynamic Applications keep collecting.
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
