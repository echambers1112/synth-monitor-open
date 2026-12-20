# Synthetic Monitor: System Manual

The Synthetic Monitor tests web applications the way a person uses them: a real browser
logs in, clicks through, and checks what it sees. It does this on a schedule and times each
step. Skylar One (SL1) receives every step as a metric, raises an event when a step keeps
failing, and shows the results on a dashboard and a service map.

This manual covers monitor **v0.30.0** and the **Synthetic Monitor PowerPack v0.12**.

## Who should read what

| You are… | Start with |
|---|---|
| New to this, and want a working result today | [0. Getting started, in three sessions](00-getting-started.md) |
| Deciding whether this fits | [1. What it is and what you get](01-introduction.md) |
| Installing it | [3. Installing the monitor](03-installing-the-monitor.md), then [4. Connecting Skylar One](04-connecting-skylar-one.md) |
| Writing tests | [2. How it works](02-how-it-works.md), then [9. Writing tests with an AI assistant](09-writing-tests-with-an-ai-assistant.md) or [5. Playwright and writing tests](05-playwright-and-writing-tests.md) |
| Running it day to day | [6. Operating the monitor](06-operating.md) |
| Reviewing security | [7. Security](07-security.md) |
| Looking something up | [8. Reference](08-reference.md) |
| Running more tests than one server carries, or from several places | [Scaling out: a control plane and workers](scaling.md) |

## Chapters

0. **[Getting started, in three sessions](00-getting-started.md)**: for a Skylar One
   administrator new to all of this. From the download to your own Skylar One's sign-in
   page in Skylar One, then a signed-in journey and a deliberate failure, then a page of
   your own application. Every step says where you do it and what you should see.
1. **[What it is and what you get](01-introduction.md)**: the problem it solves, the two
   deliverables (the container and the PowerPack), and the vocabulary used throughout.
2. **[How it works](02-how-it-works.md)**: architecture, the life of a test run, how a
   result becomes an SL1 event and clears again, and tester health versus target health.
3. **[Installing the monitor](03-installing-the-monitor.md)**: requirements, the tested
   install on Ubuntu with Docker (with or without internet on the server), Podman and
   building from source, first configuration, and the three starter tests.
4. **[Connecting Skylar One](04-connecting-skylar-one.md)**: importing the PowerPack, one
   virtual device per test group, the tester device, the service map, the dashboard, and
   proving that events raise and clear.
5. **[Playwright and writing tests](05-playwright-and-writing-tests.md)**: what Playwright
   is, the anatomy of a monitoring test, API tests, credentials, and registering a test.
6. **[Operating the monitor](06-operating.md)**: the web UI, accounts and users, lockout
   recovery, schedules, failures, screenshots and traces, capacity, retention, and upgrades
   (including upgrading to built-in accounts).
7. **[Security](07-security.md)**: sign-in, roles, credential handling, CyberArk, and the
   network surface.
8. **[Reference](08-reference.md)**: configuration variables, the SL1 payload, PowerPack
   contents, and troubleshooting.
9. **[Writing tests with an AI assistant](09-writing-tests-with-an-ai-assistant.md)**:
   having a coding assistant with a browser write a multi-step test, a prompt to paste,
   and a checklist for reviewing the result.

Chapters 0 to 9 describe one monitor on one server, and are built into the
*Synthetic Monitor Administrator Guide* PDF published with each release.
**[Scaling out: a control plane and workers](scaling.md)** is for a deployment that
outgrows one server or tests from several places: enrolling workers, locations, placement,
and converting an existing monitor.

## Related documents

- [`../api.md`](../api.md) is the full HTTP API reference.
- [`../reference/authentication.md`](../reference/authentication.md) and
  [`../reference/cyberark.md`](../reference/cyberark.md) hold the detailed reference for
  sign-in (built-in accounts, LDAP, OpenID Connect, roles, the account command) and for
  CyberArk. Chapter 7 summarises them and links to each section.
- [`../reference/endpoint-checks.md`](../reference/endpoint-checks.md) is the detailed
  reference for endpoint checks: what an endpoint is, found and added endpoints, the
  protocols, every certificate and DNS state, trusted CAs, backup resolvers, retirement,
  and what the Skylar One route exposes. Chapters 4 and 6 summarise it.
