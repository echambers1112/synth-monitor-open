# Telemetry reference

Every monitor process (all-in-one, control plane and each worker) measures what it is
doing and writes it to its own log. This page is the line format, so other tools can read
it. For the question it answers, "my monitor is slow, why?", see
[System Manual, Chapter 6](../manual/06-operating.md#my-monitor-is-slow-why). To collect the
lines into a snapshot, see the [Support scripts reference](support-scripts.md).

Telemetry is on by default. The three settings are in
[Chapter 8](../manual/08-reference.md): `SYNTH_TELEMETRY=off` turns it off,
`SYNTH_TELEMETRY_EVENT_MS` (default 1000) and `SYNTH_TELEMETRY_SLOW_MS` (default 100) set the
two thresholds. A value that is not a positive whole number of milliseconds is logged and the
default used. Anything but `off` in `SYNTH_TELEMETRY` leaves it on, with a warning.

Keep the event threshold well above a few hundred milliseconds. At a low value nearly every
database call, and ordinary timer jitter, writes an event line, and the log grows quickly on the
same disk as the database.

## Where the lines are

Each line is one JSON object on its own line of the process's standard output, so it is in
the container log whatever `LOG_LEVEL` is. Telemetry does not go through the web server's
request logger, so a worker, which has none, writes the same lines as the control plane.
Other log lines around them keep their own form; pick telemetry out by the key
`synth_telemetry`.

At start each process logs one line saying whether telemetry is on:

```text
[config] Telemetry: on (event ≥ 1000 ms, slow ≥ 100 ms)
[config] Telemetry: off
```

A worker writes the same text with its own prefix. With telemetry off, nothing is measured
and no `synth_telemetry` line is written.

Every line starts with the same three keys:

| Key | Meaning |
|---|---|
| `synth_telemetry` | The format version. This page describes version `1`. A change that removes or renames a field raises it |
| `kind` | `minute` or `event` |
| `role` | `all-in-one`, `control-plane` or `worker` |

## Minute lines

One per process per minute. A sample from an all-in-one monitor (wrapped here; the real line
is one line):

```json
{"synth_telemetry":1,"kind":"minute","role":"all-in-one",
 "from":"2026-12-07T02:00:00.000Z","to":"2026-12-07T02:01:00.003Z","window_s":60,
 "loop":{"mean_ms":0.4,"p99_ms":3.1,"max_ms":12},
 "db":{"ops":[{"name":"queries.getMonitorFaultsSince","n":4,"slow":4,"total_ms":3010,"max_ms":812,"p95_ms":812},
              {"name":"queries.immediate:ingest.apply","n":12,"slow":0,"total_ms":96.4,"max_ms":15.2,"p95_ms":12}],
       "omitted":31,
       "files":[{"file":"synth-monitor.db","bytes":190000000,"wal_bytes":4100000},
                {"file":"outbox.db","bytes":98304,"wal_bytes":0}]},
 "jobs":[{"name":"retention.delete","n":1,"slow":1,"total_ms":61234,"max_ms":61234,"p95_ms":61234}],
 "sched":{"queue_wait":{"n":9,"slow":0,"total_ms":4,"max_ms":1,"p95_ms":1},
          "late_start":{"n":9,"slow":0,"total_ms":210,"max_ms":40,"p95_ms":40},
          "missed_ticks":0,"skipped_previous_run_running":0,"skipped_change_trial_running":0,
          "skipped_at_capacity":2,"in_flight":3,"queued":1},
 "ingest":{"bundle":{"n":9,"slow":0,"total_ms":180,"max_ms":31,"p95_ms":31},
           "outbox_pending":0,"outbox_oldest_s":null},
 "http":{"routes":[{"route":"GET /api/results/latest","n":4,"slow":0,"total_ms":22,"max_ms":8,"p95_ms":8}],"omitted":12}}
```

### Window and loop

| Field | Unit | Meaning |
|---|---|---|
| `from`, `to` | UTC timestamp | The window the line covers |
| `window_s` | seconds | The window's real length, measured on a monotonic clock. Normally about 60. After a stall it is longer, because a late line covers the whole time since the last one, so a stall never reads as a quiet minute |
| `loop.mean_ms` | ms | Mean event-loop delay over the window: how late the loop ran work it had been asked to run |
| `loop.p99_ms` | ms | The 99th percentile of the same delay |
| `loop.max_ms` | ms | The worst single delay. A stall shows here, and only here |

The loop figures come from a sampler with a 20 ms resolution; that resolution is taken off
each figure, so a healthy loop reads 0 to a few ms rather than 20.

### The timing figures

Every timed figure below is the same five fields, which cover the window:

| Field | Unit | Meaning |
|---|---|---|
| `n` | count | How many were timed |
| `slow` | count | How many took `SYNTH_TELEMETRY_SLOW_MS` or longer |
| `total_ms` | ms | Their total time |
| `max_ms` | ms | The slowest |
| `p95_ms` | ms | The 95th percentile, within about 20% and never above `max_ms` |

### Groups

| Group | Shape | Contents |
|---|---|---|
| `db` | `ops` (list), `omitted`, `files` | Database operations, and the size of each SQLite file |
| `jobs` | list | Scheduled jobs, each `name` plus the five figures |
| `sched` | keyed object | The scheduler's load (see below) |
| `ingest` | keyed object | Ingest time and the outbox backlog |
| `http` | `routes` (list), `omitted` | Response time per route pattern |
| `sync` | keyed object | A worker's sync with the control plane |

A group appears once something in the process has reported to it, then in every later minute
(a quiet minute reports zeros). A `jobs` group, for example, first appears in the minute a job
first runs.

**`db.ops`.** Each entry is a `name` and the five figures. A name is one call to a method on the
monitor's query objects, so it covers the whole call including the wait for the database lock and
the commit. Names are `queries.<method>`, `outbox.<method>` and `workerState.<method>`, and
`queries.immediate:<label>` for the shared transaction runner, where the label names its
caller (for example `ingest.apply`). Only the top 15 by `total_ms` are listed; `omitted` is how
many others there were. An operation that wrote an event line this minute is always listed, even
outside the top 15. Checkpoint time is not a separate figure: SQLite checkpoints the write-ahead
log inside the write that triggers it, so the time shows in that operation's `max_ms`.

**`db.files`.** One entry per SQLite file the process has open: `file` (the base name only, never
a directory), `bytes`, and `wal_bytes` for its write-ahead log (0 when there is none). Read once
a minute.

**`jobs`.** `retention.delete` is the whole nightly delete, `retention.chunk` each piece within
it (one statement, sized so that even the slowest of its kind's recent pieces would have fit about 50 ms, with a pause after it), `retention.statistics` the planner-statistics refresh (the total time of its one-index-at-a-time steps), `placement` the control plane's
placement and `dispatch.sweep` its dispatch sweep, both run every 30 seconds.

**`sched`.**

| Field | Unit | Meaning |
|---|---|---|
| `queue_wait` | the five figures, ms | How long scheduled runs waited for a slot |
| `late_start` | the five figures, ms | How late scheduled runs started against their scheduled time (never negative) |
| `missed_ticks` | count | Scheduled runs the cron library dropped because the event loop woke 1 second or more late. Each also has an event line |
| `skipped_previous_run_running` | count | Runs skipped because the test's previous run was still going |
| `skipped_change_trial_running` | count | Runs skipped because a trial of a waiting change was running |
| `skipped_at_capacity` | count | Runs skipped because the concurrency cap was full |
| `in_flight` | count | Runs in flight when the window ended |
| `queued` | count | Runs waiting for a slot when the window ended |

**`ingest`.**

| Field | Unit | Meaning |
|---|---|---|
| `bundle` | the five figures, ms | Time to ingest one bundle (one run's result) |
| `outbox_pending` | count | Bundles waiting in the outbox when the window ended |
| `outbox_oldest_s` | seconds | How long the oldest has waited; `null` when the outbox is empty |

**`http`.** Each route entry is a `route` and the five figures. `route` is the HTTP method and
the route pattern (`GET /api/results/latest`, `GET /ui/tests/:name`), never the URL that was
asked for. A request that matched no route is `(unmatched)`. Only the 20 routes with the most
requests are listed; `omitted` counts the rest, and a route that wrote an event line is always
listed.

**`sync`.** `round_trip` (the five figures, ms) is the time of the request to the control plane
and back; a request that failed is not timed. `duration` (the five figures, ms) is the whole
sync, including applying what came back, failed or not. `failed` is how many syncs failed: the
control plane did not answer, or did not give a usable set.

## Event lines

An event line is written as soon as the thing it names ends, so it appears in the log before
the minute line that counts it. There are four kinds, told apart by `what`.

```json
{"synth_telemetry":1,"kind":"event","role":"all-in-one","what":"db","name":"queries.deleteOldRuns","test":null,"started":"2026-12-07T02:00:03.100Z","ms":61234}
{"synth_telemetry":1,"kind":"event","role":"control-plane","what":"job","name":"placement","test":null,"started":"2026-12-07T10:15:30.000Z","ms":1450.2}
{"synth_telemetry":1,"kind":"event","role":"worker","what":"stall","started":"2026-12-07T02:00:03.100Z","ms":61300}
{"synth_telemetry":1,"kind":"event","role":"all-in-one","what":"missed_tick","test":"checkout","tick":"2026-12-07T02:00:00.000Z"}
```

| `what` | Written when | Fields |
|---|---|---|
| `db` | A named database operation took `SYNTH_TELEMETRY_EVENT_MS` or longer | `name`, `test`, `started`, `ms` |
| `job` | A job took that long | `name`, `test`, `started`, `ms` |
| `stall` | The event loop was blocked that long | `started`, `ms` |
| `missed_tick` | The cron library dropped a scheduled run | `test`, `tick` |

`started` is a UTC timestamp and `ms` a duration in milliseconds. `test` is the name of the
test the operation was working on (a run being claimed or an ingested bundle), or `null` when
it was not about one test. `tick` is the scheduled time of the dropped run. Only the `db` and
`job` groups write event lines for slow timings; the `sched`, `ingest`, `http` and `sync`
figures appear in the minute line only.

A few things follow from how the lines are written:

- **A stall caused by a timed operation gives two lines.** A database operation or job that
  blocks the loop for 10 minutes writes a `db` or `job` line naming it when it ends, and the
  loop's own watch writes a `stall` line at the same moment. Both are expected; they are one
  incident. Nothing in the process can write during a stall, so the lines come when it ends.
  The next minute line then covers the whole time since the last one (`window_s`) and
  reports the stall as `loop.max_ms`.
- **A slow retention piece shows as a `db` event for its kind of history.** Each piece is one
  database operation (`queries.deleteOldRuns`, `queries.deleteOldLogsInRange`,
  `queries.deleteOldCountsInRange` and the rest), so a slow one writes a `db` event with that
  name. `retention.chunk` is in the minute line's `jobs` but writes no event of its own. The
  whole delete takes most of an hour on a large monitor, so its `retention.delete` job event is
  expected and is not a stall: look at `loop` for that. The statistics refresh at the end
  is SQLite's `PRAGMA optimize` on six nights of seven (`queries.optimizeStatistics`, which
  analyses only a table whose size has changed many times over, so it is quick once
  history is full), and on Sunday every index one at a time with the same pause after
  each. A slow index writes a `db` event (`queries.refreshStatistics`), and a slow refresh
  as a whole a `job` event (`retention.statistics`), which on a large monitor's Sunday is
  expected and is not a stall either.
- **A stall is judged by overshoot.** The loop's watch checks every 250 ms; when a check
  arrives late by the event threshold or more, that is a stall.

## Which role reports what

| Figure | All-in-one | Control plane | Worker |
|---|---|---|---|
| `loop` and `stall` events | yes | yes | yes |
| `db` operations | the monitor's database and the outbox | the monitor's database | the outbox and the worker's state database |
| `db.files` | the monitor's database and the outbox | the monitor's database | the outbox and the worker's state database |
| `jobs` | `retention.*` | `retention.*`, `placement`, `dispatch.sweep` | none |
| `sched`, `missed_tick` events | yes | no | yes |
| `ingest` | `bundle`, `outbox_pending`, `outbox_oldest_s` | `bundle` (worker bundles), no outbox figures | `outbox_pending`, `outbox_oldest_s` only |
| `http` | yes | yes | no (a worker serves only a liveness check) |
| `sync` | no | no | yes |

A worker does not forward its lines to the control plane; read each process's own log.

## What a line never carries

Lines carry operation names, job names, route patterns and the names of tests. They never
carry statement parameters, URLs, query strings, credential values or run output. Names are
fixed by the monitor's code, and the test name comes from the test being worked on, not from
anything a statement was asked to store or fetch.
