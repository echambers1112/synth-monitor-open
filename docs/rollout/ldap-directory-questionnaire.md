# LDAP Directory Questionnaire — Synth Monitor Web UI

## What this form is

The synth monitor's dashboard at `/ui/*` always requires sign-in. Out of the box, people sign in with accounts the monitor holds itself, which an Admin creates and hands out. This form is for gating the dashboard behind **your** directory instead, so that access is governed by your existing identity and group membership rather than by accounts we manage separately.

Directory authentication is now built and shipped; it is used once configured, and until then people sign in with the monitor's own built-in accounts. This form collects what we need to configure it. The answers below become deploy-time configuration, and in a few cases (flagged as **⚠ Scope-affecting**) they determine whether the planned approach works at all.

**Turning it on is a separate, staged exercise** — see the [AD authentication rollout procedure](ad-auth-rollout.md). Three of the answers below are prerequisites for it, in particular the gating group in Section 3: that single group decides who may sign in **at all**, and everyone admitted starts with read-only access regardless of the group's name. Naming an administrators-only group there locks out everyone else.

**Why a form and not a casual conversation:** the design has already made several assumptions about your environment — direct LDAP bind, a single authorizing group, a reachable directory port, one emergency local Admin account. Each is reasonable and each is falsifiable. Getting them wrong is cheap to fix now and expensive to fix after implementation.

Fill in every field marked `<<FILL IN>>`. If a field doesn't apply, write **N/A** and explain in Section 8 — don't leave it blank.

> **Do not write any password or bind credential in this form.** Secrets travel by your secure-credential channel (vault, encrypted email, sealed envelope), not in a document checked into shared docs.

---

## Section 1: Identification

| Field | Value |
|------|-------|
| Customer / engagement name | `<<FILL IN>>` |
| Form filled by (name + role) | `<<FILL IN>>` |
| Date filled (YYYY-MM-DD) | `<<FILL IN>>` |
| Directory team contact (name + role) | `<<FILL IN>>` |
| Network / firewall contact (name + role) | `<<FILL IN>>` |

---

## Section 2: Directory and protocol ⚠ Scope-affecting

The most consequential questions in this form. Question 2.2 in particular can invalidate the planned approach.

| Field | Value |
|------|-------|
| Directory type (Active Directory / OpenLDAP / other) | `<<FILL IN>>` |
| Directory hostname(s) — include failover hosts if any | `<<FILL IN>>` |
| Port (389 / 636 / other) | `<<FILL IN>>` |
| **2.2 — Do you permit applications to bind directly to the directory?** (yes / no — if no, what is the required path?) | `<<FILL IN>>` |
| Connection security (LDAPS / StartTLS / plaintext) | `<<FILL IN>>` |
| Is the directory's certificate issued by an internal CA? (yes / no) | `<<FILL IN>>` |
| If internal CA — how do we obtain the CA cert to trust it? | `<<FILL IN>>` |

> **Why 2.2 matters:** everything else in this form assumes direct LDAP bind. If your policy is that applications must authenticate through an SSO provider rather than binding to the directory, **tell us before filling in the rest** — the monitor also supports **OpenID Connect** as an alternative, mutually exclusive method (documented in the [sign-in reference](../reference/authentication.md#openid-connect)), and in that case the rest of this form does not apply and a different, shorter set of questions does: the provider's issuer URL, a client registration for this application with the `openid`, `email` and `profile` scopes, the exact callback URL it will accept, and whether the provider reports verified email addresses. SAML is not supported.

> **Why the CA question matters:** if you use LDAPS with an internally-issued cert, we need that CA certificate as a **deploy-time artifact** — a PEM file mounted into the container. Without it the monitor refuses to start with "self-signed certificate in certificate chain". Disabling certificate verification is not an option we will offer, so please treat the CA file as a prerequisite rather than a follow-up.

---

## Section 3: Identity and authorization

| Field | Value |
|------|-------|
| User search base (e.g., `OU=Users,DC=example,DC=com`) | `<<FILL IN>>` |
| Attribute users log in with (`sAMAccountName` / `uid` / `userPrincipalName` / other) | `<<FILL IN>>` |
| Is there an **existing** group for monitoring-dashboard access? (yes / no) | `<<FILL IN>>` |
| If yes — full group DN | `<<FILL IN>>` |
| If no — who creates it, and what is the expected lead time? | `<<FILL IN>>` |
| Who approves membership in that group? | `<<FILL IN>>` |
| Does your directory populate the `memberOf` attribute on user entries? (yes / no / unsure) | `<<FILL IN>>` |
| Approximate number of people who will need access | `<<FILL IN>>` |

> **Why `memberOf` matters:** it determines how we check group membership. This is now configurable rather than assumed — but it must be configured *correctly*, and only you can tell us which shape your directory uses. Getting it wrong denies every login with "Invalid username or password", which reads to your users as a password problem.

### 3a. Directory shape ⚠ Scope-affecting — required for a non-AD directory

**Skip this section entirely if your directory is Active Directory.** Everything defaults to AD's conventions.

If it is **not** AD, we need all three answers below before you deploy. These are not preferences; they are facts about your directory that we cannot discover from outside it, and each one independently prevents every user from signing in.

| Field | Value |
|------|-------|
| Stable, unique, rename-surviving user identifier (`entryUUID`, `nsuniqueid`, other) | `<<FILL IN>>` |
| Where is group membership recorded — on the **group** entry, or on the **user** entry? | `<<FILL IN>>` |
| What is that attribute called? (`member` / `uniqueMember` / `ismemberof` / `memberOf`) | `<<FILL IN>>` |
| Can a disabled or locked account still bind? If not, which attribute marks one? | `<<FILL IN>>` |

> **Why the identifier matters:** we attach each person's access tier to it. It must be unique across the whole search base and must not change when someone is renamed. `cn`, `uid` and `mail` are usually **not** safe — `uid` is unique only within a subtree, and on OpenLDAP only with the `unique` overlay loaded. Two people sharing a value would share one account **and one access tier**.
>
> It also cannot be changed after the first sign-in without resetting everyone's tier, so it is worth getting right the first time.

> **Why the disabled-account question matters:** on Active Directory we exclude disabled accounts in the user search. There is no portable way to do that — every directory spells it differently — so for a non-AD directory we need you to name the attribute, or confirm that a disabled account cannot bind at all and no filtering is needed.

> **On authorization granularity:** everyone admitted to the configured group gets **identical** access, including the ability to change test configuration (the dashboard has a write action that toggles HTTPS-error handling per test). There is no viewer-vs-admin split in this effort. If you need read-only users, say so in Section 8 — it is a scope change, not a config toggle.

---

## Section 4: Bind account ⚠ Scope-affecting

We can authenticate in one of two ways. Your answer determines which we build.

- **Bind-as-user** — the monitor binds to the directory using the credentials the person just typed. No standing service account. Group lookup happens as that user, which requires users to be able to read their own group membership.
- **Search-then-bind** — the monitor uses a read-only service account to find the user, then binds as the user to verify the password. More tolerant of directory layouts, but introduces a standing credential.

| Field | Value |
|------|-------|
| Preferred approach (bind-as-user / search-then-bind / no preference) | `<<FILL IN>>` |
| If search-then-bind — will you issue a read-only service account? (yes / no) | `<<FILL IN>>` |
| Service account DN (no password here) | `<<FILL IN>>` |
| Password rotation cadence for that account | `<<FILL IN>>` |
| How we are **notified** before/when it rotates (person, ticket queue, email) | `<<FILL IN>>` |
| Method for sharing the password securely | `<<FILL IN>>` |
| Can users read their own `memberOf` without a service account? (yes / no / unsure) | `<<FILL IN>>` |

> **⚠ Please read before answering — the lockout risk.** If the service-account password rotates without us knowing, **every directory user loses dashboard access** until the new password is supplied. Monitoring itself keeps running and SL1 keeps collecting throughout — this is an inconvenience, not an outage. The only way in meanwhile is a **break-glass Admin**: a built-in account held by the monitor, created from a shell on the host, whose password your team keeps with its other emergency credentials. It can sign in but cannot be created, reset or re-enabled from the web UI, and every use of it is logged. The notification path above is what keeps that account in the drawer. Please name a real person or queue, not "we'll let you know."

---

## Section 5: Network reachability

| Field | Value |
|------|-------|
| Can the monitor host reach the directory on the port in Section 2? (yes / no / unknown) | `<<FILL IN>>` |
| If a firewall or security-group rule is needed — who opens it? | `<<FILL IN>>` |
| Expected lead time for that rule | `<<FILL IN>>` |
| Source address the monitor will present to the directory | `<<FILL IN>>` |

> If reachability is unknown, that's a normal answer — say "unknown" and we'll test it together during deployment rather than guessing.

---

## Section 6: SL1 collector access ⚠ Scope-affecting

SL1 polls `GET /api/results/latest` as a machine. It has no browser and no directory identity, so it **cannot** authenticate via LDAP. That endpoint stays reachable without directory credentials and is instead restricted by source address at the network layer.

This means your SL1 Dynamic App needs **no changes** when we enable LDAP. It also means we need a stable address to allow.

| Field | Value |
|------|-------|
| SL1 collector source IP or CIDR | `<<FILL IN>>` |
| Is that address static? (yes / no) | `<<FILL IN>>` |
| Are additional collectors planned? (yes / no — if yes, describe) | `<<FILL IN>>` |
| Could collector addresses change without notice? (yes / no) | `<<FILL IN>>` |

> **Why the "planned collectors" question matters:** the restriction is a source-address allowlist, and token-based API authentication was ruled out of scope. If your collector addresses are dynamic, or if you expect to add collectors we haven't allowlisted, this approach needs revisiting **before** we build it. A collector that falls outside the allowlist silently stops collecting.

---

## Section 7: Posture confirmations

Each of these reflects a decision already made in the design. We need you to confirm the decision is right for your environment — a "no" here is useful, not a problem.

| Confirmation | Response |
|------|------|
| **Fail-closed is acceptable.** If the directory is unreachable, directory sign-in is **denied** rather than falling open; only the break-glass Admin can sign in. Monitoring and SL1 collection continue normally. | ☐ Yes ☐ No |
| **Self-signed certificate is acceptable.** The dashboard uses a self-signed cert; browsers will show a warning. Traffic is encrypted; the certificate is not publicly trusted. | ☐ Yes ☐ No |
| The stakeholders who will actually use the dashboard have been shown the certificate warning and accept it. | ☐ Yes ☐ No |
| **Roles are assigned in the monitor, not by directory group.** Everyone in the configured group starts as a read-only Viewer; an Admin in the monitor promotes people to Operator or Admin. | ☐ Yes ☐ No |
| **Audit scope.** Account changes and changes to test definitions are recorded with who made them; other actions, such as running a test, appear in application logs only. | ☐ Yes ☐ No |
| **One break-glass account.** Apart from the directory, the only way in is the built-in emergency Admin described in Section 4, created on the host and kept with your emergency credentials. | ☐ Yes ☐ No |

> **On the certificate row:** we scoped trusted certificates out on the understanding that the warning is acceptable. That was agreed before the dashboard had named end users. If the people about to be pointed at this dashboard would treat a browser warning as a blocker, tell us now — it is far cheaper to revisit before rollout than after.

---

## Section 8: Notes & escalations

Anything the fields above don't capture: policy constraints, directory quirks, a scope-affecting "no" from Section 2, 4, or 6, or a requirement we haven't anticipated.

```text
<<FREE TEXT>>
```

---

## Sign-off

| | Name | Role | Date |
|---|---|---|---|
| Directory / IAM owner | `<<FILL IN>>` | `<<FILL IN>>` | `<<FILL IN>>` |
| Network / security representative | `<<FILL IN>>` | `<<FILL IN>>` | `<<FILL IN>>` |
| Engagement lead on your side | `<<FILL IN>>` | `<<FILL IN>>` | `<<FILL IN>>` |

Return this completed form alongside:

1. The internal CA certificate, if Section 2 indicates one is needed.
2. The bind service-account password via your secure-credential channel, if Section 4 indicates one is being issued — **not** in this document.
