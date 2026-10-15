# Enabling CyberArk credential retrieval

**Audience:** whoever deploys the monitor, working with the client's PAM and network teams.

This is an ordered procedure. Each phase is verifiable before the next begins, because
this feature has **never been run against a real CyberArk** — see
[`cyberark-integration-notes.md`](cyberark-integration-notes.md) for what that means and
what we assumed. Working in phases is what turns "it does not work" into "it fails at
step 3 with this message", which is the difference between one round-trip and four.

**Nothing here is urgent.** Retrieval is additive. Until it is switched on, the monitor
runs exactly as it does today, reading credentials from its configuration file. If a
phase fails, stopping and leaving it off costs nothing.

---

## Before you start

### Five prerequisites, none of them code

All five come from the client. Four of them have approval lead times attached, and they
are the reason this cannot be scheduled from our side. The
[questionnaire](cyberark-vault-questionnaire.md) is the form for collecting them.

#### 1. Confirm the product is CCP ⚠ highest risk

We built for **Central Credential Provider** — an agentless HTTPS call from the
container to a CCP server.

If the client has **Credential Provider (CP)** instead, it requires a CyberArk agent
*inside the container image*. That is a different piece of work, not a configuration
change, and **nobody should start this rollout until it is confirmed**. Discovering it
at Phase 3 wastes everyone's time.

If they have **Conjur**, retrieval is possible but needs an adapter, and the outcome is
weaker — we would store one API key to avoid storing several passwords.

Ask: *which CyberArk product is available, and is it licensed for this use?*

#### 2. An AppID ⚠ longest lead time

Issued by the client's CyberArk administrators. It identifies this application to the
CCP, and **no assumption we make produces one**. Their approval process is usually the
critical path for the entire feature.

Ask for it early — before the rest of this list, if you can only ask for one thing.

#### 3. Network reachability

The monitor's host must reach the CCP on port 443. Confirm whether that path exists
today or needs a change request; the change request is often the second-longest lead
time here.

#### 4. Safe and Object names, and permission on them

For each monitored target, which **Safe** and which **Object** holds its credential, and
confirmation that the AppID has been granted read access to that safe.

Get the names exactly as they appear in PVWA. Object names routinely contain spaces and
punctuation (`Operating System-WinDomain-...`), and a transcription error produces a
failure that looks identical to a permissions failure — CyberArk returns the same error
code for both.

#### 5. A dedicated account per target ⚠ can lock out real people

If the synthetic account is shared with human users, the monitor's login attempts count
against the same lockout threshold theirs do. A test running every five minutes finds a
lockout policy very quickly, and the people locked out will be real.

Ask: *is this account dedicated to monitoring, or shared?*

### One thing to decide

**Client certificate, address allowlist, or both?** We recommend the certificate as the
primary control. The address CyberArk sees is the **host's egress address**, not the
container's — on a cloud host behind a shared NAT gateway that address can change when
the instance is replaced, and an allowlist built on it will fail at the worst time.

If a certificate is issued, note its expiry date now. The monitor warns before expiry
through the health channel, but somebody has to own the renewal.

---

## Phase 1 — Deploy the image with retrieval off

Deploy the current image with **no vault variables set at all**.

This changes nothing: tests read credentials from the configuration file exactly as
before. The point is to separate "the new image works" from "retrieval works", so that a
Phase 3 failure has only one possible cause.

Verify before continuing:

```bash
curl -sk https://<host>/api/health
```

`vault` must read `disabled`, and `schema_version` must read **at least 13** (v0.8.0
reports 13; v0.9.0 and later report 14). If it is lower than the version your build
ships, the database did not migrate and nothing later in this document will behave as
described.

Then confirm monitoring is actually working — see *Verification that does not trust the
healthcheck* below. **Do not skip this.** If monitoring is already broken for an
unrelated reason, Phase 3 will get the blame.

---

## Phase 2 — Confirm the prerequisites

Do not configure anything yet. Confirm, in writing, that all five prerequisites above
are answered and that the AppID has been issued.

This phase exists because the failure it prevents is expensive: configuring a vault with
an AppID that is still in an approval queue produces an authentication error
indistinguishable from a wrong AppID, and the next several days go into debugging a
configuration that was correct all along.

---

## Phase 3 — Enable retrieval

**Every reader of the UI is signed in**, whatever the identity source — built-in accounts,
LDAP or OpenID Connect — so a vault needs no directory. Earlier releases refused a vault on a
deployment without directory authentication, because that deployment's dashboard was open to
anyone on the network; there is no such deployment any more. Do make sure the monitor has been
claimed (no `SETUP REQUIRED` box in its log) and that only the people who should see run output
hold accounts.

Set in `.env`:

```bash
VAULT_CCP_URL=https://ccp.corp.example.com    # scheme and host ONLY, no path
VAULT_APP_ID=<the issued AppID>
VAULT_CLIENT_CERT=/certs/ccp-client.pem       # if using certificate auth
VAULT_CLIENT_KEY=/certs/ccp-client.key
VAULT_CA=/certs/internal-ca.pem               # if the CCP uses an internal CA
```

Two easy mistakes, both of which the monitor refuses to start on rather than failing
mysteriously later:

- **Do not include `/AIMWebService/api/Accounts`** in the URL. The client appends it, so
  including it requests the path twice.
- **`https://` only.** The password comes back in the response body; over plain HTTP it
  crosses the network in clear text, which is worse than the file this replaces.

Then tell one test where its credential lives, by setting `vault_coordinates` on the
test definition — a JSON object mapping each declared environment variable name to its
Safe and Object:

```json
{ "TEST_PASSWORD": { "safe": "SynthMonitor", "object": "target-login" } }
```

**Start with exactly one test.** Its variable must already be in that test's
`env_scope`; the coordinate says where a value comes from, never whether it is
delivered.

Restart, then check:

```bash
curl -sk https://<host>/api/health
```

| `vault` reads | What it means | What to do |
|---|---|---|
| `ok` | A real credential was retrieved. Everything works | Continue to Phase 4 |
| `unreachable` | The CCP could not be contacted | Prerequisite 3 — the firewall |
| `auth-rejected` | The CCP refused the AppID | Prerequisite 2, or the address allowlist |
| `misconfigured` | Reached and authenticated, but the Safe/Object is wrong or not permitted | Prerequisite 4 |
| `configured` | The probe has not finished, or no test declares coordinates yet | Wait, or check the coordinate was saved |

**Whatever it says, read the container log.** It carries the full reason and what to
check next:

```bash
podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml logs monitor | grep '\[vault\]'
```

(or `docker compose logs monitor | grep '\[vault\]'` on a Docker host — the
delivered bundle uses Podman.)

If it is not `ok`, **send us that log text**. It is written to be pasted back verbatim
and usually identifies the cause without a call.

A note on `ok`: it means the credential was **retrieved**, not that it is the right
password for the target. A wrong password fails as an ordinary test failure, which is
the correct place for it.

---

## Phase 4 — Move the remaining tests

Once one test retrieves successfully, add `vault_coordinates` to the others one at a
time, verifying each before the next.

The failure this pace prevents is a permissions gap on a *different* safe: the startup
probe proves the connection path with one coordinate, so a second safe the AppID cannot
read fails only when that test first runs.

Watch the monitor-health channel as you go:

```bash
curl -sk https://<host>/api/monitor/status
```

A test that cannot retrieve reports `vault_unreachable` — **not a failure of the
monitored application**. It did not run, so there is no result to report about the
target. That distinction is the point of the channel.

---

## Phase 5 — Remove the plaintext credentials

Only after every intended test retrieves successfully.

Remove the now-unused `TEST_*` / `TARGET_*` credential values from `.env` and restart.
This is the step that actually delivers the security outcome — until it happens, the
plaintext credentials are still on disk and the vault is decoration.

Verify each test still passes afterwards. A test that keeps passing with its plaintext
value removed is genuinely retrieving from the vault; one that fails was reading the
file.

**After this, do not remove `VAULT_CCP_URL` without also clearing the tests'
`vault_coordinates`.** The monitor refuses to start in that state deliberately: a
vaulted test would otherwise fall back to whatever plaintext value of the same name
still existed and keep passing, while everyone believed the credential was vaulted.

---

## Verification that does not trust the healthcheck

**`/api/health` returning OK does not mean this system is working.** Two real outages had
a green healthcheck throughout — most recently 2,080 orphaned Chromium processes
exhausted the container's thread limit, every Playwright worker died at startup, and
`/api/results/latest` returned an empty list while Docker reported the container healthy.

At every phase, check:

1. **SL1 is receiving data.** `steps` must be non-empty:

   ```bash
   curl -sk "https://<host>/api/results/latest?group=<group>" | head -c 400
   ```

2. **Tests are actually running.** Every test should report `ok`:

   ```bash
   curl -sk https://<host>/api/monitor/status
   ```

3. **A vaulted test produced a recent run.** Retrieval succeeding at startup does not
   prove a scheduled run retrieves — check the test's run history in the dashboard.

---

## Rollback

Retrieval is additive, and rollback is a configuration change with no image swap.

To disable it, remove the vault variables **and** clear `vault_coordinates` on every
test, then restore the plaintext credentials to `.env` and restart. Both halves are
required — the monitor refuses to start with coordinates declared and no vault, rather
than silently reading plaintext while appearing to use the vault.

The database schema needs no rollback. A v13 database is readable by an older binary:
the added columns are nullable and additive, so an older image simply ignores them.

---

## Troubleshooting after rollout

**A test reports `vault_unreachable` but the health check says `ok`.**
The startup probe proves one coordinate. This test's Safe or Object is likely wrong, or
the AppID lacks permission on that particular safe. Check the container log for that
test's name.

**Retrieval worked, then stopped.**
Check the client certificate's expiry first — the health channel reports
`vault_cert_expiring` before it becomes a failure, but only if somebody is watching it.
After that, check whether the host's egress address changed (a replaced cloud instance
does this) against the CCP's Allowed Machines list.

**A test reports `vault_unreachable` briefly and recovers.**
Normal if the CPM is rotating that account. The monitor retries and reports the state
honestly rather than failing the target. If it persists across restarts, escalate it.

**Everything works but the target login fails.**
The credential was retrieved successfully and is the wrong password for the target, or
the account is locked. Check prerequisite 5 — a shared account may have been locked out
by our own login attempts.

---

## Related documents

- [`cyberark-integration-notes.md`](cyberark-integration-notes.md) — the assumption
  register: what we assumed and what changes if it is wrong
- [`cyberark-vault-questionnaire.md`](cyberark-vault-questionnaire.md) — the questions,
  still unanswered as of this writing
- [`ad-auth-rollout.md`](ad-auth-rollout.md) — directory authentication, optional: a vault
  works with built-in accounts too
- [CyberArk reference](../reference/cyberark.md) — vault configuration reference
