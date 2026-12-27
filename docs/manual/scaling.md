# Scaling out: a control plane and workers

The rest of this manual describes one monitor on one server, which runs every test itself.
That is the right shape for most deployments: about 15 tests on 2 vCPU and 4 GB, more on a
larger server ([Capacity](06-operating.md#capacity)). This chapter is for the deployment
that outgrows one server, or needs to test from several places under one web UI.

A split deployment has a **control plane**, which keeps the web UI, sign-in, test
definitions, history and everything SL1 polls, and runs no test; and **workers**, which run
the tests and send their results to it. SL1 polls only the control plane, so its devices,
Dynamic Applications and alerts are the same as for a single monitor. The configuration
variables are in [Chapter 8](08-reference.md#control-plane-and-workers).


Workers also let one test run from more than one place. To tell a broken application from
a broken network path, run it from inside your network and from outside: see
[Is it the application, or our network path?](#is-it-the-application-or-our-network-path).

## The three roles

One image serves all three. `SYNTH_ROLE` chooses which one a container is:

| `SYNTH_ROLE` | What the container does |
|---|---|
| unset, empty or `all-in-one` | The monitor as it has always been: UI, scheduler and tests in one container |
| `control-plane` | UI, sign-in, definitions, history, the SL1 endpoints and the worker API. It runs no test. The 02:00 cleanup runs here |
| `worker` | Runs the tests its control plane assigns it. It has no UI and no sign-in, answers only a health check on its port, and never opens the control plane's database |

An unknown role, or a worker missing a required setting, stops the container at start-up
with every reason listed.

## Enrolling a worker

1. On the control plane's **Workers & locations** page, an Admin issues a **join token** for the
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
whether it has a vault client, never their values. The Workers & locations page shows them.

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
the Workers & locations page's *Placement* row lists it with the reason. Tests are spread over the
eligible workers by how many each holds. A test moves from one connected worker to another
only after its run in flight has ended and its results are delivered.

## Locations

On a control plane, a **location** is a geo location and, optionally, a network there,
such as *Frankfurt* or *Frankfurt / DMZ*. Admins manage them on the **Workers & locations** page:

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
128 characters is refused. The Skylar One page lists older names that hold one of those
characters. A rename keeps the former name, so a Skylar One device that still carries it
keeps collecting.

## A test at more than one location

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
- **SLOs** count every location ([How the figures are counted](06-operating.md#how-the-figures-are-counted)).
- **Skylar One** has a device per location
  ([Chapter 4](04-connecting-skylar-one.md#a-test-at-more-than-one-location)).

An all-in-one monitor offers no extra locations, and a test at one location looks as it
always did.

## Run now, test runs and change trials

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

## Failure traces from a worker

A worker keeps its failure traces on its own volume, two per test as described in
[Failures, screenshots and traces](06-operating.md#failures-screenshots-and-traces). The control plane
never stores one. **Download trace** asks the worker for it: the page says it is fetching
the trace, the worker sends it on its next report, and the download then starts. The
control plane holds it in memory only until it is downloaded, **once**, or for an hour,
whichever comes first; to get a second copy, ask again. Two other answers end the wait:

- **The worker is offline**: the worker keeping the trace is not connected. Try again
  when it is.
- **No longer available**: the worker was revoked, its lease ran out, or it no longer
  has the file.

## Reading the Workers & locations page

On a control plane the **Workers & locations** page (System › Workers & locations, Admin
only) has a *Workers* row, a *Placement* row (with the default location and every
unplaceable test) and a **Worker status** table: each worker's name, state, location, how many tests it holds, how many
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

The same page has the locations ([Locations](#locations)), the join-token form, the tokens issued, and the enrolled workers with a
**Revoke** button. The **Status** page, which every signed-in user reads, shows each
worker by name and state under its location, without the detail. The **Skylar One** page's
*Location names Skylar One cannot take* row lists any location whose name holds `&`, `#`,
`%` or `+`.

Tester health (`/api/monitor/status`) has seven more details on a control plane. None
of them carries a worker's name, labels, zone, address or credential names; those appear
only on the Workers & locations page.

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

## When a worker or the control plane is lost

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
   once, with no gap, and the Workers & locations page shows it as departed. If it could not deliver
   everything, it does not announce that it is leaving, and its tests wait out its lease.
2. Then **Revoke** it on the Workers & locations page, so its credential can never be used again.

Revoking a worker that is still running refuses its next request, but its tests still
wait out its lease, and that time is a monitor gap. A worker restarted gracefully for an
upgrade releases its tests in the same way and is given tests again when it reports.

## Converting an all-in-one monitor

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
6. On the Workers & locations page, issue a join token for each location (and zone) you planned.
7. Start the workers ([Enrolling a worker](#enrolling-a-worker)).
8. Check the Workers & locations page: every worker connected, and no unplaceable test left.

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

Before you start, an all-in-one monitor's Workers & locations page has a **Ready for workers** row.
It says whether anything stored in the database would block the split. It does not read the
spec files or know your planned workers, so run the pre-flight as well.

## Packaging a split deployment

- **Control plane:** one replica only (on Kubernetes or OpenShift, the Recreate
  strategy), with its database on block storage, not NFS, and backed up with SQLite's
  `VACUUM INTO` or the online backup in [Retention and storage](06-operating.md#retention-and-storage).
- **Workers:** one volume each (a StatefulSet on Kubernetes or OpenShift), holding the
  worker's credential, its state and the results it has not yet delivered. Give each a
  termination grace period of about 6 minutes, so a run in flight can finish and its
  results be delivered before the worker leaves.
- **Every container:** the PID and memory limits the concurrency cap is derived from
  ([Capacity](06-operating.md#capacity)). Chromium does not use shared memory here, so
  `/dev/shm` needs no size. For how many workers, and how big, see
  [Sizing a deployment](../reference/sizing.md).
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

## Is it the application, or our network path?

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

**1. Create the two locations.** On the **Workers & locations** page, create the geo *London* with
the network *Inside*, then the network *Outside* at *London*. Use your own names: they
appear in Skylar One device names and events.

**2. Narrow the test's home to a network.** On *Checkout*'s page, set its location to
*London / Inside* while it is the test's only location. A test with no location runs at
the default location, which is a geo, and a geo-only home cannot be joined by a network at
the same geo. *London / Inside* is now its **home location**: the test's existing Skylar
One device stands for it.

**3. Start the inside worker.** On the Workers & locations page, issue a join token for *London /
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

The Workers & locations page lists it as *connected* within 15 seconds, with the credential names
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
| **could not test from** | The monitor failed at that location, so it says nothing about the application there. See [Monitor problems](06-operating.md#monitor-problems) |
| **no result from** | That location made no run within one interval: its worker is lost or late. Its Monitor Health row and the Workers & locations page say why |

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

## Split command

Converts an all-in-one monitor into a control plane
([Converting an all-in-one monitor](#converting-an-all-in-one-monitor)).
Run it inside the monitor container, with the same prefix as the account command.

| Command | Does |
|---|---|
| `node dist/cli/split.js preflight [--workers <file.json>]` | Lists everything that would stop this monitor working as a control plane with workers, by test or draft. With `--workers`, checks each test's location and credentials against the planned workers. Exits 1 while anything blocks |
| `node dist/cli/split.js convert [--workers <file.json>]` | Runs the pre-flight and refuses if anything blocks. Otherwise backs up the database beside it as `backup-before-split-<time>.db` and prints the steps to finish. Changes no row |

The workers file is a JSON array of
`{ "name": …, "labels": ["location=…", "zone=…"], "credentials": ["NAME", …], "vault": false }`;
every worker needs a `location=` label. Like the account command, it refuses to run as root
and refuses a database at a different schema version from its own build.
