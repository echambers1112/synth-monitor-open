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
[SLO devices](#slo-devices). PowerPack **v0.10** adds one device per endpoint the monitor
checks for its certificate and DNS: see [Endpoint devices](#endpoint-devices). PowerPack
**v0.12** arranges the devices into a tree under the root, with tests grouped by
application and location: see [The device tree](#the-device-tree).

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
- [ ] You are an Admin on the monitor, to create the API token Skylar One sends.
- [ ] You have SL1 12.3 or later, and an account that can install PowerPacks and create
      devices, credentials and services. On 12.3 the card is not shown; see
      [Known limitations](#known-limitations).
- [ ] You have the PowerPack file, `Synthetic_Monitor_Version-0_12.em7pp`. It comes with
      the release, and the release's `SHA256SUMS.txt` verifies it; see
      [`sl1/README.md`](../../sl1/README.md). It does everything in this chapter: discovery
      (v0.8 or later), SLO devices (v0.9 or later), endpoint devices and renaming tests
      (v0.10 or later), the device tree (v0.12) and connecting by group. It is built on SL1
      12.3, so one file installs on 12.3 and 12.5; the v0.9 file refuses to install on 12.3
      or 12.4 ("PowerPack created by newer EM7 build"). There was no v0.11 release: its
      changes ship in v0.12, so a site on v0.10 goes straight to v0.12.
- [ ] Every monitor this SL1 polls is on v0.29.0 or later (`schema_version` 34 on
      `/api/health`) before v0.12 goes on. See
      [Moving to v0.12 from the flat tree](#moving-to-v012-from-the-flat-tree).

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

PowerPack v0.10 adds endpoint devices and identifies test devices by the test's fixed key,
and changes nothing else. Like v0.9.1, it is built on SL1 12.3 so that one file **installs
on 12.3 as well as 12.5**:

| Item | Name |
|---|---|
| Dynamic Application | **Synth Monitor: Endpoint Discovery** (Snippet Configuration, every 15 minutes). Reads the monitor's endpoint list and creates one device per endpoint ([`sl1-endpoint-discovery-app.yml`](../sl1-endpoint-discovery-app.yml)) |
| Dynamic Application | **Synth Monitor: Endpoint** (Snippet Performance, every 5 minutes). Collects one endpoint's certificate and DNS figures and raises the endpoint events ([`sl1-endpoint-app.yml`](../sl1-endpoint-app.yml)) |
| Device class | **Synthetic Monitor \| Endpoint**, one per endpoint. Aligns *Endpoint* |
| Device class change | **Synthetic Monitor \| Monitor** also aligns *Endpoint Discovery* |
| Event policies | Fourteen: eight problem events and the six Healthy events that clear them, listed under [Endpoint devices](#endpoint-devices) |
| Change | *Synth Monitor: Discovery* and *Synth Monitor: Monitor Health* identify each test by its fixed key (`test_key`), so a renamed test keeps its device ([Renaming a test](#renaming-a-test)) |

PowerPack v0.12 arranges the devices into a tree ([The device tree](#the-device-tree)). It
has 16 Dynamic Applications, and like v0.10 it is built on SL1 12.3 and installs on 12.3
and 12.5. Installed over v0.10, it keeps every application id, alignment and the collected
history, and moves each existing device once under its new parent
([Moving to v0.12 from the flat tree](#moving-to-v012-from-the-flat-tree)):

| Item | Name |
|---|---|
| Change | **Synth Monitor: Discovery**, **SLO Discovery** and **Endpoint Discovery** are changed in place and keep their GUIDs. On the root they now make the Tests, SLOs and Endpoints containers |
| Dynamic Applications | **Synth Monitor: Workers**, **Applications**, **Application Locations**, **Location Discovery**, **SLO Devices**, **Endpoint Devices**, **Worker Discovery** and **Worker Health**, one level each below the root ([Chapter 8](08-reference.md#powerpack-v012-the-device-tree)) |
| Device classes | **Synthetic Monitor \| Container**, **\| Application**, **\| Location** and **\| Worker**, each with an icon |
| Change | The **Synthetic Monitor** card also aligns *Synth Monitor: Workers* on the root it makes |
| Change | Prepared for a v0.11 that was never released, and shipped here: event messages carry a short link keyed by the test's id and fit SL1's 128-character label, and the applications collect the fields monitor v0.28.0 added ([Chapter 6](06-operating.md#upgrading)) |

The PowerPack carries an **administrative** licence: once installed, its Dynamic
Applications, policies and dashboard are yours to change, and you can export your own
build. Keep a note of what you change, because installing a newer version of the
PowerPack updates the items it carries.

## Step 2: Point a credential at the monitor

The Dynamic Applications contain only the *path* they request. The host, the port and the
monitor's API token come from the credential, so one PowerPack serves any monitor.

1. **Create an API token on the monitor.** Sign in as an Admin, open **System › Access**,
   and under **API tokens** fill in:
   - **Name:** who uses it, for example `Skylar One production`. Give each Skylar One
     that polls this monitor its own token, so you can see and revoke each one apart.
   - **Reaches:** **Skylar One polling**. That is the five routes the PowerPack reads, and
     nothing else.
   - **Expires:** never, in 90 days, in a year, or on a date. When a token expires,
     Skylar One's polls are refused from then on, so choose an expiry only if someone will
     replace the token before it. The Access page warns 14 days ahead.

   Press **Create token** and copy the token. It starts `smk_`. **It is shown only this
   once**: the monitor keeps only a hash of it. If you lose it, revoke it and create another.
2. In Skylar One, **Manage › Credentials**, and create a **Basic/Snippet** credential. The
   PowerPack does not carry one.
3. Set:
   - **Name:** `Synth Monitor - <monitor name>`, for example `Synth Monitor - dc-east-01`
   - **Hostname/IP:** the monitor's address **as the collector reaches it**
   - **Port:** `443`
   - **Username:** any text, for example `skylar`. **Do not leave it blank.** Skylar One
     sends the username and password only when both are set. With the username blank it
     sends no credential at all, and a monitor that requires API tokens refuses every poll.
     The monitor ignores the username.
   - **Password:** the token.
4. Save.

The collector accepts the monitor's self-signed certificate (`verify: false` in the
Dynamic Applications), so there is nothing to import on SL1.

**A monitor installed new requires API tokens from the start**, so a credential without
a token collects nothing. A monitor upgraded from a release before API tokens does not
require them until an Admin turns that on: see
[Moving an existing monitor to API tokens](#moving-an-existing-monitor-to-api-tokens).

**A refused poll raises no event in Skylar One.** When the monitor refuses a poll,
Skylar One makes one request for that collection, does not retry, and raises no event:
collection just stops. This was checked on Skylar One 12.3 and 12.5.5 over two polling
cycles. Monitor Health is refused too, so it cannot report the problem either. Look at the
monitor's **Access** page (System › Access) instead: under **API tokens**, *Refused calls* lists each
refused call with its reason and the address it came from.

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
- **Synth Monitor: Discovery** makes a **Tests** container under the root, and the
  levels below it make one device per Application, one per location under each, and
  **one component device per test** under its location, of class *Synthetic Monitor |
  Test* ([The device tree](#the-device-tree)). Each test device is named **exactly the
  test's name** and has **Synth Monitor: Steps** and **Synth Monitor: Transactions**
  aligned. With PowerPacks v0.8 to v0.10 the test devices sit directly under the root.

Discovery runs every 15 minutes, and each level of the tree appears one cycle after the
level above it, so the whole tree takes up to four cycles, about an hour. **Run Now** does
not make it faster: SL1 runs it in simulation mode, which shows what the application would
do, and any error it meets, but creates no device and stores nothing. Only the scheduled
run acts. Run Now is still the way to check a level as it appears: its output on *Synth
Monitor: Discovery* lists the containers, and on each new level's discovery application the
devices that level will make.

**If the card is not offered**, make the root device by hand. The card does only two
things, and these are they:

1. **Devices › Create Virtual Device** (classic UI: **Registry › Devices › Create Virtual
   Device**), with device class **Synthetic Monitor | Monitor**, and the organization and
   collector your site requires.
2. On its **Collections** tab, align **Synth Monitor: Monitor Health**, **Synth Monitor:
   Discovery**, **Synth Monitor: SLO Discovery** and **Synth Monitor: Endpoint
   Discovery**, each with the credential from Step 2. On a control plane, align **Synth
   Monitor: Workers** too.

Everything below the root is the same. On SL1 12.3 the card is never offered (see
[Known limitations](#known-limitations)), so this is the way to connect a monitor there.

Each test's page in the monitor has a **Skylar One** tab, beside Schedule, which leads
with these steps and the test's device name, with copy buttons. The Group item of a draft
carries the same panel: a draft is never discovered, so its device appears after Go live.
The **SL1** badge in a test's header links to the tab. It reads **Requested by SL1** once
SL1 has asked for the test by its name, or for every one of its groups.

## Step 4: Check the test devices

Under the root's Tests container, every test now has a device, under its Application and
location. On one of them, press **Run Now** on *Synth Monitor: Steps*. The output should
list one index per step, such as `skylar_one_journey__log_in`. With v0.10 and earlier it
also lists
`skylar_one_journey__whole_run`; from v0.12 the whole run is charted by *Synth Monitor:
Transactions* instead.

What you will see on each device:

| Metric | Type | Notes |
|---|---|---|
| **Duration** | Gauge, seconds | Charted per step. The legend reads *Log in* (with v0.10, *Skylar One Journey > Log in*) |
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
  until someone sets them, a deleted test's device stays, collecting nothing. With the
  PowerPacks before v0.10, a test re-created under the same name before its device is
  purged gets that device back. From v0.10 a device is identified by the test's key, and a
  re-created test is a new test with a new key, so it gets a new device.
- **A renamed test keeps its device** with PowerPack v0.10 or later: see
  [Renaming a test](#renaming-a-test).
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

The monitor never changes a name by itself; an Admin can rename a test (see
[Renaming a test](#renaming-a-test)), and the rename is refused for a name that breaks the
first two rules. Its **Skylar One** page (System › Skylar One) warns, under *SL1 device names*,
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

   > Synthetic step failed: Skylar One Journey > Log in - https://monitor.example.com/ui/t/1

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
Transactions application, naming the test and the run's likely cause, its detail code
and the host it concerns
([Chapter 8 › The SL1 payload](08-reference.md#the-sl1-payload)). They answer different
questions and clear independently. The transaction event's message changes when the
likely cause changes; Skylar One folds the new message into the open event and still
clears it on recovery (proven on 12.3 and 12.5). A deployment that wants one incident per failure points its ticketing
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

The Apdex alerts need scoring to be on. The monitor scores nothing until an Operator or Admin sets a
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
**v0.9** or later and a discovered monitor: SLO devices sit under the monitor's
root device ([Step 3](#step-3-discover-the-monitor)), in its SLOs container from v0.12. The test devices, the group devices
and every existing Dynamic Application collect and alert exactly as before.

1. **Install PowerPack v0.12** ([Step 1](#step-1-import-the-powerpack)).
2. **Check the root device.** A root device made by the card after the install carries
   **Synth Monitor: SLO Discovery** with the others. On a root device made earlier, open
   its **Collections** tab and, if *SLO Discovery* is not there, align it with the same
   credential.
3. **Create an SLO** on the monitor (**SLOs › New SLO**, Operator or Admin), if none exists.
4. Wait up to two discovery cycles of 15 minutes: *Synth Monitor: SLO Discovery* on the
   root device makes the SLOs container, and *Synth Monitor: SLO Devices* on it makes the
   SLO devices on the next cycle. **Run Now** on either shows what it would make, but is a
   simulation and creates nothing.

Discovery creates **one component device per SLO**, under the SLOs container (directly
under the root with v0.9 and v0.10), of class *Synthetic Monitor | SLO*, named **exactly the SLO's name**, with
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
the SLO feed answers a polling token, and anyone at all while the monitor does not
require API tokens, so it sends names and figures only.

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

From v0.12 every message ends with a link to the SLO's page on the monitor, when
`SYNTH_PUBLIC_URL` is set. With v0.10 and earlier the messages carry no link: they point at
the monitor's **SLOs** page, where the SLO is found by its name. A broken key transaction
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

## Endpoint devices

Besides running tests, the monitor checks the **certificate** and the **DNS** of every
endpoint it knows of: each `https` host a test reaches, and each host, port and protocol
an Admin adds on its **Endpoints** page. Checks run on their own schedule, beside the test
runs, and **never fail a test**. What an endpoint is, how it is found and checked, and what
each state means are in the [Endpoint checks reference](../reference/endpoint-checks.md).
In SL1 each endpoint gets its own device, so a certificate is renewed in time on any port,
and a name that stops resolving says where it was measured and whether a backup resolver
still answered. This needs **PowerPack v0.10** or later and a discovered monitor:
endpoint devices sit under the monitor's root device ([Step 3](#step-3-discover-the-monitor)),
in its Endpoints container from v0.12.
The test devices, the SLO devices, the group devices and every existing Dynamic
Application collect and alert exactly as before.

1. **Install PowerPack v0.12** ([Step 1](#step-1-import-the-powerpack)), on SL1 12.3
   as on 12.5.
2. **Check the root device.** A root device made by the card after the install carries
   **Synth Monitor: Endpoint Discovery** with the others. On a root device made earlier, or
   made by hand on 12.3, open its **Collections** tab and, if *Endpoint Discovery* is not
   there, align it with the same credential.
3. Wait up to two discovery cycles of 15 minutes: *Synth Monitor: Endpoint Discovery* on
   the root device makes the Endpoints container, and *Synth Monitor: Endpoint Devices* on
   it makes the endpoint devices on the next cycle. **Run Now** on either shows what it
   would make, but is a simulation and creates nothing. A monitor with no endpoint yet lists none: the first appears once a
   scheduled run or Run now of a test reaches an `https` host, or an Admin adds one.

Discovery creates **one component device per endpoint**, under the Endpoints container
(directly under the root with v0.10), of class *Synthetic Monitor | Endpoint*, named **host first**:
`<host>:<port>`, with `/<protocol>` for a STARTTLS endpoint (`mail.example.com:587/smtp`).
Its unique identifier is the endpoint's Skylar One name, the same with an `endpoint:`
prefix (`endpoint:mail.example.com:587/smtp`), which never changes. A device discovered by a
monitor before v0.28.1 is named with the prefix; it keeps collecting, and you can rename it
host first (or turn its Preserve Hostname off to let discovery rename it). *Synth Monitor: Endpoint* asks the monitor for its
own endpoint by the device's name every five minutes and collects:

| Metric | Type | Notes |
|---|---|---|
| **Days Remaining** | Gauge, days | Until the first certificate in the chain to expire, leaf or intermediate. Negative once expired; `-1` before a first check |
| **Lifetime Left (%)** | Gauge, percent | That certificate's validity still to run |
| **Days Since Change** | Gauge, days | Since the certificate last changed; 0 just after a renewal |
| **Lookup Time (ms)** | Gauge, ms | The main DNS lookup |
| **Minutes Since Check**, **Check Interval (min)** | Gauges | So SL1 can tell when the endpoint has stopped being checked |
| **Tests Using** | Gauge, count | Tests that reached it in the last 7 days; never their names |
| **Ignores HTTPS Errors** | Gauge | `1` when one of those tests ignores HTTPS errors there |
| **Certificate State**, **Certificate Detail**, **Expiring Certificate**, **Issuer**, **Fingerprint**, **DNS State** | Labels | The states are in the [reference](../reference/endpoint-checks.md#certificate-states). *Certificate Detail* says why a handshake failed, `none` otherwise |

No resolved address, CNAME, test name, location or resolver is sent: the endpoint feed
answers a polling token, and anyone at all while the monitor does not require API tokens,
as the test results and SLO feeds do.

**The endpoint events:**

| Policy | Severity | Raised when | Clears when |
|---|---|---|---|
| **Synth endpoint: certificate expiring (Minor)** | Minor | 30 days or fewer **and** 33% of the lifetime or less remain | *certificate expiry back to normal* |
| **Synth endpoint: certificate expiring (Major)** | Major | 14 days or fewer **and** 20% or less | *certificate expiry back to normal*. Clears the Minor |
| **Synth endpoint: certificate expiring (Critical)** | Critical | 7 days or fewer, whatever the lifetime | *certificate expiry back to normal*. Clears the Minor and Major |
| **Synth endpoint: certificate problem** | Critical | The certificate failed its check: expired, not yet valid, an incomplete or expired chain, a name mismatch, an untrusted or unaccepted self-signed certificate, or a failed handshake | *certificate problem cleared*: the state is `ok` or `accepted` |
| **Synth endpoint: name not found** | Critical | The name does not exist or has no address records (`nxdomain`, `no_answer`) | *name found again*: it resolves, through a backup resolver included |
| **Synth endpoint: DNS lookup failing** | Major | The main lookup failed: a backup resolver answered (`resolver_fault`), or none did (`servfail`, `timeout`) | *DNS lookup recovered* |
| **Synth endpoint: DNS lookup slow** | Minor | An answered lookup took 500 ms or more | *DNS lookup fast again* |
| **Synth endpoint: not being checked** | Major | No check for more than three of its intervals | *being checked again* |

Every expiry and slow-lookup figure is an SL1 threshold on *Synth Monitor: Endpoint*, so
each endpoint device can be tuned on its **Thresholds** page: *Minor expiry days* (30),
*Minor lifetime percent* (33), *Major expiry days* (14), *Major lifetime percent* (20),
*Critical expiry days* (7), *Slow lookup ms* (500) and *Missed intervals* (3). Asking for
days **and** lifetime lets one rule fit a 90-day certificate and a five-year one. No expiry
event fires before a first check, and a renewal clears the expiry events by itself. The
expiry messages quote the default figures, so a deployment that changes a threshold edits
the message too.

**What each event means for you:**

- **certificate expiring**: renew the certificate named on the endpoint's page (leaf or
  intermediate) before it lapses.
- **certificate problem**: open the endpoint's page on the monitor and read the state and
  the chain as served. An incomplete chain means the server must send its intermediate.
  An internal certificate reads untrusted or self-signed until an Admin adds its CA or
  accepts it there.
- **name not found**: the name is gone from DNS, as seen from the monitor's resolver.
- **DNS lookup failing**: the monitor's main resolver is failing. With
  `resolver_fault` a backup still answers, so the name is fine and the resolver is the
  fault; with `servfail` or `timeout` none answered.
- **not being checked**: the monitor, or on a control plane the worker at that location,
  has stopped checking it. The device's other figures stay those of its last check.

A failing test on the same host raises its own event on its test device. The monitor does
no correlation: both events are raised, and they clear independently. Alerts are
evaluated on scheduled polls only, as for every other device. From v0.12 every message
ends with a link to the endpoint's page on the monitor, when `SYNTH_PUBLIC_URL` is set.
With v0.10 the messages carry no link: they point at the monitor's **Endpoints** page,
where the endpoint is found by its name.

**How the devices follow the endpoints.** A new endpoint gets its device at the next
discovery cycle. A found endpoint that no test has reached for 7 days retires, and an
endpoint an Admin removes is deleted; either way it leaves the list and its device is
vanished and purged under SL1's *Component Vanish Timeout* and *Component Purge Timeout*
(System › Settings › Thresholds), as a deleted test's is
([Step 4](#step-4-check-the-test-devices)). **SL1 ships both at 0, which means never**, so
until someone sets them every retired endpoint's device stays, collecting nothing. Set them
before installing the PowerPack on a monitor whose tests reach many short-lived hosts. A
retired endpoint that a test reaches again comes back under the same name and gets its
device back if it has not been purged.

## More than one monitor

Monitors in different places can feed one SL1:

- **One credential per monitor**, each pointing at its own monitor and carrying that
  monitor's own API token.
- **With discovery, one root device per monitor.** Each test device sits under its own
  monitor's root, so two monitors can each have a test of the same name.
- **Connecting by group, group names unique across monitors.** A device's name selects its group, so two
  monitors cannot both use `checkout` and still be told apart. Include the location in the
  group: `checkout-east`, `checkout-west`, and name the devices *Checkout East*,
  *Checkout West*.
- **Connecting by group, one tester device per monitor.**
- In services, one Device Service per device, rolled up as suits you, for example an IT
  Service per application spanning all locations.

## The device tree

PowerPack **v0.12** arranges a monitor's devices into a tree. Before it every test, SLO and
endpoint device hung directly under the root, which is hard to read at a dozen tests and
gets longer with every location a test is added to. The tree needs every monitor the SL1
polls on schema 34 (monitor v0.29.0 or later). Its Dynamic Applications are listed in
[Chapter 8](08-reference.md#powerpack-v012-the-device-tree) and defined in the `sl1-*.yml`
files beside this manual. It was proven on SL1 12.3.1 and 12.5.5 against stand-in
monitors serving the monitor's own schema 33 and 34 answers
([Known limitations](#known-limitations)).

On a control plane, with sample names:

```mermaid
flowchart TB
  root[Root: the monitor] --> T[Tests]
  root --> S[SLOs]
  root --> E[Endpoints]
  root --> W[Workers]
  T --> A1[Shop]
  T --> A2[Loan Origination]
  T --> U[Undeclared]
  A1 --> L1[Ashburn / DMZ]
  A1 --> L2[Ashburn / Internal]
  L1 --> t1[Checkout]
  L2 --> t2[Checkout @ Ashburn / Internal]
  A2 --> L3[Ashburn / DMZ]
  L3 --> t3[Apply for loan]
  U --> L4[London]
  L4 --> t4[Status page]
  S --> s1[Checkout journey]
  E --> e1[shop.example.com:443]
  W --> w1[Ashburn / DMZ worker 7]
```

| Level | Device class | Named | Made by | Carries |
|---|---|---|---|---|
| Root | *Synthetic Monitor \| Monitor* | as you name it | the card, or by hand | *Monitor Health*, which still reports every test, and the root discovery applications |
| Container | *Synthetic Monitor \| Container* | Tests, SLOs, Endpoints, and Workers on a control plane | *Discovery*, *SLO Discovery*, *Endpoint Discovery* and *Workers*, one each, on the root | the discovery application for the level below |
| Application | *Synthetic Monitor \| Application* | the Application, or Undeclared | *Applications*, on Tests | *Application Locations* |
| Location | *Synthetic Monitor \| Location* | the location, `geo` or `geo / network` | *Application Locations*, on each Application | *Location Discovery* |
| Test | *Synthetic Monitor \| Test* | the test, or `<test> @ <location>` | *Location Discovery*, on each location | *Steps* and *Transactions* |
| SLO | *Synthetic Monitor \| SLO* | the SLO | *SLO Devices*, on SLOs | *SLO* |
| Endpoint | *Synthetic Monitor \| Endpoint* | host first | *Endpoint Devices*, on Endpoints | *Endpoint* |
| Worker | *Synthetic Monitor \| Worker* | `<location> worker <id>` | *Worker Discovery*, on Workers | *Worker Health* |

Every application named here is *Synth Monitor: …* in SL1. Container, Application and
location devices only organise the tree: they collect nothing and raise no event. Steps are
never devices; a test is always the bottom of the tree. The test, SLO and endpoint devices
collect and alert exactly as they do in the flat tree.

### Applications

Under Tests, tests are arranged by the application they test. **Applications** are a list
Operators and Admins keep on the monitor's **Applications** page (Organise › Applications),
in both roles: create, rename, delete, and move tests between Applications several at a
time, with each Application's test count. An Operator deletes only an Application with no
tests; an Admin can delete one that still has tests, which moves them to *Undeclared*. Each
test has at most one, which an Operator or Admin picks there or in the header of the test's
page (**Application › Edit**); every tier sees it there. A test's
groups are separate and unchanged: they keep their jobs, group devices included.

- **A test with no Application** sits under an Application device named **Undeclared**. A
  new test starts there: adding a test does not choose one. No Application can be named
  Undeclared.
- **Only Applications that a test has** get a device.
- **Names** must work as a device name: at most 128 characters and none of `&`, `#`, `%`
  or `+`. Two Applications cannot share a name, ignoring case.
- **Giving a test another Application** moves its device under that Application, with its
  id and history.
- **Renaming an Application** renames its device (see
  [Renames and Preserve Hostname](#renames-and-preserve-hostname)) and moves no test. An
  Application device asks the monitor for its locations by its own unique identifier, not
  its name, so a device that keeps the old name keeps listing its own locations, even
  after another Application is given that old name.
- **Deleting an Application** moves its tests under Undeclared, with their history. The
  page asks first, naming how many tests move.

The upgrade to schema 34 makes a first list from the tests' groups
([Chapter 6](06-operating.md#upgrading)).

### Locations

Under each Application there is one device per location where at least one of its tests
runs, named as the monitor names the location. One location under two Applications is two
devices, each holding only its own Application's tests: *Ashburn / DMZ* under Shop and
*Ashburn / DMZ* under Loan Origination. A location device asks the monitor for its tests by
its own unique identifier rather than its name, which is how it keeps the plain location
name.

**On an all-in-one monitor** every test runs from one location, so each Application has one
location device. It is called **This monitor** until an Admin names it on the Workers &
locations page (**Location**, shown on an all-in-one monitor only), for example *Ashburn / DMZ*. The
name follows the rules for location names: at most 64 characters, none of `&`, `#`, `%` or
`+`. Leave it empty to go back to This monitor. A new name renames the devices, with
Preserve Hostname off, and they keep collecting.

**On a control plane** each location is named on the Workers & locations page's location list
([Scaling out](scaling.md#locations)). A test sits under its home location, and each
location added to it puts its `<test> @ <location>` device under that location
([A test at more than one location](#a-test-at-more-than-one-location)). A test whose home
location is not known yet (no location label and no default location, as just after a
conversion) sits under a location device named This monitor, and moves once it is known,
keeping its id.

### Workers

On a control plane, the Workers container holds one device per enrolled worker that is not
revoked, side by side. Each is named from the location it serves and its id on the monitor,
`Ashburn / DMZ worker 7`, or `worker 7` for a worker enrolled with no location; never the
worker's own name. **Synth Monitor: Worker Health**, a configuration application, collects
every five minutes:

| Value | Notes |
|---|---|
| **Last Seen** | When the worker last synced with the control plane. Blank if it never has |
| **Seconds Since Last Seen** | Context, as *Seconds Since Last Run* is for a test |
| **Reported Cap** | The most tests it runs at once. Blank from a worker on an earlier release |
| **Reported Version** | The build it runs; compare it with the control plane's on `/api/health`. Blank from a worker on an earlier release |

It raises no event: a quiet worker's tests already raise *test stale* on the root. A worker
device is never the parent of a test, because tests move between workers by themselves.
Renaming its location renames the device. An all-in-one monitor has no Workers container.

### How many devices

Every container, Application and location device counts as a licensed device, as every
test, SLO, endpoint and worker device does. Beside the devices the flat tree has, v0.12
adds:

- **3 containers** on an all-in-one monitor, **4** on a control plane;
- **one per Application** that a test has, Undeclared included;
- **one per Application and location**: a location appears once under each Application
  that runs a test there;
- **one per worker**, on a control plane.

For example, a control plane with 3 workers and 40 tests in 5 Applications, each
Application running tests from 2 locations, adds 4 + 5 + 10 + 3 = 22 devices.

### Renames and Preserve Hostname

SL1 turns **Preserve Hostname** on for every device discovery creates, and while it is on
SL1 keeps the device's name whatever discovery reports. So a rename on the monitor reaches
a device only once its Preserve Hostname is off: renaming an Application, a location (each
of its location devices and its workers' devices) or the all-in-one location name, as for
renaming a test ([Renaming a test](#renaming-a-test)). Turn it off on the devices concerned,
in each device's properties, before renaming, and the next discovery renames each device
in place. With Preserve Hostname on, the default, a device keeps its old name and keeps
collecting, because it asks the monitor by its unique identifier, not its name.

### Devices left behind

A test given another Application moves under it with its history. Deleting an
Application sends its tests to Undeclared, each with its history. Either, or moving the
last of an Application's tests away from a location, leaves an Application or location
device with nothing under it. It is no longer discovered, and SL1 removes it under its *Component
Vanish Timeout* and *Component Purge Timeout* (System › Settings › Thresholds). **SL1 ships
both at 0, which means never**: until someone sets them, the empty device stays, still
licensed, as a deleted test's does ([Step 4](#step-4-check-the-test-devices)).

### Moving to v0.12 from the flat tree

Installing v0.12 over an earlier PowerPack keeps every Dynamic Application's id, every
alignment and the history collected so far. This was proven over v0.10 on SL1 12.5.5 and
over the unreleased v0.11 content on 12.3. The three discovery applications already on the
root are changed in place and keep their GUIDs, so nothing needs unaligning: *Discovery*
now makes the Tests container, *SLO Discovery* the SLOs container and *Endpoint Discovery*
the Endpoints container, and new applications one level down list the devices they listed
before.

On the first discovery after the install, every existing test, SLO and endpoint device
moves once under its new parent, keeping its device id, its unique identifier and its
history; a `<test> @ <location>` device that an earlier PowerPack made under the root moves
the same way. The lab proved, on 12.3.1 and 12.5.5:

- **No duplicates**, and no device is left at the root.
- **Open events stay open** on a moved device, and clear normally.
- **A Business Service** that holds a moved device keeps it.

1. **Upgrade every monitor this SL1 polls to schema 34 first.** `/api/health` shows
   `schema_version`. Earlier PowerPacks keep collecting a schema 34 monitor unchanged, so
   upgrading the monitors first is safe. Against a monitor still below schema 34, v0.12
   creates nothing new: its existing devices stay where they are and keep collecting, but
   a new test, SLO or endpoint gets no device until the monitor is upgraded. After the
   upgrade its devices move into the tree with their ids.
2. **Check the purge timeout.** With a short *Component Vanish Timeout*, the moving devices
   are briefly marked vanished and come back within about 15 seconds with the same ids.
   Nothing is deleted unless the *Component Purge Timeout* is short too: a site that set a
   short purge timeout raises it until the move is done. At SL1's defaults (both 0)
   nothing is vanished or removed.
3. **Install v0.12 over the installed PowerPack** ([Step 1](#step-1-import-the-powerpack)).
   Do not delete the old PowerPack first: deleting and reinstalling loses the history
   collected before the delete, as it did for v0.10, and the devices of a root whose
   monitor is still below schema 34 must then be re-aligned by hand.
4. **On a control plane, align Synth Monitor: Workers** on the root, once, with the root's
   credential. The card aligns it on a root it makes; a root made before v0.12 needs it by
   hand. On an all-in-one monitor it makes nothing.
5. **Wait for the scheduled discovery.** The containers appear on the first cycle and each
   level below on the next, so the tree is complete after up to four cycles of 15 minutes.
   **Run Now** shows what a level would make, and any error, but is a simulation: it moves
   and creates nothing.

A test device keeps the *Steps* and *Transactions* it was aligned, and keeps its name, so
services that select it by name still find it.

## A test at more than one location

On a control plane with workers, an Admin can run one test from several locations, for
example from inside your network and from outside it
([Scaling out](scaling.md#is-it-the-application-or-our-network-path)). Skylar One then
has a device per location, so a failure at one location raises its event on that
location's device, and the event says where else the test passes. A test at one location,
and every test on an all-in-one monitor, is unchanged.

**The devices:**

- **The test's existing device stands for its home location**, the location the test ran
  from before it gained another. It keeps its name, its identity and its history, and it
  collects the home location's results only. Adding a location never changes its past
  figures.
- **Each added location gets a device named `<test> @ <location>`**, such as
  *Checkout @ London / Outside*, which collects that location's results and raises its own
  events, with the same Dynamic Applications and policies as any test device. Its step
  indexes end with the location's key, so they never clash with the home's.
- **Each failing location raises its own event.** When the test fails from both locations,
  both devices raise one; the monitor does not merge them. Correlate them in Skylar One.
- **A group device** shows each location of a test as its own rows.
- **Monitor Health** on the root has a row per location, so a lost worker at one location
  reads *stale* on that location's row while the test passes from the other.

**The event text.** For a test at more than one location, the *transaction failed* event
names where it failed and what the other locations' runs from the same scheduled slot did:

```text
Checkout @ Londo... - dns ERR_NAME_NOT_RESOLVED - passes from London / Inside - https://<monitor>/ui/t/12?location=loc-1%2Fnet-3
```

Skylar One cuts event text at 128 characters, so the monitor fits it inside that: the
step and the host are left out first, then the test name is cut, and the cause, the
comparison and the link stay whole. The device name says which test it is. The home
device's text says `from <home location>` after the test name. The comparison
reads *passes from*, *also fails from*, *could not test from* (the monitor itself failed
there) or *no result from* (no run there within one of the test's intervals). A location
whose run has not arrived yet is left out, so the message changes once, a few seconds
later, when it arrives. It is recorded with the failed run, so it describes that moment,
never the state when someone reads it. The link opens that location's newest failure.

**Removing a location.** Its device stops collecting and keeps its history; it leaves SL1
under the component vanish timeouts like a deleted test's. **Removing the home location**
keeps its device discovered and collecting nothing, so its history is never vanished or
purged; no other location's device takes it over, and adding the location back revives
it.

**Names.** `<test> @ <location>` must work as a device name: the monitor refuses to add a
location when that name would be over 128 characters, and location names may not contain
`&`, `#`, `%` or `+`. The Skylar One page lists older location names that do. Skylar One's
lookup tries group and test names before a location's device, ignoring punctuation and
case, so `Checkout @ Paris` would collect a group `checkout-paris` or a test
`Checkout Paris` instead. Adding the location, renaming it and renaming the test refuse
that; a group or test created later that takes a device's name is listed on the
Skylar One page as *SL1 location devices answered by another name*. Renaming a
location or the test changes the device name as a test rename does
([Renaming a test](#renaming-a-test)), and a device that keeps its old name keeps
collecting.

**The location level.** With PowerPack v0.12 each location's devices sit under a location
device ([The device tree](#the-device-tree)): the test's own device under its home
location, and each `<test> @ <location>` device under that location. Until v0.12 is
installed, PowerPack v0.10 makes each `<test> @ <location>` device directly under the root,
beside the test's own device, and it collects the right location's results.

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
   one, each collects its steps, and the monitor's Skylar One page has no *SL1 device
   names* warning.
4. **Delete the old group devices and the *Synthetic Tester* device.** Until you do, each
   failing test alerts twice, once on its group device and once on its test device, and a
   stale test is reported by both the tester and the root device. If a Business Service
   selects the old devices, point it at the new ones first.

## Moving an existing monitor to API tokens

A monitor upgraded from a release before API tokens still answers Skylar One's polls
without a token, as it always did. Its Skylar One page reads *Skylar One API: open* until
an Admin requires tokens. Move in this order, and collection never stops:

1. **Create a token.** On the monitor's Access page, create a **Skylar One polling**
   token, as in [Step 2](#step-2-point-a-credential-at-the-monitor), and copy it.
2. **Put it in the credential.** In Skylar One, edit the credential aligned to the
   monitor's devices: set **Username** to any text (not blank) and **Password** to the
   token. Every device using that credential sends the token from its next poll. If the
   monitor's devices use more than one credential, edit each of them, and if more than one
   Skylar One polls this monitor, give each its own token.
3. **Check that it arrives.** Wait for a polling cycle, five minutes for the Steps
   application and fifteen for discovery. On the Access page, under **API tokens**, the
   token's *Last used* shows a time, and the count of calls answered without a token stops
   growing. If the count keeps growing, something still polls without a token; the
   *Skylar One API* row on the Skylar One page names the address the last one came from. A credential with a blank
   username is the usual cause.
4. **Require API tokens.** Press **Require API tokens** on the Access page. The
   confirmation says how many calls were answered without a token since the monitor
   started, and whatever made them is refused from its next call. The change is recorded
   in the account history.
5. **Check the refusals.** After the next polling cycle, *Refused calls* should hold
   nothing from your collectors. Skylar One raises no event for a refused poll, so this
   list, not Skylar One's events, is where a missed credential shows.

To undo it, press **Stop requiring API tokens**. The five routes then answer anyone who can
reach the monitor again.

## Renaming a test

An Admin renames a test from its page (**Rename**, in its header) or with
`PATCH /api/tests/<name>/name`. The test keeps its history, schedule, SLOs, values and
step thresholds. What SL1 sees depends on the PowerPack:

- **SL1 keeps collecting through the rename, on any PowerPack.** The test's step indexes
  do not change: they are built from a key fixed when the test was created (its name, for
  a test that existed before this release), never from its current name. The old name
  keeps reaching the test, so a device still named after it keeps collecting the same
  rows.
- **With PowerPack v0.10 or later, the device is renamed in place.** Discovery identifies each
  test device by that fixed key (`test_key` in the monitor's test list), so after a rename
  it finds the same device under a new name and SL1 renames it: the same device, with
  its collected history. This needs the device's **Preserve Hostname**
  setting to be off. It is a device property in SL1; when it is on, SL1 keeps the device's
  name whatever discovery reports. **SL1 turns it on for every device discovery creates**,
  so turn it off on a test's device, in the device's properties, before renaming the test.
- **With an earlier PowerPack, a rename makes a second device.** Discovery identifies a
  device by the test's name, so it creates a device under the new name and stops seeing the
  old one, which SL1 then vanishes under its component timeouts. Install PowerPack v0.10
  or later before renaming tests.

**Existing devices keep their identity.** For every test that existed before the
release that made tests renameable, its key is its name, so existing devices keep their
identity and nothing is re-created. PowerPack v0.10 reads a monitor from before that
release exactly as a current one, so v0.10 could go on before the monitor was upgraded.
**v0.12 cannot:** upgrade every monitor to schema 34 first
([Moving to v0.12 from the flat tree](#moving-to-v012-from-the-flat-tree)).

**If the device keeps its old name.** When SL1 still asks for a test by an old name more
than two hours after the rename, the test's **Skylar One** tab says *Skylar One still polls
this test as* the old name: its device was not renamed, because Preserve Hostname is
on or the PowerPack predates the key. Turn Preserve Hostname off, or install PowerPack
v0.12; the next discovery then renames the device.

**Reusing an old name.** An old name reaches its renamed test only until another test
takes it. From then on, a device still named after it collects the new test instead. The
monitor warns whoever creates or renames a test onto a name SL1 asked for, as an old name,
in the last day. Rename the device first, or choose another name.

## Troubleshooting

On a monitor that requires API tokens, the `curl` checks below need the token too, sent as
Skylar One sends it: add `-u skylar:<token>`. Only `/api/health` answers without one.

| Symptom | Likely cause | Check |
|---|---|---|
| Collection stopped, and Skylar One raised **no event** | The monitor refuses the polls: the credential carries no token, or its token was revoked or has expired. A refused poll raises no event | The monitor's **Access** page, under **API tokens**: *Refused calls* shows the reason and the address. *No token* from a collector means the credential sends nothing: set its username. *Token not recognised* means the password is not the token as shown: create another |
| A token is in the credential, but the Skylar One page still counts calls **answered without a token** | The credential's **Username** is blank, so Skylar One sends no credential | Set the username to any text ([Step 2](#step-2-point-a-credential-at-the-monitor)) |
| *Refused calls* reads *Outside the token's reach* | A **Skylar One polling** token is used for a route Skylar One does not poll, such as a script reading run history | Give that caller its own **Read** token |
| Run Now: connection refused or timeout | Collector cannot reach the monitor on 443 | From the collector: `curl -k https://<monitor>/api/health`. Firewall or security group |
| No test devices under the root device | Discovery has not run on its schedule yet (each level of the tree takes one 15-minute cycle), or cannot reach the monitor | **Run Now** on *Synth Monitor: Discovery* on the root device shows any error, but is a simulation and creates no device. From the collector: `curl -k https://<monitor>/api/monitor/status` lists every test |
| Run Now succeeds but collects **no indexes** | The device name matches no group or test, the test is disabled, or it has not run yet | `curl -k "https://<monitor>/api/results/latest?group=<device name>"`. An empty `steps` list means a wrong name, a disabled test, or no runs. The Skylar One page's *SL1 device names* row lists names that cannot work |
| A renamed test has **two devices** | The installed PowerPack identifies devices by name | Install PowerPack v0.12 ([Renaming a test](#renaming-a-test)), then delete the device under the old name |
| A renamed test's device keeps its **old name** | Preserve Hostname is on for the device, or the PowerPack predates the test key | The test's **Skylar One** tab. Turn Preserve Hostname off (SL1 turns it on for discovered devices); the next discovery renames the device |
| A test device collects **other tests' steps** | The test is named after a group that holds other tests, and the group wins | Rename the test or the group. The Skylar One page lists the clash |
| Two groups normalise to the same name (e.g. `a-b` and `a_b`) | The monitor refuses to guess | Rename one group, or name the device exactly after one of them |
| Run Now shows a failure, but **no event** after two failures | Run Now is a simulation: it stores nothing and evaluates no alert | Wait for the scheduled poll on the five-minute boundary |
| Event raised, but the message has **no link** | `SYNTH_PUBLIC_URL` not set | Set it and recreate the monitor. The Skylar One page's *Event links* row shows whether it is in effect |
| Chart legends show numbers instead of step names | Dynamic Application objects edited or removed | Reinstall the PowerPack's Dynamic Application, or confirm the *Step Name* label object exists in the same group as *Duration* |
| *Skylar One Edge*'s SL1 endpoint reads **Self-signed** or **Untrusted** | The SL1 has a lab, appliance or private-CA certificate | If the endpoint is not on the Endpoints page at all, see the next row but one. On the endpoint's page, an Admin presses **Accept this certificate**, or adds the CA under **Endpoint settings** on the Endpoints page. Edge itself checks only the origin and the login page |
| No endpoint devices under the root device | PowerPack v0.10 or later not installed, *Endpoint Discovery* not aligned on the root, or no endpoint exists | The root device's **Collections** tab. From the collector: `curl -k https://<monitor>/api/endpoints/latest` lists every endpoint |
| An endpoint device collects nothing | The endpoint retired or was removed, or the device was renamed | `curl -k "https://<monitor>/api/endpoints/latest?endpoint=<device name>"`. The name must be the endpoint's |
| A test's own host is **not on the Endpoints page** | The test takes its URL from a value it declares (`SL1_URL` for the Skylar One starters). The monitor never records a host that contains a declared value, in case the value is a secret, and the run's output says *Dropped … host(s)* | Add the host on the Endpoints page (**Add endpoint**, port 443, TLS) |
| An endpoint is missing from SL1 but on the Endpoints page | Its name is over 128 characters | The *Endpoint checks* row on the Workers & locations page names it. Add the host by a shorter name |
| *Skylar One Journey* fails at *Log in* with the right password; the screenshot reads "Maximum failed login attempts have been reached" | SL1 has locked out the monitor's address after repeated failed logins | An SL1 administrator clears it in the classic UI: **System › Monitor › Access Logs › Lockouts**. Then **Run now** |
| Services show empty right after creation | First scheduled service processing has not run | Wait about ten minutes |
| No SLO devices under the root device | PowerPack v0.9 or later not installed, *SLO Discovery* not aligned on the root, or no SLO exists | The root device's **Collections** tab. From the collector: `curl -k https://<monitor>/api/slos/latest` lists every SLO |
| An SLO device collects nothing | The SLO was deleted, or the device was renamed | `curl -k "https://<monitor>/api/slos/latest?slo=<device name>"`. The name must match the SLO's exactly |
| A test at two locations has **one device** in SL1 | Discovery has not run on its schedule since the location was added, or the location is unplaceable | Wait for the next scheduled *Synth Monitor: Discovery* (with v0.12, *Synth Monitor: Location Discovery* on the location's device); its **Run Now** output shows whether the new device will be made. The test's **Locations** panel in the monitor shows whether each location has a worker |
| After installing v0.12, **no Tests, SLOs or Endpoints container** under a root | The monitor is below schema 34 | `curl -k https://<monitor>/api/health` shows `schema_version`. Upgrade the monitor; the containers appear at the next discovery cycle |
| Devices show as **vanished** just after installing v0.12 | The site set a short *Component Vanish Timeout*, and the devices are moving into the tree | Nothing: they come back within about 15 seconds with the same ids. Nothing is deleted unless the *Component Purge Timeout* is short too ([Moving to v0.12](#moving-to-v012-from-the-flat-tree)) |
| No **Workers** container on a control plane | *Synth Monitor: Workers* is not aligned on a root made before v0.12 | The root device's **Collections** tab: align it with the root's credential |
| An Application, location or worker device keeps its **old name** | Its Preserve Hostname is on | Turn it off in the device's properties; the next discovery renames it ([Renames and Preserve Hostname](#renames-and-preserve-hostname)) |
| **Empty** Application or location devices | A test moved to another Application, or an Application was deleted, and the vanish timeouts are 0 | [Devices left behind](#devices-left-behind) |
| A `<test> @ <location>` device collects nothing | The location was removed from the test, or the device was renamed | `curl -k "https://<monitor>/api/results/latest?group=<device name>"`. The test's **Locations** panel lists where it runs |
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

- **Endpoint Discovery and Endpoint, and the test key** (v0.10, built on SL1 12.3.1):
  endpoint discovery made one device per endpoint, including a STARTTLS endpoint and one
  not yet checked. Every endpoint event raised and cleared on schedule on 12.3 and 12.5.5:
  the three expiry bands, each clearing the one below, the certificate problem, the name
  that does not resolve, DNS failing and slow, and not being checked; an endpoint not yet
  checked raised nothing. The figures came from payloads made by the monitor's own routes,
  served to SL1 in sequence, not from a live certificate or DNS fault. A renamed test kept
  its device on both, and SL1 renamed it in place once Preserve Hostname was off. The
  delete-and-reinstall proof was repeated on 12.3 from the exported file; on 12.5.5 the
  same file installed over v0.9 in place, keeping every application and alignment, and
  corrected the four SLO policies' write-ups, which in v0.9 carried the Transactions text. Definitions:
  [`sl1-endpoint-discovery-app.yml`](../sl1-endpoint-discovery-app.yml) and
  [`sl1-endpoint-app.yml`](../sl1-endpoint-app.yml).

- **The device tree** (v0.12, built on SL1 12.3): proven on 12.3.1 and 12.5.5 against
  stand-in monitors serving the monitor's own schema 33 and 34 answers, not a live
  monitor. Installed over v0.10 on 12.5.5, and over the unreleased v0.11 content on 12.3,
  it kept every application id, alignment and the collected history. On the first
  discovery every existing test, SLO and endpoint device moved once under its new parent,
  keeping its device id, unique identifier and history, with no duplicate and nothing
  left at the root; open events stayed open and cleared normally, and a Business Service
  holding a moved device kept it. With a short *Component Vanish Timeout* the moving
  devices were briefly vanished and came back within about 15 seconds with the same ids.
  Renaming an Application, a location, a worker or the all-in-one location name renamed
  the device in place with Preserve Hostname off, and with it on the device kept its old
  name and kept collecting. A test moved to another Application moved with its history,
  and deleting an Application sent its tests to Undeclared. Against a monitor below schema
  34, v0.12 created nothing new and left the flat devices collecting; once that monitor
  was on schema 34, its devices moved with their ids. Deleting and reinstalling the
  PowerPack, rather than installing over it, lost the history collected before the delete,
  as with v0.10, and the devices of a root whose monitor was below schema 34 then had to
  be re-aligned by hand. Definitions: the `sl1-*.yml` files listed in
  [Chapter 8](08-reference.md#powerpack-v012-the-device-tree).

**On SL1 12.3 the Synthetic Monitor card does not appear under Add Devices.** That page
shows only the first 10 card groups, 12.3 ships 10, and this one sorts after them. The
card is installed (the PowerPack editor lists it) and appears on 12.5. Until then, make the
root device by hand as described under [If the card is not offered](#step-3-discover-the-monitor).

What is still unproven:

- **The device tree against a live monitor.** v0.12 was proven against stand-in monitors
  serving the monitor's own answers, not against a running monitor. What its new devices
  create in a ServiceNow CMDB is also unproven. See [The device tree](#the-device-tree).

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
