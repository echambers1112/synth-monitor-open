# Synthetic Monitor for Skylar One

The Synthetic Monitor checks your web applications the way a person uses them. A real
browser opens each page on a schedule, signs in, clicks through, and checks what it sees.
Skylar One receives every step as a metric and raises an event when a step keeps failing.

**New here? Start with [Getting started, in three sessions](docs/manual/00-getting-started.md).**
It takes you from the download to your own Skylar One's sign-in page monitored in Skylar
One, then a page of your own application. No Playwright, Node or container experience is
assumed.

## What you download

Each release on the **Releases** page has four files:

| File | What it is | Where it goes |
|---|---|---|
| `scilo-synth-monitor-images.tar.gz` | The two container images, about 900 MB | The monitor host |
| `scilo-synth-monitor-deploy.zip` | Settings template, starter tests, and this manual | The monitor host |
| `SHA256SUMS.txt` | Checksums for the other three | Both |
| `Synthetic_Monitor_Version-*.em7pp` | The Skylar One PowerPack | Imported into Skylar One from your browser |

Check the download before using it:

```bash
sha256sum -c SHA256SUMS.txt
```

Every line must read `OK`.

## What is in this repository

This repository is the contents of the deploy zip for the latest release, so you can read
the manual and the starter tests before downloading anything.

| Path | What it is |
|---|---|
| [`docs/manual/`](docs/manual/README.md) | The system manual. Chapter 0 is the guided start |
| [`docs/reference/`](docs/reference/) | Detailed reference for sign-in and CyberArk |
| [`docs/rollout/`](docs/rollout/) | Staged procedures for turning on directory sign-in and CyberArk |
| [`tests/skylar-one/`](tests/skylar-one/) | Starter tests that check your own Skylar One |
| [`tests/example/`](tests/example/) | Self-contained demonstration tests |
| [`PODMAN-DEPLOY.md`](PODMAN-DEPLOY.md) | Installing and upgrading with Podman |
| [`RELEASES.md`](RELEASES.md) | What changed in each release |
| `docker-compose*.yml`, `.env.example` | What the monitor host runs, and its settings template |

## Keeping your own tests

Your tests are files under `tests/`. To keep them in version control alongside this
repository:

- **Fork** this repository rather than cloning it, and commit to your fork.
- Put your tests in **a folder of your own** under `tests/`, such as `tests/expenses/`.
- **Never edit the starters** in `tests/skylar-one/` or `tests/example/`. Copy one instead.
  Each release replaces them.
- **Upgrade** by merging the new release's tag into your fork. Your own folder is untouched.

## Reporting a problem

Open an issue describing what you expected and what happened, with the `version` from
`https://<monitor-host>/api/health`.

**Never paste** hostnames, IP addresses, account names, log lines containing them, or
screenshots of internal pages. This repository is public. Replace them with placeholders
such as `sl1.example.com` before posting.
