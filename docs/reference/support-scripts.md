# Support scripts reference

Two scripts ship in the deploy zip under `scripts/support/`. Use them when the monitor
feels slow, or when support asks you for a snapshot. The
[System Manual, Chapter 6](../manual/06-operating.md#when-the-monitor-is-slow) points here.

| Script | What it does | When you need it |
|---|---|---|
| `synth-diag.sh` | Collects a read-only performance snapshot into a `.tar.gz` | When support asks for one, or you want to see where the time goes |
| `synth-db-tune.sh` | Adds two database indexes and refreshes the database's statistics | Only on images **before v0.26.2** |

## Running them

Run both on the host that runs the monitor container, as the user that runs the
containers. With rootless Podman that is that user. **Neither needs sudo.** They need
`bash` and Docker or Podman on the host; everything else runs with the Node already inside
the monitor container.

Both find the monitor container themselves: the running container whose image name
contains `synth-monitor`, other than nginx. If that finds nothing, or the wrong container,
name it:

```bash
./synth-diag.sh --container <name> --runtime podman      # or --runtime docker
./synth-db-tune.sh --container <name> --runtime podman
```

`--help` prints each script's usage.

## synth-diag.sh

```bash
./synth-diag.sh                      # 6-minute sample, last 48 hours of logs
./synth-diag.sh --minutes 11         # a longer live sample
./synth-diag.sh --hours 24           # read less of the log
./synth-diag.sh --hide-names         # test names become test-1, test-2, ...
```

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
| `summary.txt` | The monitor's version and build, the index and statistics checks, the timed `/api/monitor/status` calls, and a list of the other files. Read this first |
| `host.txt` | CPU, memory, disk and pressure of the host |
| `containers.txt` | Each container's image, restarts and limits |
| `monitor.txt` | `/api/health` and the monitor's startup configuration lines |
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
| `telemetry off` | The monitor's startup line says telemetry is off |
| `telemetry absent (an earlier release, or the log was not collected)` | No telemetry line and no `Telemetry:` startup line anywhere in the log |
| `telemetry on, but no telemetry lines in the part of the log that was read` | The startup line says on, but none of the last `--hours` holds a telemetry line |

The startup line is written once, when the container starts, so the script reads the newest one from
the whole log; the telemetry lines come from the last `--hours` only.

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
- **Do not run it during the nightly cleanup**, which starts at 02:00 in the container's time
  zone. If the database is busy, the script gives up after 30 seconds without changing
  anything. Run it again later.
