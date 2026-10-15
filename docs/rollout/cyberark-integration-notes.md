# CyberArk credential retrieval — what we assumed, and what changes if we were wrong

**Status:** built and shipped, awaiting first connection to a real CCP.
**Audience:** the account team, and the client's PAM and network teams.

---

## Why this document exists

We built credential retrieval without access to a CyberArk instance, and without
answers to the vault questionnaire. Rather than wait — which
would have delivered nothing — we made explicit assumptions and built on them.

Every one of them is written down here with what we built on it and what changes
if it turns out to be wrong. The point is that a correction is a short
conversation, not an excavation. If an assumption below is wrong, tell us which
number and we can usually tell you the cost immediately.

**Two of them cannot be assumed away, and they are the reason this feature
cannot be finished without you** — see "What we need from you" at the end.

---

## What was built

Credential retrieval is complete and tested, with one gap: it has never spoken
to a real CyberArk. Everything else is in place.

- A test declares which credentials it needs (`env_scope`) and where each one
  lives in the vault (`vault_coordinates`: a Safe and an Object).
- Before a test runs, the monitor fetches those credentials from the CCP and
  passes them only to that test's browser process. Nothing is written to disk.
- If retrieval fails, **the test does not run at all** — it is not reported as a
  failure of your application. Those are different faults with different owners,
  and the monitor now says which one it is.
- Everything captured from a run has credential values removed before it is
  stored, whether they came from the vault or from a configuration file.

The credential is in memory for the life of one browser process, typically a few
seconds, and is never cached. That is a large improvement over a password in a
file on the host, and it is not the same as "the credential is never exposed" —
see A9.

---

## The assumptions

| # | We assumed | If wrong |
|---|---|---|
| **A1** | You have **CCP** (Central Credential Provider) licensed and reachable | Conjur means writing an adapter and a weaker outcome. **Credential Provider (CP) means changing the container image** to include a CyberArk agent — materially larger work and a scope conversation, not a date change |
| **A2** | The CCP is **reachable from the monitor's network segment** | The feature cannot work at all. Firewall lead time lands directly on the critical path |
| **A3** | The CCP's TLS certificate is issued by an **internal CA** | Retrieval refuses to start until the CA bundle is supplied. Fixed by mounting it and setting one variable |
| **A4** | You will issue an **AppID** for this application | Hard prerequisite. **No assumption we make produces one** — this is your approval process and your lead time |
| **A5** | **Client-certificate** authentication is available, with address allowlisting as defence in depth | If certificates are refused, we depend on an address that may not be stable (see below). A short-lifetime certificate makes renewal a trap that silently stops monitoring — the monitor now warns before expiry rather than failing on the day |
| **A6** | Synthetic accounts are **already onboarded** and dedicated to monitoring | Onboarding lead time. **A shared account is a real risk**: our repeated logins could lock out a human being using the same credentials |
| **A7** | Some targets need **both a username and a password** | Low impact — affects only what an individual test declares |
| **A8** | Accounts **may** rotate automatically via the CPM | Handled: a rotation in progress is retried, and a rotation that breaks the target presents as a target failure, which is the distinction the health channel exists to make |
| **A9** | **No on-disk caching**; per-run retrieval volume is acceptable | If your audit policy objects to the request rate, caching becomes necessary and the "never stored" property weakens. At current schedules this is roughly 288 requests per day per credential |
| **A10** | A vault outage should alert **whoever operates the monitor**, not the application owner | Reversing this collapses tester health back into target health, which is the confusion the work removed |

---

## Three things worth knowing before you plan

### The address the CCP sees is the host's, not the container's

If you allowlist by address (A5), the address CyberArk sees is the **host's
egress address**, not the container's. Pinning a container IP does not achieve
address stability — that is a property of the host and its network path.

On a cloud host behind a shared NAT gateway, the egress address can change when
the instance is replaced. If it is not stable, lean on client-certificate
authentication and treat the address allowlist as defence in depth rather than
the primary control.

This is the single most common first-deployment failure, so the monitor names it
explicitly in its own error message when the CCP refuses the application.

### A shared account can lock out a person

If the synthetic account is shared with human users (A6), our login attempts
count against the same lockout threshold theirs do. A synthetic monitor logging
in every five minutes is very good at finding a lockout policy.

We strongly recommend a dedicated account per monitored target.

### Retrieval shortens exposure; it does not eliminate it

Worth stating plainly, because it is the question a PAM reviewer will ask.

While a test runs, the credential exists in the monitor's memory and in the
browser process's environment. It is readable by anyone with root on that host
for the few seconds the test takes. It is never written to disk, never cached,
and never stored in the database.

So retrieval moves the exposure from **permanently on disk** to **per-run in
memory**. That is a large improvement and it is the honest description.

---

## What we need from you

These two are the reason this feature is built but not finished. Neither can be
worked around from our side.

### 1. An AppID (A4)

Issued by your CyberArk administrators. It identifies this application to the
CCP. There is no way for us to derive, guess, or default one.

We also need to know which **Safes** and **Objects** hold the credentials for
each monitored target, and the AppID needs read permission on those safes.

### 2. Firewall reachability (A2)

The monitor's host needs to reach the CCP on port 443. We need to know whether
that path already exists or requires a change request — the lead time on that
change is usually what decides the delivery date.

### And one question

**Which CyberArk product do you have?** (A1) We built for CCP. If it is
Credential Provider instead, the container image changes and we should talk
before anyone starts.

---

## How to tell whether it is working

Once configured, one command answers it:

```bash
curl -k https://<monitor-host>/api/health
```

The `vault` field reports one of:

| Value | Meaning |
|---|---|
| `ok` | A real credential was retrieved. Everything works |
| `unreachable` | The CCP could not be contacted — usually A2, the firewall |
| `auth-rejected` | The CCP refused the AppID — usually A4, or the address allowlist |
| `misconfigured` | Reached and authenticated, but the Safe or Object is wrong or not permitted |
| `disabled` | No vault configured |

The container log carries the full reason and what to check. **If you send us
that log text, we can usually identify the cause without a call.**

---

## Related documents

- `cyberark-rollout.md` — the ordered procedure, with prerequisites
- `cyberark-vault-questionnaire.md` — the original questions, still unanswered
- `../security-posture.md` — where credential retrieval ranks against the other
  secret-handling gaps, and why redaction shipped first
