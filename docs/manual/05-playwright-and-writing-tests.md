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
import { test, expect } from '@synth/fixtures/http-errors.js';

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
| `import … from '@synth/fixtures/http-errors.js'` | Use this instead of `@playwright/test`. It is the same API, plus it records every HTTP 4xx/5xx the page receives, and every one an API call through `request` gets ([API tests](#api-tests)), which appear with the run as supporting evidence. The alias works wherever the file lives, on the host's `tests/` or uploaded. The older relative form, `'../../src/fixtures/http-errors.js'`, still works, but only for a spec **one folder below `tests/`** (`tests/expenses/portal.spec.ts`), never for an upload |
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

## API tests

A test can call an HTTP API directly, with no browser. Use Playwright's `request` fixture
instead of `page`. Everything else works as it does for a page test: the wizard,
schedules, steps, run history, SLOs and SL1.

```ts
import { test, expect } from '@synth/fixtures/http-errors.js';

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Required env var ${name} is not set.`);
  return value;
}

const BASE_URL = 'https://orders.example.com/api/v2';

test('Orders API', async ({ request }) => {
  const headers = { Authorization: `Bearer ${requireEnv('ORDERS_API_TOKEN')}` };
  let orderId: string;

  await test.step('List orders', async () => {
    const response = await request.get(`${BASE_URL}/orders?limit=1`, { headers });
    expect(response.status()).toBe(200);
    const body = await response.json();
    expect(body.items.length).toBeGreaterThan(0);
    orderId = body.items[0].id;
  });

  await test.step('Fetch one order', async () => {
    const response = await request.get(`${BASE_URL}/orders/${orderId}`, { headers });
    expect(response.status()).toBe(200);
    expect(await response.json()).toMatchObject({ id: orderId });
  });
});
```

- **One `test.step` per call.** Each call is then timed and reported on its own, and
  becomes its own SL1 metric (`orders_api__list_orders`).
- **Assert on the status and the body.** A 200 with an empty list or an error object is
  not success. Assert on `response.status()` rather than passing `failOnStatusCode`,
  which throws before the monitor can record the response.
- **Chain values between steps.** Read an id or a token from one response and use it in
  the next call, as `orderId` does above.
- **Declare the token; keep a non-secret base URL in the file.** The token is declared
  like any credential (see [Credentials and tests](#credentials-and-tests)). Every
  declared value is redacted wherever it appears in what the monitor stores, so a base
  URL declared as a value shows as `[REDACTED]/orders` in the HTTP errors list. Declare
  it only if the address itself is sensitive.
- **Mind the target's rate limits.** A test that runs every five minutes from several
  monitors is real traffic. Ask the API's owner what is acceptable, and use the slowest
  schedule that still tells you what you need.
- **HTTP and HTTPS only.** GraphQL is an HTTP POST and works the same way. Other protocols
  are not supported.

`tests/example/api-health.spec.ts` is a two-step example that calls the monitor's own
health endpoint. It needs no credentials, so you can add it through the wizard to see an
API test working.

### What is recorded

Every call made through the test's `request` fixture that answers 4xx or 5xx appears in
the run's HTTP errors list, as a page's errors do. It is evidence only: the run passes or
fails on your assertions. A test that checks for an expected `401` will therefore still
list that `401` on a passing run. Not recorded:

- calls through `page.request`, or through a request context the spec creates itself;
- calls made with `failOnStatusCode: true` (the status is still in the run's error text).

A failed API run has no screenshot. Its evidence is the assertion message, the HTTP
errors list and the trace.

### Tokens the test obtains while it runs

Only **declared** values are redacted. A token the test gets while it runs, from a login
call, an OAuth token request or a value chained from one response into the next, is
stored as is wherever it appears. Error text is visible to every signed-in user and to
Skylar One, which reads results with an API token, and to anyone at all on a monitor that
does not require one. So:

- send runtime tokens in a header, never in a query string, so they cannot appear in an
  error URL;
- assert on specific fields of a token-issuing response (its status, that a token is
  present), never on the whole body, so a failure does not print the token.

A failed run's **trace** records every request and response, headers included, without
redaction. Operators and Admins can download it ([Chapter 7](07-security.md)). Give API
tests a **read-only, least-privilege token** wherever the target allows one.

### Performance targets for API tests

The deployment's default performance target T is sized for page loads, which take
seconds. An API call usually takes well under a second, so against the default every API
run rates as satisfied. An Admin should set a per-test T for each API test on its
**Performance** tab, close to what a good call takes (often a few hundred milliseconds).

An API test has no Web Vitals: its Performance tab shows **no page loads**, and it does
not count against the *Web Vitals capture* row on the Status page.

An API run costs much less than a browser run, and starts no browser
([Chapter 6 › Capacity](06-operating.md#capacity)).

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
  R --> P[Upload it as a draft<br/>or Start a draft for a tests/ file]
  P --> G[Checklist<br/>name · values · test run · group · schedule]
  G --> L[Go live]
  L --> S[SL1: virtual device<br/>for a new group]
```

1. **Write it.** Write it by hand, or record a draft with `npx playwright codegen <url>`
   and tidy it into steps. Alternatively, let an AI assistant drive the site and write the
   spec (see [below](#generating-tests-with-an-ai-assistant)).
2. **Run it once** before scheduling:
   ```bash
   npx playwright test tests/expenses/portal.spec.ts            # from a repository checkout
   ```
   A run started this way reaches the monitor's history within a minute, while the monitor
   is running, as a manual run with no performance rating.
   To *watch* the browser, start the `debug` service and open noVNC
   ([Chapter 6](06-operating.md#watching-a-test-run-debug-mode)).
3. **Add it in the web UI**, as an Admin. On **Tests**, open **Add a test from a spec
   file**, name a folder (such as `expenses`) and choose the file. It is checked before it
   is written: structural problems block it, with the line, and quality findings are
   shown as advice. One of them is a spec with no `test.step()`: it still runs, but SL1
   receives only its whole-run result, with no per-step timings. The file is stored on
   the monitor's data volume as `uploads/expenses/portal.spec.ts`, so no host step is
   needed, and it opens as a **draft**.

   With a shell on the host you can copy the file into its `tests/` directory instead
   (mounted at `/app/tests`), for example `tests/expenses/portal.spec.ts`, then click
   **Start a draft** beside it on **Tests**. Both kinds run the same way.
4. **Work down the draft's checklist**, then click **Go live**. Nothing runs on a schedule
   before that.
   - **Name:** the title Playwright reports for the file, never typed, because runs are
     filed under it and SL1 asks for it by it. A file must declare exactly one test.
   - **Values:** the variables the test may read (pre-filled with the ones the code names)
     and a value for each. A setting can be typed here; a password or key cannot yet, and
     must come from the monitor's environment, where it shows as *Provided by the
     monitor's environment*. Names beginning `AUTH_` or `VAULT_` are refused: those are
     the monitor's own secrets.
   - **Test run:** a real run that nothing counts, neither the test's history nor SL1.
     It must pass on the current file and values; change either and it must run again.
     An expected failure can be accepted with a one-line reason, and the test then shows
     **Never passed** until a run passes.
   - **Fault switch run** (optional): a setting that makes the test fail on purpose, such
     as a wrong address. If you name one, a run with its fail value must fail, which
     proves the test can fail.
   - **Group** and **Schedule**.

   **Or with the API**, for scripts, which skips the checklist. The name must then equal
   the title in the file, character for character:
   ```bash
   curl -k -X POST https://<monitor>/api/tests -H 'content-type: application/json' -d '{
     "name": "Expenses Portal",
     "file_path": "tests/expenses/portal.spec.ts",
     "groups": ["expenses"],
     "cron_schedule": "*/10 * * * *",
     "env_scope": ["EXPENSES_URL", "EXPENSES_USER", "EXPENSES_PASSWORD"]
   }'
   ```
   A declared name that is not set on the monitor is reported straight away (usually a
   typo). A file that a draft or a test made in the web UI already uses is refused, and
   so is a test whose code was edited in the browser, or its file.
5. **In SL1**, nothing, if the monitor is discovered: the test's device appears at the
   next discovery cycle ([Chapter 4, Step 3](04-connecting-skylar-one.md#step-3-discover-the-monitor)).
   Connecting by group instead, create a virtual device named after a new group and align
   *Synth Monitor: Steps* ([Chapter 4, Connecting by group instead](04-connecting-skylar-one.md#connecting-by-group-instead));
   a test added to an *existing* group needs nothing: its steps appear on that group's
   device at the next poll.

### Correcting a test

An Admin can change an existing test's credentials, groups or spec file without deleting
it, which would lose its run history:

```bash
curl -k -X PATCH https://<monitor>/api/tests/Expenses%20Portal/env-scope \
  -H 'content-type: application/json' -d '{"env_scope": ["EXPENSES_URL", "EXPENSES_TOKEN"]}'
```

`…/groups` takes `{"groups": [...]}` and `…/file-path` takes `{"file_path": "tests/…"}`. The
checks are the ones registration applies, every change is recorded in the test's history,
and it takes effect from the next run. The test's **name** cannot be changed: SL1 indexes
steps by it, so a new name is a new test. To change the code itself, edit it from the
**Source** tab ([below](#editing-a-live-tests-code)); once a test has been edited there,
`…/file-path` is refused for it.

A test that went live from a draft keeps its checklist's guarantees. A change is refused,
and the test left as it was, if the file would no longer declare exactly one test under
the test's name, if a variable would be left without a value, or if a group is a
near-duplicate of another test's group. Its values are edited on the **Schedule** tab of
its page, under *Settings*; the history records which variable changed, never the value.

### Editing a live test's code

An Admin can fix a live test's code from the browser, with no access to the host. On the
test's **Source** tab, click **Edit**: the whole file opens in a plain text box. Change it
and click **Save and test**.

- **Nothing goes live untested.** A save creates the test's *waiting change* and starts a
  test run of it with the test's own variables, values and credentials. The test keeps
  running its current code on schedule meanwhile, and SL1 never sees the test run. The
  change goes live when its run passes, and the next scheduled run uses the new code.
- **The same checks as adding a test.** A save is refused if the file no longer declares
  exactly one test titled with the test's name (the name is its SL1 index, so an edit
  cannot change it), or, for a test that declares its variables, if the code reads one it
  does not declare or one with no value. The refusal names the variable and where to fix
  it. An import of a neighbouring file is a warning, not a refusal, because that file does
  not move with the test. The relative fixture import is rewritten to
  `@synth/fixtures/…`, and the editor shows the code as it will run.
- **When the test run fails**, the Source tab shows its error and screenshot. Edit again
  (a new test run starts), **Run the test again** without editing (for a run that was
  interrupted, or failed for reasons outside the code), **Discard the change**, or
  **Accept and go live** with a one-line reason, for a target that is down or an edit that
  is the fix for a test already failing. The reason is kept with the version.
- **One change per test.** Every tier sees on the test page that a change is waiting,
  running its test run, or failed. Its code, error and screenshot are shown to Admins only.
  A save is refused if the code changed since you opened it (another save, a go-live or a
  restore): reload and edit again.
- **A test run holds the test's slot**, as any run does, so a scheduled run that falls
  while it is in progress is skipped: at most one per save.
- **Versions.** Every version that went live is kept, with who saved it, when it went live
  and any reason given for accepting a failed run. The code the test ran before its first
  edit is version 1. Every tier sees the list; the code of a version other than the live
  one is shown to Admins only, so a password pasted into a fix and later removed is not
  readable below Admin. **Restore into the editor** loads a version's code for a save,
  which goes through a test run like any edit.
- **Every save, go-live, accepted failure, discard, restore and takeover** is recorded in
  the test's code-change history, with who did it.

**A test whose file is in `tests/` is taken over on its first edit.** The editor says so
before you save. When that change goes live, the test runs from the monitor's own copy
under `uploads/` and keeps its run history; the host file is left as it is, and the test
page says it is no longer used. From the first save on, the monitor owns the test's file
for good: `npm run seed` keeps the monitor's file, applies the rest of the test's
definition and reports the kept file as a warning (it still exits `0`), and refuses to
put another test on that file; `POST /api/tests` and
`PATCH …/file-path` refuse to change which file the test uses. A deployment that wants the
file back on the host deletes the test and adds it again.

A file used by more than one test cannot be edited. Editing a draft's code is not offered:
a draft keeps **Replace with a fixed file**.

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
