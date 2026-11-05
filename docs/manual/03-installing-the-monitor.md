# 3. Installing the monitor

This chapter takes you from nothing to a running monitor with working tests. Connecting
Skylar One comes next, in [Chapter 4](04-connecting-skylar-one.md).

> **First install, and new to containers?** [Chapter 0](00-getting-started.md) walks the
> same ground step by step, with a check after each step. This chapter is the reference
> behind it.

## Requirements

| | Minimum | Notes |
|---|---|---|
| **Host** | 2 vCPU, 4 GB RAM, 10 GB free disk | Linux, x86-64 or ARM64. Each run starts a Chromium; memory is the usual limit. About 15 tests at mixed intervals is comfortable on this size ([capacity](06-operating.md#capacity)) |
| **Container runtime** | Docker with Compose v2, **or** Podman 4.1+ with a compose provider | Podman is the route for air-gapped hosts, using pre-built images |
| **Outbound** | HTTPS to every application you will test | The browser runs *on this host*, so it needs the same network path a user has |
| **Inbound** | TCP 443 from the SL1 Data Collector(s), and from the people who use the web UI | nginx terminates TLS on 443. Nothing else is published |
| **Skylar One** | 12.5 or later | For the PowerPack ([Chapter 4](04-connecting-skylar-one.md)) |

Put the monitor where your users are. A synthetic test measures the path from where it
runs: inside the data centre, it tests the application; at a branch or in a cloud region,
it also tests the network between there and the application. Several monitors in different
places can feed one SL1 (see [multiple monitors](04-connecting-skylar-one.md#more-than-one-monitor)).

## Choose an install route

```mermaid
flowchart TD
  Q{Can the host build images<br/>from the internet?}
  Q -- yes --> D[Route A: Docker from the repository]
  Q -- "no (air-gapped,<br/>locked-down registry)" --> P[Route B: Podman with the pre-built bundle]
```

### Route A: Docker, from the repository

```bash
git clone <repository-url> synth-monitor
cd synth-monitor
cp .env.example .env            # then edit it (next section)

mkdir -p data
sudo chown -R 1000:1000 data           # the container runs as UID 1000

docker compose up -d --build monitor nginx
```

### Route B: Podman, with the pre-built bundle

A release has four files: `scilo-synth-monitor-images.tar.gz` (about 900 MB, both images),
`scilo-synth-monitor-deploy.zip` (compose files, env template, starter tests, docs),
`SHA256SUMS.txt`, and the PowerPack (`.em7pp`), which stays on the machine whose browser
you use for Skylar One. The first three go to the monitor host.

```bash
sha256sum -c SHA256SUMS.txt --ignore-missing      # every listed file present must read OK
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

> **Create `data/` owned by UID 1000 before the first start.** If the runtime creates it,
> it is owned by root, the monitor cannot create its database, and the container
> restart-loops while nginx answers `502 Bad Gateway`. The `chown` above prevents it, and
> also fixes it after the fact.

## Configure `.env`

`.env.example` is commented line by line. For a first install, these are the values that
matter:

| Variable | Set it to | Why |
|---|---|---|
| `TZ` | Your timezone, e.g. `Europe/London` | Cron schedules are interpreted in this zone |
| `CONTAINER_ID` | A name for this monitor, e.g. `dc-east-01` | Identifies the monitor in the UI and the SL1 payload. Defaults to the cloud availability zone when it can detect one |
| `SYNTH_PUBLIC_URL` | The address people use for the web UI, e.g. `https://synth-monitor.example.com` | It becomes the link in every SL1 event. Without it, events still name the test and step but carry no link |
| `SL1_URL` | Your Skylar One UI address, e.g. `https://sl1.example.com` | Used by all three starter tests |
| `SL1_USER`, `SL1_PASSWORD` | A **local** SL1 account with read access | Used by the *Journey* starter only. It drives SL1's own login form, so an SSO account will not work |
| `SL1_ALLOW_SELF_SIGNED` | `true` only if your SL1 deliberately uses a self-signed certificate | Lets the *Edge* starter's certificate-chain step pass for a lab or appliance certificate. Leave it unset for an SL1 with a real certificate |

Everything else, including a directory or single sign-on, CyberArk and logging, is optional
and can wait. Sign-in itself needs no variable: the monitor uses its own built-in accounts
until you configure a directory. See
[Chapter 7](07-security.md) and the [variable reference](08-reference.md#configuration-variables).

After changing `.env`, recreate the monitor so it picks the change up:

```bash
docker compose up -d --force-recreate monitor nginx  # or: podman compose ... up -d --force-recreate monitor nginx
```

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
docker compose logs monitor        # or: podman compose ... logs monitor
```

```
  SETUP REQUIRED: CLAIM THIS MONITOR
  No Admin account exists yet, so nobody can sign in. Open /setup on this monitor in a
  browser and enter this one-time setup code:
  XXXX-XXXX-XXXX-…
```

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
**Deployment** page (`/ui/posture`) shows what this monitor is configured to do and whether
each part works.

## The starter tests

Three tests ship ready to run against your own Skylar One. They give you working monitors
immediately, and they double as examples of good test structure.

| Test | Group | Schedule | Steps | Needs |
|---|---|---|---|---|
| **Skylar One Login Page** | `skylar-one-login-page` | every 5 min | Sign-in page is shown | `SL1_URL` |
| **Skylar One Edge** | `skylar-one-edge` | every 5 min | Serves a complete certificate chain · Origin responds · Certificate is valid · Reaches the SL1 login page | `SL1_URL` (and optionally `SL1_ALLOW_SELF_SIGNED`) |
| **Skylar One Journey** | `skylar-one-journey` | every 10 min | Log in · Device inventory loads · Dashboards page renders · Log out | `SL1_URL`, `SL1_USER`, `SL1_PASSWORD` |

*Login Page* is the simplest: it opens SL1 and passes when the sign-in page appears, with
either a **Log In** or a **Single Sign On** button, so it works on any Skylar One. It is
also the template you copy for your first test of your own application. *Edge* needs no
account either, and checks the whole front door: is the certificate chain complete, is
the certificate valid and not near expiry, does the origin answer, does the login page
render. *Journey* signs in as a person would, so it catches a broken login or a UI that
loads but shows nothing.

The spec files are already in `tests/skylar-one/`. Add each one as a test so the scheduler
runs it. Start with *Login Page*; the others can follow at any time. Each test names the
variables it may receive; a test is given nothing it does not declare.

**In the web UI**, as an Admin: on **Tests**, click **Start a draft** next to the starter's
file. The draft is a checklist, and nothing runs on a schedule until you click **Go live**:

| Item | Skylar One Login Page | Skylar One Edge | Skylar One Journey |
|---|---|---|---|
| Name (**Ask Playwright for the name**) | `Skylar One Login Page` | `Skylar One Edge` | `Skylar One Journey` |
| Values (**Confirm this list**) | `SL1_URL` | `SL1_URL, SL1_ALLOW_SELF_SIGNED` | `SL1_URL, SL1_USER, SL1_PASSWORD` |
| Test run | One step passes | Four steps pass | Four steps pass |
| Group | `skylar-one-login-page` | `skylar-one-edge` | `skylar-one-journey` |
| Schedule | Every 5 minutes | Every 5 minutes | Every 10 minutes |

The name is the title Playwright reports for the file, so it always matches what the runs
are filed under, and what Skylar One asks for. A variable set in `.env` shows as
*Provided by the monitor's environment*. One that is not shows **Missing**, and the test
run waits until it has a value: add it to `.env` and recreate the container, type a value
into the draft (settings only, never a password), or click **Use the spec's default**.
For *Edge*, `SL1_ALLOW_SELF_SIGNED` is usually left to the spec's default.

A test run is a real run of the test that nothing counts: it is not in the test's history
and Skylar One never sees it. A test run that fails shows its error, its steps and a
screenshot. If the failure is expected, an Admin can accept it with a one-line reason;
the test then goes live marked **Never passed** until a run passes.

**Or with the API**, for scripts. It skips the checklist: nothing reads the name from the
file or proves a run passes, so the name must equal the title inside the spec, character
for character, or its runs are filed under the title and neither the test's page nor
Skylar One shows them. It needs an Admin session, so sign in first and keep the cookie (a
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
  "env_scope": ["SL1_URL", "SL1_ALLOW_SELF_SIGNED"]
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
