# Sizing a deployment

How many worker pods, how much memory and CPU per pod, how much storage, and
what load on Skylar One a deployment needs. Two tools give the same answer from
the same inputs:

- `node scripts/sizing/project.mjs` prints the request as markdown (`--csv` for
  CSV, `--inputs <file>` for your own inputs).
- `docs/sizing/sizing-calculator.fods` is a spreadsheet for people who want to
  change a number and see the result. It is delivered as `.xlsx`.

## Measured, derived and assumed

Every input says how much to trust it:

- **measured**: read from a run of the load harness or from a capture of a real
  deployment.
- **derived**: computed from something measured, or a documented product
  default (a shipped retention, a polling interval, a constant in the product's
  concurrency cap).
- **assumed**: a planning value or a placeholder nobody has measured.

Each output carries the weakest provenance of the inputs it uses: **assumed** if
any of them is assumed, otherwise **derived** if any is derived, otherwise
**measured**. Change an input's provenance and every output that uses it
updates. The Assumptions sheet lists every input currently marked assumed with
its source, which is the list to replace with measurements.

## The spreadsheet

Three sheets:

- **Inputs**: one row per input, with its value (shaded cells are the ones to
  edit), provenance, source and unit. Four optional rows at the bottom take
  measured results; leave them blank to use the formulas.
- **Outputs**: every figure, its unit and its provenance, with the working
  figures it builds on (the section named Working) above the results.
- **Assumptions**: the inputs marked assumed, found by formula.

Inputs and outputs are named ranges, so a formula reads like the ones below
(`peakConcurrency`, `runsPerPod`). The helper columns "Rank" hold 2 for assumed,
1 for derived and 0 for measured; an output's rank is the largest rank among
the inputs it uses, and its provenance is read from that rank.

### Editing

1. Open the `.fods` in LibreOffice, change shaded cells only, and save in the
   same format (Flat XML ODF Spreadsheet), so the diff stays reviewable.
2. Run `node scripts/sizing/check-calculator.mjs --inputs <file>` with a JSON
   inputs file holding the same values (same shape as
   `scripts/sizing/inputs.example.json`) to confirm the sheet still equals the
   model. Without `--inputs` it compares against the example inputs, so it
   passes only for the example values.
3. Changing a formula means changing `scripts/sizing/model.mjs` first, then the
   sheet, then running the check.

The sheet has fixed rows for the three tables that are stored per run (`runs`,
`steps`, `schedule_log`). A different set of tables needs the model and the sheet
changed together.

### Exporting for delivery

```bash
node scripts/sizing/check-calculator.mjs --xlsx sizing-calculator.xlsx
```

This checks the sheet against the model, and only if they match converts it
with LibreOffice (headless) to `.xlsx`. Formulas and named ranges are kept.
LibreOffice must be installed; without it the command exits 2.

## How the model and the sheet relate

`scripts/sizing/model.mjs` is the source of truth. The sheet mirrors its
arithmetic, and `check-calculator.mjs` is the guard that keeps them equal: it
recalculates the sheet with LibreOffice, then compares every output's value (to
within rounding) and provenance with the model's. It exits 0 on a match, 1
listing the mismatches, 2 when LibreOffice is absent. CI has no LibreOffice, so
run it by hand after changing either side.

LibreOffice keeps the results a file has cached and does not recalculate them on
load. The check therefore strips every cached result from the formula cells of
a temporary copy before converting, so the values it reads are always computed.
The committed `.fods` carries no cached results for the same reason.

## Inputs

| Input | Meaning |
|---|---|
| `tests` | Tests deployed. |
| `locations` | Locations each test runs from; every location runs every test. |
| `intervalSec` | Seconds between runs of a test. |
| `runLengthSec` | Typical time one run holds its slot: from its claim, before the browser process starts, to the process's exit. |
| `staggerMode` | `today`: starts spread over at most `staggerMaxSec`, and at most half the interval. `wide`: spread over the whole interval. |
| `staggerMaxSec` | Longest start offset in `today` mode. |
| `apiShare`, `apiCostFactor` | Share of tests that open no browser, and what one of them costs relative to a browser run. |
| `perRunThreads`, `perRunMemMb`, `perRunCpuCores`, `perRunShmMb` | Cost of one browser run. |
| `fixedThreads`, `fixedMemMb`, `fixedCpuCores` | Fixed cost of a worker container, however many runs it holds. |
| `pidLimit`, `podMemLimitMb`, `podCpuLimitCores` | The pod limits being tested. |
| `spareWorkers` | Pods added on top of the peak. |
| `placementSkewTests` | How many more tests placement may give one worker than another. |
| `controlPlaneCpuCores`, `controlPlaneMemMb`, `workerVolumeGb` | Control plane and worker volume figures, carried to the output unchanged. |
| `endpoints`, `slos`, `monitors` | Counts of the other devices on the Skylar One side. |
| `pollsPerTest`, `pollIntervalMin`, `discoveryIntervalMin` | How the PowerPack polls: results polls per test per cycle, cycle length, discovery cycle length. |
| `rateLimitPerMin` | Machine rate limit per client address per route. |
| `retentionDays_<table>`, `bytesPerRun_<table>` | Retention and stored size per run, for each of `runs`, `steps` and `schedule_log`. |
| `measured.ceilingRunsPerPod` | Optional: the most runs one pod held before it stopped reporting truthfully. The sheet's row is `measuredCeilingRunsPerPod`. |
| `measured.ceilingPeakMemMb` | Optional: one pod's memory at that ceiling. A pod is never sized below it. The sheet's row is `measuredCeilingPeakMemMb`. |
| `measured.peakConcurrency.today`, `measured.peakConcurrency.wide` | Optional: runs in flight at the peak, measured under each stagger. The sheet's rows are `measuredPeakToday` and `measuredPeakWide`. |

In an inputs file the four optional figures sit under one `measured` object,
for example `"measured": {"ceilingRunsPerPod": {"value": 15, "provenance":
"measured", "source": "..."}}`. `today` is the narrow spread
(`START_SPREAD=narrow`) and `wide` the default.

## Formulas

Each is stated once. "ceil" and "floor" are taken after a 1e-9 tolerance so a
value that is whole in theory is not pushed up by floating-point noise.

- **runs** = tests x locations.
- **window** = `today`: min(staggerMaxSec, intervalSec / 2); `wide`: intervalSec.
- **share** = min(runLengthSec, window) / window, or 0 when the window is 0.
- **averageConcurrency** = runs x runLengthSec / intervalSec.
- **peakConcurrency** = the measured peak for the chosen stagger when that cell
  is filled, otherwise runs x share.
- **Blended run cost**, for each of threads, memory, CPU and shared memory:
  when apiShare > 0, cost x (1 - apiShare + apiShare x apiCostFactor); else cost.
- **Runs by limit**: by PIDs = floor((pidLimit - fixedThreads) / threads);
  by memory = floor((podMemLimitMb - fixedMemMb) / memory); by CPU =
  floor((podCpuLimitCores - fixedCpuCores) / CPU).
- **runsPerPod** = measured.ceilingRunsPerPod - 1 when that cell is filled,
  otherwise the smallest of the three by-limit values. It is the pod's
  `MAX_CONCURRENT_RUNS`.
- **skewRuns** = placementSkewTests x share.
- **pods** (for a peak p) = 0 when p is 0; otherwise the smallest n for which
  p / n + skewRuns <= runsPerPod, plus spareWorkers. The model finds n by
  counting up from ceil(p / runsPerPod). The sheet has no loop, and computes the
  same n as max(ceil(p / runsPerPod), ceil(p / (runsPerPod - skewRuns))). The
  two agree whenever runsPerPod > skewRuns, which is the only case with an
  answer; otherwise the sheet shows #N/A and the model reports an error
  naming the skew. The parity check covers the example inputs and
  variants that sit on the boundary.
- **perPodPeak** = peak / (pods - spareWorkers) + skewRuns.
- **Per pod**: CPU request = CPU x runsPerPod + fixedCpuCores; memory (request
  and limit) = ceil(memory x runsPerPod + fixedMemMb), or ceil(the measured
  ceiling's peak memory) when that is larger and both measured ceiling cells are
  filled; PID limit = ceil(threads x runsPerPod + fixedThreads); shared memory =
  max(0, ceil(shared memory x runsPerPod)).
- **slowDay** (runs twice as long, not sized for) = pods computed with the peak
  runs x min(2 x runLengthSec, window) / window; with a measured peak, min(runs,
  2 x the measured peak).
- **sl1Devices** = tests + locations + endpoints + slos + monitors.
- **Results polls**: per cycle = pollsPerTest x tests; per minute, even = per
  cycle / pollIntervalMin; per minute, burst = per cycle.
- **Status polls**: per minute, even = monitors / pollIntervalMin + monitors /
  discoveryIntervalMin; burst = 2 x monitors.
- **sl1CollectorAddressesBurst** = max(ceil(results burst / rateLimitPerMin),
  ceil(status burst / rateLimitPerMin)).
- **Control plane CPU, control plane memory, worker volume** = the input, with
  its provenance.
- **runsPerDay** = runs x 86400 / intervalSec.
- **Storage** for a table = runsPerDay x bytesPerRun_table x retentionDays_table,
  in bytes; the total is the sum over the tables.

## What was measured

A load run in December 2026 measured 700 browser tests on five-minute
schedules, on worker pods of 2 CPU and 4 GiB. Its stand-in tests were calibrated
against a capture of real tests, and their median run held its slot for 28.6 s.

| Figure | Value | Provenance |
|---|---|---|
| Threads per run, and fixed per container | 85, and 11 | measured (fit over 1.3 million samples, r² 0.99) |
| Memory per run, and fixed per container | 221 MiB, and 107 MiB | measured (r² 0.99) |
| CPU per run | about 0.14 cores | derived: CPU comes in a burst at each run's start, so it fits no per-run line (r² 0.001); a 2-CPU pod held 14 runs with no slower runs |
| Shared memory per run | 0 | measured: Playwright starts Chromium with `--disable-dev-shm-usage` |
| One 2 CPU / 4 GiB pod's ceiling | 15 runs, at 4,013 MiB | measured; the next step was killed for memory |
| Fleet peak, narrow and wide spread | 188 and 78 runs | measured |
| Control plane peak | 1.0 core, 558 MiB | measured |
| Database for 700 tests at the shipped retention | 18.6 GB | derived from a database aged with generated history |

## Limits of the model

- **Pods share the peak unevenly.** The pods formula spreads the fleet's peak
  evenly over the pods. Each pod's own tests can start close together, so a
  single pod's peak is higher than its share. At 700 tests on 16 pods with the
  wide spread, pods averaged about 4 runs each but reached 7 to 13. With few
  pods running close to their cap, add a pod or two: for 700 tests the model
  gives 7 pods, and a simulation of each pod's starts, calibrated on the
  measured per-pod peaks, gave 8 (plus the spare): with 7, 4 runs in 100
  waited for a slot; with 8, 1 in 100, for at most 8 s.
- **The CPU figure is not a fit.** Treat CPU per run as derived from a pod size
  that worked, not as a cost to scale linearly.
- **Not measured:** API-only runs (`apiCostFactor`), more than one location, and
  what each collection costs Skylar One's collectors.
