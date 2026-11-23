# 6. Operating the monitor

## The web UI

Open `https://<monitor>/ui`. Eight destinations sit in the left-hand navigation:

| Destination | Answers |
|---|---|
| **Overview** | *How is everything doing?* Every test as a tile, broken ones first, with the last six hours of durations. Refreshes itself every minute |
| **Tests** | The full inventory: every test with its schedule, a twelve-run trend strip and its last result. Admins add tests here, each starting as a draft |
| **Failures** | What is broken across all tests: the error, the failure screenshot and, for Operators, trace downloads |
| **Activity** | The scheduler's audit trail: what ran, when, and how it ended, including skipped ticks and monitor problems |
| **SLOs** | *Is each service keeping its promise this period?* Every SLO with its objectives, error budget left, burn rates and coverage, at-risk ones first, and the monthly report. Admins create and edit them here ([SLOs and error budgets](#slos-and-error-budgets)) |
| **Users** | Who can do what: accounts, temporary passwords, disable and enable, roles. Admin only |
| **Performance targets** | The deployment's default T, Apdex target and window, and every test's effective values. Admin only |
| **Deployment** | What this monitor is configured to do, and whether each part works: the identity source and its break-glass Admins, the vault, credential scoping, the public URL, the build |

Opening a test gives seven tabs: **Runs**, **Steps**, **Failures**, **Source**,
**Performance**, **Schedule** and **Skylar One**. Each has its own URL, so any of them can be bookmarked or pasted into a ticket.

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
- **A red tile names the step that failed**, the innermost one when steps are nested. It
  never shows the error text: open the tile, which lands on the test's **Performance** tab,
  and switch to **Failures** for that. *Failed outside a named step* means
  the run broke before its first step or in setup.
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
| Run a test now | Test page › **Run now**. Refused while that test is already running; never queued | Operator |
| Pause or resume a test | Test page › enable toggle. Pausing stops the schedule; *Run now* still works | Operator |
| Change a schedule | Test page › **Schedule** tab: nine intervals from 5 minutes to 12 hours, or *Manual only*, or a raw cron expression under **Advanced**. Takes effect within 60 seconds | Admin |
| Ignore a target's certificate errors | Test page › TLS toggle, for targets with self-signed certificates. Not for the *Edge* starter, which checks certificates on purpose | Operator |
| Link a runbook | Test header › **Documentation URL**. One click from any tab when the test goes red | Operator |
| Set performance targets | **Performance targets** page: the deployment's default T (seconds a run should complete in), Apdex target and window N. A test's own override is on its **Performance** tab | Admin |
| Alert on slow pages | Test page › **Performance** tab › vitals alert switch, and per-step thresholds beside it. Off by default ([Web Vitals](#web-vitals)) | Admin |
| Set an SLO for a service | **SLOs › New SLO**: name, owner, key transactions, objectives and period ([SLOs and error budgets](#slos-and-error-budgets)) | Admin |
| Export a month's SLO report | **SLOs › Monthly report**: a printable page or CSV | Viewer |
| Export history | `GET /api/tests/<name>/export.csv` | Viewer |
| Delete a test | `DELETE /api/tests/<name>`: removes its runs, screenshots and traces, a waiting code change and its kept versions, and its uploaded spec file unless another test or draft uses it. A `tests/` file is never removed: delete it on the host. There is no undo, so export first (the delete panel offers the history and the spec) | Admin |
| Edit a live test's code | Test page › **Source** tab › **Edit**, then **Save and test**. The change waits for a test run and goes live when it passes; the test keeps running its current code until then ([Chapter 5](05-playwright-and-writing-tests.md#editing-a-live-tests-code)) | Admin |
| Deal with a failed test run of a change | **Source** tab: read the run's error and screenshot, then edit again, **Run the test again**, **Discard the change**, or **Accept and go live** with a one-line reason | Admin |
| See or restore an earlier version | **Source** tab › *Versions*: every tier sees who saved each version and when; the code of a version other than the live one is shown to Admins only. **Restore into the editor** loads it for a save, which goes through a test run like any edit | Viewer (list), Admin (code, restore) |
| Replace or delete an uploaded spec | On a draft, **Replace with a fixed file**. For a live test, `PUT /api/specs` with the same body as the upload does not replace the file: it saves the test's waiting change, which goes live only after its test run, as a browser edit does. `DELETE /api/specs?path=uploads/…` deletes a file, refused while a test uses it. Both are recorded in the change history | Admin |

Schedules are shown in plain language ("Every 10 minutes", "Weekdays at 09:00"), with the
cron expression beside them. The UI never rewrites a schedule it did not set: an unusual
expression shows as itself, with a note, so saving an unrelated change cannot silently slow
a monitor.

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

## Failures, screenshots and traces

When a test fails, the **Failures** views and the run page show:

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

Each test keeps two traces at most: the **first** failure of the current outage (what
broke) and the **latest** (what it looks like now). Earlier ones are deleted as new ones
arrive. A trace is about 0.5–1 MB.

> Traces contain what the test typed, which can include credentials, and they are not
> redacted. That is why downloading needs an Operator: a Viewer sees the button disabled,
> with a note saying who can download it.

The link in an SL1 event (`…/latest-failure`) always lands on the test's newest failed run.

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
- no trace is kept for it.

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
   location the worker runs at: a location, and optionally a zone. They become the labels
   `location=<value>` and `zone=<value>`, which every worker enrolled with the token keeps.
   The token is shown once. The page also shows the fingerprint of the control plane's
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
  only tests labelled for it;
- is in the test's zone, when the test has a `zone=` label;
- supplies every credential the test declares that has no stored value. A name fetched
  from the vault needs a worker with a vault client.

**A test must declare its credentials to be placed**: its variable list, or `[]` when it
reads none. A test with no declared list is never placed on a control plane. A test no
worker can run is **unplaceable**: nothing runs it, nothing is recorded as a failure, and
the Deployment page's *Placement* row lists it with the reason. Tests are spread over the
eligible workers by how many each holds. A test moves from one connected worker to another
only after its run in flight has ended and its results are delivered.

### Run now, test runs and change trials

On a control plane these are sent to a worker, which starts them on its next report
(within 15 seconds). The attempt is on **Activity** from the moment it is sent.

- **Run now** and a code change's test run go to the worker that holds the test, never to
  another, so they cannot overlap its scheduled run.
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
every signed-in user: each worker's name, state, labels, how many tests it holds, how many
it still holds results for, the credential names it reported (and `vault client`), and its
last report.

| State | Meaning |
|---|---|
| connected | Reported in the last minute |
| buffering | Connected, and still delivering results it kept while it could not |
| quiet | No report in the last minute. Its tests stay with it until its lease runs out |
| lost | Its lease ran out. Its tests move to another worker, or wait for one |
| never synced | Enrolled, and has not reported yet |
| departed | Shut down on purpose and released its tests |
| revoked | Revoked by an Admin |

Admins also see the join-token form, the tokens issued, and the enrolled workers with a
**Revoke** button.

Tester health (`/api/monitor/status`) has six more details on a control plane. None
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

## Retention and storage

| Data | Kept for |
|---|---|
| Runs, steps, HTTP errors, page loads (Web Vitals), screenshots | 30 days. Page loads go with their run |
| Scheduler activity log | 90 days |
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
scheduler, and the setup code lives in one process's memory.

## Upgrading

1. Back up the database (above).
2. Get the new version:
   - **Docker, from the repository:** `git pull`, then `docker compose up -d --build monitor nginx`.
   - **Podman bundle:** follow
     [Upgrading from an earlier bundle](../../PODMAN-DEPLOY.md#upgrading-from-an-earlier-bundle):
     verify, load the new images, unzip the new companion files, then
     `podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx`.
     `restart` is not enough: every bundle tags its images `:latest`, so only a recreate
     picks up the new one.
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
