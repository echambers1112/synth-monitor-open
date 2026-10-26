# CyberArk Vault Questionnaire — Synth Monitor Target Credentials

## What this form is

The synth monitor drives **real logins against your applications**. To do that it needs the username and password of a synthetic test account for each monitored target. Today those live in an environment file (`.env`) on the monitor host — which means a working credential sits at rest on disk, is excluded from your rotation policy, and has to be hand-edited by someone with shell access whenever it changes.

We want to remove that. The goal is that **no target-system password is ever stored in the monitor, in its configuration, or in the test code** — the monitor retrieves it from your vault at the moment it runs a test, holds it in memory for the life of that run, and never writes it down.

This form collects what we need to determine whether that is achievable in your environment, and by which of CyberArk's three integration paths. **Question 2.1 is the one that decides the design** — the three products have very different deployment consequences for us, and one of them may not be viable at all.

Fill in every field marked `<<FILL IN>>`. If a field doesn't apply, write **N/A** and explain in Section 7 — don't leave it blank.

> **Do not write any password, API key, or certificate private key in this form.** Secrets travel by your secure-credential channel, not in a document checked into shared docs. This form asks only for names, addresses, and policy answers.

---

## Section 1: Identification

| Field | Value |
|------|-------|
| Customer / engagement name | `<<FILL IN>>` |
| Form filled by (name + role) | `<<FILL IN>>` |
| Date filled (YYYY-MM-DD) | `<<FILL IN>>` |
| CyberArk / PAM team contact (name + role) | `<<FILL IN>>` |
| Network / firewall contact (name + role) | `<<FILL IN>>` |
| PKI / certificate team contact (name + role) | `<<FILL IN>>` |

---

## Section 2: Which CyberArk product ⚠ Scope-affecting

The most consequential question in this form.

| Field | Value |
|------|-------|
| **2.1 — Which do you have licensed and deployed?** (see table below) | `<<FILL IN>>` |
| Version | `<<FILL IN>>` |
| Is it self-hosted or CyberArk Privilege Cloud? | `<<FILL IN>>` |
| Who operates it — your team, or a managed service? | `<<FILL IN>>` |

**The three paths, and what each costs us:**

| Product | How it works | Fit for this system |
|---|---|---|
| **Central Credential Provider (CCP)** | Agentless. Our container makes an HTTPS REST call to an `AIMWebService` endpoint on your CCP server and gets the credential back in the response. | **Strongly preferred.** Nothing installed in our image, works from a Linux container, and the caller is authenticated by certificate + source address rather than by a stored password — so we genuinely reach zero stored secrets. |
| **Credential Provider (CP)** | An agent is installed on every host that needs credentials; the app queries it over localhost. | **Problematic.** Requires a CyberArk agent inside our container image or on the host, which changes how we build and ship the product. Possible, but it is a materially larger piece of work — tell us early if this is the only option. |
| **Conjur / Secrets Manager** | Modern REST API; our app authenticates with an API key or workload identity, then reads secrets. | **Workable, weaker outcome.** Unless workload identity is available to us, we would store one Conjur credential in order to avoid storing many target credentials. That is a real improvement, but it is not the "nothing stored" result. |

> **Why this matters:** if the answer is CCP, this is a contained feature. If the answer is CP, the container build changes. If the answer is Conjur, the "no credentials stored anywhere" goal is only partly reachable and we should agree on that before building. **If you have more than one available, say so** — we will choose CCP.

---

## Section 3: Reachability and network ⚠ Scope-affecting

The monitor runs in a Docker container on a Linux host. It must be able to reach the vault endpoint on every test run.

| Field | Value |
|------|-------|
| Vault / CCP endpoint hostname and port | `<<FILL IN>>` |
| Is that endpoint reachable from the monitor's network segment today? (yes / no / unknown) | `<<FILL IN>>` |
| If no — what is the firewall change process and lead time? | `<<FILL IN>>` |
| Is the endpoint's TLS certificate issued by an internal CA? (yes / no) | `<<FILL IN>>` |
| If internal CA — how do we obtain the CA certificate to trust it? | `<<FILL IN>>` |
| Is there a load balancer or HA pair in front of it? (yes / no — give all names) | `<<FILL IN>>` |
| Expected availability / maintenance windows for the vault | `<<FILL IN>>` |

> **Why the CA question matters:** we must validate the vault's certificate. An internally-issued cert means the CA certificate becomes a deploy-time artifact we need before the feature can work at all.

> **Why availability matters:** if the vault is unreachable at test time, the monitor cannot log in to your application. We need to agree what that should look like in your monitoring — see Section 6.

---

## Section 4: Application identity — how the vault will recognize us ⚠ Scope-affecting

CCP does not authenticate callers with a password. It identifies the calling application by an **AppID** combined with one or more of: the caller's source address, a client certificate, an OS user, and an application hash. This is what makes the "no stored credential" outcome possible — but it has a hard prerequisite, in 4.4.

| Field | Value |
|------|-------|
| **4.1 —** Will you issue us an **AppID** for the synth monitor? (yes / no) | `<<FILL IN>>` |
| Proposed AppID name, if you have a convention | `<<FILL IN>>` |
| **4.2 —** Which authentication methods will you require on it? (certificate / allowed machines / OS user / hash) | `<<FILL IN>>` |
| **4.3 —** If client certificate: who issues it, and what is the request process and lead time? | `<<FILL IN>>` |
| Certificate lifetime, and what the renewal process looks like | `<<FILL IN>>` |
| **4.4 —** If allowed machines: can you allowlist by **IP or CIDR**? What address will you see us as? | `<<FILL IN>>` |
| Who creates and approves an AppID, and what is the lead time? | `<<FILL IN>>` |

> **⚠ Why 4.4 is a genuine prerequisite:** the monitor runs in a container behind Docker networking, and on a cloud host its egress address may be a NAT address shared with other workloads, and may change if the instance is replaced. Before we commit to address-based authentication we need to know **what source address your CCP will actually observe** and whether it is stable. If it is not stable, we should lean on client-certificate authentication instead and treat the address allowlist as defense in depth rather than the primary control. Please answer this one with your network contact in the room.

> **Why 4.3 matters to scheduling:** a client certificate with a short lifetime that renews through a manual ticket becomes an operational trap — the monitor silently stops being able to log in when it expires. If certificate auth is required, we also need to know the renewal path, not just the issuance path.

---

## Section 5: The credentials themselves

One row per monitored target. Copy the block if there is more than one.

| Field | Value |
|------|-------|
| Target application name | `<<FILL IN>>` |
| Target URL the monitor will test | `<<FILL IN>>` |
| **Are the synthetic test accounts already onboarded into the vault?** (yes / no) | `<<FILL IN>>` |
| If no — who creates them, and what is the lead time? | `<<FILL IN>>` |
| Safe name | `<<FILL IN>>` |
| Folder (if not `Root`) | `<<FILL IN>>` |
| Object name | `<<FILL IN>>` |
| Does the monitor need the username from the vault too, or only the password? | `<<FILL IN>>` |
| **Is this account subject to automatic rotation?** (yes / no) | `<<FILL IN>>` |
| If yes — rotation frequency | `<<FILL IN>>` |

> **Why rotation matters, and why it is a benefit:** retrieving at run time means a rotated password is picked up automatically on the next run with no redeploy — that is one of the main reasons to do this. But it also means a **rotation failure becomes a monitoring failure**: if the vault rotates the account and the target application is not updated in step, our test fails and reports your application as broken when the real fault is the credential. Tell us if these accounts rotate, so we can distinguish that case in the alerting rather than paging someone about a false outage.

> **Please confirm the synthetic accounts are dedicated to monitoring** and are not shared with human users or other automation. A shared account means our repeated logins can trigger lockouts that affect real people.

---

## Section 6: Policy and failure behavior

| Field | Value |
|------|-------|
| Is a caching of retrieved credentials in memory acceptable, or must every run fetch fresh? | `<<FILL IN>>` |
| Is any on-disk caching of credentials permitted? (we assume **no**) | `<<FILL IN>>` |
| Are vault retrievals audited on your side, and will our per-run retrievals be acceptable in that audit volume? | `<<FILL IN>>` |
| Expected retrieval rate is one per test run — is that acceptable at our schedule (as often as every 5 minutes per test)? | `<<FILL IN>>` |
| **If the vault is unreachable, should the affected test be reported as FAILED or as SKIPPED?** | `<<FILL IN>>` |
| Who should be contacted when vault retrieval fails? | `<<FILL IN>>` |

> **Why the FAILED/SKIPPED question matters:** these are meaningfully different in SL1. **Failed** says "your application is broken" and will page whoever owns the target application — which is wrong and erodes trust in the monitor, because the actual fault is in the vault path. **Skipped** says "we could not test", which is honest but is silent unless someone is watching for absence. Our recommendation is to report it distinctly so it alerts the *monitoring* owner rather than the *application* owner, but this is your operational call.

> **Why the retrieval-rate question matters:** a test on a five-minute schedule is roughly 288 vault retrievals per day per test. That is small, but it is not zero, and some PAM teams have audit-volume or rate policies we should know about before we turn it on rather than after.

---

## Section 7: Anything else

Use this space for constraints, exceptions, or answers that didn't fit above — particularly anything that contradicts an assumption stated in this form.

```
<<FILL IN>>
```

---

## What happens next

1. You return this form.
2. We confirm which integration path is viable and whether the "nothing stored" outcome is fully reachable in your environment.
3. We write the requirements and implementation plan against your actual answers.
4. Certificate issuance, AppID creation, and firewall changes typically have the longest lead times — **starting those early is the main thing that keeps this off the critical path.**

Nothing in this form commits you to a change. If the answers show that a different approach fits your environment better, we would rather learn that now.
