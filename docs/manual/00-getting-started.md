# 0. Getting started, in three sessions

This chapter is for a Skylar One administrator who has never used Playwright, Node or
containers. It takes you from the download to your own web page monitored in Skylar One,
in three sittings. Each one ends with something you can see in Skylar One.

| Session | You finish with | Time |
|---|---|---|
| [1. First hour](#session-1-your-skylar-one-sign-in-page-in-skylar-one) | Your own Skylar One's sign-in page checked every 5 minutes, visible on a device in Skylar One | About an hour |
| [2. A real journey](#session-2-a-signed-in-journey-and-a-failure-on-purpose) | A signed-in check of Skylar One, and an event you raised and cleared on purpose | About 45 minutes |
| [3. Your application](#session-3-your-own-application) | A page of your own application monitored in Skylar One | About 30 minutes |

The first target is **your own Skylar One**, because it is the one web application every
reader has. You learn every moving part on a system you know before you write anything for
your own application.

Every step is marked with **where you do it**:

| Mark | Means |
|---|---|
| **[Your computer]** | The machine you downloaded the release on, with a web browser |
| **[Monitor host]** | The Linux server that will run the monitor, in a terminal |
| **[Monitor UI]** | The monitor's web pages, in your browser |
| **[Skylar One]** | Your Skylar One, in your browser |

Each step ends with **Check:** what you should now see, and what to do if you do not.
Do not move on from a check that fails. The next step will fail in a less helpful way.

> **On Ubuntu with Docker?** Session 1's steps 1 to 5 are written for Podman on Red Hat
> Enterprise Linux. On Ubuntu, install with
> [Chapter 3, Install on Ubuntu with Docker](03-installing-the-monitor.md#install-on-ubuntu-with-docker),
> the tested route, then come back here at
> [step 6](#6-add-the-login-page-test).

## Before you start

Collect these first. Each one has stopped a first install that did not have it.

**The monitor host**

- [ ] A Linux server, x86-64, with 2 vCPU, 4 GB RAM and **10 GB free disk**.
- [ ] **Podman 4.1 or newer with Docker Compose 2.22 or newer as its compose provider**, or
      **Docker with Compose 2.22 or newer**. On RHEL 9: `sudo dnf install podman`, then the
      `docker-compose` binary from Docker's releases and Podman's socket, as in
      [`PODMAN-DEPLOY.md`](../../PODMAN-DEPLOY.md#prerequisites). podman-compose (from EPEL)
      does not work with this bundle's files.
- [ ] Whether you run Podman **rootless** or as root. If you type `podman` commands
      without `sudo`, you are rootless, which is the usual case. Rootless Podman cannot use
      port 443 without one extra step, covered below.
- [ ] Whether **SELinux** is enforcing: run `getenforce`. If it says `Enforcing`, note it.
- [ ] `sudo` on the host, to open the firewall port and install small tools. The chapter
      uses `unzip` and the `nano` editor; if either is missing,
      `sudo dnf install unzip nano`.
- [ ] The host can reach your Skylar One over HTTPS **directly**, the same way a user's
      browser does. The monitor has no web-proxy setting, so a host that reaches the web
      only through a proxy cannot test through it.

**Skylar One**

- [ ] Its address exactly as you type it into a browser, with no path after it, such as
      `https://sl1.example.com`.
- [ ] Version **12.5 or later**.
- [ ] An account that can import a PowerPack and create credentials and virtual devices.
- [ ] Which **Organization** and **Collector Group** new devices belong in.
- [ ] The monitor host's address **as the Data Collector reaches it**. This may differ from
      the address you use.
- [ ] Session 2 only: a **local** Skylar One account, not single sign-on, that can open the
      device inventory and the dashboards. The monitor signs in with it every 10 minutes.

**The release**

The files of one release:

| File | Goes to | What it is |
|---|---|---|
| `scilo-synth-monitor-images.tar.gz` | Monitor host | The two container images, about 900 MB |
| `scilo-synth-monitor-deploy.zip` | Monitor host | Settings template, starter tests and this manual |
| `SHA256SUMS.txt` | Both | Checksums for the other files |
| `Synthetic_Monitor_Version-*.em7pp` | Stays on your computer | The PowerPack, imported into Skylar One from your browser |
| `Synthetic-Monitor-Administrator-Guide-*.pdf` | Stays on your computer | This guide, to read or print |

## Session 1: your Skylar One sign-in page, in Skylar One

### 1. Copy three files to the monitor host

**[Your computer]** Verify the download, then copy three of the files to the host.
The `.em7pp` and the guide PDF stay here.

```bash
sha256sum -c SHA256SUMS.txt
scp scilo-synth-monitor-images.tar.gz scilo-synth-monitor-deploy.zip SHA256SUMS.txt you@monitor-host:
```

**Check:** every line reads `OK`, one per file. On Windows, `Get-FileHash <file>` prints the hash to
compare by eye. A mismatch means a damaged download: fetch that file again.

### 2. Load the images and unpack the files

**[Monitor host]**

```bash
sha256sum -c SHA256SUMS.txt --ignore-missing
gunzip -c scilo-synth-monitor-images.tar.gz | podman load
unzip scilo-synth-monitor-deploy.zip -d synth-monitor
cd synth-monitor
```

**Check:** `podman images | grep scilo-synth-monitor` lists two images, `-monitor` and
`-nginx`, each twice: under the release's version and under `latest`. Every command from here on runs inside the `synth-monitor` folder.
`cat BUILD-INFO.txt` shows the release's version, such as `version=v0.26.1`; you will
compare it with the running monitor in step 5.

With Docker instead of Podman, write `docker` wherever this chapter says `podman`.

### 3. Create the data folder

**[Monitor host]** The monitor runs as user ID 1000 inside its container and keeps its
database in `./data`. Create the folder and give it to that user:

```bash
mkdir -p data
podman unshare chown -R 1000:1000 data       # rootful Podman or Docker: sudo chown -R 1000:1000 data
```

Do **not** do the same to `./tests`. The monitor only reads it, and in Session 3 you will
copy files into it as yourself.

**Check:** `ls -ln` shows `data` owned by a large number such as `100999` (rootless
Podman) or by `1000`, and `tests` still owned by your own user ID, which is the number
`id -u` prints.

### 4. Write the settings file

**[Monitor host]**

```bash
cp .env.example .env
```

Open `.env` in an editor: `nano .env`. In nano, move with the arrow keys, save with
**Ctrl+O** then **Enter**, and quit with **Ctrl+X**. Set three lines:

- Find `# SL1_URL=` and delete the `#` **and the space after it**, so the line starts
  with `SL1_URL=`. Then put your address after the `=`.
- Change the existing `TZ=` line to your time zone.
- Add a `SYNTH_PUBLIC_URL=` line at the end if there is none without a `#`.

The result:

```
SL1_URL=https://sl1.example.com
SYNTH_PUBLIC_URL=https://monitor-host.example.com
TZ=Europe/London
```

- `SL1_URL` is your Skylar One's address, from *Before you start*.
- `SYNTH_PUBLIC_URL` is how people reach the monitor in a browser. It becomes the link in
  every Skylar One event, so set it now even though you will not need it until Session 2.
  If you will use port 8443 (next step), include it: `https://monitor-host.example.com:8443`.
- `TZ` is your time zone, for schedules.

**Check:** `grep -E '^(SL1_URL|SYNTH_PUBLIC_URL|TZ)=' .env` prints your three lines.

### 5. Open the port and start the monitor

**[Monitor host]** First choose the port. Rootful Podman and Docker use **443**. Rootless
Podman cannot bind 443, so either lower the limit:

```bash
sudo sysctl net.ipv4.ip_unprivileged_port_start=443
```

(this lasts until the next reboot; add the same setting to a file in `/etc/sysctl.d/` to
keep it), or use **8443** instead: in `docker-compose.yml` change `"443:443"` to
`"8443:443"`. **Write down the port you chose.** You need it for the health check below,
for the browser, and for the Skylar One credential.

Then open that port in the firewall. On RHEL and Fedora, with your port in place of 443:

```bash
sudo firewall-cmd --permanent --add-port=443/tcp && sudo firewall-cmd --reload
```

`FirewallD is not running` means this host has no local firewall to open; carry on.

Start the two services:

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d monitor nginx
```

**Check:** wait 20 seconds, then:

```bash
curl -k https://localhost/api/health          # add :8443 after localhost if you chose it
```

It answers with `"status":"ok"` and the same `version` as `BUILD-INFO.txt` (step 2). The
monitor takes up to a minute to start, so if you get `502 Bad Gateway` or *connection
refused*, wait 30 seconds and try again before using the table below.

If it still does not:

| You see | Cause | Fix |
|---|---|---|
| `compose provider not found`, `could not determine a constructor for the tag '!reset'`, or `'ResetTag' is not a container or iterable` | No compose provider, or podman-compose, which cannot read the bundle's override | Use Docker Compose 2.22 or newer as the provider ([`PODMAN-DEPLOY.md`](../../PODMAN-DEPLOY.md#compose-provider-not-found-or-podman-compose-errors)) |
| `permission denied` binding 443 | Rootless Podman | The sysctl line above, or port 8443 |
| `502 Bad Gateway`, and `podman ps` shows the monitor restarting | It cannot write `./data` | Repeat step 3. If `getenforce` says `Enforcing`, add `:Z` to both volume lines of the `monitor` service in `docker-compose.yml`, `./data:/data:Z` and `./tests:/app/tests:Z`, then start again |
| `502 Bad Gateway` just after you recreated the monitor | nginx still points at the old container | Recreate both: `podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx` |
| Connection refused | Containers not running | `podman ps -a`, then `podman logs --tail 30 $(podman ps -a --format '{{.Names}}' \| grep monitor)`: the last lines name the problem |

**After a reboot**, rootless containers do not start by themselves. Run the start command
above again from the `synth-monitor` folder.

### 6. Add the Login Page test

**[Monitor host]** A new monitor has no accounts yet, so it prints a one-time setup code
to its log. Read it:

```bash
podman logs $(podman ps --format '{{.Names}}' | grep monitor) 2>&1 | grep -A5 'SETUP REQUIRED'
```

The last line it prints is the code, in groups of letters and digits.

**[Monitor UI]** Open `https://monitor-host.example.com/ui` (add the port if you chose
8443; no slash at the end). Accept the browser's certificate warning: the monitor made its
own certificate when it first started.

The page that opens is **Claim this monitor**. Enter the code, then choose your username
and a password of at least 15 characters. You are signed in as the monitor's first
**Admin**. Keep the password where your team keeps such things: there is no email reset.

- **The code changes every time the monitor restarts.** If the page refuses it, read the
  log again and use the newest one.
- **Until you claim the monitor, anyone who can read its logs can claim it.** Do it now,
  before going further.
- Colleagues get their own accounts later, on **Users**. [Chapter 6](06-operating.md#accounts-and-users)
  explains how.

Open **Tests** in the left navigation. A panel says the starter spec files are not
registered: that is normal. Next to `tests/skylar-one/login-page.spec.ts`, click **Start a
draft**.

A draft is a test that does not run yet. Its page is a checklist, and nothing is scheduled
or sent to Skylar One until every required item is done and you click **Go live**. Work
down it:

| Item | What to do |
|---|---|
| Spec file | Already **Done** |
| Name | Click **Ask Playwright for the name**. It reports `Skylar One Login Page`: click **Use this name** |
| Values | The list already reads `SL1_URL`, because the code reads it. Click **Confirm this list**. The table shows `SL1_URL` as *Provided by the monitor's environment* |
| Test run | Click **Start a test run** |
| Fault switch run | Optional: leave it |
| Group | Type `skylar-one-login-page` and click **Save** |
| Schedule | Choose **Every 5 minutes** and click **Save** |

> **The name is the one Playwright reports, never one you type.** The monitor files each
> run under the title written inside the test file, and Skylar One asks for it by that
> name, so the checklist takes the name from the file.

**Check:** within a minute the test run shows **Passed**, with one step, *Sign-in page is
shown*. If `SL1_URL` shows **Missing** instead, the `.env` change in step 4 did not reach
the container: fix `.env`, then
`podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx`,
and reload the draft. If the test run failed, its error and a screenshot are shown under
it:

| Error mentions | Cause | Fix |
|---|---|---|
| `ERR_CERT_…` or `certificate` | Your Skylar One uses a self-signed certificate | Tick **Ignore HTTPS certificate errors** under *Schedule*, **Save**, then **Start a test run** again |
| `ERR_NAME_NOT_RESOLVED`, `ERR_CONNECTION_…`, `Timeout` | The host cannot reach Skylar One | Check `SL1_URL`, the host's DNS, and any proxy |
| `did not show a "Log In" or "Single Sign On" button` | Something answered, but not the Skylar One sign-in page | Open `SL1_URL` in your own browser and compare; check for a trailing path |

When every required item says **Done**, click **Go live**. The test's own page opens,
saying *This test is live and scheduled*, with a **Next run** time.

If the panel lists no spec files at all and SELinux is enforcing, add `:Z` to the volume
lines as in step 5's table.

### 7. Run it once

**[Monitor UI]** On the test's page, press **Run now**.

**Check:** within a minute the page says *Run finished. Reload to see the result.*
Reload: the run shows **passed** with one step, *Sign-in page is shown*. (*This test is
already running* means a scheduled run started first: wait for it, then reload.) A
failure here has the same causes as a failed test run in step 6.

The test run in step 6 was only a check: it is not in the test's history and Skylar One
never sees it. This run is the first one that counts. It proves the monitor, the browser
inside it and the route to Skylar One all work. Nothing has reached Skylar One yet.

### 8. Import the PowerPack

**[Skylar One]**

1. **System › Manage › PowerPacks**.
2. **Actions › Import PowerPack**, choose the `.em7pp` file, and confirm.
3. **Actions › Install PowerPack**, select **Synthetic Monitor**, and install.

**Check:** **System › Manage › Dynamic Applications** lists **Synth Monitor: Steps** and
**Synth Monitor: Monitor Health**.

### 9. Create the credential

**[Monitor UI]** A new monitor answers Skylar One only when it sends an API token. Open
**System › Access**, and under **API tokens** create one: **Name** `Skylar One`, **Reaches**
*Skylar One polling*, **Expires** *Never*. Press **Create token** and copy the token,
which starts `smk_`. It is shown only once.

**[Skylar One]** **Manage › Credentials**, create a **Basic/Snippet** credential:

| Field | Value |
|---|---|
| Name | `Synth Monitor - <a name for this monitor>` |
| Hostname/IP | The monitor host's address as the **Data Collector** reaches it |
| Port | The port you wrote down in step 5: `443` or `8443` |
| Username | Any text, for example `skylar`. **Not blank**: with a blank username Skylar One sends no credential, and the monitor refuses its polls |
| Password | The token |

**Check:** it is saved. There is no certificate to import: the Dynamic Applications accept
the monitor's own certificate.

### 10. Create the device and collect

**[Skylar One]**

1. **Devices › Create Virtual Device** (classic UI: **Registry › Devices › Create Virtual
   Device**). **Device Name:** `Skylar One Login Page`, exactly. Device class: a Virtual
   Device class such as *Virtual Device / Content Verification*. Organization and
   collector: as your site requires.
2. On the new device's **Collections** tab, **Align Dynamic Application**: **Synth
   Monitor: Steps**, with the credential from step 9.
3. Press **Run Now** on that Dynamic Application.

The device's name is how it finds its test: the monitor turns `Skylar One Login Page` into
the group `skylar-one-login-page` you gave the test in step 6.

**Check:** the Run Now output lists two indexes,
`skylar_one_login_page__sign_in_page_is_shown` and `skylar_one_login_page__whole_run`, each
with **Status `1`**. That is the finish line for the first session's main goal: Skylar One
is collecting your monitor's result.

If the output is empty or shows an error:

| You see | Cause | Fix |
|---|---|---|
| Connection refused, timeout, or no route | The collector cannot reach the monitor | Check the credential's host and port, and the firewall from step 5. From the collector, `curl -k https://<monitor-host>/api/health` must answer |
| A 401 (Unauthorized) error | The monitor refused the poll: the credential's username is blank, or its password is not the token | Set the username, paste the token again, or create a new one. The monitor's **Access** page (System › Access), under **API tokens**, lists each refused call with its reason |
| An empty result | The device name does not match a group | Rename the device to exactly `Skylar One Login Page` |
| The index is there, but **Status `0`** | The test is failing | Go back to step 7 |
| Nothing for this test, though the monitor shows it passing | The test's group is not the device name turned into a group | The test's page lists each of its groups, the device name that finds it, and whether Skylar One has requested it yet |

A virtual device has no availability colour of its own, so "working" means these indexes
with Status `1` and no open event whose name begins *Synth*. The Duration chart fills in
from SL1's five-minute polls.

### 11. Add the tester device

One more device makes sure you will hear about it if the **monitor** stops, rather than
the page it checks. Without it, Skylar One keeps showing the last result it received.

**[Skylar One]**

1. **Create Virtual Device** named `Synthetic Tester`.
2. Align **Synth Monitor: Monitor Health**, with the **same** credential.
3. **Run Now**.

**Check:** the output lists `Skylar One Login Page` with **Monitor State `ok`** and
**Monitor Detail `running_to_schedule`**. If the detail says `never_run`, the test has had
no run that counts yet (step 6's test run does not): press **Run now** as in step 7.

**Session 1 is done.** Your Skylar One's sign-in page is checked every 5 minutes, Skylar
One collects the result, and the tester device watches the monitor itself.

Optional: add **Skylar One Edge** too, the same way, which also checks your Skylar One's
certificate chain and expiry. Its values are in
[Chapter 3](03-installing-the-monitor.md#the-starter-tests).

## Session 2: a signed-in journey, and a failure on purpose

### 1. Add the Skylar One account

**[Monitor host]** Add the local Skylar One account from *Before you start* to `.env`.
On each of the two lines, delete the `#` and the space after it:

```
SL1_USER=synthetic-monitor
SL1_PASSWORD='its-password'
```

Put the password in **single quotes**. Without them, a `$` in it is read as a variable
and a ` #` starts a comment, so the monitor would sign in with a different password and
could lock the address out.

**Check:** `grep -E '^SL1_(USER|PASSWORD)=' .env` prints both lines.

The monitor reads `.env` only when its container is created, so recreate it (and nginx,
which must follow it to its new container):

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx
```

`restart` is not enough; it reuses the container with its old settings.

### 2. Add the Journey test

**[Monitor UI]** On **Tests**, click **Start a draft** next to
`tests/skylar-one/journey.spec.ts`, and work down its checklist as in Session 1:

| Item | Value |
|---|---|
| Name | **Ask Playwright for the name**: `Skylar One Journey` |
| Values | The list reads `SL1_URL, SL1_USER, SL1_PASSWORD`: **Confirm this list** |
| Group | `skylar-one-journey` |
| Schedule | Every 10 minutes |

**Check:** all three variables show *Provided by the monitor's environment*. If `SL1_USER`
or `SL1_PASSWORD` shows **Missing**, step 1's recreate did not happen or `.env` has a typo.
A password cannot be typed into the draft yet; it always comes from `.env`.

The list of variables is a safety rule: a test receives only the variables named there.
The Login Page test never sees this password.

Then **Start a test run**. **Check:** four steps pass: *Log in*, *Device inventory loads*,
*Dashboards page renders*, *Log out*. If *Log in* fails, open the run's screenshot: it
shows what the browser saw. When it passes, click **Go live**.

> **If *Log in* fails, do not run it again and again.** Each run, a test run included, is a real sign-in, and
> Skylar One locks out an address after a few failures (by default 3, for an hour, for
> every account from that address). Fix the cause first: a single sign-on account, a
> wrong password, or a password-change prompt. The screenshot usually shows which.

### 3. Its device

**[Skylar One]** Create a virtual device named `Skylar One Journey`, align **Synth
Monitor: Steps** with the same credential, and **Run Now**.

**Check:** five indexes, one per step plus `skylar_one_journey__whole_run`, all Status
`1`. Each step is now a separate metric in Skylar One, so you can chart and alert on
*Log in* separately from *Device inventory loads*.

### 4. Break it on purpose

Seeing an event raise and clear once proves the whole chain. Break the **address**, never
the password, for the lockout reason above.

1. **[Monitor host]** In `.env`, add a path that does not exist to the end of `SL1_URL`:
   `SL1_URL=https://sl1.example.com/forced-failure-test`. Recreate as in step 1.
2. **[Monitor UI]** Open **Skylar One Journey**, press **Run now**, wait for it to finish,
   and press it again. *Log in* fails both times, before any password is sent. **Skylar One
   Login Page** reads `SL1_URL` too. Whether it also fails depends on how your Skylar One
   answers an address it does not know, so do not be surprised by a second event, or by
   its absence.
3. **[Skylar One]** Wait for the next **scheduled** poll, on the five-minute boundary. *Run
   Now* in Skylar One collects but never raises events. A minute or two after the poll, a
   **Major** event appears:

   > Synthetic step failed: Skylar One Journey > Log in - https://monitor-host.example.com/ui/t/1

**Check:** the event's link opens the failing run in the monitor, with the error and a
screenshot of what the browser saw. The **Synthetic Tester** device raises nothing: the
monitor itself is working, and it is the target that is broken. That difference is what
the tester device is for.

The run page also offers a **trace**, a step-by-step replay of the run. Downloading it
needs an Operator or Admin account, because it contains what the test typed; as the Admin
you can download it now. See [Chapter 6](06-operating.md#failures-screenshots-and-traces).

### 5. Fix it and watch it clear

1. **[Monitor host]** Restore `SL1_URL` and recreate as in step 1.
2. **[Monitor UI]** **Run now** on Skylar One Journey once.
3. **[Skylar One]** After the next scheduled poll, a Healthy *Synthetic step recovered*
   event clears each Major.

**Check:** no open event whose name begins *Synth*.

**Session 2 is done.** You have seen a credential delivered to one test only, steps
become separate metrics, a failure raise an event with a link to the evidence, and the
event clear itself.

## Session 3: your own application

### 1. Start the file

**[Your computer]** Create a file named `portal.spec.ts`, and make its first line:

```ts
import { test, expect } from '@synth/fixtures/http-errors.js';
```

That line gives the test the monitor's version of Playwright's `test` and `expect`, which
also records HTTP errors.

> **With a shell on the monitor host,** you can start from a starter instead. Your tests
> go in a folder of your own under `tests/`, one level down, like the starters. Never edit
> the starters themselves: an upgrade replaces them.
>
> ```bash
> mkdir -p tests/expenses
> cp tests/skylar-one/login-page.spec.ts tests/expenses/portal.spec.ts
> ```
>
> The folder must be **exactly one level below `tests/`**, because the starter's first
> line refers to `../../src/fixtures/`. Edit it with `nano tests/expenses/portal.spec.ts`.

### 2. Change three things

Below the first line (in the starter copy, replacing everything from the line starting
`test(` to the end), write your own test. For a page at
`https://expenses.example.com` that shows a heading *Expense claims*:

```ts
test('Expenses Portal', async ({ page }) => {
  await test.step('Home page is shown', async () => {
    await page.goto('https://expenses.example.com/', { waitUntil: 'domcontentloaded', timeout: 30_000 });

    await expect(
      page.getByRole('heading', { name: 'Expense claims' }),
      'the Expenses home page did not show its heading',
    ).toBeVisible({ timeout: 20_000 });
  });
});
```

The three things you changed:

1. **The test's name**, `'Expenses Portal'`. This is the name the monitor and Skylar One
   will know it by: the checklist reads it from here.
2. **The address**, written straight in. An address is not a secret; passwords are, and
   they always go in `.env` as in Session 2.
3. **What it expects to see.** Pick something that only appears when the page really
   worked: a heading, a button, a piece of text. `getByRole('heading', …)` finds a heading
   by its text; `getByText('…')` finds any visible text.

Each `test.step()` becomes its own metric in Skylar One. A test with none still runs, but
Skylar One receives only its whole-run result, and the upload says so.

In a starter copy, delete the `requireEnv` function if you no longer use it, and update
the comment at the top so the next reader knows what this test checks.

### 3. Add it as a draft

**[Monitor UI]** On **Tests**, open **Add a test from a spec file**. Type `expenses` as
the **Folder**, choose `portal.spec.ts` as the **Spec file**, and click **Upload and start
a draft**. The file is stored on the monitor's data volume as
`uploads/expenses/portal.spec.ts`; no host step is needed.

- **This file was not accepted** lists what stops it being a test at all, with the line.
  Fix the file and upload it again.
- **Worth knowing before you schedule this** lists advice, such as a test that asserts
  nothing. Read it, then click **Continue to the draft**.

With a starter copy under `tests/`, reload **Tests** instead (the list of files is read
when the page loads) and click **Start a draft** next to `tests/expenses/portal.spec.ts`.
If it is not listed, check the folder depth and that the name ends in `.spec.ts`.

Then the checklist:

| Item | Value |
|---|---|
| Name | **Ask Playwright for the name**: `Expenses Portal` |
| Values | The list is empty, because the address is written in: **Confirm this list** |
| Test run | **Start a test run**, and wait for **Passed** |
| Group | `expenses-portal` |
| Schedule | Every 5 minutes |

Then **Go live**.

> **The name cannot be changed after Go live.** It is how Skylar One indexes the test.
> If Playwright reports a name you did not mean, change it inside `test('…')` first: for
> an upload, use **Replace with a fixed file** on the draft; for a file under `tests/`,
> edit it on the host. Then click **Check it again**.

**Check:** **Run now** passes, and the test's page shows the run.

### 4. Its device

**[Skylar One]** Create a virtual device named `Expenses Portal`, align **Synth Monitor:
Steps** with the same credential, and **Run Now**.

**Check:** `expenses_portal__home_page_is_shown` and `expenses_portal__whole_run`, both
with Status `1`.

**Session 3 is done.** A page of your own application is monitored in Skylar One.

## Where next

- **A real multi-step journey**, such as signing in and opening a report: have a coding
  assistant write it. [Chapter 9](09-writing-tests-with-an-ai-assistant.md) has a prompt
  to paste and a checklist for reviewing what it writes.
- **Writing it yourself:** [Chapter 5](05-playwright-and-writing-tests.md) explains the
  parts of a test.
- **Keeping your tests:** an uploaded test lives on the monitor's data volume, and a copied
  one in your own folder under `tests/`. No upgrade touches either. If you keep that folder
  in Git, see the release notes on upgrading by merging.
- **Upgrading:** [Chapter 6](06-operating.md#upgrading).
- **Business Services and the dashboard** for Skylar One: [Chapter 4](04-connecting-skylar-one.md#step-5-the-business-service).
- **Accounts for colleagues:** **Users** in the left navigation, explained in [Chapter 6](06-operating.md#accounts-and-users).
- **Signing in with your directory or single sign-on** instead of the monitor's own accounts: [Chapter 7](07-security.md#sign-in).

## Next

[1. What it is and what you get](01-introduction.md)
