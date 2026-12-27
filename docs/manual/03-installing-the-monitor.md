# 3. Installing the monitor

This chapter takes you from nothing to a running monitor with working tests. Connecting
Skylar One comes next, in [Chapter 4](04-connecting-skylar-one.md).

> **First install, and new to containers?** [Chapter 0](00-getting-started.md) walks the
> same ground step by step, with a check after each step. This chapter is the reference
> behind it.

## Requirements

| | Minimum | Notes |
|---|---|---|
| **Host** | 2 vCPU, 4 GB RAM, 10 GB free disk | Linux, x86-64. (ARM64 only when building from the repository: the release's image archive is x86-64.) Each run starts a Chromium; memory is the usual limit. About 40 five-minute tests of 30 s fit on this size with the shipped settings ([capacity](06-operating.md#capacity)) |
| **Container runtime** | Docker with Compose 2.22 or later, **or** Podman 4.1+ with a compose provider | Both run the release's pre-built images, with or without internet on the host |
| **Outbound** | HTTPS to every application you will test | The browser runs *on this host*, so it needs the same network path a user has |
| **Inbound** | TCP 443 from the SL1 Data Collector(s), and from the people who use the web UI | nginx terminates TLS on 443. Nothing else is published |
| **Skylar One** | 12.5 or later | For the PowerPack ([Chapter 4](04-connecting-skylar-one.md)) |

Put the monitor where your users are. A synthetic test measures the path from where it
runs: inside the data centre, it tests the application; at a branch or in a cloud region,
it also tests the network between there and the application. Several monitors in different
places can feed one SL1 (see [multiple monitors](04-connecting-skylar-one.md#more-than-one-monitor)).

## Install on Ubuntu with Docker

This is the tested route: a new Ubuntu server, Docker from Docker's own repository, and the
release's pre-built images. It was run step by step on a fresh Ubuntu 24.04 server, and on
a customer's own server, before it was written down. Each step says **where you do it**:
**[Laptop]** (a machine with a browser and the release files) or **[Host]** (a terminal on
the server), and ends with a **Check:**. Do not move on from a check that fails.

On **OpenShift or Kubernetes**, use [the Helm chart](#openshift-or-kubernetes-with-the-helm-chart) instead.

| Step | You finish with | Time |
|---|---|---|
| [1. Prepare the host](#1-prepare-the-host) | Docker running on the server | 10 minutes |
| [2. Get the release onto the host](#2-get-the-release-onto-the-host) | The release's files on the server, checked | 5–30 minutes, by connection |
| [3. Load, configure and start](#3-load-configure-and-start) | The monitor answering on port 443 | 10 minutes |

Then [claim the monitor](#claim-the-monitor) and add [the starter tests](#the-starter-tests).

**Before you start**, have the server's architecture: `uname -m` must print `x86_64`,
because the release's image archive is x86-64 only. For 5–10 tests with room to grow, give
the server 4 vCPU, 8 GB RAM and 30 GB of disk: each release's images take about 1.6 GB once
loaded, and you keep the previous one for rollback.

### 1. Prepare the host

**[Host]** Install Docker Engine and its Compose plugin from Docker's package repository.
Ubuntu's own `docker.io` package works too, but its Compose may be older than the 2.22 the
release needs.

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl unzip
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")
ARCH=$(dpkg --print-architecture)
KEY=/etc/apt/keyrings/docker.asc
echo "deb [arch=$ARCH signed-by=$KEY] \
https://download.docker.com/linux/ubuntu $CODENAME stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker $USER
```

Sign out and back in, so the last line takes effect and you can run `docker` without
`sudo`.

**Check:** `docker compose version` prints 2.22 or newer, and `docker ps` prints an empty
table rather than *permission denied*. Docker starts at boot by itself
(`systemctl is-enabled docker` prints `enabled`), and so will the monitor.

> **No internet on the host?** Docker's packages have to come from somewhere: a local
> mirror of Docker's repository, or the `.deb` files from
> `https://download.docker.com/linux/ubuntu/dists/<codename>/pool/stable/amd64/`
> (`containerd.io`, `docker-ce`, `docker-ce-cli`, `docker-buildx-plugin`,
> `docker-compose-plugin`) copied over and installed with `sudo apt-get install ./*.deb`.
> Nothing else in this procedure needs the internet.

### 2. Get the release onto the host

A release is these files:

| File | Size | Goes to |
|---|---|---|
| `scilo-synth-monitor-images.tar.gz` | about 600 MB | the host |
| `scilo-synth-monitor-deploy.zip` | about 300 KB | the host |
| `SHA256SUMS.txt` | under 1 KB | the host |
| `Synthetic_Monitor_Version-N_N.em7pp` | about 19 MB | your laptop, for Skylar One ([Chapter 4](04-connecting-skylar-one.md)) |
| `Synthetic-Monitor-Administrator-Guide-vX.Y.Z.pdf` | about 2 MB | your laptop, to read |

**If the host can reach the internet:** **[Host]** download the first three straight onto
the host, into your home folder. Each command is complete on its own, so it does not matter
if you run them one at a time or in a new terminal. Each is two lines joined by the `\` at
the end of the first: copy both lines together.

```bash
cd ~
curl -fLO https://github.com/echambers1112/synth-monitor-open/\
releases/latest/download/scilo-synth-monitor-images.tar.gz
curl -fLO https://github.com/echambers1112/synth-monitor-open/\
releases/latest/download/scilo-synth-monitor-deploy.zip
curl -fLO https://github.com/echambers1112/synth-monitor-open/\
releases/latest/download/SHA256SUMS.txt
```

`latest` fetches the newest release. For a particular one, replace `latest/download` with
`download/<version>`, such as `download/v0.28.1`.

**If it cannot:** **[Laptop]** download the files from the release page (or take them
from the bundle you were sent), then copy three of them across:

```bash
scp scilo-synth-monitor-images.tar.gz \
    scilo-synth-monitor-deploy.zip \
    SHA256SUMS.txt <you>@<host>:~/
```

At 3–4 MB/s the image archive takes about three minutes. Any other way of moving files onto
the host works the same.

**Check, either way:** **[Host]**

```bash
cd ~ && sha256sum -c SHA256SUMS.txt --ignore-missing
```

It prints **two** `OK` lines, one for the image archive and one for the zip.
`SHA256SUMS.txt` does not list itself, and `--ignore-missing` skips the PowerPack and the
guide, which stay on the laptop. A file that reads `FAILED` was damaged on the way: fetch it again.

### 3. Load, configure and start

**[Host]** Load the images, and unpack the companion files into a folder of their own:

```bash
gunzip -c scilo-synth-monitor-images.tar.gz | docker load
mkdir -p synth-monitor
unzip -q scilo-synth-monitor-deploy.zip -d synth-monitor
cd synth-monitor
cat BUILD-INFO.txt
```

**Check:** `docker images | grep scilo-synth-monitor` lists `-monitor` and `-nginx`, each
under the release's version (such as `v0.28.1`) and under `latest`. The load takes about a
minute. **Every command from here on runs in the `synth-monitor` folder.**

Create the data folder. The monitor runs as user ID 1000 inside its container and keeps its
database here:

```bash
mkdir -p data
sudo chown -R 1000:1000 data
```

(On Ubuntu, ID 1000 is usually the first account made on the server, so `ls -l` may show
`data` owned by that account's name. That is correct.)

Write the settings file:

```bash
cp .env.example .env
nano .env
```

Set three lines. `SL1_URL` is commented out in the file: remove the `# ` in front of it.
Add `SYNTH_PUBLIC_URL` at the end if there is no uncommented one.

```
SL1_URL=https://sl1.example.com
SYNTH_PUBLIC_URL=https://monitor-host.example.com
TZ=America/New_York
```

- `SL1_URL`: your Skylar One, as you type it in a browser. The starter tests check it.
- `SYNTH_PUBLIC_URL`: how people reach the monitor in a browser. It becomes the link in
  every Skylar One event. **No DNS name yet? Use the server's IP address**, such as
  `https://10.1.2.3`, and change it when you have a name; events raised after the change
  carry the new link.
- `TZ`: your time zone, for schedules and the times the pages show.

**Check:** `grep -E '^(SL1_URL|SYNTH_PUBLIC_URL|TZ)=' .env` prints your three lines.

Open the port if Ubuntu's firewall is on, then start:

```bash
# "Status: inactive" means there is nothing to open
sudo ufw status
# only if it is active:
sudo ufw allow 443/tcp

docker compose -f docker-compose.yml -f docker-compose.prebuilt.yml \
  up -d monitor nginx
```

A cloud server also has the provider's firewall (an AWS security group, an Azure network
security group): it must allow 443 in from the Data Collector and from your users.

**Check:** wait 20 seconds, then run `curl -k https://localhost/api/health`. It answers
`"status":"ok"`, with the same `version` and `build_sha` as `BUILD-INFO.txt`. Then check the
route Skylar One will use: **from the Data Collector**,
`curl -k https://<host address>/api/health` must answer the same way. If it times out, a
firewall between them is closed.

| You see | Cause | Fix |
|---|---|---|
| `502 Bad Gateway` for more than a minute, and `docker ps` shows the monitor restarting | It cannot write `./data` | Repeat the `chown` above, then run the `up -d` line again |
| `502 Bad Gateway` just after you recreated the monitor | nginx still points at the old container | `docker compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx` |
| `bind: address already in use` | Something else already uses 443 | Stop it, or publish another port: in `docker-compose.yml` change `"443:443"` to `"8443:443"`, and use 8443 everywhere after this |
| Connection refused | The containers are not running | `docker ps -a`, then `docker logs --tail 30 synth-monitor-monitor-1`: the last lines name the problem |

The containers restart by themselves after a reboot (`restart: unless-stopped`), because
Docker starts at boot.

## Other ways to install

### Podman, with the pre-built bundle

For a host that runs Podman rather than Docker, such as Red Hat Enterprise Linux. Get the
release's files onto the host as in [step 2](#2-get-the-release-onto-the-host), then:

```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
gunzip -c scilo-synth-monitor-images.tar.gz | podman load

unzip scilo-synth-monitor-deploy.zip -d synth-monitor
cd synth-monitor
cp .env.example .env                              # then edit it (next section)

mkdir -p data
podman unshare chown -R 1000:1000 data            # rootless Podman; leave tests/ as yours

podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d monitor nginx
```

The bundle's own `PODMAN-DEPLOY.md` covers Podman specifics: compose providers, SELinux
volume labels, upgrading from an earlier bundle, and running a second copy alongside.

### Docker, building from the repository

For a host that can build images from the internet and should run the source rather than
a release's images:

```bash
git clone <repository-url> synth-monitor
cd synth-monitor
cp .env.example .env            # then edit it (next section)

mkdir -p data
sudo chown -R 1000:1000 data           # the container runs as UID 1000

docker compose up -d --build monitor nginx
```

> **Create `data/` owned by UID 1000 before the first start**, whichever route you take. If
> the runtime creates it, it is owned by root, the monitor cannot create its database, and
> the container restart-loops while nginx answers `502 Bad Gateway`. The `chown` prevents
> it, and also fixes it after the fact.

### OpenShift or Kubernetes, with the Helm chart

The chart in `charts/synth-monitor/` deploys a control plane with pools of workers, or one all-in-one pod. It is made for GitOps (ArgoCD or Flux): the values file holds no secrets, and every credential is read from a Secret by name, so SealedSecrets fit as they are. It runs under OpenShift's default `restricted-v2` policy with the namespace's random user.

Load the release's image tarball, push the monitor image to a registry your cluster can pull from, and follow the chart's [README](../../charts/synth-monitor/README.md). It covers what you provide, the Secrets, the install, upgrades, and rollback (each upgrade copies the database first). Claiming the monitor works as below, with the setup code read through `oc logs`.

## Configure `.env`

`.env.example` is commented line by line. For a first install, these are the values that
matter:

| Variable | Set it to | Why |
|---|---|---|
| `TZ` | Your timezone, e.g. `Europe/London` | Cron schedules are interpreted in this zone |
| `CONTAINER_ID` | A name for this monitor, e.g. `dc-east-01` | Identifies the monitor in the UI and the SL1 payload. Defaults to the cloud availability zone when it can detect one |
| `SYNTH_PUBLIC_URL` | The address people use for the web UI, e.g. `https://synth-monitor.example.com`, or the server's IP address until it has a name | It becomes the link in every SL1 event. Without it, events still name the test and step but carry no link |
| `SL1_URL` | Your Skylar One UI address, e.g. `https://sl1.example.com` | Used by all three starter tests |
| `SL1_USER`, `SL1_PASSWORD` | A **local** SL1 account with read access | Used by the *Journey* starter only. It drives SL1's own login form, so an SSO account will not work |

Everything else, including a directory or single sign-on, CyberArk and logging, is optional
and can wait. Sign-in itself needs no variable: the monitor uses its own built-in accounts
until you configure a directory. See
[Chapter 7](07-security.md) and the [variable reference](08-reference.md#configuration-variables).

After changing `.env`, recreate the monitor so it picks the change up:

```bash
docker compose -f docker-compose.yml -f docker-compose.prebuilt.yml \
  up -d --force-recreate monitor nginx
```

(Building from the repository, leave out the two `-f` options; under Podman, use
`podman compose`.)

## Check that it is running

```bash
curl -k https://localhost/api/health
```

```json
{ "status": "ok", "version": "vX.Y.Z", "schema_version": N, "vault": "disabled", "auth": "local", ... }
```

- **`status: ok`** means the monitor is answering through nginx.
- **`version`** confirms which build is serving: it should match the release you installed. On an upgrade, check it changed.
- **`auth: local`** means sign-in uses the monitor's own built-in accounts, which is the
  default. [Chapter 7](07-security.md#sign-in) covers using a directory or single sign-on
  instead.

## Claim the monitor

A new monitor has no accounts, so nobody can sign in until you create the first Admin. It
prints a **one-time setup code** in its log:

```bash
docker logs synth-monitor-monitor-1 2>&1 | grep -A6 'SETUP REQUIRED'
```

```
  ┌────────────────────────────────────────────────────────────────────┐
  │ SETUP REQUIRED: CLAIM THIS MONITOR                                 │
  │                                                                    │
  │ No Admin account exists yet, so nobody can sign in. Open /setup on │
  │ this monitor in a browser and enter this one-time setup code:      │
  │                                                                    │
  │ XXXX-XXXX-XXXX-XXXX                                                │
```

The code is the line of letters and digits in groups of four.

Open `https://<host>/ui` in a browser and accept the certificate warning. The certificate
is self-signed and generated on the nginx container's first start; to use your own, see
[TLS certificates](07-security.md#tls-certificates). Every page sends you to **Claim this
monitor** (`/setup`): enter the code, choose your username and a password of at least 15
characters, and you are signed in as the first Admin.

- **The code changes every time the monitor restarts.** If the page refuses it, read the
  newest one from the log.
- **Until you claim it, anyone who can read the monitor's logs can.** That includes a log
  aggregator the container's output is shipped to. Claim a new monitor straight away.
- Monitoring and SL1 collection do not wait for this: they run whether or not anyone has
  signed in.

Then add the people who will use it on **Users**: each gets a temporary password, shown
once, to hand over yourself ([Chapter 6](06-operating.md#accounts-and-users)). The
**Status** page (System › Status, `/ui/system/status`) shows whether the monitor is healthy and
which optional features are on; the other System pages hold the detail, one topic each.

## The starter tests

Three tests ship ready to run against your own Skylar One. They give you working monitors
immediately, and they double as examples of good test structure.

| Test | Group | Schedule | Steps | Needs |
|---|---|---|---|---|
| **Skylar One Login Page** | `skylar-one-login-page` | every 5 min | Sign-in page is shown | `SL1_URL` |
| **Skylar One Edge** | `skylar-one-edge` | every 5 min | Origin responds · Reaches the SL1 login page | `SL1_URL` |
| **Skylar One Journey** | `skylar-one-journey` | every 10 min | Log in · Device inventory loads · Dashboards page renders · Log out | `SL1_URL`, `SL1_USER`, `SL1_PASSWORD` |

*Login Page* is the simplest: it opens SL1 and passes when the sign-in page appears, with
either a **Log In** or a **Single Sign On** button, so it works on any Skylar One. It is
also the template you copy for your first test of your own application. *Edge* needs no
account either, and checks the front door: does the origin answer, does the login page
render. Its SL1's certificate is not one of its steps: the SL1 is a host the test reaches,
so it becomes an endpoint, and an [endpoint check](06-operating.md#endpoint-checks) watches
its chain, expiry and name on its own schedule without ever failing the test. If your SL1
has a self-signed or private-CA certificate, its endpoint reads *Self-signed* or
*Untrusted* until an Admin accepts the certificate on the endpoint's page or adds the CA
under **Endpoint settings** on the Endpoints page. *Journey* signs in as a person would, so it catches a broken login or a UI that
loads but shows nothing.

The spec files are already in `tests/skylar-one/`. Add each one as a test so the scheduler
runs it. Start with *Login Page*; the others can follow at any time. Each test names the
variables it may receive; a test is given nothing it does not declare.

**In the web UI**, as an Admin: on **Tests**, click **Start a draft** next to the starter's
file. The draft is a checklist, and nothing runs on a schedule until you click **Go live**:

| Item | Skylar One Login Page | Skylar One Edge | Skylar One Journey |
|---|---|---|---|
| Name (**Ask Playwright for the name**) | `Skylar One Login Page` | `Skylar One Edge` | `Skylar One Journey` |
| Values (**Confirm this list**) | `SL1_URL` | `SL1_URL` | `SL1_URL, SL1_USER, SL1_PASSWORD` |
| Test run | One step passes | Two steps pass | Four steps pass |
| Group | `skylar-one-login-page` | `skylar-one-edge` | `skylar-one-journey` |
| Schedule | Every 5 minutes | Every 5 minutes | Every 10 minutes |

**Tick _Ignore HTTPS certificate errors_ under Schedule** when your Skylar One's certificate
is self-signed or from a private CA, **or when `SL1_URL` is an IP address**. A certificate
is issued for a name, so opening Skylar One by IP fails the run at once with
`ERR_CERT_COMMON_NAME_INVALID` (or `ERR_CERT_AUTHORITY_INVALID` for a self-signed one),
before any step. The box makes the test ignore that, and only for that test. Better still,
when the server can resolve it, set `SL1_URL` to the name your users type, and the
certificate matches.

The name is the title Playwright reports for the file, so it always matches what the runs
are filed under, and what Skylar One asks for. A variable set in `.env` shows as
*Provided by the monitor's environment*. One that is not shows **Missing**, and the test
run waits until it has a value: add it to `.env` and recreate the container, type a value
into the draft (settings only, never a password), or click **Use the spec's default**.

A test run is a real run of the test that nothing counts: it is not in the test's history
and Skylar One never sees it. A test run that fails shows its error, its steps and a
screenshot. If the failure is expected, an Admin can accept it with a one-line reason;
the test then goes live marked **Never passed** until a run passes.

**Or with the API**, for scripts. It skips the checklist: nothing reads the name from the
file or proves a run passes, so the name must equal the title inside the spec, character
for character, or its runs are filed under the title and neither the test's page nor
Skylar One shows them. Add `"ignore_https_errors": true` to a starter's body in the same cases as the
draft's tick box: a self-signed or private-CA certificate on Skylar One, or an IP address
in `SL1_URL`. It needs an Admin session, so sign in first and keep the cookie (a
form post, not JSON):

```bash
curl -k -c jar.txt -X POST https://localhost/login --data-urlencode 'username=<you>' --data-urlencode 'password=<your password>'

curl -k -b jar.txt -X POST https://localhost/api/tests -H 'content-type: application/json' -d '{
  "name": "Skylar One Login Page",
  "file_path": "tests/skylar-one/login-page.spec.ts",
  "groups": ["skylar-one-login-page"],
  "cron_schedule": "*/5 * * * *",
  "env_scope": ["SL1_URL"]
}'

curl -k -b jar.txt -X POST https://localhost/api/tests -H 'content-type: application/json' -d '{
  "name": "Skylar One Edge",
  "file_path": "tests/skylar-one/edge.spec.ts",
  "groups": ["skylar-one-edge"],
  "cron_schedule": "*/5 * * * *",
  "env_scope": ["SL1_URL"]
}'

curl -k -b jar.txt -X POST https://localhost/api/tests -H 'content-type: application/json' -d '{
  "name": "Skylar One Journey",
  "file_path": "tests/skylar-one/journey.spec.ts",
  "groups": ["skylar-one-journey"],
  "cron_schedule": "*/10 * * * *",
  "env_scope": ["SL1_URL", "SL1_USER", "SL1_PASSWORD"]
}'
```

Each call answers with the next run time, and `env_not_set` lists any declared name this
monitor does not have. A `warnings` entry means the name matches no title in the file
([API reference](../api.md#post-apitests--admin)).

Within one interval the new tests appear on **Overview** with their first results. To see a
run immediately, open the test and use **Run now**.

### Checking what SL1 will see

Before touching SL1, confirm the feed it will poll:

```bash
curl -sk "https://localhost/api/results/latest?group=skylar-one-journey" | jq '.steps[] | {display_name, status, duration_s, consecutive_failures}'
```

One row per step, plus a `(whole run)` row, each with `status: 1` once the test passes.
If `steps` is empty, the test has not run yet or the group name is wrong.

## Next

[Connect Skylar One](04-connecting-skylar-one.md).
