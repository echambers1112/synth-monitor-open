# 4. Connecting Skylar One

By the end of this chapter SL1 is collecting every step, raising and clearing events,
showing the *Synthetic Monitoring* dashboard, and placing the checks in a Business Service.
Allow about 30 minutes. Most of that is waiting for SL1's five-minute polls.

If you followed [Chapter 0](00-getting-started.md), Steps 1 to 4 and 7 are already done:
continue at [Step 5](#step-5-the-business-service). Its service template expects a
**Skylar One Edge** device, so register Edge and create its device first if you skipped it.

```mermaid
flowchart LR
  A[1. Import the<br/>PowerPack] --> B[2. Credential<br/>pointing at the monitor]
  B --> C[3. One virtual device<br/>per test group]
  C --> D[4. One tester<br/>device]
  D --> E[5. Business Service<br/>from the template]
  E --> F[6. Dashboard]
  F --> G[7. Prove it:<br/>force a failure]
```

## Before you start

- [ ] The monitor is running and its starter tests pass ([Chapter 3](03-installing-the-monitor.md)).
- [ ] `SYNTH_PUBLIC_URL` is set, so events carry a link to the failure.
- [ ] The SL1 Data Collector that will poll the monitor can reach it on **TCP 443**.
      From the collector: `curl -k https://<monitor>/api/health`.
- [ ] You have SL1 12.5 or later, and an account that can install PowerPacks and create
      devices, credentials and services.
- [ ] You have the PowerPack file: `Synthetic_Monitor_Version-0_6.em7pp` (it comes with the release, and the release's `SHA256SUMS.txt` verifies it; see [`sl1/README.md`](../../sl1/README.md)).

## Step 1: Import the PowerPack

1. In SL1, open **System › Manage › PowerPacks**.
2. **Actions › Import PowerPack**, choose the `.em7pp` file, and confirm.
3. **Actions › Install PowerPack**, select **Synthetic Monitor** v0.6, and install.

This adds, ready to use:

| Item | Name |
|---|---|
| Dynamic Application | **Synth Monitor: Steps** (Snippet Performance, every 5 minutes) |
| Dynamic Application | **Synth Monitor: Monitor Health** (Snippet Configuration, every 5 minutes) |
| Event policies | **Synth: step failed** (Major) and **Synth: step recovered** (Healthy, clears it) · **Synth: step slow** (Minor) and **Synth: step back under threshold** (Healthy, clears it) · **Synth tester: test stale** (Major) and **Synth tester: test back on schedule** · **Synth tester: vault unreachable** (Major) and **Synth tester: vault reachable again** |
| Dashboard | **Synthetic Monitoring** |
| Service template | **Synthetic Monitor: Skylar One** |

Both Dynamic Applications run in the *Low-code Tools* execution environment, which the
PowerPack carries with it. That is why the file is about 19 MB.

PowerPack v0.7, in preparation, adds a third Dynamic Application, **Synth Monitor:
Transactions**, aligned to the same group devices. It reads the whole-run row of the same
payload and raises the transaction-level alerts described under [The events](#the-events).
Nothing installed from v0.6 changes, and v0.6 keeps collecting a monitor that sends the
new fields.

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

## Step 3: One virtual device per test group

Each **group** of tests becomes one SL1 virtual device, and its steps become that device's
collection indexes.

> **The device's name selects its group.** The Steps Dynamic Application asks the monitor
> for `?group=<the device's name>`. The monitor matches leniently: it ignores case and
> treats spaces and punctuation as hyphens. A device named **Skylar One Journey** therefore
> collects group `skylar-one-journey`. An exact group name works too. A name that matches
> no group collects nothing.

For each group (start with the starters you registered):

1. **Devices › Create Virtual Device** (classic UI: **Registry › Devices › Create Virtual
   Device**).
   - **Device Name:** the group, readable: `Skylar One Journey`
   - **Device Class:** a Virtual Device class. *Virtual Device / Content Verification* suits it.
   - **Organization / Collector:** as your site requires. The collector must reach the monitor.
2. On the new device's **Collections** tab, **Align Dynamic Application**:
   **Synth Monitor: Steps**, with the credential from Step 2.
3. **Run Now** on that Dynamic Application. The output should list one index per step,
   such as `skylar_one_journey__log_in`, plus `skylar_one_journey__whole_run`.

Repeat for **Skylar One Edge**.

What you will see on each device:

| Metric | Type | Notes |
|---|---|---|
| **Duration** | Gauge, seconds | Charted per step. The legend reads *Skylar One Journey > Log in* |
| **Status** | Gauge | `1` passed, `0` failed |
| **Consecutive Failures** | Gauge | Runs in a row the test has not passed |
| **Step Name**, **Event Text** | Labels | Used for chart legends and event messages |

## Step 4: The tester device

One device per monitor carries **tester health**: whether each test is running to schedule
and can reach its credentials.

1. **Create Virtual Device** named **Synthetic Tester** (or `Synthetic Tester - <monitor>`
   if you have several monitors).
2. Align **Synth Monitor: Monitor Health** with the **same credential**.
3. **Run Now**. The output lists every test the monitor owns, each with `Monitor State`
   (`ok`), `Monitor Detail` (`running_to_schedule`) and `Seconds Since Last Run`.

This device is not tied to a group: it always reports every test, so a mislabelled test
cannot drop out of view.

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
  IT --> D3["Synthetic Tester (Device Service)"]
```

Each Device Service selects its device **by name**, so the names from Steps 3 and 4 must
match: *Skylar One Edge*, *Skylar One Journey*, *Synthetic Tester*.

Health and availability appear after SL1's **first scheduled service processing**, about
ten minutes after creation. Until then the services can show as empty. That is normal, and
nothing needs fixing.

**For your own applications**, build the same shape by hand. Create a **Device Service**
per test group whose device search is the group's virtual device. Create an **IT Service**
for the application over those Device Services, plus the tester. Then create a **Business
Service** over the IT Services. Alternatively, edit the template-built services and add
Device Services as you add groups.

## Step 6: The dashboard

Open **Dashboards › Synthetic Monitoring**.

| Panel | Shows | How it finds its content |
|---|---|---|
| **Skylar One** | The Business Service's availability, health and risk | Service named *Skylar One* |
| **Synthetic Tester** | The tester's availability, health and risk | Service named *Synthetic Tester* |
| **Active synthetic events** | Every open event from a *Synth…* policy, worst first | Event policy name begins with `Synth` |
| **Synthetic checks** | Every device running the Steps Dynamic Application | Aligned to *Synth Monitor: Steps* |
| **Step duration (s)** | One line per step for the devices selected in *Synthetic checks*, over 24 hours | Follows the selection |

Three of the five panels find their content by pattern, so new groups appear without
editing. The two service tiles use fixed names. If you name your services differently,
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
   above it turn **Major**. The *Synthetic Tester* stays healthy, because the monitor
   itself is working.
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

### Tuning the slow-step threshold

**Slow step (s)** is a threshold on *Synth Monitor: Steps*. Its default of 10 seconds sits
above an ordinary run of every step we have measured, so it fires on genuine slowness. To
change it for one group, open that group's virtual device, go to **Thresholds**, and set
*Slow step (s)*. It applies to every step on that device: SL1 thresholds are per device,
not per step. A group with one step that is slow by design needs its own device threshold,
or that step in a separate group.

## More than one monitor

Monitors in different places can feed one SL1:

- **One credential per monitor**, each pointing at its own monitor.
- **Group names unique across monitors.** A device's name selects its group, so two
  monitors cannot both use `checkout` and still be told apart. Include the location in the
  group: `checkout-east`, `checkout-west`, and name the devices *Checkout East*,
  *Checkout West*.
- **One tester device per monitor.**
- In services, one Device Service per device, rolled up as suits you, for example an IT
  Service per application spanning all locations.

## Troubleshooting

| Symptom | Likely cause | Check |
|---|---|---|
| Run Now: connection refused or timeout | Collector cannot reach the monitor on 443 | From the collector: `curl -k https://<monitor>/api/health`. Firewall or security group |
| Run Now succeeds but collects **no indexes** | The device name matches no group, or the group has not run yet | `curl -k "https://<monitor>/api/results/latest?group=<device name>"`. An empty `steps` list means a wrong name or no runs |
| Two groups normalise to the same name (e.g. `a-b` and `a_b`) | The monitor refuses to guess | Rename one group, or name the device exactly after one of them |
| Data collects, but **no event** after two failures | You used Run Now, which does not evaluate alerts | Wait for the scheduled poll on the five-minute boundary |
| Event raised, but the message has **no link** | `SYNTH_PUBLIC_URL` not set | Set it and recreate the monitor. The Deployment page shows whether it is in effect |
| Chart legends show numbers instead of step names | Dynamic Application objects edited or removed | Reinstall the PowerPack's Dynamic Application, or confirm the *Step Name* label object exists in the same group as *Duration* |
| *Skylar One Edge* chain step fails on a lab SL1 | SL1 has a self-signed certificate | Set `SL1_ALLOW_SELF_SIGNED=true`, and add it to the test's `env_scope` if you registered it yourself |
| *Skylar One Journey* fails at *Log in* with the right password; the screenshot reads "Maximum failed login attempts have been reached" | SL1 has locked out the monitor's address after repeated failed logins | An SL1 administrator clears it in the classic UI: **System › Monitor › Access Logs › Lockouts**. Then **Run now** |
| Services show empty right after creation | First scheduled service processing has not run | Wait about ten minutes |
| Tester shows `stale` for every test | The monitor's scheduler stopped, or the container is restarting | The monitor's **Activity** page, and `docker compose logs monitor` |

## Known limitations in PowerPack v0.6

v0.6 was proven by deleting it from an SL1 12.5.5 system and reinstalling it from the
exported file. After the reinstall both Dynamic Applications collected, a forced failure
raised and cleared, a slow step raised and cleared, and the dashboard and service template
were present. What is still unproven:

- **A stopped monitor container** is expected to surface as an SL1 collection failure on
  every synthetic device. This has not yet been confirmed.
- **The vault alerts** (*vault unreachable* / *reachable again*) have not been raised on a
  live system, because the test deployment has no vault.
- **The service template was checked, not instantiated,** after the reinstall: its full
  tree came back intact. It was instantiated successfully on the system it was built on.
- **The virtual devices are a generic class.** A dedicated device class with automatic
  discovery is planned.
- **The Transactions application and its six alerts** (*Synth: transaction failed* /
  *recovered*, *Synth: Apdex below target* / *back on target*, *Synth: page vitals poor* /
  *recovered*) are defined for PowerPack
  v0.7 ([`sl1-transactions-app.yml`](../sl1-transactions-app.yml)) and have not yet been
  raised on a live SL1. The v0.7 lab run proves them, on a slowed target and a forced
  failure, before the PowerPack is exported.

**v0.5 is withdrawn.** It was built without an embedded licence, so SL1 refuses to install
it anywhere but the system it was built on (*License key is missing*). Use v0.6.
