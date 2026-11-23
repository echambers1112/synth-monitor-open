# 4. Connecting Skylar One

By the end of this chapter SL1 has a device for every test, is collecting every step,
raising and clearing events, showing the *Synthetic Monitoring* dashboard, and placing the
checks in a Business Service. Allow about 30 minutes. Most of that is waiting for SL1's
polls.

The way to connect is **discovery**: one credential and one click on the **Synthetic
Monitor** card, and SL1 creates a device for the monitor and one for each of its tests. A
new test gets its device on the next discovery cycle with nobody touching SL1. Discovery
needs PowerPack **v0.8** or later. The older way, one virtual device per group of tests,
still works exactly as before: see [Connecting by group instead](#connecting-by-group-instead).
PowerPack **v0.9** adds one device per SLO beside the test devices: see
[SLO devices](#slo-devices).

If you followed [Chapter 0](00-getting-started.md), you connected by group: Steps 1, 2
and 7 are done. Continue at [Step 5](#step-5-the-business-service), or move the monitor to
discovery with [Moving an existing monitor to discovery](#moving-an-existing-monitor-to-discovery).
The service template expects a **Skylar One Edge** device, so register Edge first if you
skipped it.

```mermaid
flowchart LR
  A[1. Import the<br/>PowerPack] --> B[2. Credential<br/>pointing at the monitor]
  B --> C[3. Discover the monitor:<br/>the Synthetic Monitor card]
  C --> D[4. Check the<br/>test devices]
  D --> E[5. Business Service<br/>from the template]
  E --> F[6. Dashboard]
  F --> G[7. Prove it:<br/>force a failure]
```

## Before you start

- [ ] The monitor is running and its starter tests pass ([Chapter 3](03-installing-the-monitor.md)).
- [ ] `SYNTH_PUBLIC_URL` is set, so events carry a link to the failure.
- [ ] The SL1 Data Collector that will poll the monitor can reach it on **TCP 443**.
      From the collector: `curl -k https://<monitor>/api/health`.
- [ ] You have SL1 12.3 or later, and an account that can install PowerPacks and create
      devices, credentials and services. On 12.3 the card is not shown; see
      [Known limitations](#known-limitations).
- [ ] You have the PowerPack file, `Synthetic_Monitor_Version-0_9_1.em7pp`. It comes with
      the release, and the release's `SHA256SUMS.txt` verifies it; see
      [`sl1/README.md`](../../sl1/README.md). It does everything in this chapter: discovery
      (v0.8 or later), SLO devices (v0.9 or later) and connecting by group. v0.9.1 has
      the same content as v0.9, built on SL1 12.3 so that it installs there too; the v0.9
      file refuses to install on 12.3 or 12.4 ("PowerPack created by newer EM7 build").

## Step 1: Import the PowerPack

1. In SL1, open **System › Manage › PowerPacks**.
2. **Actions › Import PowerPack**, choose the `.em7pp` file, and confirm.
3. **Actions › Install PowerPack**, select **Synthetic Monitor**, and install.

This adds, ready to use:

| Item | Name |
|---|---|
| Dynamic Application | **Synth Monitor: Steps** (Snippet Performance, every 5 minutes) |
| Dynamic Application | **Synth Monitor: Monitor Health** (Snippet Configuration, every 5 minutes) |
| Event policies | **Synth: step failed** (Major) and **Synth: step recovered** (Healthy, clears it) · **Synth: step slow** (Minor) and **Synth: step back under threshold** (Healthy, clears it) · **Synth tester: test stale** (Major) and **Synth tester: test back on schedule** · **Synth tester: vault unreachable** (Major) and **Synth tester: vault reachable again** |
| Dashboard | **Synthetic Monitoring** |
| Service template | **Synthetic Monitor: Skylar One** |

The Dynamic Applications run in the *Low-code Tools* execution environment, which the
PowerPack carries with it. That is why the file is about 19 MB.

PowerPack v0.7 adds a third Dynamic Application, **Synth Monitor: Transactions**. It reads
the whole-run row of the same payload and raises the transaction-level alerts described
under [The events](#the-events). Nothing installed from v0.6 changes, and v0.6 keeps
collecting a monitor that sends the new fields.

PowerPack v0.8 adds discovery:

| Item | Name |
|---|---|
| Dynamic Application | **Synth Monitor: Discovery** (Snippet Configuration, every 15 minutes). Reads the monitor's test list and creates one device per test ([`sl1-discovery-app.yml`](../sl1-discovery-app.yml)) |
| Device class | **Synthetic Monitor \| Monitor**, the monitor's root device. Aligns *Monitor Health* and *Discovery* |
| Device class | **Synthetic Monitor \| Test**, one per test. Aligns *Steps* and *Transactions* |
| Guided Discovery card | **Synthetic Monitor**, under **Devices › Add Devices** |

PowerPack v0.9 adds SLO devices, and changes nothing it does not list:

| Item | Name |
|---|---|
| Dynamic Application | **Synth Monitor: SLO Discovery** (Snippet Configuration, every 15 minutes). Reads the monitor's SLO list and creates one device per SLO ([`sl1-slo-discovery-app.yml`](../sl1-slo-discovery-app.yml)) |
| Dynamic Application | **Synth Monitor: SLO** (Snippet Performance, every 5 minutes). Collects one SLO's figures and raises the SLO events ([`sl1-slo-app.yml`](../sl1-slo-app.yml)) |
| Device class | **Synthetic Monitor \| SLO**, one per SLO. Aligns *SLO* |
| Device class change | **Synthetic Monitor \| Monitor** also aligns *SLO Discovery* |
| Event policies | **Synth SLO: burning fast** (Major) and **Synth SLO: burn rate back to normal** (Healthy, clears it) · **Synth SLO: budget exhausted** (Critical) and **Synth SLO: budget restored** (Healthy, clears it) |

The PowerPack carries an **administrative** licence: once installed, its Dynamic
Applications, policies and dashboard are yours to change, and you can export your own
build. Keep a note of what you change, because installing a newer version of the
PowerPack updates the items it carries.

## Step 2: Point a credential at the monitor

The Dynamic Applications contain only the *path* they request. The host and port come from
the credential, so one PowerPack serves any monitor.

1. **Manage › Credentials**, and create a **Basic/Snippet** credential. The PowerPack does
   not carry one.
2. Set:
   - **Name:** `Synth Monitor - <monitor name>`, for example `Synth Monitor - dc-east-01`
   - **Hostname/IP:** the monitor's address **as the collector reaches it**
   - **Port:** `443`
   - **Username / Password:** leave blank. The SL1 endpoints need no sign-in.
3. Save.

The collector accepts the monitor's self-signed certificate (`verify: false` in the
Dynamic Applications), so there is nothing to import on SL1.

## Step 3: Discover the monitor

1. **Devices › Add Devices**, and choose the **Synthetic Monitor** card.
2. Select the credential from Step 2, and the organization and collector your site
   requires. The collector must reach the monitor.
3. Finish the card.

The card creates **one root device for the monitor**, of class *Synthetic Monitor |
Monitor*, carrying two Dynamic Applications:

- **Synth Monitor: Monitor Health** reports every test the monitor owns: whether it runs
  to schedule and can reach its credentials. This is the tester health that a separate
  *Synthetic Tester* device carried before.
- **Synth Monitor: Discovery** reads the monitor's test list and creates **one component
  device per test**, directly under the root, of class *Synthetic Monitor | Test*. Each is
  named **exactly the test's name** and has **Synth Monitor: Steps** and **Synth Monitor:
  Transactions** aligned.

Discovery runs every 15 minutes. To see the devices straight away, press **Run Now** on
*Synth Monitor: Discovery* on the root device.

**If the card is not offered**, make the root device by hand. The card does only two
things, and these are they:

1. **Devices › Create Virtual Device** (classic UI: **Registry › Devices › Create Virtual
   Device**), with device class **Synthetic Monitor | Monitor**, and the organization and
   collector your site requires.
2. On its **Collections** tab, align **Synth Monitor: Monitor Health**, **Synth Monitor:
   Discovery** and **Synth Monitor: SLO Discovery**, each with the credential from Step 2.

Everything below the root is the same. On SL1 12.3 the card is never offered (see
[Known limitations](#known-limitations)), so this is the way to connect a monitor there.

Each test's page in the monitor has a **Skylar One** tab, beside Schedule, which leads
with these steps and the test's device name, with copy buttons. The Group item of a draft
carries the same panel: a draft is never discovered, so its device appears after Go live.
The **SL1** badge in a test's header links to the tab. It reads **Requested by SL1** once
SL1 has asked for the test by its name, or for every one of its groups.

## Step 4: Check the test devices

Under the root device, every test now has a device. On one of them, press **Run Now** on
*Synth Monitor: Steps*. The output should list one index per step, such as
`skylar_one_journey__log_in`, plus `skylar_one_journey__whole_run`.

What you will see on each device:

| Metric | Type | Notes |
|---|---|---|
| **Duration** | Gauge, seconds | Charted per step. The legend reads *Skylar One Journey > Log in* |
| **Status** | Gauge | `1` passed, `0` failed |
| **Consecutive Failures** | Gauge | Runs in a row the test has not passed |
| **Step Name**, **Event Text** | Labels | Used for chart legends and event messages |

**How the devices follow the tests:**

- **A new test** gets its device at the next discovery cycle. A draft never does.
- **A disabled test keeps its device**, which goes quiet: the monitor sends it no rows, so
  no failure alert raises again, and open events expire under their policies. *Monitor
  Health* on the root reports the test as `ok` with detail `disabled`.
- **A deleted test's device** stops being discovered, and SL1 moves it to its vanished
  devices under its *Component Vanish Timeout* (System › Settings › Thresholds), then
  removes it under the *Component Purge Timeout*. SL1 ships both at 0, which means never:
  until someone sets them, a deleted test's device stays, collecting nothing. A test
  re-created under the same name before its device is purged gets that device back.
- **To disconnect a monitor**, unalign *Synth Monitor: Discovery* from its root device
  before deleting the root. Deleting the root and its test devices while Discovery is
  still aligned lets its next cycle create the test devices again.

**Name rules.** A device's name is how it asks for its test, so a test's name has to work
as an SL1 device name:

- **Up to 128 characters.** SL1 cannot hold a longer device name.
- **Avoid `&`, `#`, `%` and `+`.** They do not survive SL1's request intact.
- **Do not name a test after a group that holds other tests.** A group is matched first,
  so a device named after the test collects that whole group. A test alone in a group of
  its own name, as each starter is, is fine.

The monitor never changes a name. Its **Deployment** page warns, under *SL1 device names*,
about every test that breaks one of these rules.

## Step 5: The Business Service

1. Open **Business Services**.
2. Click the arrow beside **Create Service**, then **Create Service From Template**.
3. Choose **Synthetic Monitor: Skylar One** and create it.

This builds:

```mermaid
flowchart TB
  BS["Skylar One (Business Service)"] --> IT["Skylar One UI (IT Service)"]
  IT --> D1["Skylar One Edge (Device Service)"]
  IT --> D2["Skylar One Journey (Device Service)"]
  IT --> D3["Synthetic Monitor health (Device Service)"]
```

The *Skylar One Edge* and *Skylar One Journey* Device Services select their device **by
name**. That works with both ways of connecting: under discovery the test devices carry
those names, and connected by group the group devices do. *Synthetic Monitor health*
selects every device of class *Synthetic Monitor | Monitor* (the monitor's root device,
made by the card) **and** any device named *Synthetic Tester* (connected by group). So the
same template fits either way, and a site moving from groups to discovery keeps its
services while both kinds of device exist.

Health and availability appear after SL1's **first scheduled service processing**, about
ten minutes after creation. Until then the services can show as empty. That is normal, and
nothing needs fixing.

**For your own applications**, build the same shape by hand. Create a **Device Service**
per test (or per group, if you connect by group) whose device search is its device. Create
an **IT Service** for the application over those Device Services, plus the monitor's root
device (or the tester). Then create a **Business
Service** over the IT Services. Alternatively, edit the template-built services and add
Device Services as you add groups.

## Step 6: The dashboard

Open **Dashboards › Synthetic Monitoring**.

| Panel | Shows | How it finds its content |
|---|---|---|
| **Skylar One** | The Business Service's availability, health and risk | Service named *Skylar One* |
| **Synthetic Monitor health** | The monitor's own availability, health and risk | Service named *Synthetic Monitor health* |
| **Active synthetic events** | Every open event from a *Synth…* policy, worst first | Event policy name begins with `Synth` |
| **Synthetic checks** | Every device running the Steps Dynamic Application | Aligned to *Synth Monitor: Steps* |
| **Step duration (s)** | One line per step for the devices selected in *Synthetic checks*, over 24 hours | Follows the selection |

Three of the five panels find their content by pattern, so new test devices (and new group
devices) appear without editing. The two service tiles use fixed names. If you name your services differently,
open the dashboard's **Edit** mode and change those two tiles' filters.

## Step 7: Prove it, by forcing a failure

Watch an event raise and clear once, so you know the chain works end to end.

> **Do not force the failure with a wrong password.** SL1 locks out an address after a few
> failed logins (by default 3, for an hour, and "by IP address" locks out *every* account
> from that address). Two manual runs plus one scheduled run of *Journey* with a bad
> password is three failed logins, and SL1 then refuses the monitor even after the
> password is corrected. If it happens, an SL1 administrator clears it in the classic UI:
> **System › Monitor › Access Logs › Lockouts**.

Break the address instead, so no login is ever attempted:

1. On the monitor, append a path that does not exist to `SL1_URL` in `.env`, e.g.
   `SL1_URL=https://sl1.example.com/forced-failure-test`, and recreate the monitor.
2. In the monitor's web UI, open **Skylar One Journey** and press **Run now** twice, letting
   the first run finish. *Log in* fails both times, before any credentials are sent,
   because the login form never appears. `consecutive_failures` reaches 2. *Skylar One
   Edge* reads `SL1_URL` too, so it fails at *Origin responds* on its next two runs and
   raises its own Major. Expect both.
3. Wait for SL1's next **scheduled** poll (on the five-minute boundary). *Run Now* in SL1
   collects but never evaluates alerts. Within a minute or two of the poll, a **Major**
   event appears for each failing step:

   > Synthetic step failed: Skylar One Journey > Log in - https://monitor.example.com/ui/tests/Skylar%20One%20Journey/latest-failure

   Its link opens the failing run with the error and screenshot. Within about 15 minutes
   (SL1's service recalculation interval), the failing Device Service and the services
   above it turn **Major**. The monitor's root device (or the *Synthetic Tester*) stays
   healthy, because the monitor itself is working.
4. Restore `SL1_URL`, recreate the monitor, and **Run now** once more. After the next
   poll, a Healthy *Synthetic step recovered* event clears each Major. The services turn
   healthy at the following recalculation.

## The events

| Policy | Severity | Raised when | Clears when |
|---|---|---|---|
| **Synth: step failed** | Major | A step's `status` is 0 and the test has failed **2+ runs in a row** | *Synth: step recovered*: the step passes. Also expires 30 minutes after the step stops reporting |
| **Synth: step slow** | Minor | A step took longer than the **Slow step (s)** threshold, 10 seconds by default. The `(whole run)` row is never compared | *Synth: step back under threshold*: the next poll is under it. Also expires 30 minutes after the step stops reporting |
| **Synth tester: test stale** | Major | A test has missed two of its own scheduled intervals | *Synth tester: test back on schedule* |
| **Synth tester: vault unreachable** | Major | A test's credentials could not be retrieved from CyberArk | *Synth tester: vault reachable again* |
| **Synth: transaction failed** (v0.7) | Major | The latest run itself failed (`transaction_status` is 0) and the test has failed **2+ runs in a row** | *Synth: transaction recovered*: the next run passes. Also expires 30 minutes after the test stops reporting |
| **Synth: Apdex below target** (v0.7) | Minor | The test's newest scored runs have scored below their Apdex target **K runs in a row**, K being the **Runs below target (K)** threshold (3 by default), **and the test is not failing** (`consecutive_failures` is 0). While a transaction fails, its Major speaks and this Minor stays quiet | *Synth: Apdex back on target*: the streak is under K. Also expires 30 minutes after the test stops reporting |
| **Synth: page vitals poor** (v0.7) | Minor | Only for a test whose **vitals alert** an Admin switched on (its Performance tab). The test's newest scheduled runs have had some step's page vital above its *poor* line **K runs in a row**, the same K, **and the test is not failing**. Like the Apdex Minor, it yields to the failure Major | *Synth: page vitals recovered*: the streak is under K. Also expires 30 minutes after the test stops reporting |

Each event names its test (and step), and each policy carries a write-up covering what it
means, likely causes, what to check first and how it clears. It shows in the event's
details.

**Two Majors per failure, by design.** A failed run raises *Synth: step failed* from the
Steps application, naming the step that broke, and *Synth: transaction failed* from the
Transactions application, naming the test. They answer different questions and clear
independently. A deployment that wants one incident per failure points its ticketing
integration (ServiceNow or another) at **one** of the two policies: the transaction policy
for one ticket per test, the step policy for one per broken step. Suppressing either
policy in SL1 instead removes a signal the other does not carry.

**The Minor after an outage.** A failed scheduled run counts against the Apdex score as
well as raising the Major. With the default window of 24 scored runs and a target of 0.85,
four or more failures in the window keep the score below target after the transaction
recovers, so *Synth: Apdex below target* opens when the Major clears and lasts until the
failures leave the window, about twenty runs later. That is Apdex working as designed: the
transaction's recent record is worse than its owners accept. It clears on its own. If you
do not want that signal, raise K on the device's **Thresholds** page or lower the target
on the monitor's **Performance targets** page.

The Apdex alerts need scoring to be on. The monitor scores nothing until an Admin sets a
deployment default T and target on the **Performance targets** page; until then the
Transactions application collects the run status and the failure alert works, but the
Apdex objects receive no samples. Manual runs (*Run now*) are never scored.

The vitals alert does not need scoring: it works whether or not performance defaults are
set. It is off for every test until an Admin switches it on, and until then SL1 receives no
vitals value for that test, so the *Vitals Over Threshold* object has no samples and the
alert cannot raise. The values behind it, and what they cannot see, are in
[Chapter 6 › Web Vitals](06-operating.md#web-vitals). Turning capture off for the
deployment (`SYNTH_WEB_VITALS=off`) ends every streak, which clears the alert.

The SLO events are listed under [SLO devices](#slo-devices).

### Tuning the slow-step threshold

**Slow step (s)** is a threshold on *Synth Monitor: Steps*. Its default of 10 seconds sits
above an ordinary run of every step we have measured, so it fires on genuine slowness. To
change it for one test, open that test's device, go to **Thresholds**, and set *Slow step
(s)*. It applies to every step on that device: SL1 thresholds are per device, not per step.
On a group device it applies to every step of every test in the group, so a group with one
step that is slow by design needs its own device threshold, or that step in a separate
group.

## SLO devices

An SLO on the monitor ([Chapter 6 › SLOs and error budgets](06-operating.md#slos-and-error-budgets))
can have its own SL1 device, so a Business Service can be built on the promise rather than
on individual tests, and SL1 warns before the error budget runs out. This needs PowerPack
**v0.9** and a discovered monitor: SLO devices sit under the monitor's
root device ([Step 3](#step-3-discover-the-monitor)). The test devices, the group devices
and every existing Dynamic Application collect and alert exactly as before.

1. **Install PowerPack v0.9** ([Step 1](#step-1-import-the-powerpack)).
2. **Check the root device.** A root device made by the card after the install carries
   **Synth Monitor: SLO Discovery** with the other two. On a root device made earlier, open
   its **Collections** tab and, if *SLO Discovery* is not there, align it with the same
   credential.
3. **Create an SLO** on the monitor (**SLOs › New SLO**, Admin), if none exists.
4. Press **Run Now** on *Synth Monitor: SLO Discovery* on the root device, or wait up to
   15 minutes.

Discovery creates **one component device per SLO**, directly under the root beside the
test devices, of class *Synthetic Monitor | SLO*, named **exactly the SLO's name**, with
**Synth Monitor: SLO** aligned. That application asks the monitor for its own SLO by the
device's name every five minutes and collects:

| Metric | Type | Notes |
|---|---|---|
| **Availability**, **Speed**, **Coverage** | Gauges, fractions | `0.995` is 99.5%. Speed has no sample while the SLO has no speed objective or Apdex scoring is off |
| **Budget Left** | Gauge, fraction | Below 0 when overspent: `-0.4` is −40% |
| **Burn Rate (Short)**, **Burn Rate (Long)** | Gauges, multiples | 1 spends the budget exactly over the period. Short is the current hour and the previous one; long, the current hour and the previous six |
| **Bad Runs (Long)** | Gauge, count | Bad runs in the long window |
| **Key Transactions** | Gauge, count | How many tests the SLO covers; never their names |
| **Period** | Label | `rolling` or `month` |

A figure the monitor cannot measure yet has no sample that poll, rather than a zero.
The owner, the description, the objectives and the key transactions' names are never sent:
the monitor serves SLO figures without sign-in, so it sends names and figures only.

**The SLO events:**

| Policy | Severity | Raised when | Clears when |
|---|---|---|---|
| **Synth SLO: burning fast** | Major | **Both** burn rates are at or above the **Burn rate multiple (K)** threshold, 6 by default, **and** the long window holds at least **Minimum bad runs (M)**, 3 by default | *Synth SLO: burn rate back to normal*: any of the three stops holding. Also expires 30 minutes after the SLO stops reporting |
| **Synth SLO: budget exhausted** | Critical | *Budget Left* is at or below 0, however far overspent | *Synth SLO: budget restored*: the budget is above 0 again, when a rolling period moves past the failures or a calendar month starts. Also expires 30 minutes after the SLO stops reporting |

K and M are thresholds on *Synth Monitor: SLO*, so each SLO device can be tuned on its
**Thresholds** page. The defaults fire on an hour of failures of a five-minute key
transaction (about 28× on the long window) and stay quiet for a single failed run, even
at 99.9% or on a fifteen-minute schedule, where one bad run alone exceeds 6×. Setting M to
1 makes *burning fast* depend on the burn rates alone. A monitor that stops running
cannot clear *burning fast* by going quiet: a window in which runs were expected but none
were counted has no burn rate. A window in which nothing was expected reads 0, so the
event clears once the broken key transaction is paused.

The messages carry no link, because SL1 knows only the SLO's name: they point at the
monitor's **SLOs** page, where the SLO is found by that name. A broken key transaction
also raises *Synth: transaction failed* on its test device; the two answer different
questions (this test is failing; this service is spending its budget) and clear
independently. Alerts are evaluated on scheduled polls only, as for every other device.

**To see it work**, break a key transaction as in [Step 7](#step-7-prove-it-by-forcing-a-failure)
and leave it broken for an hour. *Burning fast* raises within that hour, at the first
scheduled poll where the long window holds M failures and both burn rates are past K.
*Budget exhausted* takes as long as the budget lasts: a rolling SLO at 99.5% over one five-minute test allows about 43
failures, about three and a half hours of failing runs.

**How the devices follow the SLOs** is as for tests ([Step 4](#step-4-check-the-test-devices)):
a new SLO gets its device at the next discovery cycle, and a deleted SLO's device is
vanished and purged under SL1's component timeouts. An SLO cannot be renamed; one deleted
and re-created under a new name gets a new device. An SLO and a test may share a name:
each SLO device's identifier is `slo:` plus its name, so neither swallows the other. Do not
name a test `slo:` followed by an SLO's name.

## More than one monitor

Monitors in different places can feed one SL1:

- **One credential per monitor**, each pointing at its own monitor.
- **With discovery, one root device per monitor.** Each test device sits under its own
  monitor's root, so two monitors can each have a test of the same name.
- **Connecting by group, group names unique across monitors.** A device's name selects its group, so two
  monitors cannot both use `checkout` and still be told apart. Include the location in the
  group: `checkout-east`, `checkout-west`, and name the devices *Checkout East*,
  *Checkout West*.
- **Connecting by group, one tester device per monitor.**
- In services, one Device Service per device, rolled up as suits you, for example an IT
  Service per application spanning all locations.

## Connecting by group instead

This is the way to connect before PowerPack v0.8, and it still works, unchanged. Each
**group** of tests becomes one SL1 virtual device, and its steps become that device's
collection indexes. One more device, the tester, carries tester health. Do these instead
of Steps 3 and 4.

> **The device's name selects its group.** The Steps Dynamic Application asks the monitor
> for `?group=<the device's name>`. The monitor matches leniently: it ignores case and
> treats spaces and punctuation as hyphens. A device named **Skylar One Journey** therefore
> collects group `skylar-one-journey`. An exact group name works too. A name that matches
> no group is tried as a test name, the same way, which is how a discovered device finds
> its test; a name that matches neither collects nothing.

A group device collects its tests as it always has, with one exception: a group whose only
test is disabled collects nothing, so it goes quiet as that test's own device would.

A test's **Skylar One** tab, after the discovery steps, has these steps for each of its groups: the device name to create and the Dynamic Applications to align, with copy buttons. A group SL1 already requests shows as done, because one device collects every test in its group.

For each group (start with the starters you registered):

1. **Devices › Create Virtual Device** (classic UI: **Registry › Devices › Create Virtual
   Device**).
   - **Device Name:** the group, readable: `Skylar One Journey`
   - **Device Class:** a Virtual Device class. *Virtual Device / Content Verification* suits it.
   - **Organization / Collector:** as your site requires. The collector must reach the monitor.
2. On the new device's **Collections** tab, **Align Dynamic Application**:
   **Synth Monitor: Steps**, with the credential from Step 2, and **Synth Monitor:
   Transactions** from v0.7.
3. **Run Now** on that Dynamic Application. The output should list one index per step,
   such as `skylar_one_journey__log_in`, plus `skylar_one_journey__whole_run`.

Repeat for **Skylar One Edge**.

Each device shows the metrics listed under [Step 4](#step-4-check-the-test-devices).

### The tester device

One device per monitor carries **tester health**: whether each test is running to schedule
and can reach its credentials.

1. **Create Virtual Device** named **Synthetic Tester** (or `Synthetic Tester - <monitor>`
   if you have several monitors).
2. Align **Synth Monitor: Monitor Health** with the **same credential**.
3. **Run Now**. The output lists every test the monitor owns, each with `Monitor State`
   (`ok`), `Monitor Detail` (`running_to_schedule`) and `Seconds Since Last Run`.

This device is not tied to a group: it always reports every test, so a mislabelled test
cannot drop out of view.

## Moving an existing monitor to discovery

A monitor already connected by group moves to discovery without a gap in collection:

1. **Install PowerPack v0.8 or later** ([Step 1](#step-1-import-the-powerpack)). The group
   devices keep collecting exactly as before.
2. **Discover the monitor** ([Step 3](#step-3-discover-the-monitor)), with the credential
   the group devices already use.
3. **Check the test devices** ([Step 4](#step-4-check-the-test-devices)): every test has
   one, each collects its steps, and the monitor's Deployment page has no *SL1 device
   names* warning.
4. **Delete the old group devices and the *Synthetic Tester* device.** Until you do, each
   failing test alerts twice, once on its group device and once on its test device, and a
   stale test is reported by both the tester and the root device. If a Business Service
   selects the old devices, point it at the new ones first.

## Troubleshooting

| Symptom | Likely cause | Check |
|---|---|---|
| Run Now: connection refused or timeout | Collector cannot reach the monitor on 443 | From the collector: `curl -k https://<monitor>/api/health`. Firewall or security group |
| No test devices under the root device | Discovery has not run yet, or cannot reach the monitor | **Run Now** on *Synth Monitor: Discovery* on the root device. From the collector: `curl -k https://<monitor>/api/monitor/status` lists every test |
| Run Now succeeds but collects **no indexes** | The device name matches no group or test, the test is disabled, or it has not run yet | `curl -k "https://<monitor>/api/results/latest?group=<device name>"`. An empty `steps` list means a wrong name, a disabled test, or no runs. The Deployment page's *SL1 device names* row lists names that cannot work |
| A test device collects **other tests' steps** | The test is named after a group that holds other tests, and the group wins | Rename the test or the group. The Deployment page lists the clash |
| Two groups normalise to the same name (e.g. `a-b` and `a_b`) | The monitor refuses to guess | Rename one group, or name the device exactly after one of them |
| Data collects, but **no event** after two failures | You used Run Now, which does not evaluate alerts | Wait for the scheduled poll on the five-minute boundary |
| Event raised, but the message has **no link** | `SYNTH_PUBLIC_URL` not set | Set it and recreate the monitor. The Deployment page shows whether it is in effect |
| Chart legends show numbers instead of step names | Dynamic Application objects edited or removed | Reinstall the PowerPack's Dynamic Application, or confirm the *Step Name* label object exists in the same group as *Duration* |
| *Skylar One Edge* chain step fails on a lab SL1 | SL1 has a self-signed certificate | Set `SL1_ALLOW_SELF_SIGNED=true`, and add it to the test's `env_scope` if you registered it yourself |
| *Skylar One Journey* fails at *Log in* with the right password; the screenshot reads "Maximum failed login attempts have been reached" | SL1 has locked out the monitor's address after repeated failed logins | An SL1 administrator clears it in the classic UI: **System › Monitor › Access Logs › Lockouts**. Then **Run now** |
| Services show empty right after creation | First scheduled service processing has not run | Wait about ten minutes |
| No SLO devices under the root device | PowerPack v0.9 not installed, *SLO Discovery* not aligned on the root, or no SLO exists | The root device's **Collections** tab. From the collector: `curl -k https://<monitor>/api/slos/latest` lists every SLO |
| An SLO device collects nothing | The SLO was deleted, or the device was renamed | `curl -k "https://<monitor>/api/slos/latest?slo=<device name>"`. The name must match the SLO's exactly |
| Tester shows `stale` for every test | The monitor's scheduler stopped, or the container is restarting | The monitor's **Activity** page, and `docker compose logs monitor` |

## Known limitations

Every PowerPack from v0.6 to v0.9 was proven by deleting it from an SL1 12.5.5 system and
reinstalling it from the exported file. For v0.9, after the reinstall every Dynamic
Application collected, both discovery applications re-aligned every test and SLO device by
themselves, and an overspent SLO raised *budget exhausted* again. Before the export:

- **Steps and Monitor Health** (v0.6): a forced failure raised and cleared, and a slow step
  raised and cleared.
- **Transactions** (v0.7): *Apdex below target* / *back on target* and *page vitals poor* /
  *recovered* raised and cleared on a slowed target. *Transaction failed* / *recovered*
  evaluated on live data but was not forced; it uses the same rule as *step failed*.
- **Discovery and the Synthetic Monitor card** (v0.8): a monitor discovered from the card,
  with one device per test.
- **SLO Discovery and SLO** (v0.9): one device per SLO, named exactly the SLO, including a
  name with spaces. All four SLO events raised and cleared on live data: *burning fast*
  (Major) and *budget exhausted* (Critical), then *burn rate back to normal* and *budget
  restored* (Healthy).

- **SL1 12.3** (v0.9.1, the same content built on SL1 12.3.1): the same delete and
  reinstall proof. Every Dynamic Application collected, discovery made one device per test
  and per SLO, and *budget exhausted*, *step failed*, *transaction failed* and *Apdex below
  target* raised. The Healthy recoveries and *burning fast* were not raised on 12.3; their
  definitions are identical to the 12.5.5 ones above.

**On SL1 12.3 the Synthetic Monitor card does not appear under Add Devices.** That page
shows only the first 10 card groups, 12.3 ships 10, and this one sorts after them. The
card is installed (the PowerPack editor lists it) and appears on 12.5. Until then, make the
root device by hand as described under [If the card is not offered](#step-3-discover-the-monitor).

What is still unproven:

- **A stopped monitor container** is expected to surface as an SL1 collection failure on
  every synthetic device. This has not yet been confirmed.
- **The vault alerts** (*vault unreachable* / *reachable again*) have not been raised on a
  live system, because the test deployment has no vault.
- **The service template was checked, not instantiated,** after the reinstall: its full
  tree came back intact. It was instantiated successfully on the system it was built on.
- **The service template and the dashboard fit both ways of connecting** (v0.8). Its
  tester-health Device Service is now *Synthetic Monitor health*, which selects the root
  device by class or the *Synthetic Tester* by name. It was checked on SL1 12.5.5 against
  a discovered root and a group-connected tester side by side, but **has not been
  instantiated from the exported file**. A service built from the earlier template keeps
  its *Synthetic Tester* Device Service; edit its device search, or recreate it from the
  template.

**v0.5 is withdrawn.** It was built without an embedded licence, so SL1 refuses to install
it anywhere but the system it was built on (*License key is missing*). Use v0.6.
