# CyberArk reference

The detailed reference for retrieving test credentials from CyberArk. The
[System Manual, Chapter 7](../manual/07-security.md) summarises it.

## CyberArk Credential Retrieval

Off unless `VAULT_CCP_URL` is set. With it unset, tests read credentials from the environment exactly as they always have, and nothing about an existing deployment changes.

When it is set, a test can declare **where each credential lives** rather than carrying its value. `tests.env_scope` already says which variables a test may receive; `tests.vault_coordinates` says where each one comes from:

```json
{ "TEST_PASSWORD": { "safe": "SynthMonitor", "object": "target-login" } }
```

The monitor fetches from the CyberArk **Central Credential Provider** before each run and passes the value only to that test's browser process. Nothing is cached or written to disk. `env_scope` remains the sole gate on delivery — a coordinate changes where a value comes from, never whether it arrives.

**A failed retrieval blocks the run rather than failing it.** No `runs` row is created, because the target was never exercised; reporting a target result would be a lie. The test reports `vault_unreachable` through the monitor-health channel, which is a tester fault with a different owner than an application fault.

### Configuration

```bash
VAULT_CCP_URL=https://ccp.corp.example.com    # scheme and host ONLY — no path
VAULT_APP_ID=SynthMonitor                     # issued by CyberArk admins
VAULT_CLIENT_CERT=/certs/ccp-client.pem       # usually required in practice
VAULT_CLIENT_KEY=/certs/ccp-client.key
VAULT_CA=/certs/internal-ca.pem               # if the CCP uses an internal CA
```

A partial configuration is a **hard startup failure** listing everything that is wrong at once, not one fault per restart. A vault works under every identity source, built-in accounts included: what it needs is that every reader of the UI is signed in, which is now always true. One further refusal is deliberate:

- **Once a vault has run here, removing `VAULT_CCP_URL` alone will not start.** A vaulted test would otherwise fall back to the plaintext environment value of the same name and keep passing, while appearing to use the vault. Clear the tests' `vault_coordinates` too if the removal is deliberate.

### Is it working?

```bash
curl -k https://<host>/api/health
```

The `vault` field carries the startup probe's verdict — `ok`, `unreachable`, `auth-rejected`, `misconfigured`, or `disabled` — not a configured/not-configured binary, because the vault's likeliest wrong state is configured-but-silently-not-working. The container log carries the full reason and what to check.

### Deployment note: the address is the host's, not the container's

If the AppID uses address allowlisting, CyberArk sees the **host's egress address**. Pinning a container IP does not achieve address stability — that is a property of the host and its network path, and on a cloud host behind a shared NAT gateway it can change when the instance is replaced. Prefer client-certificate authentication and treat the allowlist as defence in depth.

### What this does and does not achieve

Retrieval moves a credential from **permanently on disk** to **per-run in memory**. While a test runs, the value is in the monitor's heap and in the browser process's environment, readable by root on that host for the few seconds the test takes. It is never cached, written to disk, or stored in the database.

That is a large improvement, and it is the honest description — worth stating plainly, because it is the first question a PAM reviewer asks.

Operator-facing rollout procedure: [`cyberark-rollout.md`](../rollout/cyberark-rollout.md). What we assumed while building without access to a CCP, and what changes if any of it is wrong: [`cyberark-integration-notes.md`](../rollout/cyberark-integration-notes.md).
