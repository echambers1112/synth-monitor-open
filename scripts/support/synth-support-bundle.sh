#!/usr/bin/env bash
# synth-support-bundle.sh: write one support bundle for a Synthetic Monitor.
#
# Run it on the host that runs the monitor container, as the user that runs the
# containers (rootless Podman: that user, no sudo), from the directory that
# holds the compose files and .env, or name it with --compose-dir. Under
# Kubernetes or OpenShift, run it wherever oc or kubectl reaches the cluster,
# with --kube. It needs bash and docker, podman, oc or kubectl; everything that
# sees a secret runs inside the monitor's own container (the support CLI).
#
# It changes nothing. Every capture (logs, compose files, container and host
# facts) is piped into the container's support CLI, which removes every known
# secret before anything is written here; the CLI then checks every file of
# the bundle for every known secret, and on a hit no archive is written.
#
#   ./synth-support-bundle.sh                    # 6-minute sample, last 48 h of logs
#   ./synth-support-bundle.sh --minutes 1        # a shorter sample
#   ./synth-support-bundle.sh --hide-names       # test names become test-<id>, such as test-12
#   ./synth-support-bundle.sh --mask-hosts       # host names, addresses and emails masked
#   ./synth-support-bundle.sh --worker           # a worker's container, not the monitor's
#   ./synth-support-bundle.sh --container my-monitor --runtime podman --compose-dir /opt/synth
#   ./synth-support-bundle.sh --kube --namespace synth --release synth-monitor
#
# Options: --hours N (log window, default 48), --minutes N (sample, default 6,
# at least 1), --hide-names, --mask-hosts, --compose-dir DIR, --worker,
# --container NAME, --runtime docker|podman, --out DIR (default: here),
# --kube, --namespace NS, --release NAME.
#
# Output: <out>/synth-support-<UTC time>.tar.gz, its path printed on stdout.
# Progress goes to stderr; no collected data is printed.
set -uo pipefail
umask 077

MINUTES=6
HOURS=48
CONTAINER=""
RUNTIME=""
HIDE_NAMES=0
MASK_HOSTS=0
COMPOSE_DIR=""
WORKER=0
OUT_DIR="."
KUBE=0
NAMESPACE=""
RELEASE=""

need_value() { [ $# -ge 2 ] || { echo "$1 needs a value (see --help)" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --minutes) need_value "$@"; MINUTES="$2"; shift 2 ;;
    --hours) need_value "$@"; HOURS="$2"; shift 2 ;;
    --container) need_value "$@"; CONTAINER="$2"; shift 2 ;;
    --runtime) need_value "$@"; RUNTIME="$2"; shift 2 ;;
    --compose-dir) need_value "$@"; COMPOSE_DIR="$2"; shift 2 ;;
    --out) need_value "$@"; OUT_DIR="$2"; shift 2 ;;
    --namespace) need_value "$@"; NAMESPACE="$2"; shift 2 ;;
    --release) need_value "$@"; RELEASE="$2"; shift 2 ;;
    --hide-names) HIDE_NAMES=1; shift ;;
    --mask-hosts) MASK_HOSTS=1; shift ;;
    --worker) WORKER=1; shift ;;
    --kube) KUBE=1; shift ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done
case "$MINUTES" in ''|*[!0-9]*) echo "--minutes must be a whole number of at least 1" >&2; exit 2 ;; esac
[ "$MINUTES" -ge 1 ] || { echo "--minutes must be a whole number of at least 1" >&2; exit 2; }
case "$HOURS" in ''|*[!0-9]*) echo "--hours must be a whole number of at least 1" >&2; exit 2 ;; esac
[ "$HOURS" -ge 1 ] || { echo "--hours must be a whole number of at least 1" >&2; exit 2; }
if [ "$KUBE" = 1 ] && [ -z "$RELEASE" ]; then echo "--kube needs --release <the Helm release name>" >&2; exit 2; fi
[ -d "$OUT_DIR" ] || { echo "--out: no such directory: $OUT_DIR" >&2; exit 2; }

# The options every scrub and collect of this bundle shares. The alias key makes
# masked names the same across every call; it is never written to the bundle.
ALIAS_KEY=$(od -An -tx1 -N32 /dev/urandom | tr -d ' \n')
SCRUB_OPTS=(--alias-key "$ALIAS_KEY")
[ "$HIDE_NAMES" = 1 ] && SCRUB_OPTS+=(--hide-names)
[ "$MASK_HOSTS" = 1 ] && SCRUB_OPTS+=(--mask-hosts)

STAMP=$(date -u +%Y%m%d-%H%M%SZ)
NAME="synth-support-$STAMP"
ARCHIVE="${OUT_DIR%/}/$NAME.tar.gz"
STAGING=$(mktemp -d "${OUT_DIR%/}/.$NAME.XXXXXX") || { echo "cannot create a staging directory in $OUT_DIR" >&2; exit 1; }
trap 'rm -rf "$STAGING"' EXIT
B="$STAGING/$NAME"
mkdir "$B" || exit 1

NOTES=()
note() { NOTES+=("$1"); }
stage() { echo "[$1/5] $2" >&2; }

# What the CLI wrote to stderr, for the terminal: its own failure lines, and
# each leak as the file and the source's name. It never prints a value.
report_failure() {
  local line path name
  while IFS= read -r line; do
    case "$line" in
      'progress: '*) ;;
      'leak: '*)
        path=$(printf '%s\n' "$line" | sed -n 's/^leak: {"path":"\([^"]*\)","name":"\([^"]*\)"}$/\1/p')
        name=$(printf '%s\n' "$line" | sed -n 's/^leak: {"path":"\([^"]*\)","name":"\([^"]*\)"}$/\2/p')
        echo "support bundle failed: $path holds the value of $name" >&2 ;;
      *) echo "  $line" >&2 ;;
    esac
  done < "$1"
}

# The CLI's progress lines, shown as the current stage's.
show_progress() {
  local prefix=$1 line
  while IFS= read -r line; do
    case "$line" in
      'progress: '*) echo "${prefix}${line#progress: }" >&2 ;;
      *) echo "  $line" >&2 ;;
    esac
  done
}

# Splits a framed stream (`--- support-file <path> <bytes>` + bytes + newline)
# into files under a directory. Paths are checked before anything is written.
unframe() {
  local file=$1 dest=$2 off=0 size header path len hl
  size=$(wc -c < "$file" | tr -d ' ')
  while [ "$off" -lt "$size" ]; do
    header=$(tail -c +"$((off + 1))" "$file" | head -n 1)
    case "$header" in '--- support-file '*) ;; *) return 1 ;; esac
    read -r path len <<< "${header#--- support-file }"
    [[ $path =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$ ]] || return 1
    case "/$path/" in */../*|*/./*) return 1 ;; esac
    [[ $len =~ ^[0-9]+$ ]] || return 1
    hl=$(( $(printf '%s' "$header" | wc -c) + 1 ))
    mkdir -p "$dest/$(dirname "$path")"
    tail -c +"$((off + hl + 1))" "$file" | head -c "$len" > "$dest/$path"
    off=$((off + hl + len + 1))
  done
}

# Every file under <root>/<sub>, framed, with paths relative to <root>.
frames_of() {
  local root=$1 sub=${2:-.}
  ( cd "$root" && find "$sub" -type f | LC_ALL=C sort | while IFS= read -r p; do
      p=${p#./}
      printf -- '--- support-file %s %s\n' "$p" "$(wc -c < "$p" | tr -d ' ')"
      cat "$p"
      printf '\n'
    done )
}

# ── Running the support CLI ──────────────────────────────────────────────────
# CLI_MODE: exec (in the running container), oneoff (a one-off container from
# the same image), kube (in pod $CLI_POD), or none (no CLI could run).
CLI_MODE=none
CLI_POD=""
ONEOFF_ARGS=()
IMAGE_ID=""
ENV_FILE=""
NS=()

run_cli() {
  case "$CLI_MODE" in
    # SYNTH_API_TOKEN by name only, so the sample can time monitor status on a
    # monitor that requires API tokens; its value never appears in an argument list.
    exec) "$RUNTIME" exec -i -e SYNTH_API_TOKEN "$CONTAINER" node dist/cli/support.js "$@" ;;
    oneoff) "$RUNTIME" run --rm -i --network none "${ONEOFF_ARGS[@]}" --entrypoint node "$IMAGE_ID" dist/cli/support.js "$@" ;;
    kube) "$KC" exec -i "${NS[@]}" "$CLI_POD" -c monitor -- node dist/cli/support.js "$@" ;;
    *) return 1 ;;
  esac
}

# The host's .env as the one frame `--env-values` expects: its values join the
# secret set. Streamed straight from the file, never read by this script.
env_frame() {
  [ -n "$ENV_FILE" ] || return 0
  printf -- '--- support-file env-values %s\n' "$(wc -c < "$ENV_FILE" | tr -d ' ')"
  cat "$ENV_FILE"
  printf '\n'
}
env_opts() { [ -n "$ENV_FILE" ] && echo --env-values; }

# Raw text on stdin → scrubbed in the container → <dest>. Nothing raw is written here.
# Under pipefail a pipeline fails with any part, so each capture piped in here
# ends with `true`: a capture that fails is kept as its error text, and a
# failed pipeline means the scrub failed.
scrub_to() {
  local dest=$1 kind=$2 err="$STAGING/scrub.err" opts
  opts=$(env_opts)
  mkdir -p "$(dirname "$dest")"
  if { env_frame; cat; } | run_cli scrub --kind "$kind" "${SCRUB_OPTS[@]}" $opts > "$dest" 2> "$err"; then
    rm -f "$err"
    return 0
  fi
  rm -f "$dest"
  report_failure "$err"
  rm -f "$err"
  return 1
}

# collect into <dir>, its progress lines shown with <prefix>.
collect_to() {
  local dir=$1 prefix=$2 minutes=$3 frames code
  frames=$(mktemp "$STAGING/collect.XXXXXX") || return 1
  run_cli collect --minutes "$minutes" "${SCRUB_OPTS[@]}" 2>&1 > "$frames" | show_progress "$prefix"
  code=${PIPESTATUS[0]}
  if [ "$code" != 0 ] || ! unframe "$frames" "$dir"; then rm -f "$frames"; return 1; fi
  rm -f "$frames"
}

# The self-check over the framed stream on stdin. Fails on a hit; the caller
# then exits, and the trap removes the staging directory: no archive.
check_or_fail() {
  local err="$STAGING/check.err" opts
  opts=$(env_opts)
  if { env_frame; cat; } | run_cli check $opts 2> "$err" > /dev/null; then rm -f "$err"; return 0; fi
  report_failure "$err"
  echo "No archive was written: the bundle failed its own check for secrets. Send the lines above to support; they name files and sources, never values." >&2
  return 1
}

# The notes, scrubbed like everything else, after the CLI's summary.
append_notes() {
  local pod_note
  [ ${#NOTES[@]} -gt 0 ] || NOTES=("(none)")
  {
    echo
    echo "host script ($(basename "$0")):"
    for pod_note in "${NOTES[@]}"; do echo "  - $pod_note"; done
  } | scrub_to "$STAGING/notes.txt" text && cat "$STAGING/notes.txt" >> "$B/summary.txt"
  rm -f "$STAGING/notes.txt"
}

finish() {
  stage 5 "writing the archive"
  tar -czf "$ARCHIVE" -C "$STAGING" "$NAME" || { echo "could not write $ARCHIVE" >&2; rm -f "$ARCHIVE"; exit 1; }
  echo "done. Send this file to support:" >&2
  echo "$ARCHIVE"
}

# ════════════════════════════════════════════════════════════════════════════
# Kubernetes and OpenShift
# ════════════════════════════════════════════════════════════════════════════
if [ "$KUBE" = 1 ]; then
  if command -v oc >/dev/null 2>&1; then KC=oc
  elif command -v kubectl >/dev/null 2>&1; then KC=kubectl
  else echo "neither oc nor kubectl found" >&2; exit 1; fi
  [ -n "$NAMESPACE" ] && NS=(-n "$NAMESPACE")
  CLI_MODE=kube
  # kubectl exec cannot pass a variable by name, and a token on its command
  # line would show in the process list, so the pod never gets the token.
  [ -n "${SYNTH_API_TOKEN:-}" ] && echo "note: SYNTH_API_TOKEN is not passed into a pod; on a monitor that requires API tokens, the sample records monitor status as not sampled" >&2

  # By the chart's labels, not built names: the chart truncates the release name.
  pods_of() {
    "$KC" get pods "${NS[@]}" -l "app.kubernetes.io/instance=$RELEASE,app.kubernetes.io/component=$1" \
      -o 'jsonpath={range .items[*]}{.metadata.name}{"\n"}{end}'
  }
  CP=$(pods_of control-plane | head -n 1)
  [ -n "$CP" ] || { echo "no control plane pod with app.kubernetes.io/instance=$RELEASE${NAMESPACE:+ in namespace $NAMESPACE}" >&2; exit 1; }
  WORKERS=()
  while IFS= read -r p; do [ -n "$p" ] && WORKERS+=("$p"); done < <(pods_of worker)
  ALL_PODS=("$CP" "${WORKERS[@]}")
  echo "$KC: release $RELEASE, control plane $CP, ${#WORKERS[@]} worker pod(s)" >&2

  CLI_POD=$CP
  if ! "$KC" exec "${NS[@]}" "$CP" -c monitor -- test -f dist/cli/support.js >/dev/null 2>&1; then
    echo "The control plane's image has no support CLI (dist/cli/support.js): it is older than the support bundle." >&2
    echo "Upgrade it, or collect what synth-diag.sh collects." >&2
    exit 1
  fi

  stage 1 "pods and cluster"
  # Pod facts from jsonpath over the status and labels only: never a whole pod, a Secret or Helm values.
  FACTS='{.metadata.name}{" chart="}{.metadata.labels.helm\.sh/chart}{" app_version="}{.metadata.labels.app\.kubernetes\.io/version}{" node="}{.spec.nodeName}{" phase="}{.status.phase}{"\n"}{range .status.containerStatuses[*]}{"  "}{.name}{": ready="}{.ready}{" restarts="}{.restartCount}{" image="}{.image}{" image_id="}{.imageID}{"\n"}{end}'
  {
    echo "$KC version:"; "$KC" version 2>&1
    echo
    for p in "${ALL_PODS[@]}"; do "$KC" get pod "${NS[@]}" "$p" -o "jsonpath=$FACTS" 2>&1; echo; done
    true
  } | scrub_to "$B/cluster/pods.txt" text || note "cluster/pods.txt: not collected (the scrub failed)"

  stage 2 "logs (last $HOURS h)"
  restarts_of() {
    "$KC" get pod "${NS[@]}" "$1" -o 'jsonpath={range .status.containerStatuses[*]}{.name}{" "}{.restartCount}{"\n"}{end}' 2>/dev/null \
      | awk -v c="$2" '$1 == c {print $2}'
  }
  # <pod> <container> <dir>: the log, and the one before the last restart, scrubbed in <pod>.
  pod_logs() {
    local pod=$1 c=$2 dir=$3 n
    CLI_POD=$pod
    { "$KC" logs "${NS[@]}" "$pod" -c "$c" --since="${HOURS}h" --timestamps 2>&1; true; } | scrub_to "$dir/$c.log" log \
      || note "$pod $c log: not collected (the scrub in $pod failed)"
    n=$(restarts_of "$pod" "$c")
    if [ -n "$n" ] && [ "$n" != 0 ]; then
      { "$KC" logs "${NS[@]}" "$pod" -c "$c" --previous --timestamps 2>&1; true; } | scrub_to "$dir/$c.previous.log" log \
        || note "$pod $c log before its last restart: not collected (the scrub in $pod failed)"
    fi
  }
  pod_logs "$CP" monitor "$B/logs"
  pod_logs "$CP" tls "$B/logs"
  for w in "${WORKERS[@]}"; do pod_logs "$w" monitor "$B/workers/$w/logs"; done

  stage 3 "collecting and sampling for $MINUTES minute(s) in ${#ALL_PODS[@]} pod(s) at once"
  # Every pod at once, so the samples overlap and the bundle still takes about $MINUTES minutes.
  for p in "${ALL_PODS[@]}"; do
    (
      CLI_POD=$p
      dir="$B"; [ "$p" = "$CP" ] || dir="$B/workers/$p"
      mkdir -p "$dir"
      collect_to "$dir" "[3/5] $p: " "$MINUTES" && touch "$STAGING/collected.$p"
    ) &
  done
  wait
  for p in "${ALL_PODS[@]}"; do
    [ -e "$STAGING/collected.$p" ] || note "$p: the support CLI's sections were not collected"
    rm -f "$STAGING/collected.$p"
  done

  stage 4 "checking every file for secrets"
  CLI_POD=$CP
  append_notes
  # Each worker's own secrets exist only in that worker's pod: check its files there first.
  for w in "${WORKERS[@]}"; do
    [ -d "$B/workers/$w" ] || continue
    CLI_POD=$w
    frames_of "$B" "workers/$w" | check_or_fail || exit 1
  done
  CLI_POD=$CP
  frames_of "$B" | check_or_fail || exit 1
  finish
  exit 0
fi

# ════════════════════════════════════════════════════════════════════════════
# Docker and Podman
# ════════════════════════════════════════════════════════════════════════════
if [ -z "$RUNTIME" ]; then
  if command -v podman >/dev/null 2>&1 && [ -n "$(podman ps -q 2>/dev/null)" ]; then RUNTIME=podman
  elif command -v docker >/dev/null 2>&1; then RUNTIME=docker
  elif command -v podman >/dev/null 2>&1; then RUNTIME=podman
  else echo "neither docker nor podman found" >&2; exit 1; fi
fi
# The monitor (or with --worker, the worker) is the container whose image is the
# monitor image, not nginx; a running one first, then a stopped one.
find_container() {
  "$RUNTIME" ps "$@" --format '{{.Names}} {{.Image}}' 2>/dev/null \
    | awk -v w="$WORKER" '$2 ~ /synth-monitor/ && $2 !~ /nginx/ && $1 !~ /nginx/ && ((w == 1) == ($1 ~ /worker/)) {print $1; exit}'
}
if [ -z "$CONTAINER" ]; then
  CONTAINER=$(find_container)
  [ -n "$CONTAINER" ] || CONTAINER=$(find_container -a)
fi
if [ -z "$CONTAINER" ]; then
  echo "could not find the $([ "$WORKER" = 1 ] && echo worker || echo monitor) container; the containers are:" >&2
  "$RUNTIME" ps -a --format '  {{.Names}}  {{.Image}}  {{.Status}}' >&2
  echo "name it with --container <name>" >&2; exit 1
fi
COMPOSE_DIR=$(cd "${COMPOSE_DIR:-.}" && pwd) || { echo "--compose-dir: no such directory" >&2; exit 2; }
[ -f "$COMPOSE_DIR/.env" ] && ENV_FILE="$COMPOSE_DIR/.env"
LOG_NAME=monitor; [ "$WORKER" = 1 ] && LOG_NAME=worker
echo "runtime: $RUNTIME   container: $CONTAINER   compose files: $COMPOSE_DIR" >&2

inspect() { "$RUNTIME" inspect --format "$1" "$CONTAINER" 2>/dev/null; }
DATA_SRC=$(inspect '{{range .Mounts}}{{if eq .Destination "/data"}}{{if eq .Type "volume"}}{{.Name}}{{else}}{{.Source}}{{end}}{{end}}{{end}}')

if [ "$(inspect '{{.State.Running}}')" = true ]; then
  if "$RUNTIME" exec "$CONTAINER" test -f dist/cli/support.js >/dev/null 2>&1; then
    CLI_MODE=exec
  else
    echo "The $LOG_NAME's image has no support CLI (dist/cli/support.js): it is older than the support bundle." >&2
  fi
else
  # The container is down: scrub in a one-off container from the same image, with
  # the same .env, the data volume read-write (the CLI opens it read-only, and a
  # cleanly closed database needs its -shm recreated), no network, and the
  # service's own hardening as its inspect reports it.
  echo "The $LOG_NAME container is not running: trying a one-off container from the same image." >&2
  IMAGE_ID=$(inspect '{{.Image}}')
  HARD=$(inspect '{{.HostConfig.ReadonlyRootfs}}|{{range .HostConfig.CapDrop}}{{.}},{{end}}|{{range .HostConfig.CapAdd}}{{.}},{{end}}|{{range .HostConfig.SecurityOpt}}{{.}},{{end}}|{{.Config.User}}|{{.HostConfig.PidsLimit}}|{{.HostConfig.Init}}|{{range $k, $v := .HostConfig.Tmpfs}}{{$k}},{{end}}')
  HARD_OK=$?
  if [ -n "$IMAGE_ID" ] && [ -n "$DATA_SRC" ] && [ "$HARD_OK" = 0 ] && [ -n "$HARD" ]; then
    IFS='|' read -r h_ro h_drop h_add h_sec h_user h_pids h_init h_tmpfs <<< "$HARD"
    [ -n "$ENV_FILE" ] && ONEOFF_ARGS+=(--env-file "$ENV_FILE")
    ONEOFF_ARGS+=(-e DB_PATH=/data/synth-monitor.db)
    [ "$WORKER" = 1 ] && ONEOFF_ARGS+=(-e SYNTH_ROLE=worker)
    ONEOFF_ARGS+=(-v "$DATA_SRC:/data")
    [ "$h_ro" = true ] && ONEOFF_ARGS+=(--read-only)
    IFS=',' read -r -a list <<< "$h_drop"; for v in "${list[@]}"; do [ -n "$v" ] && ONEOFF_ARGS+=(--cap-drop "$v"); done
    IFS=',' read -r -a list <<< "$h_add"; for v in "${list[@]}"; do [ -n "$v" ] && ONEOFF_ARGS+=(--cap-add "$v"); done
    IFS=',' read -r -a list <<< "$h_sec"; for v in "${list[@]}"; do [ -n "$v" ] && ONEOFF_ARGS+=(--security-opt "$v"); done
    [ -n "$h_user" ] && ONEOFF_ARGS+=(--user "$h_user")
    [[ $h_pids =~ ^[1-9][0-9]*$ ]] && ONEOFF_ARGS+=(--pids-limit "$h_pids")
    [ "$h_init" = true ] && ONEOFF_ARGS+=(--init)
    IFS=',' read -r -a list <<< "$h_tmpfs"; for v in "${list[@]}"; do [ -n "$v" ] && ONEOFF_ARGS+=(--tmpfs "$v"); done
    # A scrub of nothing proves the one-off starts and can read every secret source.
    CLI_MODE=oneoff
    if env_frame | run_cli scrub --kind text $(env_opts) > /dev/null 2> "$STAGING/probe.err"; then
      note "The $LOG_NAME container was not running. Its log was scrubbed, and the sections collected, in a one-off container from the same image with no network; the sample is of that one-off container, for 1 minute, not of the $LOG_NAME."
    else
      CLI_MODE=none
      report_failure "$STAGING/probe.err"
    fi
    rm -f "$STAGING/probe.err"
  fi
  if [ "$CLI_MODE" = none ]; then
    echo "A one-off container could not start from the $LOG_NAME's image to scrub what this script collects." >&2
  fi
fi

# Nothing is ever written unscrubbed: with no support CLI to scrub and check
# the files, there is no bundle.
if [ "$CLI_MODE" = none ]; then
  echo "No bundle was written: nothing could scrub it. Upgrade the $LOG_NAME to an image with the support CLI (or start it, if it is stopped) and run this again; until then, synth-diag.sh collects a performance snapshot." >&2
  exit 1
fi

stage 1 "host, containers and compose files"
{
  echo "collected $(date -u +%FT%TZ) by $(basename "$0")"
  echo "runtime: $RUNTIME $("$RUNTIME" --version 2>/dev/null | head -1)"
  echo "kernel: $(uname -srm)"
  [ -r /etc/os-release ] && echo "os: $(. /etc/os-release; echo "$PRETTY_NAME")"
  echo "cpus: $(nproc)   model: $( (lscpu 2>/dev/null | awk -F': *' '/^Model name/ {print $2; exit}') || true)"
  echo "cgroup: $(stat -fc %T /sys/fs/cgroup 2>/dev/null)"
  echo "uptime/load: $(uptime)"
  echo; free -m
  echo; echo "disk free on the data volume:"
  if [ -n "$DATA_SRC" ] && [ -d "$DATA_SRC" ]; then df -h "$DATA_SRC"
  else echo "  (the data volume is a named volume: $DATA_SRC)"; df -h / 2>/dev/null; fi
  for p in cpu memory io; do [ -r /proc/pressure/$p ] && { echo; echo "pressure $p:"; cat /proc/pressure/$p; }; done
  true
} 2>&1 | scrub_to "$B/host/facts.txt" text || note "host/facts.txt: not collected (the scrub failed)"

# Container state, limits and log driver: always a field template, never the environment.
{
  "$RUNTIME" ps -a --format '{{.Names}}  {{.Image}}  {{.Status}}'
  echo
  for c in $("$RUNTIME" ps -a --format '{{.Names}}'); do
    "$RUNTIME" inspect "$c" --format "$c: image={{.Config.Image}} image_id={{.Image}} status={{.State.Status}} created={{.Created}} started={{.State.StartedAt}} restarts={{.RestartCount}} health={{if .State.Health}}{{.State.Health.Status}}{{end}} pids_limit={{.HostConfig.PidsLimit}} memory={{.HostConfig.Memory}} nano_cpus={{.HostConfig.NanoCpus}} cpu_quota={{.HostConfig.CpuQuota}} shm={{.HostConfig.ShmSize}} log={{.HostConfig.LogConfig.Type}}"
  done
  echo; echo "images (repository:tag, id, digest, created):"
  "$RUNTIME" images --digests --format '{{.Repository}}:{{.Tag}}  {{.ID}}  {{.Digest}}  {{.CreatedAt}}' | grep -i synth
  true
} 2>&1 | scrub_to "$B/host/containers.txt" text || note "host/containers.txt: not collected (the scrub failed)"

found=0
for f in "$COMPOSE_DIR"/docker-compose*.yml "$COMPOSE_DIR"/docker-compose*.yaml "$COMPOSE_DIR"/compose*.yml "$COMPOSE_DIR"/compose*.yaml; do
  [ -f "$f" ] || continue
  found=1
  safe=$(basename "$f" | tr -c 'A-Za-z0-9._\n-' '_')
  scrub_to "$B/host/compose/$safe" compose < "$f" || note "host/compose/$safe: not collected (the scrub failed)"
done
[ "$found" = 1 ] || note "no compose files in $COMPOSE_DIR; name their directory with --compose-dir"
if [ -n "$ENV_FILE" ]; then
  scrub_to "$B/host/dotenv-names.txt" env < "$ENV_FILE" || note "host/dotenv-names.txt: not collected (the scrub failed)"
else
  note "no .env in $COMPOSE_DIR"
fi

stage 2 "logs (last $HOURS h)"
LOG_DRIVER=$(inspect '{{.HostConfig.LogConfig.Type}}')
if [ "$LOG_DRIVER" = journald ]; then
  JOURNAL_HINT="The log driver is journald: this bundle holds only the current container's log. Earlier logs are in the system journal, which this script does not read: journalctl CONTAINER_NAME=$CONTAINER --since \"$HOURS hours ago\" (root, or the systemd-journal or adm group; rootless Podman: journalctl --user CONTAINER_NAME=$CONTAINER). Read it before you send it: it is not scrubbed."
  echo "$JOURNAL_HINT" >&2
  note "$JOURNAL_HINT"
fi
{ "$RUNTIME" logs --since "${HOURS}h" --timestamps "$CONTAINER" 2>&1; true; } | scrub_to "$B/logs/$LOG_NAME.log" log \
  || note "logs/$LOG_NAME.log: not collected (the scrub failed)"

SAMPLE_MINUTES=$MINUTES
[ "$CLI_MODE" = oneoff ] && SAMPLE_MINUTES=1
stage 3 "collecting and sampling for $SAMPLE_MINUTES minute(s)"
collect_to "$B" "[3/5] " "$SAMPLE_MINUTES" || note "the support CLI's sections were not collected"

stage 4 "checking every file for secrets"
append_notes
frames_of "$B" | check_or_fail || exit 1
finish
