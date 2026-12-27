# Podman Deployment — Pre-Built Images

These instructions are for deploying `scilo-synth-monitor` in a Podman environment where building images from source is not possible (air-gapped, locked-down, or base-image pull failures).

Instead of building, you load two pre-built images and use a compose override that skips the build step.

## What you should have received

| File | Size (approx) | Purpose |
|---|---|---|
| `scilo-synth-monitor-images.tar.gz` | ~900 MB | Pre-built `monitor` and `nginx` images |
| `scilo-synth-monitor-deploy.zip` | ~25 KB | Companion files (compose, env template, example tests, this doc) |
| `SHA256SUMS.txt` | <1 KB | Checksums for the files above, and for the PowerPack when it is supplied alongside |

The version of this bundle is in its release notes and, once running, on `/api/health`
(Step 4). This guide is the same for every version. Verify the download before loading
anything:

```bash
sha256sum -c SHA256SUMS.txt
```

Every line must read `OK`. If the PowerPack (`.em7pp`) is listed but you have not copied
it to this host, its line reads `No such file`; verify it on the machine where you
downloaded it instead, since it is imported into Skylar One from your browser, not loaded
here.

The zip contains:

- `docker-compose.yml` — base service definitions
- `docker-compose.prebuilt.yml` — compose override that uses the loaded images instead of building
- `.env.example` — template for the required environment file
- `tests/example/` — self-contained demo transactions (also baked into the image)
- `tests/skylar-one/` — Login Page, Edge and Journey starters to point at your own Skylar One
- `PODMAN-DEPLOY.md` — this file
- `docs/manual/` — the system manual, with its pictures, `docs/api.md` and the SL1 Dynamic Application definitions (`docs/sl1-*.yml`) it links to. The same manual's chapters 0–9, as the *Synthetic Monitor Administrator Guide* PDF, are published beside each release
- `docs/reference/` — the detailed sign-in and CyberArk reference the manual links to
- `docs/rollout/ad-auth-rollout.md` — the staged procedure for turning on directory sign-in, when you want it
- `docs/rollout/cyberark-rollout.md` — turning on CyberArk credential retrieval
- your site's Release Notes for this release, when they were supplied with the build

If anything is missing, ask for a fresh set — the tarball and the zip must come from the same build, or image tags may not line up.

## Prerequisites

- Podman 4.1 or newer (for the native `podman compose` subcommand). Check with `podman --version`.
- **Docker Compose 2.22 or newer as the compose provider.** `podman compose` hands the
  work to a provider, and the one that runs `docker-compose.prebuilt.yml` is Docker
  Compose, talking to Podman through Podman's API socket:
  - install the `docker-compose` binary (Docker Compose v2, a single file from Docker's
    releases) somewhere on your `PATH`, or point `PODMAN_COMPOSE_PROVIDER` at it;
  - start Podman's socket: `systemctl --user enable --now podman.socket` (rootless) or
    `sudo systemctl enable --now podman.socket` (rootful);
  - if `podman compose` cannot reach Podman, export
    `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock` (rootless) first.

  Check with `podman compose version`: it must report *Docker Compose version v2.22* or
  later. **podman-compose does not work** with this bundle today: every release that reads
  the override's `!reset` tag (1.4.0 to 1.6.0, including EPEL 9's 1.5.0) then stops with
  *argument of type 'ResetTag' is not a container or iterable*, and older ones refuse the
  tag. If `podman compose version` names podman-compose, set `PODMAN_COMPOSE_PROVIDER` to
  the `docker-compose` binary.
- Enough disk space: ~2.4 GB for the loaded images (plus ~1.0 GB for the tarball itself while loading) and room for the `./data` volume.

## Step 1 — Load the images

```bash
gunzip -c scilo-synth-monitor-images.tar.gz | podman load
```

This imports two images into your local Podman storage. Expect it to take 30–60 seconds.

Verify:

```bash
podman images | grep scilo-synth-monitor
```

You should see each image twice, under this release's version and under `latest` (the same image ID):

```
scilo-synth-monitor-monitor   vX.Y.Z    ...   ~2.33 GB
scilo-synth-monitor-monitor   latest    ...   ~2.33 GB
scilo-synth-monitor-nginx     vX.Y.Z    ...   ~62 MB
scilo-synth-monitor-nginx     latest    ...   ~62 MB
```

## Step 2 — Unzip the companion files and prepare the environment

```bash
unzip scilo-synth-monitor-deploy.zip -d scilo-synth-monitor
cd scilo-synth-monitor
cp .env.example .env
```

Edit `.env` and fill in any values required for your environment: timezone, log level, and the address of your Skylar One (`SL1_URL`) for the starter tests. Skylar One itself needs no credential from this file; its collector's credential is created in Skylar One (System Manual, Chapter 4). The `monitor` service will refuse to start without this file.

Both compose files unzip side by side. Keep `docker-compose.prebuilt.yml` separate from the base file — the `-f` chaining below applies it as an override, and you can fall back to building from source later by dropping it.

### Create the data directory first, owned by UID 1000

**Do this before Step 3.** The container runs as the non-root `node` user (UID 1000). If `./data` does not already exist, the container runtime creates it owned by **root**, and the monitor cannot create its database inside it. The container then crash-loops on startup:

```
SqliteError: unable to open database file
  code: 'SQLITE_CANTOPEN'
```

Under `restart: unless-stopped` that shows up as a container endlessly restarting and nginx answering `502 Bad Gateway` — the cause is a directory permission, not a broken image.

```bash
mkdir -p data
podman unshare chown -R 1000:1000 data
```

`podman unshare` runs the `chown` inside your user namespace, which is what makes it map to the right host UID under rootless Podman. Rootful Podman or Docker: use a plain `sudo chown -R 1000:1000 data`.

**Leave `./tests` owned by you.** The container only reads it, so you keep being able to copy your own spec files into it. (The one exception is uploading specs through the web UI, which needs sign-in configured and then needs `./tests` writable by UID 1000. Change its ownership only when you start using upload.)

If you have already hit the crash loop, the same two commands fix it — then `podman compose ... restart monitor`.

## Step 3 — Start the services

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d monitor nginx
```

The `-f` flags chain the two files. The override tells compose to use the loaded images and clears the `build:` directive, so no build is attempted. Always name `monitor nginx`: the compose files also define two maintenance services, `debug` and `shell`, which the base compose file keeps behind a profile so that even a bare `up -d` does not start them.

The override names this release's images by version (`scilo-synth-monitor-monitor:vX.Y.Z`). Each bundle tags its images with its version as well as `:latest`, so releases you have loaded sit side by side, and `SYNTH_VERSION` chooses among them (see *Rolling back to the previous release* below).

Verify the containers are running:

```bash
podman ps
```

You should see both `monitor` and `nginx` containers in the `Up` state.

## Step 4 — Check it works

The `nginx` sidecar terminates TLS on port 443. Test the health endpoint:

```bash
curl -k https://localhost/api/health
```

Expected response:

```json
{"status":"ok","version":"vX.Y.Z","build_sha":"...","built_at":"...","schema_version":N,"vault":"disabled"}
```

**Check `version` is the version in this bundle's release notes.** That field is stamped
into the image at build time and is the only way to confirm, from inside a running
container, that the bundle you loaded is the one now serving traffic. If it reports an
older version, a previously loaded image is still being used — see *Upgrading from an
earlier bundle* below. `schema_version` is the database layout; it rises when a release
migrates the database, and the release notes say when that happens.

## Step 5 — Claim the monitor

Every deployment requires sign-in, and a new one has no accounts yet. It prints a **one-time setup code** to its log:

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml logs monitor
```

```
  SETUP REQUIRED: CLAIM THIS MONITOR
  No Admin account exists yet, so nobody can sign in. Open /setup on this monitor in a
  browser and enter this one-time setup code:
  XXXX-XXXX-XXXX-…
```

Open the dashboard in a browser at `https://<host>/ui` (accept the self-signed certificate warning). Every page sends you to **Claim this monitor**: enter the code, choose a username and a password of at least 15 characters, and you are signed in as the first Admin. Then add the people who will use it on **Users** — each gets a temporary password, shown once, to hand over yourself.

- **The code changes every time the monitor restarts.** If the page refuses it, read the newest one from the log.
- **Until the monitor is claimed, anyone who can read its logs can claim it** — including a log aggregator its output is shipped to. Claim it straight away.
- Monitoring and SL1 collection do not wait for this; they run whether or not anyone has signed in.

**The self-signed certificate is generated when the nginx container first starts**, so each deployment has its own private key; none ships inside the image. Recreating the container generates a new one, and browsers will warn again. To use a certificate issued by your own CA instead, mount a directory holding `selfsigned.crt` (the certificate, with any intermediates after it) and `selfsigned.key` at `/etc/nginx/ssl` on the `nginx` service — for example `- ./certs:/etc/nginx/ssl:ro` under its `volumes:`. A supplied certificate is used as-is and never overwritten.

**Note the URL has no trailing slash.** `/ui/` returns 404 — the route is registered as `/ui` exactly. Every in-app link is correct; this only affects a hand-typed address.

Once signed in, the left navigation is described in the System Manual, Chapter 6. Nothing will be on Overview until tests have run.

## Sign-in: built-in accounts, or your directory

**Out of the box the monitor uses its own built-in accounts** (Step 5): usernames and passwords it holds itself, managed by Admins on the **Users** page. No variable is needed for that. If you want people to sign in with their directory accounts instead, **follow `docs/rollout/ad-auth-rollout.md`** rather than filling in the `AUTH_*` variables ad hoc — it is a staged procedure with prerequisites your directory team has to answer first, and one of them (which group governs who may sign in) is the difference between working and locking everyone out. Built-in Admins keep working under a directory as break-glass access.

Things worth knowing:

**A partial directory configuration stops the container, deliberately.** Setting `AUTH_LDAP_URL` without every companion variable makes the server refuse to start rather than run with a front door you believe is there and is not. Under `restart: unless-stopped` that reads as a crash loop — check the logs, which name exactly which variable is missing:

```bash
podman logs <monitor-container>
```

**`AUTH_SESSION_KEY` is optional.** Without it the monitor generates a key into `./data/session.key` and keeps using it; deleting that file and restarting signs everyone out. If you do set it, it must be exactly 64 hexadecimal characters — generate it with `openssl rand -hex 32` and nothing else; a base64 string of the same length is rejected at startup. Either way, **a copy of `./data` is a secret**: with the key beside the database it is enough to forge a session.

**There is no switch that turns sign-in off.** `AUTH_DISABLED` is retired: a monitor with it set starts with sign-in anyway and prints a boxed warning — remove it. If everyone is locked out, or the last Admin's password is lost, recover from a shell on the host:

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml exec monitor node dist/cli/accounts.js list-admins
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml exec monitor node dist/cli/accounts.js reset <username>
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml exec monitor node dist/cli/accounts.js create-admin <username>
```

Each prints a temporary password once, to your terminal; sign in with it and choose your own. Under a directory, `create-admin` makes a break-glass Admin — create one when you set the directory up, so a directory outage cannot lock everyone out. Monitoring and SL1 collection keep running throughout a lockout, so it is an access problem rather than an outage. The full reference is `docs/reference/authentication.md`.

### If your directory is not Active Directory

Everything above defaults to Active Directory's conventions, and until this version those conventions were *assumptions* — a directory that was not AD could not sign anyone in at all. That is fixed, but it has to be configured: the three differences below each deny every login on their own, and all three deny it the same unhelpful way, with **"Invalid username or password"**. That message points your users at their own passwords when the cause is configuration.

If you are on Oracle Unified Directory, OpenDJ, OpenLDAP or 389 Directory Server, you need some or all of these. On Active Directory you need none of them.

| What differs | Variable | Typical non-AD value |
|---|---|---|
| The stable user identifier | `AUTH_LDAP_ID_ATTR` | `entryUUID` |
| Where group membership is recorded | `AUTH_LDAP_MEMBERSHIP_MODE` | `user-attribute` or `group-member` |
| What that attribute is called | `AUTH_LDAP_MEMBERSHIP_ATTR` | `ismemberof` or `member` |

**Oracle Unified Directory / OpenDJ:**

```
AUTH_LDAP_ID_ATTR=entryUUID
AUTH_LDAP_MEMBERSHIP_MODE=user-attribute
AUTH_LDAP_MEMBERSHIP_ATTR=ismemberof
```

**OpenLDAP with the `memberof` overlay enabled** — the same, but the attribute is spelled differently:

```
AUTH_LDAP_MEMBERSHIP_ATTR=memberOf
```

**OpenLDAP without that overlay**, where membership lives on the group entry instead:

```
AUTH_LDAP_ID_ATTR=entryUUID
AUTH_LDAP_MEMBERSHIP_MODE=group-member
AUTH_LDAP_MEMBERSHIP_ATTR=member        # or uniqueMember, matching your schema
```

You should not need `AUTH_LDAP_SEARCH_FILTER`: setting a non-AD membership mode also switches the default user filter to a portable one. Override it only if your directory keys users differently again.

**If your directory's certificate comes from an internal CA**, the container will not start without it — you will see `self-signed certificate in certificate chain`. Mount the CA bundle in and point at it:

```
AUTH_LDAP_TLS_CA=/etc/ssl/certs/internal-ca.pem
```

Add the mount to the `monitor` service in `docker-compose.prebuilt.yml`, alongside the existing volumes:

```yaml
      - ./internal-ca.pem:/etc/ssl/certs/internal-ca.pem:ro,Z
```

This **adds** a trust anchor. It does not switch verification off, so `NODE_TLS_REJECT_UNAUTHORIZED=0` is not needed and should not be used — it would disable certificate checking for everything the container does.

Two things worth deciding before you set these, because both are awkward to undo:

**Pick `AUTH_LDAP_ID_ATTR` carefully, and pick it once.** Local user records are keyed on it, and access tiers hang off those records. Change it after people have signed in and every existing record is orphaned: everyone comes back as a Viewer and every tier has to be reassigned.

It also has to be genuinely unique across your whole search base. `cn`, `uid` and `mail` usually are not — `uid` is unique only within a subtree, and on OpenLDAP only with the `unique` overlay loaded. Two people sharing a value would share one account **and one access tier**. The container warns at startup if you name one of these, but it cannot check your directory for you. An operational attribute such as `entryUUID` is the safe choice.

**The portable filter does not exclude disabled accounts.** On Active Directory the default filter skips them; there is no portable equivalent, because every directory spells it differently (`pwdAccountLockedTime` on OpenLDAP, `ds-pwp-account-disabled` on OUD). If a disabled account must not be able to sign in, add your directory's own attribute to `AUTH_LDAP_SEARCH_FILTER`. In most directories a disabled account cannot bind at all, so this is a second line of defence rather than the only one — but it is one AD deployments have and others do not.

**After changing any of these, read the startup log before trying to sign in.** The container checks what it can reach and names the variable at fault:

```bash
podman logs <monitor-container> | grep '\[auth\]'
```

A line reading `Directory probe OK` means the directory answered and the gating group resolved. Anything else names the setting to change — which is faster than discovering it one failed login at a time.

## Common issues

### "permission denied" binding port 443

Rootless Podman can't bind to ports below 1024 by default. Pick one:

- **Run rootful:** `sudo podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d monitor nginx`
- **Change the host port:** edit `docker-compose.yml` and change `"443:443"` to something like `"8443:443"`, then connect to `https://<host>:8443`
- **Lower the unprivileged port threshold** (persists across reboots if added to `/etc/sysctl.d/`):

  ```bash
  sudo sysctl net.ipv4.ip_unprivileged_port_start=443
  ```

### Volume permission errors, or the monitor crash-loops on `SQLITE_CANTOPEN`

> If you are seeing this on a **fresh** deployment, you most likely skipped the ownership step at the end of Step 2 — go back and run it. The rest of this section covers the same problem on an existing `./data`.

The container runs as UID 1000 (`node` user). In rootless Podman, the host UID is remapped, so the `./data` directory on the host needs to be writable by the container's mapped UID. Easiest fix:

```bash
podman unshare chown -R 1000:1000 ./data
```

`podman unshare` runs the command inside your user namespace, so the `chown` applies correctly. Leave `./tests` alone unless you use upload (see Step 2).

Note: the monitor writes **failure screenshots** to `./data/screenshots/` (created automatically on the first failed run). If you are updating an existing deployment whose `./data` predates the screenshot feature, the `chown -R` above (or `chown 1000:1000` on the new subdirectory once it appears) ensures the container can write there. Screenshots are served at `https://<host>/api/runs/<run_id>/screenshot` and shown inline on each test's detail page; files are pruned automatically when their run ages out of retention.

### "compose provider not found", or podman-compose errors

"compose provider not found" means no provider is installed. The other two mean `podman compose` is using
podman-compose, which cannot read `docker-compose.prebuilt.yml` (see Prerequisites).
Install Docker Compose 2.22 or newer, start Podman's socket, and point `podman compose` at
it:

```bash
systemctl --user enable --now podman.socket
export PODMAN_COMPOSE_PROVIDER=/path/to/docker-compose
podman compose version     # must report Docker Compose version v2.22 or later
```

### Services won't start, logs mention missing `.env`

You skipped Step 2. The `monitor` service has `env_file: .env` declared as required. Create it from `.env.example`.

### SELinux denies volume mounts (RHEL/Fedora/CentOS)

Add the `:Z` flag to volume mounts in `docker-compose.yml`, e.g. `./data:/data:Z`. This relabels the host directory for container access. Only needed if SELinux is in enforcing mode.

## Stopping and updating

Stop:

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml down
```

If you ever started `debug` or `shell` by name, `down` leaves them running; stop them by
name too.

**`down` and every recreate delete the containers' logs.** Each container's log is capped
at 10 MB per file (five files where conmon is 2.2.0 or newer; with an older conmon a single
file, emptied when it is full) and lives only as long as the container; a `restart` or a
reboot keeps it. Save it first when you need it, for example before an upgrade:

```bash
mkdir -p logs
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml logs --no-color --timestamps monitor nginx > "logs/before-$(date -u +%Y%m%dT%H%M%SZ).log"
```

To keep logs across a recreate instead, send them to the system journal; see
[Logs in the operating manual](docs/manual/06-operating.md#where-logs-live-and-how-long-they-are-kept).

Update to a newer build: follow *Upgrading from an earlier bundle* below. Your `.env`, `./data` volume (DB + screenshots), and `./tests` are untouched by an image update — the SQLite schema migrates itself automatically on first startup of the new version.

**Schema migration is one-way, but rollback tolerance depends on the migration.** A newer image upgrades the database in place. Whether an older image can still read it depends on what the upgrade did:

- **An additive migration is backward-tolerant.** A migration that only adds nullable columns leaves every existing column where it was, so an older binary sees a version number higher than its own, takes no migration branch, and reads and writes correctly — it simply ignores the columns it does not know about. The v12 (`vault_coordinates`) and v13 (`vault_ever_configured`) migrations are both of this kind, and a test enforces the property rather than leaving it to chance. **Rolling back across these is an image swap.**
- **A rebuild-style migration is not.** The v4 migration rebuilt tables to change foreign keys, and no older image can read the result. Do not generalise the point above.

Two consequences either way:

- **If you need a guaranteed rollback, copy `./data` before updating.** It costs nothing and removes the need to reason about which kind of migration you are crossing.
- **Two versions must never share a `./data` directory.** See below.

### Upgrading to built-in accounts

The bundle that introduced built-in accounts (schema **16**) changes how every monitor is reached:

- **Sign-in is now always required.** A monitor that ran without sign-in comes up in setup: read the code from the log and claim it as in Step 5, then create accounts for the people who used it. Do it straight after the upgrade — until it is claimed, anyone who can read the logs can claim it.
- **SL1 needs no change.** The results feed, monitor status, screenshots and health check stay reachable without credentials.
- **Everyone is signed out once**, including on a directory deployment.
- **A leftover `AUTH_DISABLED` is ignored**, with a boxed warning. Remove it.
- **Directory deployments**: create a break-glass Admin with `create-admin` (above).
- `/api/health` reads `"schema_version":16` and, without a directory, `"auth":"local"`.

**Rolling back** below this bundle: the older image refuses to start on a monitor with no directory, because this one recorded that sign-in is in use. To run the older image anyway, set `AUTH_DISABLED=true` in `.env` for that older image only, and remove it again when you upgrade.

Under a directory the older image starts without that variable, but it cannot see the account state this bundle added: a directory user you disabled signs in again, the break-glass Admin cannot sign in at all, and its last-Admin check counts every Admin row, so it can let you demote the only directory Admin who can still sign in. Treat a rollback under a directory as reopening the monitor to everyone in the gating group.

### Upgrading from an earlier bundle

This section is the single upgrade procedure for every bundle; the System Manual links
here. The release notes say whether a release migrates the database, and whether it needs
any `.env` or compose change (most need neither). A migration runs on first startup with no
action from you, and `schema_version` on `/api/health` tells you it happened.

Before you start, copy the compose files and `.env` aside, then unzip the new deploy zip
over your directory. Your `./data` and your own folders under `./tests` are not in the zip,
so they are untouched; the starters under `./tests/skylar-one/` and `./tests/example/` are
replaced with the new release's copies, which is why your own tests belong in a folder of
your own.

```bash
# 0. Only when upgrading FROM a bundle older than version tags, and BEFORE step 1:
#    give the images your containers run now a version tag, so you can roll
#    back to them. Use the version /api/health reports now, such as vX.Y.Z.
#    Tag the running containers' images, not :latest, which an earlier load may
#    already have moved. Later bundles tag themselves.
MON=$(podman ps -q --filter label=com.docker.compose.service=monitor)
NGX=$(podman ps -q --filter label=com.docker.compose.service=nginx)
podman tag "$(podman inspect --format '{{.Image}}' "$MON")" scilo-synth-monitor-monitor:<version running now>
podman tag "$(podman inspect --format '{{.Image}}' "$NGX")" scilo-synth-monitor-nginx:<version running now>
# (If MON or NGX is empty or names two containers, as when a test stack also runs,
#  find this stack's two containers with `podman ps` and use their names.)

# 1. Verify, then load the new images. They arrive under their own version tag
#    and move :latest; the images you run now keep theirs.
sha256sum -c SHA256SUMS.txt
gunzip -c scilo-synth-monitor-images.tar.gz | podman load

# 2. Save the logs, which the recreate deletes, then recreate the containers
#    from the new images. The new docker-compose.prebuilt.yml names them by
#    version.
mkdir -p logs
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml logs --no-color --timestamps monitor nginx > "logs/before-$(date -u +%Y%m%dT%H%M%SZ).log"
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx

# 3. Confirm what is actually running
curl -k https://localhost/api/health
```

Step 3 is not optional. A container started from the old image keeps running
happily after a load: `podman ps` shows it `Up` and nginx serves pages as
normal. The **`version` field** must read the new release's version.

If it still reports the old version, the container was not recreated, the
old `docker-compose.prebuilt.yml` is still in place (it names the old
version), or `.env` still pins an older release from a rollback
(`grep SYNTH_VERSION .env`: remove the line, then recreate). `restart` alone is not enough: it restarts the existing container
from its existing image. Use `--force-recreate` as above, or `down` then `up -d`.

**Stopping takes up to five and a half minutes.** On a stop or recreate the
monitor stops starting runs and lets the runs in progress finish, for up to
the watchdog's five minutes, so none is lost to the upgrade; the compose file
gives it that long (`stop_grace_period`) before the runtime kills it. A run
still going at the limit is stopped and shows as **Interrupted** on Activity,
not counted against the application. To stop at once, give a shorter timeout
(`podman compose ... stop -t 10 monitor`).

Only `./tests` and `./data` carry your state, and neither is touched here.

### Rolling back to the previous release

Each release's images keep their version tag after a newer bundle is loaded,
so going back is pinning the earlier tag in `.env` and recreating:

```bash
echo 'SYNTH_VERSION=<previous version>' >> .env
mkdir -p logs
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml logs --no-color --timestamps monitor nginx > "logs/before-$(date -u +%Y%m%dT%H%M%SZ).log"
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx
curl -k https://localhost/api/health    # version must read the previous version
```

Pin it in `.env`, not only on the command line. A `SYNTH_VERSION=...` prefix
lasts for that one command: the next recreate (after an `.env` change, say)
goes back to the release `docker-compose.prebuilt.yml` names, which is the
newer one, and migrates the database again. Remove the line from `.env` when
you take the next upgrade. If the release notes say the compose files changed,
put back the copies you set aside before upgrading too.

`podman images | grep scilo-synth-monitor` lists the versions you have
loaded; remove one you no longer need with
`podman image rm scilo-synth-monitor-monitor:<version> scilo-synth-monitor-nginx:<version>`.

The image is the easy half. Whether the older image can read the database the
newer one migrated is the hard half: see *Schema migration is one-way* above,
the release notes, and the backup you took before upgrading.

### Running a test version alongside production

If you want to try a new build while the current one keeps running, give the second stack **its own everything** — the failure mode here is silent:

```bash
# A separate copy, with its own data directory
cp -r scilo-synth-monitor scilo-synth-monitor-test
cd scilo-synth-monitor-test
rm -rf data                     # do NOT share ./data with the running stack

# The new build: load its images and unzip its files into the copy. Its
# docker-compose.prebuilt.yml names its own release, so the copy runs it.
gunzip -c <new release>/scilo-synth-monitor-images.tar.gz | podman load
unzip -o <new release>/scilo-synth-monitor-deploy.zip -d .

# Its own port: edit docker-compose.yml, change "443:443" to "8443:443"

# Its own container names, via a distinct project name
podman compose -p synth-test -f docker-compose.yml -f docker-compose.prebuilt.yml up -d monitor nginx
curl -k https://localhost:8443/api/health   # version must read the new build's
```

**If production runs a bundle older than version tags**, its `docker-compose.prebuilt.yml` names `:latest`, and loading the new build moves `:latest`: production's next recreate would silently run the new build and migrate its database. Before loading, tag production's images (step 0 of *Upgrading from an earlier bundle*) and pin them in production's `.env` with `SYNTH_VERSION=<version running now>`.

Without `-p`, compose derives container names from the directory and the two stacks fight over them. Without a separate `./data`, the newer container upgrades the shared database and the older one is then running against a schema it does not recognise — with no warning from either.

Reach the test stack at `https://<host>:8443/ui` (no trailing slash — see the note in Step 4).

## What's in these images

Both images are built from the repo's `Dockerfile` and `nginx/Dockerfile`:

- **`scilo-synth-monitor-monitor`**: Debian 13 + Node 24 + Chromium + Playwright + the compiled app. Multi-stage build, no dev dependencies, no build tools, no curl or Python. Runs as non-root `node` user (UID 1000).
- **`scilo-synth-monitor-nginx`**: `nginx:alpine` base. Its self-signed TLS certificate is generated at first container start, not at build time, unless you mount your own. Reverse-proxies HTTPS/443 to the monitor service on internal port 8000.

No external base images need to be pulled — everything is baked in.

## Release history

What changed in each release is in that release's notes. Two older entries are kept here
because they explain behaviour a long-running deployment may still meet.

**What changed in v0.8.0:**

- **Captured run output is scrubbed of credential values before it is stored.**
  Playwright's own call log can echo a filled password into `schedule_log.output`
  and `runs.error`, which render in the UI and export through CSV. This closes
  that on both write paths. **This is the reason to take this build even if you
  never use the vault.**
- **Monitor health** — a new `/api/monitor/status` endpoint, and an SL1
  Configuration Dynamic Application to consume it (`sl1-monitor-health-app.yml`).
  It distinguishes "the monitor could not test" from "the target is broken",
  which were previously indistinguishable. Adoption is optional and the existing
  results feed is unchanged.
- **CyberArk credential retrieval (CCP)** — off unless configured. See
  `docs/rollout/cyberark-rollout.md` in this zip. Nothing changes for a deployment that does
  not set the vault variables.
- **Schema v13**, applied automatically on first start.
- A test spec listing no longer inherits the monitor's full environment.

**What changed in v0.6.1:** on the Tests page, the *Register a test* and
*Upload a spec* panels were wired together in a way that let each break the
other. Registering a test could attach the wrong file with no error shown, and
on a container with no spec files the Upload button was never activated at all
— the one situation where uploading is the only way to add a test. The panels
are now independent. Nothing else changed.
