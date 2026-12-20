#!/usr/bin/env bash
# synth-diag.sh: collect a read-only performance snapshot of a Synthetic Monitor.
#
# Run it on the host that runs the monitor container, as the user that runs the
# containers (rootless Podman: that user, no sudo). It needs bash and docker or
# podman on the host; everything else runs with the node inside the monitor
# container. It changes nothing: it reads the database read-only, reads the
# container's logs and cgroup files, and times two read-only endpoints.
#
# It never collects environment variables, .env, credentials, specs, run output,
# screenshots or traces. Test names are included unless --hide-names is given.
# Every file it writes is plain text: read them before you send them.
#
#   ./synth-diag.sh                 # 6-minute sample, last 48 h of logs
#   ./synth-diag.sh --minutes 11    # sample two 5-minute cycles
#   ./synth-diag.sh --hide-names    # replace test names with test-1, test-2...
#   ./synth-diag.sh --container my-monitor --runtime podman
#   SYNTH_API_TOKEN=smk_... ./synth-diag.sh   # time /api/monitor/status on a monitor that requires API tokens
#
# A monitor that requires API tokens refuses /api/monitor/status without one.
# Give a token in SYNTH_API_TOKEN (never as an argument, which other users can
# see): it is passed into the container by name, sent to that one route, and
# written nowhere. Without one, sample.jsonl says the route was not sampled.
#
# Output: ./synth-diag-<UTC time>/ and ./synth-diag-<UTC time>.tar.gz
#
# summary.txt states the monitor's version, and whether the two indexes that
# v0.26.2 and later create (idx_steps_parent_step_id, idx_schedule_log_run_id)
# exist. Its query-plan check runs its own unpinned copy of the two
# /api/monitor/status queries; judge the monitor by the timed
# /api/monitor/status calls, not by that plan.
set -uo pipefail

VERSION=2
MINUTES=6
HOURS=48
CONTAINER=""
RUNTIME=""
HIDE_NAMES=0

while [ $# -gt 0 ]; do
  case "$1" in
    --minutes) MINUTES="$2"; shift 2 ;;
    --hours) HOURS="$2"; shift 2 ;;
    --container) CONTAINER="$2"; shift 2 ;;
    --runtime) RUNTIME="$2"; shift 2 ;;
    --hide-names) HIDE_NAMES=1; shift ;;
    -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done
case "$MINUTES" in ''|*[!0-9]*) echo "--minutes must be a whole number" >&2; exit 2 ;; esac
case "$HOURS" in ''|*[!0-9]*) echo "--hours must be a whole number" >&2; exit 2 ;; esac

# ── Find the runtime and the monitor container ─────────────────────────────
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1 && [ -n "$(podman ps -q 2>/dev/null)" ]; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  elif command -v podman >/dev/null 2>&1; then RUNTIME=podman
  else echo "neither docker nor podman found" >&2; exit 1; fi
fi
if [ -z "$CONTAINER" ]; then
  # The monitor is the running container whose image is the monitor image, not nginx.
  CONTAINER=$($RUNTIME ps --format '{{.Names}} {{.Image}}' | awk '$2 ~ /synth-monitor/ && $2 !~ /nginx/ && $1 !~ /nginx/ {print $1; exit}')
fi
if [ -z "$CONTAINER" ]; then
  echo "could not find the monitor container; running containers are:" >&2
  $RUNTIME ps --format '  {{.Names}}  {{.Image}}' >&2
  echo "name it with --container <name>" >&2; exit 1
fi

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
OUT="synth-diag-$STAMP"
mkdir -p "$OUT" || exit 1
echo "runtime: $RUNTIME   container: $CONTAINER   output: $OUT/"

xnode() { "$RUNTIME" exec -i "$CONTAINER" node --input-type=module -e "$1" -- "${@:2}"; }

# ── 1. Host ──────────────────────────────────────────────────────────────
{
  echo "synth-diag version $VERSION, collected $(date -u +%FT%TZ)"
  echo "runtime: $RUNTIME $($RUNTIME --version 2>/dev/null | head -1)"
  echo "kernel: $(uname -srm)"
  [ -r /etc/os-release ] && echo "os: $(. /etc/os-release; echo "$PRETTY_NAME")"
  echo "cpus: $(nproc)   model: $( (lscpu 2>/dev/null | awk -F': *' '/^Model name/ {print $2; exit}') || true)"
  echo "cgroup: $(stat -fc %T /sys/fs/cgroup 2>/dev/null)"
  echo "uptime/load: $(uptime)"
  echo; free -m
  echo; df -h / "${HOME:-/}" 2>/dev/null
  for p in cpu memory io; do [ -r /proc/pressure/$p ] && { echo; echo "pressure $p:"; cat /proc/pressure/$p; }; done
} > "$OUT/host.txt" 2>&1

# ── 2. Containers (limits and state; never the environment) ────────────────
{
  $RUNTIME ps -a --format '{{.Names}}  {{.Image}}  {{.Status}}'
  echo
  for c in $($RUNTIME ps --format '{{.Names}}'); do
    $RUNTIME inspect "$c" --format "$c: image={{.Config.Image}} created={{.Created}} started={{.State.StartedAt}} restarts={{.RestartCount}} health={{if .State.Health}}{{.State.Health.Status}}{{end}} pids_limit={{.HostConfig.PidsLimit}} memory={{.HostConfig.Memory}} nano_cpus={{.HostConfig.NanoCpus}} cpu_quota={{.HostConfig.CpuQuota}} shm={{.HostConfig.ShmSize}} log={{.HostConfig.LogConfig.Type}}" 2>&1
  done
  echo; echo "images:"; $RUNTIME images --format '{{.Repository}}:{{.Tag}}  {{.ID}}  {{.CreatedAt}}' | grep -i synth
} > "$OUT/containers.txt" 2>&1

# ── 3. Monitor: health, config lines from the log, cgroup limits ───────────
HEALTH_JS='
const r = await fetch("http://127.0.0.1:" + (process.env.PORT || 8000) + "/api/health");
console.log(JSON.stringify(await r.json(), null, 1));'
{
  echo "health:"; xnode "$HEALTH_JS" 2>&1
  # The monitor repeats one configuration line every hour, so the newest is in the log
  # however long ago the startup lines rotated out. An earlier release writes none.
  echo; echo "configuration (the newest summary line):"
  CONFIG_LINE=$($RUNTIME logs "$CONTAINER" 2>&1 | grep -F '[config] Configuration:' | tail -n 1)
  echo "${CONFIG_LINE:-  (none in the log: an earlier release, or the log was not collected)}"
  echo; echo "startup lines (first of each still in the log; gone once the log has rotated):"
  $RUNTIME logs "$CONTAINER" 2>&1 | grep -E '^\[config\]|Concurrency cap|Telemetry: (on|off)|schema|migrat' | grep -vF '[config] Configuration:' | awk '!seen[$0]++' | head -40
} > "$OUT/monitor.txt" 2>&1

# ── 4. Database: sizes, counts and run history (read-only) ──────────────────
DB_JS='
import { createRequire } from "node:module";
import { statSync } from "node:fs";
const require = createRequire("/app/package.json");
const Database = require("better-sqlite3");
const path = process.env.DB_PATH || "/data/synth-monitor.db";
const hide = process.argv[1] === "1";
const db = new Database(path, { readonly: true, fileMustExist: true });
db.pragma("busy_timeout = 5000");
const size = (p) => { try { return statSync(p).size; } catch { return null; } };
const cols = (t) => db.prepare(`PRAGMA table_info(${t})`).all().map((c) => c.name);
const tables = db.prepare("SELECT name FROM sqlite_master WHERE type = ? AND name NOT LIKE ? ORDER BY name").all("table", "sqlite_%").map((r) => r.name);
const pct = (a, p) => (a.length ? a[Math.min(a.length - 1, Math.floor(a.length * p))] : null);
const names = new Map();
const nm = (n) => { if (!hide) return n; if (!names.has(n)) names.set(n, `test-${names.size + 1}`); return names.get(n); };
const out = {};
out.db = { path, bytes: size(path), wal_bytes: size(path + "-wal"),
  page_size: db.pragma("page_size", { simple: true }), page_count: db.pragma("page_count", { simple: true }),
  freelist_count: db.pragma("freelist_count", { simple: true }), journal_mode: db.pragma("journal_mode", { simple: true }) };
out.schema_version = tables.includes("schema_version") ? db.prepare("SELECT version FROM schema_version").get()?.version : null;
out.row_counts = Object.fromEntries(tables.map((t) => [t, db.prepare(`SELECT COUNT(*) AS n FROM "${t}"`).get().n]));
out.tests = db.prepare("SELECT enabled, cron_schedule FROM tests").all().reduce((a, t) => {
  const k = `${t.enabled ? "enabled" : "disabled"} ${t.cron_schedule ?? "(none)"}`; a[k] = (a[k] ?? 0) + 1; return a; }, {});
const runCols = cols("runs");
const trig = runCols.includes("trigger") ? "trigger" : "NULL AS trigger";
const fault = runCols.includes("monitor_fault") ? "monitor_fault" : "NULL AS monitor_fault";
// runs.started_at is ISO with a T; compare with an ISO cutoff.
const since = (days) => new Date(Date.now() - days * 86400e3).toISOString();
const runs = db.prepare(`SELECT test_name, status, duration_ms, started_at, ${fault}, ${trig} FROM runs WHERE started_at >= ? ORDER BY started_at`).all(since(35)).filter((r) => r.trigger !== "trial");
const byDay = new Map(); const byTestDay = new Map();
for (const r of runs) {
  const day = r.started_at.slice(0, 10);
  if (!byDay.has(day)) byDay.set(day, { runs: 0, failed: 0, monitor_faults: 0, d: [] });
  const b = byDay.get(day); b.runs++; if (r.status !== "passed") b.failed++; if (r.monitor_fault) b.monitor_faults++; b.d.push(r.duration_ms);
  const k = nm(r.test_name); if (!byTestDay.has(k)) byTestDay.set(k, new Map());
  const td = byTestDay.get(k); if (!td.has(day)) td.set(day, []); td.get(day).push(r.duration_ms);
}
out.runs_by_day = [...byDay].map(([day, b]) => { b.d.sort((x, y) => x - y);
  return { day, runs: b.runs, failed: b.failed, monitor_faults: b.monitor_faults, p50_ms: pct(b.d, 0.5), p95_ms: pct(b.d, 0.95) }; });
out.median_duration_ms_by_test_and_day = Object.fromEntries([...byTestDay].map(([t, m]) => [t,
  Object.fromEntries([...m].map(([day, d]) => { d.sort((x, y) => x - y); return [day, pct(d, 0.5)]; }))]));
// Run starts per 5 minutes over the last 48 hours: a hole here is a gap SL1 would show.
const recent = runs.filter((r) => r.started_at >= since(2));
const buckets = new Map();
for (const r of recent) { const t = Date.parse(r.started_at); const k = new Date(Math.floor(t / 300e3) * 300e3).toISOString().slice(0, 16); buckets.set(k, (buckets.get(k) ?? 0) + 1); }
const all = []; for (let t = Math.floor((Date.now() - 2 * 86400e3) / 300e3) * 300e3; t < Date.now() - 300e3; t += 300e3) all.push(new Date(t).toISOString().slice(0, 16));
const counts = all.map((k) => buckets.get(k) ?? 0); const med = pct([...counts].sort((a, b) => a - b), 0.5);
out.run_starts_per_5min_last_48h = { median: med, low_buckets: all.filter((k, i) => counts[i] < med / 2).map((k) => `${k}Z ${buckets.get(k) ?? 0}`) };
// The scheduler'"'"'s own record: attempts, skips, queue waits.
const slCols = cols("schedule_log");
const pick = (c, alt) => (slCols.includes(c) ? c : `${alt} AS ${c}`);
const sl = db.prepare(`SELECT triggered_at, completed_at, status, run_id, ${pick("trigger", "NULL")}, ${pick("skip_reason", "NULL")}, ${pick("queue_wait_ms", "NULL")}, ${pick("in_flight", "NULL")}, ${pick("monitor_fault", "NULL")} FROM schedule_log WHERE triggered_at >= ?`).all(since(35).replace("T", " ").slice(0, 19));
const slDay = new Map();
for (const s of sl) { if (s.trigger === "trial") continue; const day = s.triggered_at.slice(0, 10);
  if (!slDay.has(day)) slDay.set(day, { attempts: 0, no_run: 0, statuses: {}, skips: {}, faults: {}, q: [], inflight_max: 0 });
  const b = slDay.get(day); b.attempts++; if (!s.run_id) b.no_run++;
  b.statuses[s.status ?? "null"] = (b.statuses[s.status ?? "null"] ?? 0) + 1;
  if (s.skip_reason) b.skips[s.skip_reason] = (b.skips[s.skip_reason] ?? 0) + 1;
  if (s.monitor_fault) b.faults[s.monitor_fault] = (b.faults[s.monitor_fault] ?? 0) + 1;
  if (s.queue_wait_ms != null) b.q.push(s.queue_wait_ms); if (s.in_flight != null) b.inflight_max = Math.max(b.inflight_max, s.in_flight); }
out.schedule_log_by_day = [...slDay].map(([day, b]) => { b.q.sort((x, y) => x - y);
  return { day, attempts: b.attempts, without_run: b.no_run, statuses: b.statuses, skips: b.skips, monitor_faults: b.faults,
    queue_wait_p95_ms: pct(b.q, 0.95), queue_wait_max_ms: b.q.at(-1) ?? null, in_flight_max: b.inflight_max }; });
// Known checks. The two status queries below are copies kept by this script, without INDEXED BY,
// so on v0.26.2 and later they still show what an unpinned query does; they are not the plan of the monitor.
// The real measure is the timed /api/monitor/status calls in sample.jsonl.
const plan = (sql, ...a) => db.prepare("EXPLAIN QUERY PLAN " + sql).all(...a).map((p) => p.detail).join(" / ");
const timed = (sql, ...a) => { const st = db.prepare(sql); const t0 = performance.now(); st.all(...a); return +(performance.now() - t0).toFixed(1); };
const cutoff = since(1).replace("T", " ").slice(0, 19);
// "partial" (v0.26.2, or the current tune script), "whole" (an earlier tune script; v0.26.2 rebuilds it), or "missing".
const hasIdx = (n) => { const r = db.prepare("SELECT sql FROM sqlite_master WHERE type = ? AND name = ?").get("index", n);
  return !r ? "missing" : /\bWHERE\b/i.test(r.sql) ? "partial" : "whole"; };
out.query_plan_check = { sqlite_stat1: !!db.prepare("SELECT 1 FROM sqlite_master WHERE type = ? AND name = ?").get("table", "sqlite_stat1"),
  fk_indexes: { idx_steps_parent_step_id: hasIdx("idx_steps_parent_step_id"), idx_schedule_log_run_id: hasIdx("idx_schedule_log_run_id") },
  unpinned_status_queries: {} };
if (slCols.includes("monitor_fault")) {
  const q = "SELECT test_name, monitor_fault, MAX(triggered_at) AS last_at FROM schedule_log WHERE monitor_fault IS NOT NULL AND trigger IS NOT ? AND triggered_at >= ? GROUP BY test_name ORDER BY test_name";
  out.query_plan_check.unpinned_status_queries.monitor_faults = { ms: timed(q, "trial", cutoff), plan: plan(q, "trial", cutoff) }; }
if (slCols.includes("skip_reason")) {
  const q = "SELECT test_name, MAX(triggered_at) AS last_at FROM schedule_log WHERE trigger = ? AND skip_reason = ? AND triggered_at >= ? GROUP BY test_name ORDER BY test_name";
  out.query_plan_check.unpinned_status_queries.capacity_skips = { ms: timed(q, "cron", "at-capacity", cutoff), plan: plan(q, "cron", "at-capacity", cutoff) }; }
console.log(JSON.stringify(out, null, 1));
// The name-to-alias map, on its own last line, so the log reading below gives each test the same alias.
// The shell strips it before database.json is written and never keeps it in the bundle.
if (hide) console.log(JSON.stringify(Object.fromEntries(names)));'
echo "reading the database (read-only)..."
DB_RAW=$(xnode "$DB_JS" "$HIDE_NAMES" 2> "$OUT/database.err")
NAME_ALIASES="{}"
if [ "$HIDE_NAMES" = 1 ]; then
  NAME_ALIASES=$(printf '%s\n' "$DB_RAW" | tail -n 1)
  printf '%s\n' "$DB_RAW" | sed '$d' > "$OUT/database.json"
else
  printf '%s\n' "$DB_RAW" > "$OUT/database.json"
fi

# ── 5. Logs: request times by route, slowest requests, warnings by message ──
LOG_JS='
import { createInterface } from "node:readline";
const rl = createInterface({ input: process.stdin, crlfDelay: Infinity });
const pending = new Map(); const routes = new Map(); const slow = []; const msgs = new Map(); const hourly = new Map();
let lines = 0, first = null, last = null;
// Telemetry lines (synth_telemetry). The newest configuration or startup line holding the telemetry
// setting is read from the whole log by the shell and passed in.
const hide = process.argv[1] === "1"; const startup = process.argv[2] ?? "";
let aliases = {}; try { aliases = JSON.parse(process.argv[3] || "{}"); } catch {}
const minutes = []; const events = []; let malformed = 0;
const dbAgg = new Map(); const jobAgg = new Map(); const names = new Map(Object.entries(aliases));
let nextAlias = Math.max(0, ...[...names.values()].map((a) => Number(String(a).replace("test-", "")) || 0)) + 1;
const nm = (n) => { if (n == null || !hide) return n; if (!names.has(n)) names.set(n, `test-${nextAlias++}`); return names.get(n); };
const merge = (m, o) => { const a = m.get(o.name) ?? { name: o.name, n: 0, slow: 0, total_ms: 0, max_ms: 0, p95_ms: 0 };
  a.n += o.n; a.slow += o.slow; a.total_ms = Math.round((a.total_ms + o.total_ms) * 10) / 10; a.max_ms = Math.max(a.max_ms, o.max_ms); a.p95_ms = Math.max(a.p95_ms, o.p95_ms); m.set(o.name, a); };
function telemetry(line) {
  try {
    const j = JSON.parse(line.slice(line.indexOf("{")));
    if (j.kind === "minute") {
      if (typeof j.loop.max_ms !== "number") throw new Error("no loop");
      for (const o of j.db?.ops ?? []) merge(dbAgg, o);
      for (const o of j.jobs ?? []) merge(jobAgg, o);
      minutes.push({ role: j.role, from: j.from, to: j.to, window_s: j.window_s, loop: j.loop });
    } else if (j.kind === "event") {
      events.push({ ...j, test: nm(j.test ?? null) });
    } else throw new Error("unknown kind");
  } catch { malformed++; }
}
// Collapse a URL to a route shape: no query string, numbers and long segments masked.
const shape = (u) => (u ?? "?").split("?")[0].split("/").map((s) => (/^\d+$/.test(s) ? ":n" : s.length > 24 ? ":s" : s)).join("/")
  .replace(/^\/ui\/tests\/[^/]+/, "/ui/tests/:name").replace(/^\/api\/tests\/[^/]+/, "/api/tests/:name");
for await (const line of rl) {
  lines++;
  if (line.includes("synth_telemetry")) { telemetry(line); continue; }
  let j; try { j = JSON.parse(line.slice(line.indexOf("{"))); } catch { continue; }
  if (j.time) { first ??= j.time; last = j.time; }
  if (j.msg === "incoming request" && j.reqId) { pending.set(j.reqId, shape(j.req?.url)); if (pending.size > 5000) pending.delete(pending.keys().next().value); continue; }
  if (j.msg === "request completed" && j.reqId) {
    const r = pending.get(j.reqId) ?? "?"; pending.delete(j.reqId); const ms = j.responseTime ?? 0;
    if (!routes.has(r)) routes.set(r, []); routes.get(r).push(ms);
    const h = new Date(j.time).toISOString().slice(0, 13); if (!hourly.has(h)) hourly.set(h, []); hourly.get(h).push(ms);
    if (ms >= 1000) slow.push({ at: new Date(j.time).toISOString(), route: r, ms: Math.round(ms), status: j.res?.statusCode });
    continue; }
  if (j.level >= 40) { const k = `${j.level >= 50 ? "error" : "warn"}: ${String(j.msg ?? "").replace(/\d+/g, "#").slice(0, 120)}`; msgs.set(k, (msgs.get(k) ?? 0) + 1); }
}
const pct = (a, p) => a[Math.min(a.length - 1, Math.floor(a.length * p))];
const stat = (a) => { a.sort((x, y) => x - y); return { n: a.length, p50: +pct(a, 0.5).toFixed(1), p95: +pct(a, 0.95).toFixed(1), p99: +pct(a, 0.99).toFixed(1), max: +a.at(-1).toFixed(1) }; };
// Telemetry summary. A stall caused by a timed operation writes two event lines, so events whose
// time windows overlap are listed as one incident.
const top = (m, k) => [...m.values()].sort((a, b) => b.max_ms - a.max_ms).slice(0, k);
const worst = minutes.slice().sort((a, b) => b.loop.max_ms - a.loop.max_ms).slice(0, 5);
const isTimed = (e) => ["db", "job", "stall"].includes(e.what) && Number.isFinite(Date.parse(e.started)) && typeof e.ms === "number";
const timed = events.filter(isTimed).map((e) => ({ ...e, t0: Date.parse(e.started) })).sort((a, b) => a.t0 - b.t0);
const incidents = [];
for (const e of timed) {
  const cur = incidents.at(-1);
  if (cur && e.t0 <= cur.end) { cur.events.push(e); cur.end = Math.max(cur.end, e.t0 + e.ms); }
  else incidents.push({ t0: e.t0, end: e.t0 + e.ms, events: [e] });
}
const incOut = incidents.map((i) => ({ started: new Date(i.t0).toISOString(), ms: Math.round(i.end - i.t0),
  events: i.events.map(({ t0, synth_telemetry, kind, ...e }) => e) }));
const untimed = events.filter((e) => !isTimed(e)).map(({ synth_telemetry, kind, ...e }) => e);
const startupText = startup.match(/Telemetry: [^"]*/)?.[0] ?? null;
const status = minutes.length + events.length + malformed > 0 ? "telemetry on"
  : startupText === null ? "telemetry absent (an earlier release, or the log was not collected)"
  : /Telemetry: off/.test(startupText) ? "telemetry off" : "telemetry on, but no telemetry lines in the part of the log that was read";
const dbTop = top(dbAgg, 10), jobTop = top(jobAgg, 10);
const rep = [status];
if (startupText) rep.push(`configuration or startup line: ${startupText}`);
if (minutes.length + events.length + malformed > 0) {
  rep.push(`${minutes.length} minute lines, ${events.length} event lines, ${malformed} malformed lines skipped`);
  rep.push("worst minutes by event loop max:", ...worst.map((m) => `  ${m.from} ${m.window_s} s: loop max ${m.loop.max_ms} ms, p99 ${m.loop.p99_ms} ms, mean ${m.loop.mean_ms} ms`));
  rep.push("slowest database operations (max ms, then runs, slow runs, total ms):", ...dbTop.map((o) => `  ${o.name}: ${o.max_ms} ms, ${o.n} runs, ${o.slow} slow, ${o.total_ms} ms total`));
  rep.push("slowest jobs:", ...jobTop.map((o) => `  ${o.name}: ${o.max_ms} ms, ${o.n} runs, ${o.slow} slow, ${o.total_ms} ms total`));
  rep.push("incidents (events with overlapping time windows are one incident):", ...incOut.map((i) => `  ${i.started} ${i.ms} ms: ` +
    i.events.map((e) => `${e.what}${e.name ? " " + e.name : ""}${e.test ? " (" + e.test + ")" : ""} ${e.ms} ms`).join("; ")));
  rep.push("missed or other events:", ...untimed.map((e) => `  ${e.what}${e.test ? " (" + e.test + ")" : ""}${e.tick ? " tick " + e.tick : ""}`));
}
console.log(JSON.stringify({
  log_lines: lines, from: first && new Date(first).toISOString(), to: last && new Date(last).toISOString(),
  requests_by_route_ms: Object.fromEntries([...routes].sort((a, b) => b[1].length - a[1].length).map(([r, a]) => [r, stat(a)])),
  requests_by_hour_ms: Object.fromEntries([...hourly].map(([h, a]) => [h + ":00Z", stat(a)])),
  requests_over_1s: slow.length, slowest: slow.sort((a, b) => b.ms - a.ms).slice(0, 40),
  warnings_and_errors: Object.fromEntries([...msgs].sort((a, b) => b[1] - a[1]).slice(0, 40)),
  telemetry: { status, startup: startupText, minutes: minutes.length, malformed, worst_minutes: worst, slowest_db_ops: dbTop, slowest_jobs: jobTop, incidents: incOut, untimed_events: untimed },
  telemetry_report: rep,
}, null, 1));'
echo "reading the last ${HOURS} h of the monitor's log..."
# The telemetry setting is read from the whole log, not only the last ${HOURS} h: from the
# hourly configuration line (Telemetry: is its last part), or on an earlier release from the
# startup line, which is written once. The last one counts: a restart with a changed setting
# writes a new one.
TELEMETRY_START=$($RUNTIME logs "$CONTAINER" 2>&1 | grep -E 'Telemetry: (on|off)' | tail -n 1)
$RUNTIME logs --since "${HOURS}h" "$CONTAINER" 2>&1 | "$RUNTIME" exec -i "$CONTAINER" node --input-type=module -e "$LOG_JS" -- "$HIDE_NAMES" "$TELEMETRY_START" "$NAME_ALIASES" > "$OUT/logs.json" 2> "$OUT/logs.err"

# ── 6. Live sample: container cgroup, endpoint times, host CPU ──────────────
SAMPLE_JS='
import { readFileSync, existsSync } from "node:fs";
const minutes = Number(process.argv[1]); const port = process.env.PORT || 8000;
const rd = (p) => { try { return readFileSync(p, "utf8").trim(); } catch { return null; } };
const num = (p) => { const v = rd(p); return v === null || v === "max" ? v : Number(v); };
const v2 = existsSync("/sys/fs/cgroup/cgroup.controllers");
const kv = (t) => Object.fromEntries((t ?? "").split("\n").map((l) => l.split(" ")).filter((p) => p.length === 2).map(([k, v]) => [k, Number(v)]));
function cg() {
  if (v2) { const c = kv(rd("/sys/fs/cgroup/cpu.stat")); return { cpu_us: c.usage_usec, throttled: c.nr_throttled ?? null,
    pids: num("/sys/fs/cgroup/pids.current"), pids_max: num("/sys/fs/cgroup/pids.max"),
    mem: num("/sys/fs/cgroup/memory.current"), mem_max: num("/sys/fs/cgroup/memory.max"),
    shmem: kv(rd("/sys/fs/cgroup/memory.stat")).shmem ?? null, oom_kill: kv(rd("/sys/fs/cgroup/memory.events")).oom_kill ?? null, cpu_max: rd("/sys/fs/cgroup/cpu.max") }; }
  const ns = num("/sys/fs/cgroup/cpuacct/cpuacct.usage") ?? num("/sys/fs/cgroup/cpu,cpuacct/cpuacct.usage");
  return { cpu_us: ns == null ? null : ns / 1000, throttled: kv(rd("/sys/fs/cgroup/cpu/cpu.stat")).nr_throttled ?? null,
    pids: num("/sys/fs/cgroup/pids/pids.current"), pids_max: num("/sys/fs/cgroup/pids/pids.max"),
    mem: num("/sys/fs/cgroup/memory/memory.usage_in_bytes"), mem_max: num("/sys/fs/cgroup/memory/memory.limit_in_bytes"), shmem: null, oom_kill: null, cpu_max: null };
}
const token = (process.env.SYNTH_API_TOKEN || "").trim();
async function time(path, auth) { const t0 = performance.now();
  try { const r = await fetch(`http://127.0.0.1:${port}${path}`, { signal: AbortSignal.timeout(30000), ...(auth ? { headers: { authorization: `Bearer ${auth}` } } : {}) }); await r.arrayBuffer(); return { s: r.status, ms: +(performance.now() - t0).toFixed(1) }; }
  catch (e) { return { s: e.name, ms: +(performance.now() - t0).toFixed(1) }; } }
// /api/monitor/status is timed three times only: on an affected version each call
// holds the server for seconds, so sampling it would cause the slowness it measures.
// Refused for want of a token, it is not timed: a refusal says nothing about speed.
const statusTimes = []; let statusNote;
for (let i = 0; i < 3; i++) { const c = await time("/api/monitor/status", token);
  if (c.s === 401 && !token) { statusNote = "not sampled: this monitor requires API tokens; give one as SYNTH_API_TOKEN to time /api/monitor/status"; break; }
  statusTimes.push(c); await new Promise((r) => setTimeout(r, 2000)); }
console.log(JSON.stringify({ cgroup: v2 ? "v2" : "v1", limits: (({ pids_max, mem_max, cpu_max }) => ({ pids_max, mem_max, cpu_max }))(cg()), monitor_status_ms: statusTimes, ...(statusNote ? { monitor_status_note: statusNote } : {}) }));
let prev = cg(), prevT = performance.now(); const end = Date.now() + minutes * 60e3;
while (Date.now() < end) {
  await new Promise((r) => setTimeout(r, 2000));
  const health = await time("/api/health");
  const now = cg(), t = performance.now();
  console.log(JSON.stringify({ at: new Date().toISOString(),
    cores: prev.cpu_us != null && now.cpu_us != null ? +((now.cpu_us - prev.cpu_us) / ((t - prevT) * 1000)).toFixed(2) : null,
    throttled: now.throttled != null && prev.throttled != null ? now.throttled - prev.throttled : null,
    pids: now.pids, mem_mb: now.mem == null ? null : Math.round(now.mem / 1048576), shmem_mb: now.shmem == null ? null : Math.round(now.shmem / 1048576),
    oom_kill: now.oom_kill, health_ms: health.ms, health_s: health.s }));
  prev = now; prevT = t;
}'
echo "sampling for ${MINUTES} minutes (the monitor keeps running normally)..."
host_sample() {
  local end=$(( $(date +%s) + MINUTES * 60 )) u n s i w q sq st t pt pi pw pst dt
  read -r _ u n s i w q sq st _ < /proc/stat; pt=$((u+n+s+i+w+q+sq+st)); pi=$i; pw=$w; pst=$st
  echo "time busy_pct iowait_pct steal_pct load1"
  while [ "$(date +%s)" -lt "$end" ]; do
    sleep 5
    read -r _ u n s i w q sq st _ < /proc/stat; t=$((u+n+s+i+w+q+sq+st)); dt=$((t-pt))
    [ "$dt" -gt 0 ] && echo "$(date -u +%H:%M:%S) $(( (dt-(i-pi)-(w-pw))*100/dt )) $(( (w-pw)*100/dt )) $(( (st-pst)*100/dt )) $(cut -d' ' -f1 /proc/loadavg)"
    pt=$t; pi=$i; pw=$w; pst=$st
  done
}
host_sample > "$OUT/host-sample.txt" 2>&1 &
HP=$!
# The token, if any, by name only: its value never appears in an argument list.
"$RUNTIME" exec -i -e SYNTH_API_TOKEN "$CONTAINER" node --input-type=module -e "$SAMPLE_JS" -- "$MINUTES" > "$OUT/sample.jsonl" 2> "$OUT/sample.err"
wait $HP

# ── 7. Summary ─────────────────────────────────────────────────────────────
{
  echo "Synthetic Monitor diagnostics, $STAMP"
  echo "container: $CONTAINER ($RUNTIME)"
  VER=$(grep -E '"(version|build_sha|schema_version)"' "$OUT/monitor.txt" | tr -d ' ,')
  echo "monitor version:"; echo "${VER:-  (not reported by /api/health; see monitor.txt)}" | sed 's/^/  /'
  echo "configuration: $(grep -A1 '^configuration (the newest summary line):' "$OUT/monitor.txt" | sed -n 2p | sed 's/^ *//; s/^\[config\] Configuration: //')"
  grep -vF '[config] Configuration:' "$OUT/monitor.txt" | grep -m1 'Concurrency cap'
  echo "host: $(grep -E '^cpus:' "$OUT/host.txt")"
  echo "monitor_status_ms: $(head -1 "$OUT/sample.jsonl" | grep -o '"monitor_status_ms":[^]]*]' | cut -d: -f2-)"
  echo "database checks (database.json, query_plan_check):"
  grep -A40 '"query_plan_check"' "$OUT/database.json" | grep -E '"(sqlite_stat1|idx_steps_parent_step_id|idx_schedule_log_run_id)"' | sed 's/^ */  /'
  echo "  unpinned_status_queries: this script's own copies of the two status queries, run WITHOUT the"
  echo "  index hints the monitor uses from v0.26.2. They are not the monitor's own plan. Judge the monitor"
  echo "  by monitor_status_ms above (the real /api/monitor/status), not by these:"
  grep -A40 '"unpinned_status_queries"' "$OUT/database.json" | grep -E '"(ms|plan)"' | sed 's/^ */    /'
  echo
  echo "telemetry (logs.json, telemetry_report):"
  sed -n '/^ "telemetry_report": \[/,/^ \]/p' "$OUT/logs.json" | sed '1d;$d' | sed 's/^ *"//; s/",\{0,1\}$//; s/\\"/"/g; s/^/  /'
  echo
  echo "Files:"
  echo "  host.txt          CPU, memory, disk and pressure of the host"
  echo "  containers.txt    each container's image, restarts and limits"
  echo "  monitor.txt       /api/health, the newest configuration line and the startup lines still in the log"
  echo "  database.json     sizes, row counts, runs and scheduler attempts per day, gaps in the last 48 h"
  echo "  logs.json         request times by route and by hour, slowest requests, warning counts, telemetry summary"
  echo "  sample.jsonl      first line: limits and three /api/monitor/status times; then every 2 s: CPU, threads, memory, /api/health time"
  echo "  host-sample.txt   every 5 s: the host's CPU busy and steal percentage and load"
  grep -q '"log_lines": 0,' "$OUT/logs.json" 2>/dev/null && echo "note: no log lines were read; check that '$RUNTIME logs $CONTAINER' shows the monitor's log"
  for f in "$OUT"/*.err; do [ -s "$f" ] && { echo; echo "problems in $(basename "$f"):"; head -5 "$f"; }; done
} > "$OUT/summary.txt"

tar -czf "$OUT.tar.gz" "$OUT" && echo "done: $OUT.tar.gz (read the files in $OUT/ before sending)"
