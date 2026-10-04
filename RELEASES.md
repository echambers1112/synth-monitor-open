# Releases

Newest first. Each release's files are on the **Releases** page. After upgrading, check
that `https://<monitor-host>/api/health` reports the new `version`; see
[Upgrading from an earlier bundle](PODMAN-DEPLOY.md#upgrading-from-an-earlier-bundle).

## v0.15.0

The first public release.

- **A guided start.** [Chapter 0](docs/manual/00-getting-started.md) takes a Skylar One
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
- **The rollout guides moved** from the top of the zip to `docs/rollout/`.
- **No database migration** in this release.

After starting, `/api/health` should report `"version":"v0.15.0"`.
