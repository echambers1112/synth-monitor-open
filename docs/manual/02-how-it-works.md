# 2. How it works

This chapter follows a test from its schedule to an SL1 event and back. None of it is
needed to *install* the system, but all of it helps when something looks wrong.

## The components

```mermaid
flowchart TB
  subgraph container["monitor container"]
    S[Scheduler<br/>node-cron, one job per test]
    P[Playwright runner<br/>one process per run · headless Chromium]
    R[SQLite reporter<br/>runs · steps · errors · HTTP errors]
    O[(Outbox)]
    I[Ingest]
    DB[(SQLite database)]
    F[(screenshots · traces)]
    API[HTTP API<br/>Fastify]
    UI[Web UI<br/>server-rendered]
    S -- "spawns, with only the<br/>test's own credentials" --> P
    P -- "step results" --> R
    R -- "one record per run" --> O
    S -- "one bundle per attempt,<br/>when the run ends" --> O
    O --> I
    I --> DB
    I --> F
    DB --> API
    DB --> UI
  end
  NG[nginx :443<br/>TLS] --> API
  NG --> UI
  V[(CyberArk CCP<br/>optional)] -. "credentials, per run" .-> S
  P -- "drives a real browser" --> T[Target application]
```

| Component | Role |
|---|---|
| **Scheduler** | Holds one cron job per enabled test. It re-reads the test definitions every 60 seconds, so schedule changes need no restart. It runs the daily 2 AM retention cleanup |
| **Playwright runner** | Each run is a separate `playwright test` process with its own working directory, its own environment, and a headless Chromium |
| **SQLite reporter** | A custom Playwright reporter. It records the run, every named step (with nesting), the bounded error text, failed HTTP requests seen by the page, the failure screenshot and the failure trace. It strips colour codes and redacts the test's own secrets before anything is written. It never opens the database: it writes one record to the outbox |
| **Outbox and ingest** | The outbox is a small SQLite file in `outbox/` beside the database. When a run ends, the scheduler adds how the attempt ended and hands the bundle to ingest, the only part that writes run history. Ingest stores a bundle once, however often it is delivered, and a bundle it cannot store yet waits in the outbox for the next minute's pass |
| **Database** | A single SQLite file on the mounted `/data` volume. Screenshots, traces and the outbox sit beside it, so everything survives container replacement |
| **HTTP API** | Serves Skylar One (an API token, not a person's sign-in, on the Skylar One paths) and the web UI's data. Full reference: [`api.md`](../api.md) |
| **Web UI** | For people: what is failing, history, evidence, schedules. See [Chapter 6](06-operating.md) |
| **nginx** | Terminates HTTPS on 443 and forwards to the monitor on the internal network. The monitor's own port 8000 is not published |

## The life of a run

```mermaid
sequenceDiagram
  autonumber
  participant Cron as Scheduler
  participant Vault as CyberArk (optional)
  participant PW as Playwright + Chromium
  participant App as Target application
  participant Rep as Reporter
  participant DB as Database

  Cron->>Cron: cron tick for "Checkout"<br/>(skip if already running)
  opt test declares vault coordinates
    Cron->>Vault: fetch credentials
    Vault-->>Cron: values (held in memory only)
  end
  Cron->>PW: spawn playwright test checkout.spec.ts<br/>env = only the variables in env_scope
  loop each test.step()
    PW->>App: navigate, type, click, assert
    App-->>PW: pages, responses
    PW->>Rep: step finished (duration, pass/fail, error)
  end
  alt run failed
    PW->>Rep: screenshot + trace
  end
  Rep->>Rep: strip ANSI codes, redact the test's secrets
  Rep->>DB: run row, step rows, HTTP errors,<br/>screenshot and trace paths
  PW-->>Cron: process exits
```

Points worth knowing:

- **A test never overlaps itself.** If a test is still running when its next tick arrives,
  that tick is skipped and logged. A **watchdog** kills a run that exceeds five minutes,
  so one hung browser cannot stop a test for good.
- **A test receives only the credentials it declares** (its `env_scope`). Another test's
  passwords are not in its environment. See [Chapter 7](07-security.md#credentials-and-tests).
- **If credentials cannot be retrieved from the vault, the run does not happen.** There
  is no run row, because the target was never tested. The failure is reported as a
  *tester* fault (`vault_unreachable`), not as a target failure.
- **Evidence is kept selectively.** The screenshot is kept for every failure. Traces are
  bigger and can contain what the test typed, so each test keeps at most two: the first
  failure of the current outage and the latest one.

## From a run to an SL1 metric

SL1 does not receive pushes. Its Data Collector **polls** the monitor every five minutes.

```mermaid
sequenceDiagram
  participant DC as SL1 Data Collector
  participant NG as nginx (443)
  participant API as Monitor API
  participant DB as Database

  DC->>NG: GET /api/results/latest?group=Skylar One Journey<br/>(host and port from the device's credential)
  NG->>API: forward
  API->>API: resolve the group leniently:<br/>"Skylar One Journey" → skylar-one-journey
  API->>DB: latest run of each test in the group
  API-->>DC: one row per step, plus one whole-run row per test
  DC->>DC: Steps DA stores duration, status,<br/>consecutive failures, event text per step
  DC->>DC: evaluate alerts → event policies
```

The Steps Dynamic Application asks for `?group=${silo_comp_name}`, which is **the device's
own name**. That is why each test group's virtual device is named after its group:
the monitor matches the name leniently, so a device called *Skylar One Journey* finds the
group `skylar-one-journey`. One Dynamic Application therefore serves every group device
without per-device editing.

Each step arrives as one row:

| Field | Example | Used for |
|---|---|---|
| `step_name` | `skylar_one_journey__log_in` | The SL1 index: `{test}__{step}`, lower-case |
| `display_name` | `Skylar One Journey > Log in` | Readable label |
| `duration_s` | `2.41` | The **Duration** metric and its chart |
| `status` | `1` (passed) / `0` (failed) | The **Status** metric and the alert |
| `consecutive_failures` | `0` | The alert's "two in a row" rule |
| `step_label` | `Log in` on a test's own device, `Skylar One Journey > Log in` on a group's | The step's chart label |
| `event_text` | `Skylar One Journey > Log in - https://monitor.example.com/ui/t/12` | The event message, at most 128 characters |

Every test also gets a **whole-run row** (`<test>__whole_run`). Its status is `0` only when
the run failed *and no step shows the failure*, for example a crash before the first step,
or a missing credential. Without it, those failures would never alert.

When the newest run failed, the whole-run row's event text also names its **likely cause**:
a fixed cause code, a fixed detail code, the host it concerns and the step it broke in,
for example
`Skylar One Journey - dns ERR_NAME_NOT_RESOLVED on sl1.example.com at Log in - https://monitor.example.com/ui/t/12`.
Step rows never carry it. How the cause is decided is in
[Chapter 6 › Failures, screenshots and traces](06-operating.md#failures-screenshots-and-traces).

The full field list is in [Chapter 8](08-reference.md#the-sl1-payload).

## From a metric to an event, and back

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Passing
  Passing --> FailedOnce: step fails<br/>(consecutive_failures = 1)
  FailedOnce --> Passing: next run passes
  FailedOnce --> MajorEvent: fails again<br/>(consecutive_failures ≥ 2)
  MajorEvent --> MajorEvent: keeps failing<br/>(same event, count rises)
  MajorEvent --> Cleared: step passes<br/>"Synth: step recovered" auto-clears
  Cleared --> Passing
```

- **One failure is not an event.** A single blip, such as a slow network or a deploy in
  progress, is recorded but does not page anyone. Two runs in a row is the threshold, and
  the monitor computes "in a row" itself, so SL1 does not need an occurrence window.
- **One event per failing step.** If "Log in" fails, you get one event about "Log in",
  not one per downstream step.
- **The message is stable.** The event text holds no run number, timestamp or error text,
  so every poll of a still-failing step matches the existing event rather than opening a
  new one. A whole-run row's text changes only when the likely cause, or the host or step
  it names, changes. Skylar One then keeps the open event and replaces its message with
  the newest text, and still clears it on recovery (proven on 12.3 and 12.5).
- **The link goes to the evidence.** `…/ui/t/<id>` always redirects to the test's
  newest failed run, skipping monitor problems, so it opens the run the event describes:
  the likely cause, the error, the screenshot, and for Operators the trace. An
  interrupted run counts as a failure, so when the newest failed run was interrupted the
  link opens that run, which reads *interrupted* and has no likely cause.
- **Clearing is automatic.** The first passing run raises a Healthy "recovered" event that
  clears the Major. If a step disappears entirely (renamed or removed), the Major event
  expires after 30 minutes.
- **Alerts are evaluated on scheduled polls only.** SL1's *Run Now* is a simulation:
  it shows what the application collects, but stores nothing and evaluates no alert. When testing, wait for the next five-minute boundary.

## Target health versus tester health

Two different things can go wrong, and they belong to different people:

| | Target failure | Tester failure |
|---|---|---|
| **Means** | The application did not behave | The monitor could not test the application |
| **Example** | Login page returns an error | The scheduler stalled; the vault refused the monitor's credentials; the browser crashed |
| **Owner** | The application team | Whoever runs the monitor |
| **Seen in SL1 on** | The test's device, or the group's (Steps DA) | The monitor's root device, or the *Synthetic Tester* (Monitor Health DA) |
| **Events** | "Synthetic step failed: …" | "Synthetic tester: … is stale" / "… could not retrieve its credentials" |

Tester health comes from `GET /api/monitor/status`, which reports every test the container
owns, with no group filter. That is deliberate: a group filter would let a mislabelled test
fall out of view, which is precisely the silence this channel exists to catch. Each test
is one of:

| State | Meaning |
|---|---|
| `ok` | Running to its own schedule |
| `stale` | Overdue: it has missed **two of its own intervals**, so a 5-minute test is stale after about 10 minutes and a 12-hour test after about a day |
| `vault_unreachable` | Its credentials could not be retrieved, so it was not run |
| `vault_cert_expiring` | The CyberArk client certificate is close to expiry |
| `near_capacity` | A scheduled run was skipped in the last hour because the monitor was at its concurrency cap |
| `monitor_failure` | A run failed in the last hour because the monitor broke, not the application (the browser did not start or crashed, threads ran out, the watchdog stopped it…). The detail names which. The run is kept out of the application's results ([Monitor problems](06-operating.md#monitor-problems)) |

A stale test names its cause in the detail when it has one: a capacity skip, or a monitor
problem, since its last application run.

Tests that cannot be late (manual-only, disabled, never run) report `ok`, so the channel
does not cry wolf.

## How it maps onto a service

```mermaid
flowchart TB
  BS["Business Service<br/><b>Skylar One</b>"] --> IT["IT Service<br/><b>Skylar One UI</b>"]
  IT --> D1["Device Service<br/><b>Skylar One Edge</b>"]
  IT --> D2["Device Service<br/><b>Skylar One Journey</b>"]
  IT --> D3["Device Service<br/><b>Synthetic Monitor health</b>"]
  D1 --> V1["test device<br/>Skylar One Edge"]
  D2 --> V2["test device<br/>Skylar One Journey"]
  D3 --> V3["monitor root device"]
  V1 -. "Steps DA" .-> G1(("test<br/>Skylar One Edge"))
  V2 -. "Steps DA" .-> G2(("test<br/>Skylar One Journey"))
  V3 -. "Monitor Health DA" .-> H(("every test"))
```

This is the discovered shape (Chapter 4). Connected by group, the same services hold the
group devices and the *Synthetic Tester* instead. A Major event on a test's (or group's)
device turns its Device Service, and everything above it,
unhealthy. The tester sits beside the checks it runs, so a broken tester is visible in the
same tree without being mistaken for a broken application.
