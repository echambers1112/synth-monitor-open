# Endpoint checks reference

The detailed reference for endpoint checks: what the monitor checks about each host it
knows of, how often, from where, and what each state means. The
[System Manual, Chapter 4](../manual/04-connecting-skylar-one.md#endpoint-devices) covers
the Skylar One side, and [Chapter 6](../manual/06-operating.md#endpoint-checks) the
day-to-day pages.

## What an endpoint is

An **endpoint** is a host, a port and a protocol that the monitor checks for two things:
its **certificate** (the chain as served, its expiry and the name on it) and its **DNS**
(whether the name resolves, and how fast, from the monitor's own resolver). Each endpoint
is checked on its own schedule, beside the test runs. **A check never fails a test, and no
test result changes because of one**: no run's outcome, duration, Apdex score,
availability or SLO figure is different with endpoint checks on or off.

An endpoint's identity is its host, port and protocol, never its location. Its name in
Skylar One is fixed at creation and never changes. It is the device's unique identifier;
the device itself is named host first, without the `endpoint:` prefix (since v0.28.1):

| Endpoint | Skylar One name |
|---|---|
| `shop.example.com`, port 443, direct TLS | `endpoint:shop.example.com:443` |
| `mail.example.com`, port 587, SMTP with STARTTLS | `endpoint:mail.example.com:587/smtp` |
| An IPv6 address, port 8443, direct TLS | `endpoint:[2001:db8::1]:8443` |

The host is stored lower-cased, an international name in its punycode form, without a
trailing dot, and an IPv6 address in its canonical form. Skylar One holds a device name of
at most 128 characters, so a longer name is refused when an Admin adds it; a found one is
kept but never sent to Skylar One, and the *Endpoint checks* row on the Workers & locations page names it.

## Found and added endpoints

- **Found.** Every `https` host a test reaches becomes an endpoint by itself, on port 443
  unless the URL names another, with protocol `tls`. Only a **scheduled run or Run now**
  counts, and whether it passed does not matter: a run that could not reach its host
  still tried to. A draft's test run, a change trial and a hand run from the command line
  find nothing. Plain `http` hosts are not endpoints.
- **Added.** An Admin adds an endpoint by host, port and protocol on the **Endpoints** page
  (**Add endpoint**), or with `POST /api/endpoints`
  (`{ host, port, protocol, location?, zone?, interval_minutes?, backups? }`). On a control
  plane an added endpoint can name the location it is checked from; with none it is the
  default location. Adding one that was already found converts it to added.

What a test reaches is recorded by the monitor's own fixture, the one every spec imports
(`@synth/fixtures/http-errors.js`, or `src/fixtures/http-errors.js`):

- each **main-frame navigation** the test's page, or a popup from it, requests, including
  one that fails or that a redirect sends elsewhere;
- each call through the test's **`request`** fixture, recorded before the call is made.

**Hosts never found automatically**, which an Admin adds instead:

- a host reached from a browser context the spec creates itself (`browser.newContext()`);
- a call through `page.request`, the page's own request context;
- anything a spec reaches when it imports `test` from `@playwright/test` rather than from
  the monitor's fixture;
- an iframe's, an image's or a script's host: something the page loads, not an application
  the test reaches;
- a host whose name contains a value the test declares, which is dropped rather than
  stored (the log says so, without the host).

At most 100 hosts are recorded per run. Origins only are kept, never a path or a query.

## Protocols

| Protocol | `protocol` | How the check reaches TLS |
|---|---|---|
| Direct TLS | `tls` | The handshake starts at once (HTTPS, LDAPS, IMAPS, SMTPS, a database on a TLS port) |
| SMTP with STARTTLS | `smtp` | `EHLO`, then `STARTTLS` |
| LDAP with StartTLS | `ldap` | The StartTLS extended operation |
| IMAP with STARTTLS | `imap` | `STARTTLS` |
| POP3 with STLS | `pop3` | `STLS` |
| PostgreSQL with SSLRequest | `postgres` | The SSLRequest message |
| FTP with AUTH TLS | `ftp` | `AUTH TLS` |
| XMPP with STARTTLS | `xmpp` | The stream header for the host, then `<starttls/>` |

Each upgrade sends only its protocol's greeting and upgrade command, never a credential.
**MySQL STARTTLS is not supported yet**: its binary handshake needs a parser of its own. A
MySQL server that offers TLS on a direct port is covered with `tls`.

## Intervals and slots

- Every endpoint is checked **every 15 minutes** by default. An Admin can change it, to no
  less than **5 minutes** (**Change interval and backups** on the endpoint's page, or
  `PATCH /api/endpoints/:id` with `interval_minutes`).
- Each endpoint has a **fixed slot** within its interval, from a stable hash of its name,
  so checks spread out and the gap between two checks of one endpoint is its interval. After
  the monitor was down, endpoints come due at their own slots rather than all at once.
- Checks run on their own 30-second tick, outside the test scheduler, so a check never
  takes a place a test run could have had. At most 16 run at once, and one per host. Each
  check has 15 seconds, the DNS lookup included.
- In all-in-one the monitor checks every endpoint itself. On a control plane, each
  endpoint is checked **at each location it is reached from** (an added one at its own
  location) by a worker there: the lowest-numbered present worker that reports it checks
  endpoints, in the endpoint's network when the location is one. Every worker on the
  release that adds endpoint checks reports it; an older worker checks nothing. A location
  with no such worker is listed on the Workers & locations page and on each endpoint as **Not
  checked here**. An endpoint a test reaches from a network is checked only by a worker
  in that network.

## Certificate states

A check connects to the address the main DNS lookup returned, sends the host as SNI,
accepts whatever the server presents, and judges the chain itself. It **does not fetch a
missing intermediate**, as browsers do, so an incomplete chain is visible: curl, Java
clients, containers and Skylar One collectors fail on one even when a browser shows a
padlock.

The chain is judged against the public CAs Node.js bundles plus the deployment's
**trusted private CAs**. The host's own CA store and `NODE_EXTRA_CA_CERTS` are not read.

When several states hold, the first in this table is reported:

| State | Meaning |
|---|---|
| `handshake_failed` | No certificate was read. The detail says why: `connect_refused`, `connect_timeout`, `no_starttls` (the server did not offer the upgrade) or `tls_error` |
| `expired` | The leaf certificate has expired |
| `not_yet_valid` | The leaf certificate is not valid yet |
| `chain_expired` | An intermediate certificate the server sent has expired |
| `chain_incomplete` | The chain does not reach a trusted CA and does not end in a self-signed certificate: an intermediate is missing |
| `hostname_mismatch` | The leaf does not name the host (its subject alternative names; the common name is never used, as in browsers) |
| `self_signed` | The leaf is self-signed and has not been accepted |
| `untrusted` | The chain ends in a self-signed root that is not trusted: add it as a trusted private CA |
| `accepted` | A self-signed leaf an Admin accepted, by its fingerprint |
| `ok` | The chain reaches a trusted CA, every certificate is in date, and the name matches |
| `not_checked` | No check has read a certificate yet. Only the pages and Skylar One show this; no check produces it |

**Days remaining** counts to whichever certificate in the judged chain expires first,
leaf or intermediate, and **lifetime left** is the share of that certificate's validity
still to run. A root never counts. The defaults Skylar One raises events at are in
[Chapter 4](../manual/04-connecting-skylar-one.md#endpoint-devices): Minor at 30 days and
33% of the lifetime, Major at 14 days and 20%, Critical at 7 days whatever the lifetime.

When the name stops resolving, no certificate is checked, and the last certificate read is
kept, with the time it was seen. Its state is not turned into `handshake_failed`.

### Trusting a private CA, or accepting a self-signed certificate

Without either, every internal endpoint reads `untrusted` or `self_signed` on every check.

- **A private CA.** An Admin pastes its PEM certificates under **Endpoint settings ›
  Trusted private CAs** on the Endpoints page and presses **Save settings**
  (`PUT /api/settings/endpoints` with `trusted_cas`; `null` or an empty string trusts
  none). The bundle holds certificates and nothing else. It applies to every endpoint, in
  both roles, and is sent to every worker that checks endpoints. Each CA's subject and
  expiry are shown on the Endpoints page and on the Workers & locations page.
- **A self-signed certificate.** On the endpoint's page, an Admin checks the certificate
  shown under *Certificate chain as served* and presses **Accept this certificate**. The
  acceptance is pinned to that certificate's SHA-256 fingerprint: it is refused (409) unless
  a location's latest check saw exactly that certificate, and a new self-signed certificate
  reads `self_signed` again until it is accepted in turn. **Stop accepting it** clears it.
  An acceptance changes the state of a self-signed leaf only; a chain ending in a private
  root needs the root as a trusted CA.

## DNS states

The DNS result is **the monitor's resolver view**: how the monitor's host looks the name
up, as any program on it would (its hosts file, search domains and resolvers). It is not
what a test's browser saw, which can differ when the browser uses its own resolver or a
proxy.

| State | Meaning |
|---|---|
| `ok` | The main lookup answered |
| `nxdomain` | The name does not exist |
| `no_answer` | The name exists but has no address records |
| `servfail` | The resolver could not answer for the name |
| `timeout` | No resolver gave an answer: it timed out or refused (the main lookup has 5 seconds, each backup query 2) |
| `resolver_fault` | The main lookup failed and a **backup resolver** answered: the resolver, not the name, is at fault |
| `not_applicable` | The host is an IP address, so nothing is looked up |
| `not_checked` | No check has run yet |

The lookup time is the main lookup's. Skylar One raises *DNS lookup slow* at 500 ms or
more by default. A certificate is checked only after an `ok` lookup or for an IP address:
on `resolver_fault` the backup's answer is shown, but it is not where the host's programs
connect, so the last certificate is kept.

### Backup resolvers

Backup resolvers are **internal fallbacks**, asked only when the main lookup fails, never
a comparison with a public resolver (which cannot see internal names and is often
blocked). Each is an IP address with an optional port (`10.0.0.53`, `10.0.0.53:5353`,
`[2001:db8::53]:53`); at most two. The first in order that returns addresses makes the
state `resolver_fault`, and the endpoint's page shows which one answered.

| Where | Set by |
|---|---|
| All-in-one, every endpoint | **Endpoint settings › Backup resolvers** on the Endpoints page (`PUT /api/settings/endpoints` with `backup_resolvers`; `null` for none) |
| Control plane, per location | **Set backup resolvers** beside the location under **Locations** on the Workers & locations page (System › Workers & locations, Admin), or `PATCH /api/locations/:id` with `backup_resolvers` (an array, or `null`). A network's own list replaces its geo's; a network with none uses its geo's (**Use the geo's** clears its own) |
| One endpoint | **Change interval and backups** on its page (`PATCH /api/endpoints/:id` with `backups`): a list replaces its location's, `[]` asks none, `null` goes back to the location's |

The override sits on the endpoint, not on a test, because tests share endpoints. Every
location's resolvers are listed on the Workers & locations page, which only Admins read;
no resolver address is ever sent on `/api/health` or to Skylar One.

## Retirement

- **A found endpoint retires after 7 days with no test reaching it**, counted per location
  and only while something could check it there: in all-in-one, while the monitor runs;
  on a control plane, while a worker that checks endpoints is present at that location.
  Time the monitor was down never counts. After 2 days unreached it reads **No longer
  reached**, with the time left.
- A retired endpoint is no longer checked, shown or sent to Skylar One. A test reaching it
  again brings it back with the same row and the same Skylar One name.
- **Converting to split mode retires the found endpoints**, because what the monitor
  checked itself no worker can check. Each comes back, with its history and Skylar One
  name, the first time a worker's test run reaches it. Added endpoints carry on at their
  own location. Rolling back to all-in-one does the same the other way.
- **An added endpoint never retires.** An Admin keeps a found one with **Keep as an added
  endpoint** (`POST /api/endpoints/:id/convert`).
- **Remove** (`DELETE /api/endpoints/:id`) deletes an endpoint no test reached in the last
  7 days, with its results and history. One a test did reach goes back to being found, and
  retires on its own from then on. The endpoint's page says which will happen before
  anything is confirmed.

Every Admin change (added, converted, removed, interval, backups, an acceptance, the
trusted CAs and the deployment's backups) is audited. Each endpoint keeps its newest 50
certificate and DNS changes, shown under *Changes* on its page.

## Where to see them

- **Endpoints** in the navigation: every endpoint not retired, worst first, with its
  certificate and DNS state; every signed-in user reads it, and the group filter keeps
  the endpoints a test in that group reaches.
- **An endpoint's page**: the chain as served, DNS by location and resolver, the tests that
  reach it, its changes, and exactly what Skylar One receives.
- **A test's Endpoints tab**: the endpoints that test reaches, with when it last did.
- **The *Endpoint checks* row on the Workers & locations page**: counts by severity, the trusted CAs,
  every location's backup resolvers, any location no worker checks, and any name too long
  for Skylar One. With no endpoint yet it reads *off* and says how checks start.

A test that ignores HTTPS errors still passes whatever its host's certificate state; the
endpoint reads **A test ignores HTTPS errors here**, and the check still judges the
certificate.

## The Skylar One route and what it exposes

`GET /api/endpoints/latest` needs **no sign-in**, like `/api/results/latest`,
`/api/monitor/status` and `/api/slos/latest`: it answers a session or an API token, and
anyone at all while the monitor does not require API tokens
([Sign-in reference › API tokens](authentication.md#api-tokens)). It writes nothing. With no parameter it
lists every endpoint not retired whose name fits in 128 characters; with
`?endpoint=<name>` it returns that one, matched exactly, then normalised. An unknown name
is an empty list.

Each row carries the endpoint's name and key, days remaining, lifetime left, certificate
state and handshake detail, which certificate expires first, the leaf's issuer and
SHA-256 fingerprint, days since the certificate changed, DNS state and lookup time,
minutes since the last check, the check interval, the **number** of tests reaching it in
the last 7 days, whether one ignores HTTPS errors, and (since v0.28.0) an event text: the
endpoint's name and a link to its page in the monitor, which the endpoint events carry. No
value is ever empty: before a first check a state is `not_checked`, a number is `-1` and a
string `none`, and without `SYNTH_PUBLIC_URL` the event text is the name alone.

**What this exposes without sign-in, by decision:** every checked host name and port, with
the figures above. An Admin-added endpoint can name an internal host no test result ever
showed, and an issuer can name an internal CA. This was accepted when the route needed no
credential at all. **Never sent:** a resolved address, a CNAME, a test name, a location, a
network, a worker or a resolver. If host names are sensitive, require API tokens, and
restrict who can reach the monitor's port.

## Network traffic

Endpoint checks open connections the monitor did not open before: a DNS lookup through the
host's resolvers (and the backups, when the main lookup fails), then a TLS handshake, or a
protocol greeting and its upgrade, to each endpoint's host and port. Hosts tests reach are
already reachable; an Admin-added endpoint on another port may need an egress rule. A
check sends no credential and reads nothing past the certificate.
