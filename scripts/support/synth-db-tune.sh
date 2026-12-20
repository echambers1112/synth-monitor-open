#!/usr/bin/env bash
# synth-db-tune.sh: two database fixes for a Synthetic Monitor that has grown slow.
#
# Needed only on images before v0.26.2. It affects every version up to v0.26.1;
# v0.26.2 and later create the two indexes and refresh the statistics themselves
# at every start (and after each nightly cleanup), so there is nothing to run.
#
# 1. Adds two indexes the nightly retention cleanup needs. Without them, every old
#    run the 02:00 cleanup deletes makes SQLite read the whole steps and
#    schedule_log tables, which can hold the monitor for hours each night.
#    Affects every version up to v0.26.1.
# 2. Runs SQLite's ANALYZE, so /api/monitor/status (the Skylar One Monitor Health
#    and Discovery apps) uses the indexes built for it instead of reading the
#    whole schedule_log on every poll. Affects v0.25.0 to v0.26.1.
#
# The monitor keeps running and needs no restart. Building the indexes takes a
# few seconds on a large database, during which the monitor's own writes wait.
# Both changes stay in the database, so this is needed once. A later release
# creates the same indexes under the same names, and an earlier image ignores them.
# Run again, it replaces indexes an earlier copy of this script made whole.
#
# Do not run it while the nightly cleanup is in progress (from 02:00 in the
# container's time zone, and up to an hour or more on a large monitor, until
# the log says "Cleanup: deleted"): it will wait for it, and give up after 30 seconds.
#
#   ./synth-db-tune.sh                       # finds the monitor container
#   ./synth-db-tune.sh --container <name> --runtime podman
set -uo pipefail
CONTAINER=""; RUNTIME=""
while [ $# -gt 0 ]; do
  case "$1" in
    --container) CONTAINER="$2"; shift 2 ;;
    --runtime) RUNTIME="$2"; shift 2 ;;
    -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
done
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1 && [ -n "$(podman ps -q 2>/dev/null)" ]; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  else RUNTIME=podman; fi
fi
[ -z "$CONTAINER" ] && CONTAINER=$($RUNTIME ps --format '{{.Names}} {{.Image}}' | awk '$2 ~ /synth-monitor/ && $2 !~ /nginx/ && $1 !~ /nginx/ {print $1; exit}')
[ -z "$CONTAINER" ] && { echo "monitor container not found; give --container <name>" >&2; exit 1; }
echo "runtime: $RUNTIME   container: $CONTAINER"

# A monitor that requires API tokens refuses the timing call without one; give
# it in SYNTH_API_TOKEN (passed by name, never on a command line).
TIME_JS='
const token = process.env.SYNTH_API_TOKEN;
const headers = token ? { authorization: "Bearer " + token } : {};
const t = []; for (let i = 0; i < 3; i++) { const t0 = performance.now();
  const r = await fetch("http://127.0.0.1:" + (process.env.PORT || 8000) + "/api/monitor/status", { headers }); await r.arrayBuffer();
  if (r.status === 401) { console.log("not timed: this monitor requires API tokens; give one as SYNTH_API_TOKEN"); process.exit(0); }
  t.push(Math.round(performance.now() - t0)); }
console.log(t.join(" ms, ") + " ms");'
TUNE_JS='
import { createRequire } from "node:module";
const Database = createRequire("/app/package.json")("better-sqlite3");
const db = new Database(process.env.DB_PATH || "/data/synth-monitor.db", { fileMustExist: true });
db.pragma("busy_timeout = 30000");
const step = (label, sql) => { const t0 = performance.now(); db.exec(sql); console.log(label + " in " + Math.round(performance.now() - t0) + " ms"); };
// Partial (IS NOT NULL), as v0.26.2 creates them: a whole index of the same name,
// from an earlier copy of this script, is replaced, because once statistics
// exist a reader filtering IS NULL can pick a whole index and walk it.
const index = (label, name, sql) => {
  const row = db.prepare("SELECT sql FROM sqlite_master WHERE type = ? AND name = ?").get("index", name);
  if (row && row.sql.replace(/\s+/g, " ").trim() === sql) { console.log(label + ": already in place"); return; }
  step(label, (row ? "BEGIN; DROP INDEX " + name + "; " : "BEGIN; ") + sql + "; COMMIT;");
};
try {
  index("index on steps(parent_step_id)", "idx_steps_parent_step_id", "CREATE INDEX idx_steps_parent_step_id ON steps(parent_step_id) WHERE parent_step_id IS NOT NULL");
  index("index on schedule_log(run_id)", "idx_schedule_log_run_id", "CREATE INDEX idx_schedule_log_run_id ON schedule_log(run_id) WHERE run_id IS NOT NULL");
  step("ANALYZE", "ANALYZE");
} catch (e) {
  if (db.inTransaction) db.exec("ROLLBACK");
  console.error(e.code === "SQLITE_BUSY" ? "The database stayed busy for 30 s (the nightly cleanup may be running). Nothing was changed by the failed step; run this again later." : String(e));
  process.exitCode = 1;
} finally { db.close(); }'

echo -n "/api/monitor/status before: "; $RUNTIME exec -e SYNTH_API_TOKEN "$CONTAINER" node --input-type=module -e "$TIME_JS" || exit 1
$RUNTIME exec "$CONTAINER" node --input-type=module -e "$TUNE_JS" || exit 1
echo -n "/api/monitor/status after:  "; $RUNTIME exec -e SYNTH_API_TOKEN "$CONTAINER" node --input-type=module -e "$TIME_JS"
