# Releases

Newest first. Each release's files are on the **Releases** page. After upgrading, check
that `https://<monitor-host>/api/health` reports the new `version`; see
[Upgrading from an earlier bundle](PODMAN-DEPLOY.md#upgrading-from-an-earlier-bundle).

## v0.16.0

The first public release. Everything below is new to anyone installing from a release.

**Sign-in is always required.** The monitor has its own built-in accounts; there is no
longer a way to run it open.

- A new install comes up in **setup**: every page sends you to `/setup`, and the one-time
  code to claim it is printed in the monitor's log. Chapter 0 walks through it.
- A monitor upgraded from an earlier bundle also comes up in setup. Read
  [Upgrading to built-in accounts](docs/manual/06-operating.md#upgrading-to-built-in-accounts)
  first: everyone is signed out once, a leftover `AUTH_DISABLED` is ignored, and a
  directory deployment should create a break-glass Admin straight after.
- **Database migration to schema 16.** It runs on first start. Back up `data/` before
  upgrading. Rolling back to an older bundle is covered in the same section.
- Skylar One needs no change: the results feed, monitor status, screenshots and the
  health check stay reachable without credentials.

**A guided start.** [Chapter 0](docs/manual/00-getting-started.md) takes a Skylar One
administrator from the download to their own pages monitored in Skylar One, in three
sessions, with a check after every step.

- **A new starter, Skylar One Login Page.** It opens your Skylar One and passes when the
  sign-in page appears. It needs no account, and it is the template for your first test of
  your own application.
- **A warning when a test's registered name does not match the name inside its file.**
  Before, the test ran but Skylar One silently received nothing.
- **Writing tests with an AI assistant.** [Chapter 9](docs/manual/09-writing-tests-with-an-ai-assistant.md)
  has a prompt to paste and a checklist for reviewing what the assistant writes.
- **A bare `up -d` no longer starts the maintenance services.** Always naming
  `monitor nginx`, as the manual does, is unchanged.
- **The rollout guides moved** from the top of the zip to `docs/rollout/`, and the
  sign-in and CyberArk reference now lives in `docs/reference/`.

**PowerPack 0.6** ships with this release. It adds a Minor event when a step is slow, and
carries its own licence, so it imports on any Skylar One 12.5 or later.

**The image archive is for x86-64 hosts.** It contains images for that architecture only.
An ARM64 host (Apple Silicon under Docker Desktop, AWS Graviton) needs a native image,
which a later release will provide from a container registry.

After starting, `/api/health` should report `"version":"v0.16.0"`, `"schema_version":16`
and, without a directory, `"auth":"local"`.
