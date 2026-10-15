# 5. Playwright and writing tests

## What Playwright is

[Playwright](https://playwright.dev) is an open-source browser automation and testing
framework from Microsoft. A Playwright script opens a real browser (Chromium here), and
drives it the way a person would: it goes to a page, finds things by what they *are*
("the button labelled *Log in*"), types, clicks, and checks what appears.

Three properties make it a good engine for synthetic monitoring:

- **It is a real browser.** JavaScript runs, single-page apps render, redirects and cookies
  behave normally. If the page works for people, it works for the test, and if it is broken
  for people, the test sees that too.
- **It waits automatically.** Before clicking, Playwright waits for the element to exist,
  be visible, be enabled and stop moving. Before failing an assertion, it retries until a
  timeout. Tests therefore do not need `sleep()` calls, and they are not flaky on a
  slightly slow page, while a page that never gets there still fails.
- **It explains failures.** A failed step reports what it was looking for and what it found
  instead. The monitor also keeps a **screenshot** and a **trace**: a replayable recording
  of every action, network request and DOM snapshot in the run (see
  [Chapter 6](06-operating.md#failures-screenshots-and-traces)).

Tests are written in **TypeScript** as `.spec.ts` files. You do not need to be a developer
to read one, and the patterns below cover most monitoring journeys.

## Anatomy of a monitoring test

```ts
import { test, expect } from '../../src/fixtures/http-errors.js';

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Required env var ${name} is not set.`);
  return value;
}

test('Expenses Portal', async ({ page }) => {
  const BASE_URL = requireEnv('EXPENSES_URL');
  const USERNAME = requireEnv('EXPENSES_USER');
  const PASSWORD = requireEnv('EXPENSES_PASSWORD');

  await test.step('Log in', async () => {
    await page.goto(`${BASE_URL}/login`);
    await page.getByLabel('Username').fill(USERNAME);
    await page.getByLabel('Password').fill(PASSWORD);
    await page.getByRole('button', { name: 'Sign in' }).click();
    await expect(page.getByText(`Signed in as ${USERNAME}`)).toBeVisible();
  });

  await test.step('Open my claims', async () => {
    await page.getByRole('link', { name: 'My claims' }).click();
    await expect(page.getByRole('heading', { name: 'My claims' })).toBeVisible();
  });

  await test.step('Claims table loads', async () => {
    await expect(page.getByRole('row')).not.toHaveCount(0);
  });
});
```

| Element | Why it matters |
|---|---|
| `import … from '../../src/fixtures/http-errors.js'` | Use this instead of `@playwright/test`. It is the same API, plus it records every HTTP 4xx/5xx the page receives, which appear with the run as supporting evidence. The relative path assumes the spec sits **one folder below `tests/`** (`tests/expenses/portal.spec.ts`), so keep that depth |
| `test('Expenses Portal', …)` | The **test name**: what the UI, the SL1 index and the event text call it |
| `test.step('Log in', …)` | Each step is **measured and reported separately**, and becomes its own SL1 metric (`expenses_portal__log_in`). Name steps for what a person would say broke |
| `requireEnv()` inside the test | Credentials come from the environment, never from the file. Reading them *inside* the test makes a missing variable fail the run with a clear message |
| `getByRole`, `getByLabel`, `getByText` | **Locators** find elements by what users perceive. They survive restyling that would break CSS selectors |
| `expect(…).toBeVisible()` | **Assertions** define success. A step without one only proves the click happened, not that the page worked |

### Writing good steps

- **Assert a positive signal of success.** "The login form disappeared" also happens when
  an error page replaces it. "My own username appears" happens only when sign-in worked.
- **One user-visible outcome per step.** Four to eight steps is typical. Fewer gives
  vague events; more makes noisy dashboards.
- **Give assertions a message.** `expect(x, 'not signed in: check the password or an
  unaccepted EULA').toBeVisible()` puts the likely cause in the event's evidence.
- **Clean up sessions.** If an application limits concurrent sessions, log out in a
  `test.afterEach` hook as well as in the final step. Otherwise every failed run leaks a
  session, and the monitor eventually locks its own account out. The *Skylar One Journey*
  starter shows the pattern.
- **Mind the target's lockout policy.** A test that signs in with a wrong password fails
  every run, and many applications (SL1 included) lock out the account or the source
  address after a few failures. One bad password in `.env` can then lock out every
  monitor sharing that address. Fix credentials promptly, or pause the test until you can.
- **Do not name environment-specific things** (record ids, a particular dashboard) unless
  that is what you mean to monitor. A test that runs unchanged elsewhere is easier to keep.
- **Keep timeouts honest.** The default for an assertion is 5 seconds; raise it per
  assertion (`{ timeout: 15_000 }`) for pages known to be slow, rather than globally.

## Credentials and tests

A test **declares** the environment variables it may read: its `env_scope`. When it runs,
it receives those and nothing else.

```mermaid
flowchart LR
  ENV[".env / CyberArk<br/>EXPENSES_USER, EXPENSES_PASSWORD,<br/>HR_USER, HR_PASSWORD, SL1_URL …"] --> S{Scheduler}
  S -- "env_scope = EXPENSES_URL, EXPENSES_USER, EXPENSES_PASSWORD" --> T1[Expenses Portal run]
  S -- "env_scope = HR_URL, HR_USER, HR_PASSWORD" --> T2[HR Portal run]
```

- Put credentials in `.env`, or in CyberArk ([Chapter 7](07-security.md#cyberark)). Never
  put them in the spec.
- Any variable name works except `AUTH_*` and `VAULT_*`, which hold the monitor's own
  secrets and are never given to a test. Use a prefix per application so `env_scope` reads
  clearly.
- A test needing no credentials declares `[]`.
- The reporter **redacts** a test's own secret values from everything it stores, including
  errors and step titles, in their literal and URL-encoded forms. It is a safety net, not a
  reason to print secrets.
- Use a **dedicated, least-privilege account** for each monitored application. The monitor
  logs in every few minutes, so a personal account would be locked or noisy.

## Getting a test onto the monitor

```mermaid
flowchart LR
  W[Write or generate<br/>the spec] --> R[Run it once<br/>locally or in debug mode]
  R --> P[Put it on the monitor<br/>tests/ volume or UI upload]
  P --> G[Register it<br/>name · groups · schedule · env_scope]
  G --> S[SL1: virtual device<br/>for a new group]
```

1. **Write it.** Write it by hand, or record a draft with `npx playwright codegen <url>`
   and tidy it into steps. Alternatively, let an AI assistant drive the site and write the
   spec (see [below](#generating-tests-with-an-ai-assistant)).
2. **Run it once** before scheduling:
   ```bash
   npx playwright test tests/expenses/portal.spec.ts            # from a repository checkout
   ```
   To *watch* the browser, start the `debug` service and open noVNC
   ([Chapter 6](06-operating.md#watching-a-test-run-debug-mode)).
3. **Put the file on the monitor.** Either:
   - copy it into the host's `tests/` directory (mounted at `/app/tests`), for example
     `tests/expenses/portal.spec.ts`; or
   - use **Tests › Upload a spec file** in the web UI, as an Admin. The upload is checked before it is written: structural
     problems block it, and quality findings (such as "no `test.step()`") are shown for you
     to acknowledge.
4. **Register it**, naming its groups, schedule and credentials. Use **Tests › Register a
   test** in the web UI, with the variable names under *Credentials it may read*, or the API:
   ```bash
   curl -k -X POST https://<monitor>/api/tests -H 'content-type: application/json' -d '{
     "name": "Expenses Portal",
     "file_path": "tests/expenses/portal.spec.ts",
     "groups": ["expenses"],
     "cron_schedule": "*/10 * * * *",
     "env_scope": ["EXPENSES_URL", "EXPENSES_USER", "EXPENSES_PASSWORD"]
   }'
   ```
   Either way, a declared name that is not set on the monitor is reported straight away
   (usually a typo). Names beginning `AUTH_` or `VAULT_` are refused: those are the
   monitor's own secrets.
5. **In SL1**, create a virtual device named after the new group and align *Synth Monitor:
   Steps* ([Chapter 4, Step 3](04-connecting-skylar-one.md#step-3-one-virtual-device-per-test-group)).
   A test added to an *existing* group needs nothing in SL1: its steps appear on that
   group's device at the next poll.

### Correcting a registered test

An Admin can change an existing test's credentials, groups or spec file without deleting
it, which would lose its run history:

```bash
curl -k -X PATCH https://<monitor>/api/tests/Expenses%20Portal/env-scope \
  -H 'content-type: application/json' -d '{"env_scope": ["EXPENSES_URL", "EXPENSES_TOKEN"]}'
```

`…/groups` takes `{"groups": [...]}` and `…/file-path` takes `{"file_path": "tests/…"}`. The
checks are the ones registration applies, every change is recorded in the test's history,
and it takes effect from the next run. The test's **name** cannot be changed: SL1 indexes
steps by it, so a new name is a new test.

### Choosing groups

A group is "what one SL1 device shows". Common choices are one group per application
(`expenses`) or per application and location (`expenses-east`). A test can belong to
several groups. A step name must be unique within a test, and a test name unique on the
monitor.

### Choosing a schedule

Every run is a real browser session against a real application, so the interval is load on
that application too. Five minutes is the most frequent interval the UI offers. Ten or
fifteen minutes suits most journeys, and a cheap front-door check like *Skylar One Edge*
can run every five. Anything else is available as a raw cron expression.

## Generating tests with an AI assistant

An AI coding assistant with a browser tool, such as Claude Code with the Playwright MCP
server, can write a test by actually using the site, then you review it. That is now its
own chapter, with a prompt to paste and a review checklist:
[Chapter 9](09-writing-tests-with-an-ai-assistant.md).
