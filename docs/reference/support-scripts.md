# Support scripts reference

Three scripts ship in the deploy zip under `scripts/support/`. Use them when you report a
problem, when the monitor feels slow, or when support asks you for a snapshot. The
[System Manual, Chapter 6](../manual/06-operating.md#reporting-a-problem) points here.

| Script | What it does | When you need it |
|---|---|---|
| `synth-support-bundle.sh` | Collects logs, versions, configuration and a performance sample into one `.tar.gz`, with every known secret removed and the result checked for them | When you open a support case. See [The support bundle](#the-support-bundle) |
| `synth-diag.sh` | Collects a read-only performance snapshot into a `.tar.gz` | When support asks for one, or you want to see where the time goes |
| `synth-db-tune.sh` | Adds two database indexes and refreshes the database's statistics | Only on images **before v0.26.2** |

## Running them

Run them on the host that runs the monitor container, as the user that runs the
containers. With rootless Podman that is that user. **None needs sudo.** They need
`bash` and Docker or Podman on the host; everything else runs with the Node already inside
the monitor container. None needs `docker compose` or `podman compose`.

Each finds the monitor container itself: the running container whose image name
contains `synth-monitor`, other than nginx. If that finds nothing, or the wrong container,
name it:

```bash
./synth-support-bundle.sh --container <name> --runtime podman      # or --runtime docker
./synth-diag.sh --container <name> --runtime podman
./synth-db-tune.sh --container <name> --runtime podman
```

`--help` prints each script's usage.

## The support bundle

A support case starts with the same request: send the logs, the versions and the
configuration. The support bundle answers it with one archive. It holds nothing a reader
could use to sign in, reach a tested application, enroll a worker or forge a session: every
known secret is removed from every file, and the finished bundle is searched for them
before the archive is written. If one is still there, no archive is written.

There are three ways to make one:

| Way | Who | What it holds |
|---|---|---|
| **The Support page** (System › Support), *Support bundle* | An Admin, in the browser, on an all-in-one monitor or a control plane | What the monitor itself can see, and the server's recent log lines. Not what only the host sees: see [What a page bundle lacks](#what-a-page-bundle-lacks) |
| **`synth-support-bundle.sh`** on the host | Whoever runs the containers | Everything: the monitor's sections, plus container state, image digests, compose files, `.env` names, host facts and the container logs |
| **The support CLI** inside the container | A site that can exec into the container but cannot run scripts on the host | The monitor's sections. No container logs, unless you pipe them in |

All three run the same code inside the monitor's image (`node dist/cli/support.js`), and
all three pass the same check. Building one takes about as long as its performance sample,
6 minutes by default. The monitor keeps running tests and answering requests meanwhile.

**Read the files before you send them.** Every file is plain text. See
[What it can still contain](#what-it-can-still-contain).

### Running the host script

**Docker or Podman.** Run it from the directory that holds the compose files and `.env`, or
name that directory with `--compose-dir`:

```bash
./synth-support-bundle.sh                    # 6-minute sample, last 48 h of logs
./synth-support-bundle.sh --minutes 1        # a shorter sample
./synth-support-bundle.sh --hide-names       # test names become test-<id>, such as test-12
./synth-support-bundle.sh --mask-hosts       # host names, addresses and emails masked
./synth-support-bundle.sh --worker           # a worker's container, not the monitor's
./synth-support-bundle.sh --container my-monitor --runtime podman --compose-dir /opt/synth
```

It picks Podman when Podman has running containers, and Docker otherwise. With `--worker` it
looks for a container whose name contains `worker`. Run it once per host: on a worker's host
with `--worker`, and on the control plane's host without it.

**Kubernetes or OpenShift** (the Helm chart). Run it wherever `oc` or `kubectl` reaches the
cluster, and name the Helm release:

```bash
./synth-support-bundle.sh --kube --namespace synth --release synth-monitor
```

It uses `oc` if it is installed, otherwise `kubectl`. It finds the pods by the chart's
labels (`app.kubernetes.io/instance=<release>`, and `app.kubernetes.io/component` of
`control-plane` or `worker`), so one run covers the control plane and every worker pod. The
performance sample runs in every pod at once, so the bundle still takes about `--minutes`.
It reads pod facts through field templates only: never a whole pod, a Secret or the Helm
values.

While it runs it prints which stage it is in (`[1/5]` to `[5/5]`) and, during the sample, how
many minutes are left. Progress goes to stderr. At the end it prints the archive's path on
stdout:

```
<out>/synth-support-<UTC time>.tar.gz
```

The archive is written only by the user that ran the script, readable only by that user.

| Option | Meaning |
|---|---|
| `--minutes N` | How long the performance sample runs. Default 6, at least 1 |
| `--hours N` | How much of each container log to read. Default 48 |
| `--hide-names` | Replace each test name with `test-<id>`, the test's id, so a test has the same alias in every file, including the files from worker pods |
| `--mask-hosts` | Replace host names, IP addresses and email addresses with `host-…`, `ip-…` and `user-…`, the same name keeping the same alias in every file. The aliases are drawn from a key made for this bundle and never written, so two bundles alias the same host differently |
| `--compose-dir DIR` | Where the compose files and `.env` are. Default: the current directory |
| `--worker` | Collect a worker's container instead of the monitor's |
| `--container NAME` | The container to collect, when it cannot find it |
| `--runtime docker\|podman` | The container runtime, when it picks the wrong one |
| `--out DIR` | Where to write the archive. Default: the current directory |
| `--kube` | Kubernetes or OpenShift. Needs `--release` |
| `--namespace NS` | The namespace. Default: the current one |
| `--release NAME` | The Helm release name |

**When things are not as expected**, it still writes what it can, and `summary.txt` ends with
a note for each part it left out:

- **The monitor container is stopped.** Its log is scrubbed and the monitor's sections are
  collected in a one-off container started from the same image, with the same `.env`, the data
  volume, no network, and the container's own hardening. The sample is then 1 minute of that
  one-off container, not of the monitor.
- **No one-off container can start either.** The script writes nothing and exits non-zero.
  Start the monitor and run it again.
- **The image is older than the support bundle** (it has no `dist/cli/support.js`). The
  script writes nothing and exits non-zero, under Docker, Podman and Kubernetes alike.
  Upgrade first; until then, `synth-diag.sh` collects a performance snapshot.
- **The log driver is journald.** The bundle holds only the current container's log. The
  script prints the `journalctl` command that reads the earlier ones. That output is not
  scrubbed: read it before you send it.

The script never writes a bundle it could not scrub and check: when no support CLI can run,
there is no bundle.

### Running the support CLI yourself

For a site that can exec into the container but cannot run scripts on the host. `bundle`
writes the archive to stdout, and nothing at all if the check fails:

```bash
docker compose exec -T monitor node dist/cli/support.js bundle > support-bundle.tar.gz
podman exec <container> node dist/cli/support.js bundle > support-bundle.tar.gz
oc exec deploy/<release>-control-plane -c monitor -- node dist/cli/support.js bundle > support-bundle.tar.gz
```

`bundle` reads no input unless you add `--log-stdin`; without it, `logs/monitor.log` says no
log lines were held. If you can read the container's log, pipe it in with `--log-stdin`, and its
lines are scrubbed and added as `logs/monitor.log`:

```bash
docker logs --since 48h --timestamps <container> 2>&1 | docker exec -i <container> node dist/cli/support.js bundle --log-stdin > support-bundle.tar.gz
```

`bundle` takes `--minutes N`, `--hide-names` and `--mask-hosts`, as above. It runs as the
image's own user and refuses to run as root. It opens the database read-only, never migrates
it, and writes no file in the container. `node dist/cli/support.js help` lists its other
commands (`collect`, `scrub`, `check`), which the host script drives.

### What is in the archive

The archive unpacks to one folder, `synth-support-<UTC time>/`. These files come from inside
the monitor's container, in every kind of bundle:

| File | Contents |
|---|---|
| `summary.txt` | `bundle_format` (a number that goes up when this file list changes) and the image version that wrote the bundle, then the role, the time, whether names and hosts were hidden, the sample length, and a note for every section that could not be collected. A host script bundle ends with the script's own notes. Read this first |
| `health.json` | `/api/health` as the monitor answered it, or that it did not answer |
| `versions.json` | Image version and build, Node, Playwright, Chromium revision, SQLite, and the database's schema version against the image's |
| `deployment.txt` | Every row of the System pages (Status, Access, Skylar One, Workers & locations, Load) and the Performance targets row, as text. On a worker, a line saying a worker has none |
| `database.json` | Counts only: rows per table, tests by enabled state and schedule, the database, WAL and data folder sizes. On a worker, the same for its own `worker/state.db` |
| `activity.json` | The last 24 hours: capacity figures, capacity skips and monitor faults per test. On a worker, what its own state holds: claims by trigger and pending gaps by reason |
| `workers.json` | On a control plane, each worker's name, labels, version, protocol, reported cap and last sync. On a worker, its own assignment revision, lease, pending gaps, credential presence and any refusal, and its kept traces and buffered bundles. On an all-in-one, a line saying it has none |
| `env-names.txt` | The container's environment variable **names**, never their values |
| `sample.jsonl` | The performance sample: the container's CPU, memory, threads and throttling, and `/api/health` response time, every 2 seconds; three timed `/api/monitor/status` calls; the host's CPU busy and steal. On a worker, health timing only. On a monitor that requires API tokens, monitor status is refused without one, so the sample says it was *not sampled* instead of timing a refusal |
| `logs/monitor.log` | The log, scrubbed. Where it comes from depends on how the bundle was made: below |

**The host script adds**, under Docker or Podman:

| File | Contents |
|---|---|
| `host/facts.txt` | OS, kernel, runtime and its version, CPUs, memory, disk free on the data volume, CPU, memory and I/O pressure |
| `host/containers.txt` | Each container's image, image ID, status, start time, restarts, health, limits and log driver, and the monitor images' repository digests |
| `host/compose/<file>` | Each `docker-compose*.yml` and `compose*.yml` in the compose directory, with every environment value replaced by `<set>` or `<empty>` |
| `host/dotenv-names.txt` | `.env` as `NAME=<set>` or `NAME=<empty>` |
| `logs/monitor.log` | The container's log for the last `--hours`. With `--worker`, `logs/worker.log` |

and under Kubernetes or OpenShift:

| File | Contents |
|---|---|
| `cluster/pods.txt` | The `oc` or `kubectl` version, and for each pod its chart, app version, node, phase, and each container's readiness, restarts, image and image ID |
| `logs/monitor.log`, `logs/tls.log` | The control plane's `monitor` and `tls` containers' logs for the last `--hours`. A container that has restarted also has `<name>.previous.log`, its log before the restart |
| `workers/<pod>/…` | For each worker pod, every file in the first table, and `logs/monitor.log` |

### What is never included

- The database file, the outbox, traces and screenshots.
- Spec code, including a worker's `worker/specs/`.
- `session.key` and a worker's `worker-credential.json`.
- `.env` values, and every environment value: only names.
- TLS and vault client keys.
- The `credential_hash` and `token_hash` columns, and every stored test value.

Nothing is collected by printing a whole environment: no `inspect` without a field
template, no unfiltered `compose config`, no `kubectl get secret`, no full pod dump.

**What is removed from every file**, wherever it appears:

- Every known secret value: every `AUTH_*`, `VAULT_*`, `TEST_*`, `TARGET_*` and
  `SYNTH_JOIN_TOKEN` value, every variable any test declares in its credential scope, every
  other environment value of 8 characters or more (but the monitor's own settings), every
  stored test value, the session key, the worker credential, the vault address, and the
  values in the host's `.env`. Each is matched as written, URL-encoded, with `+` for spaces,
  JSON-escaped, and lower-cased in host names.
- Secrets by their shape, whatever their value: API tokens, worker join tokens and worker credentials,
  the user and password part of any URL, private-key blocks, `Authorization` and `Cookie`
  header values, and the setup code. The setup-code box in the log is replaced by a one-line
  note that it was there.

### What it can still contain

The bundle is built to be safe to send, not to be anonymous. It can still hold:

- **Test names**, in the `deployment.txt` rows, the activity figures and the log, unless you pass
  `--hide-names`.
- **Host names, IP addresses and email addresses** of the monitor and the tested
  applications, unless you pass `--mask-hosts`. That includes the usernames the log records
  for sign-ins and Admin actions when they are email addresses; other usernames stay.
- **Vault Safe and Object names**, and the names of Applications, locations, groups and
  workers.
- **A short value in a variable no test declares.** An environment value under 8 characters
  is not treated as a secret unless its name is one of the above.
- **A short stored setting.** A test's stored value of kind setting under 8 characters (a
  page size of `12`, a retry count of `1`) is not a secret, so it stays. A stored secret is
  removed at any length.

**Credentials the vault fetches at run time are not in the set the bundle removes and
checks for.** They exist only inside each run, so the bundle cannot know them. For those it
relies on the redaction applied when run output is written, and on the shapes above. If a
spec prints a fetched credential in a form neither catches, it can reach the log.

### The check before the archive is written

Before it writes the archive, the support CLI searches every file in the bundle for every
known value, in every spelling above, and for every shape. On any hit it writes no archive,
exits non-zero, and names the file and the variable or source, never the value. From the
host script:

```
support bundle failed: logs/monitor.log holds the value of TEST_SHOP_PASSWORD
No archive was written: the bundle failed its own check for secrets. Send the lines above to support; they name files and sources, never values.
```

On the Support page the status line shows the same `support bundle failed: … holds the
value of …` line. Run by hand, `bundle` prints `leak: {"path":"…","name":"…"}` lines on
stderr and nothing on stdout.

The check also fails closed. If the CLI cannot read a source of secrets (the database,
`session.key`, the worker credential or a worker's `state.db`), it stops and names the
source: `support bundle cannot read session.key (EACCES)`. The host script then leaves out
the files that needed it, with a note in `summary.txt`, and writes no archive if the final
check cannot run.

### What a page bundle lacks

The Support page's bundle holds every file in the first table above, built by the same
code and passed by the same check. It does not hold `host/` or `cluster/`: no container
state, image digests, compose files, `.env` names or host facts.

Its `logs/monitor.log` is not the container's log. It is the server's in-memory buffer: up to
the last 20,000 lines (16 MB at most) since the monitor last started, with no 48-hour window.
That buffer holds requests, the scheduler, ingest and route warnings. It does **not** hold
what the server prints straight to the console: the start-up lines (`[config]`, `[db]`,
`[auth]`, `[vault]`), the hourly configuration line, the directory and vault clients' own
lines, the directory probe, or the setup code. So **sign-in, directory and vault problems
need the host script's container log.** The page bundle's `summary.txt` says the same.

The page offers the same two choices as `--hide-names` and `--mask-hosts`. One bundle is
built at a time, and an Admin can start three an hour and download twenty. A built archive
is kept for 24 hours from when it was built, however often it is downloaded, so a failed
save can be tried again; then it is deleted, and a restart deletes it sooner. While it is
kept, only the monitor's own user can read it. It is downloaded as `synth-monitor-support-<id>.tar.gz`. Starting a bundle, and every
download, is recorded in the account history with the Admin who did it.

## synth-diag.sh

```bash
./synth-diag.sh                      # 6-minute sample, last 48 hours of logs
./synth-diag.sh --minutes 11         # a longer live sample
./synth-diag.sh --hours 24           # read less of the log
./synth-diag.sh --hide-names         # test names become test-1, test-2, ...
```

**On a monitor that requires API tokens**, `/api/monitor/status` answers only with a token.
Give one in the `SYNTH_API_TOKEN` environment variable, never as an argument, which other
users on the host can read; a *Skylar One polling* token is enough:

```bash
read -rs SYNTH_API_TOKEN && export SYNTH_API_TOKEN   # paste the token; it is not echoed
./synth-diag.sh
```

The script passes the variable into the container by name, so its value appears in no
argument list, and writes it to no file. Without a token, `sample.jsonl` says the route was
*not sampled* and why (`monitor_status_note`), `summary.txt` shows no monitor status
times, and the health timings are still taken.

`synth-support-bundle.sh` reads the same variable when it runs in the monitor container
(Docker or Podman). With `--kube` it cannot pass the token into the pod, so a Kubernetes
or OpenShift bundle records monitor status as *not sampled* on a monitor that requires
tokens.

| Option | Meaning |
|---|---|
| `--minutes N` | How long the live sample runs. Default 6 |
| `--hours H` | How much of the monitor's log to read. Default 48 |
| `--hide-names` | Replace test names with `test-1`, `test-2`, ... in the output, including the test names in the telemetry lines. A test keeps the same number in the database and telemetry sections. Operation, job and route names are kept |
| `--container <name>`, `--runtime docker\|podman` | As above |

The monitor keeps running normally while the script samples. It writes a folder
`synth-diag-<UTC time>/` and the same folder as `synth-diag-<UTC time>.tar.gz`, in the
directory you ran it from.

**What it collects**

| File | Contents |
|---|---|
| `summary.txt` | The monitor's version and build, its newest configuration line, the index and statistics checks, the timed `/api/monitor/status` calls, and a list of the other files. Read this first |
| `host.txt` | CPU, memory, disk and pressure of the host |
| `containers.txt` | Each container's image, restarts and limits |
| `monitor.txt` | `/api/health`, the newest configuration line, and the startup lines still in the log |
| `database.json` | Sizes, row counts, runs and scheduler attempts per day, gaps in the last 48 hours |
| `logs.json` | Request times by route and by hour, the slowest requests, warning and error counts, and the telemetry summary |
| `sample.jsonl` | Limits, three `/api/monitor/status` timings, then every 2 seconds CPU, threads, memory and `/api/health` time |
| `host-sample.txt` | Every 5 seconds, the host's CPU busy and steal percentage and load |

**Telemetry.** `summary.txt` ends with a telemetry section, built from the monitor's own
telemetry lines in the log (`logs.json` holds the same figures as data). It lists the five
worst minutes by event-loop maximum, the slowest database operations and jobs, every
missed cron tick, and every event line. A database operation or job that held the monitor
also shows up as a stall; the two lines overlap in time, so they are listed together as one
incident. A telemetry line the script cannot read is skipped and counted. The section says
plainly when there is nothing to read:

| It says | Meaning |
|---|---|
| `telemetry off` | The monitor's configuration line (or, on an earlier release, its startup line) says telemetry is off |
| `telemetry absent (an earlier release, or the log was not collected)` | No telemetry line, and no configuration or startup line with `Telemetry:`, anywhere in the log |
| `telemetry on, but no telemetry lines in the part of the log that was read` | The configuration or startup line says on, but none of the last `--hours` holds a telemetry line |

Every process writes its configuration in one line when it starts and again every hour, so the
newest one is always in the log ([Chapter 6 › Logs](../manual/06-operating.md#where-logs-live-and-how-long-they-are-kept)).
The script reads the telemetry setting from the newest configuration line in the whole log, and on
an earlier release, which writes none, from the startup line. The telemetry lines come from the
last `--hours` only. The log is capped at about 50 MB (less under Podman), so on a container that
has run long enough the startup lines have rotated out of it: `monitor.txt` then lists the
configuration line and few or no startup lines. On an earlier release a monitor with telemetry
off then reads as `telemetry absent`. The last `--hours` also cannot reach further back than the
log does.

**What it never reads:** environment variables, `.env`, credentials, specs, run output,
screenshots and traces. The database is opened read-only. Test names are included unless you
pass `--hide-names`. Every file is plain text, so read them before you send them.

**Reading the summary.** It reports each of the two indexes `idx_steps_parent_step_id` and
`idx_schedule_log_run_id` as `partial`, `whole` or `missing`. From v0.26.2 both are created
as partial at every start; `whole` means an earlier copy of the tune script made it, and
v0.26.2 rebuilds it at its next start (or run the current tune script). The
`unpinned_status_queries` lines are the script's own copies of the two status queries, run
without the index hints the monitor uses from v0.26.2, so they can look slow on a healthy
monitor. They are not the monitor's own plan. Judge the monitor by `monitor_status_ms`, the
timed calls to the real `/api/monitor/status`.

## synth-db-tune.sh

```bash
./synth-db-tune.sh
```

**Run it only on an image before v0.26.2.** Every version up to v0.26.1 is affected by two
slow spots, and this script fixes both in the database:

1. It creates `idx_steps_parent_step_id` and `idx_schedule_log_run_id` if they are missing, or
   replaces them if an earlier copy of the script made them as whole rather than partial indexes.
   Without them, each old run the nightly cleanup deletes makes the database read the whole
   steps and scheduler tables, which can hold the monitor for hours.
2. It runs `ANALYZE`, so `/api/monitor/status` (polled by the Skylar One Monitor Health and
   Discovery apps) uses its indexes instead of reading the whole scheduler log on every poll.

From v0.26.2 the monitor creates the indexes and refreshes its statistics itself, at start
and after each nightly cleanup, so there is nothing to run. The script is harmless there, but
pointless.

What to expect:

- The monitor keeps running, and **needs no restart**. Building the indexes takes a few
  seconds on a large database, during which the monitor's own writes wait.
- The changes stay in the database, so you run it once.
- It prints the `/api/monitor/status` time before and after.
- **Do not run it while a nightly cleanup is running.** It starts at 02:00 in the container's time
  zone and, on a large monitor, can run for an hour or more: its last log line, `Cleanup:
  deleted …`, says it has finished. If the database is busy, the script gives up after 30 seconds without changing
  anything. Run it again later.
