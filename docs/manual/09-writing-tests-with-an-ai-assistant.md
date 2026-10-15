# 9. Writing tests with an AI assistant

A single-page check like the one in [Chapter 0, Session 3](00-getting-started.md#session-3-your-own-application)
can be written by hand. A real journey, such as signing in, opening a report and checking
its contents, is easier to have a coding assistant write. The assistant opens the
application in its own browser, finds each button and field the way you would, and writes
the test file from what actually worked. You review the file and put it on the monitor.

This chapter gives you a prompt to paste and a checklist for reviewing the result. It uses
**Claude Code with the Playwright MCP server** as the worked example. Any coding assistant
that can drive a browser works the same way; give it the same prompt.

If you would rather write tests yourself, [Chapter 5](05-playwright-and-writing-tests.md)
explains each part of a test.

## When an assistant helps, and when it does not

| Helps | Does not help |
|---|---|
| Multi-step journeys: sign in, navigate, check a result | A single page with one expected text. Copy the starter instead ([Chapter 0](00-getting-started.md#session-3-your-own-application)) |
| Applications whose pages you do not know the inner structure of | Applications you are not permitted to show to an AI service |
| Finding labels and buttons that survive restyling | Deciding *what* proves the application works. That is your judgement, and the checklist below asks for it |

## Before you start

- [ ] **Permission.** The assistant sends what it sees in the browser to its provider.
      Check that your organisation allows that for this application, and for its test
      account.
- [ ] **A dedicated test account** for the application, with the least access that can
      complete the journey. Never your own. The password you give the assistant becomes
      part of its session, and the monitor will use this account every few minutes.
- [ ] **The account's lockout policy.** Each attempt by the assistant is a real sign-in.
      Know how many failures lock the account, and tell the assistant (the prompt has a
      line for it).
- [ ] **A computer that can reach the application** in a browser. The assistant's browser
      runs there, not on the monitor.
- [ ] **The assistant installed.** For Claude Code: install
      [Node.js](https://nodejs.org) 20 or newer and
      [Claude Code](https://claude.com/claude-code), then add the browser tool once:

      ```bash
      claude mcp add playwright npx @playwright/mcp@latest
      ```

      Start Claude Code in an empty folder. The first time it uses the browser, it may ask
      you to allow it.

## The prompt

The prompt has the assistant read the start address from a setting, `<PREFIX>_URL`,
rather than writing it into the file. An address is not a secret, and
[Chapter 0](00-getting-started.md#2-change-three-things) writes one straight in; a setting
just lets the same file test a second copy of the application, such as a staging site,
without editing it.

Copy this whole block into the assistant, then fill in the five lines marked `<…>`. Write
the journey in business terms, as you would explain it to a new colleague.

```text
Write a synthetic monitoring test for the application below, using your browser tool to
walk through the journey yourself first, so every step in the file is one you have
actually completed.

Application: <the start address, for example https://expenses.example.com>
Journey: <what a person does and what proves it worked, for example: sign in, open
  "My claims", and check the claims table has at least one row>
Test name: <for example Expenses Portal>
Settings prefix: <a short upper-case prefix, for example EXPENSES>
Sign-in: <"none", or: username <name>, password <password>. The account locks after
  <N> failed sign-ins, so stop and ask me after one failure.>

Rules for the file. They come from the monitor it will run on; follow all of them.

1. One file, saved as <folder>/<name>.spec.ts, where <folder> is a short lower-case name
   for the application. It will sit one folder below the monitor's tests/ directory.
2. First line, exactly:
   import { test, expect } from '../../src/fixtures/http-errors.js';
   Do not change this path, and do not try to run the file locally: this import only
   resolves on the monitor. Prove the journey in your browser instead.
3. Exactly one test(...), and its title is exactly the Test name above, character for
   character. The monitor files results under this title.
4. One test.step(...) per thing a person would say broke, named that way ("Log in",
   "My claims opens", "Claims table has rows"). Four to eight steps is typical. Each
   step becomes its own metric and alert.
5. Every step ends with an expect(...) that proves success positively: something that
   appears only when it worked, such as the signed-in user's name or the report heading.
   "The sign-in form went away" is not proof. Give each expect a short message naming the
   likely cause, as its second argument.
6. Find elements with getByRole, getByLabel or getByText, as you found them in the
   browser. No CSS paths, no nth-child, no XPath.
7. No fixed waits (no waitForTimeout). Playwright waits by itself. Where a page is known
   to be slow, pass { timeout: 15_000 } to that one expect.
8. Never put an address with a password, a username or a password in the file. Read
   them inside the test with this helper, using the Settings prefix:
     function requireEnv(name: string): string {
       const value = process.env[name];
       if (!value) throw new Error(`Required env var ${name} is not set.`);
       return value;
     }
   Use <PREFIX>_URL for the start address, and <PREFIX>_USER and <PREFIX>_PASSWORD if it
   signs in.
9. If the journey signs in, sign out as the last step, and also in a test.afterEach
   hook, so a failed run does not leave a session open.
10. Start the file with a comment saying what the test checks, in plain words, and
    listing the settings it reads.

When you are done, show me the file, then give me these four values for registering it:
the test name, the file path under tests/, a group name (lower-case, hyphens, usually the
test name), and the comma-separated list of settings it reads.
```

**Do not paste a password you would mind the assistant's provider seeing.** If that rules
out the test account's password, let the assistant explore the pages that need no sign-in,
and finish the sign-in steps from [Chapter 5](05-playwright-and-writing-tests.md).

## Reviewing what it wrote

Read the file before it goes anywhere near the monitor. Every item here is something an
assistant gets wrong often enough to check every time.

- [ ] **The title.** `test('…')` matches the name you gave, exactly.
- [ ] **The first line** is the import from `'../../src/fixtures/http-errors.js'`.
- [ ] **Each step proves something.** Every `test.step` ends in an `expect(…)`, and what it
      expects only appears when the step really worked. Ask: *would this still pass if
      the page showed an error?* If yes, it is not proof.
- [ ] **The steps are the ones you care about.** The step names are what you will see in
      Skylar One's events. Rename any that would not make sense to the person on call.
- [ ] **No secrets in the file.** Search it for the password and the username. Both must
      come from `requireEnv(…)`.
- [ ] **No fixed waits.** No `waitForTimeout`.
- [ ] **Locators read like the page.** `getByRole('button', { name: 'Sign in' })`, not
      `div > div:nth-child(3) > button`.
- [ ] **Nothing tied to one record** unless that record is what you mean to check, such as
      a claim number that will not exist next month.
- [ ] **Sign-out**, if it signs in: in the last step and in a `test.afterEach`.

Uploading a file through the monitor's web UI (which needs sign-in configured) checks a
few of these mechanically: it refuses a file that is not a test at all, and warns on a test
with no assertions, fixed waits, fragile locators, or a literal password. The rest of this
list is yours to check.

## Putting it on the monitor

1. **The settings.** **[Monitor host]** Add the values to `.env`, using the names the
   assistant gave you, and recreate the monitor:

   ```
   EXPENSES_URL=https://expenses.example.com
   EXPENSES_USER=synthetic-monitor
   EXPENSES_PASSWORD='its-password'
   ```

   Keep the password in single quotes, so a `$` or `#` in it reaches the test unchanged.

   ```bash
   podman compose -f docker-compose.yml -f docker-compose.prebuilt.yml up -d --force-recreate monitor nginx
   ```

2. **The file.** **[Your computer]** Copy it to the monitor host, into a folder of your
   own under `tests/`, at the same depth as the starters:

   ```bash
   ssh you@monitor-host mkdir -p synth-monitor/tests/expenses
   scp expenses/portal.spec.ts you@monitor-host:synth-monitor/tests/expenses/
   ```

   On Windows, WinSCP does the same. Then reload the monitor's **Tests** page, so its list
   of files includes the new one. (An Admin can also upload it on the **Tests** page,
   but the monitor then needs to write to `tests/`: give it the same
   ownership as `data/`, as in [`PODMAN-DEPLOY.md`](../../PODMAN-DEPLOY.md#create-the-data-directory-first-owned-by-uid-1000).)

3. **Register it.** **[Monitor UI]** **Tests › Register a test**, with the four values the
   assistant gave you. The name goes in exactly as in the file; the form warns you if it
   does not match. *Credentials it may read* is the list of settings.

   **Check:** no *Not set on this monitor* message, and no warning about the name.

4. **Run it.** Open the test and press **Run now**.

   **Check:** every step passes. If one fails, the run page shows the error and a
   screenshot. Paste the error into the assistant and ask it to fix that step; it can
   open the page again to see what changed. The monitor's browser is a fresh one every
   time, with no saved cookies, so a step that worked in the assistant's browser can meet
   a cookie banner or a first-visit prompt here. The screenshot shows it.

5. **Its device.** **[Skylar One]** Create a virtual device named after the group, align
   **Synth Monitor: Steps**, and **Run Now**, as in
   [Chapter 0](00-getting-started.md#10-create-the-device-and-collect).

## Example session

Roughly what working through the prompt looks like with Claude Code:

```text
You:     [the prompt, with Application https://expenses.example.com, Journey "sign
         in, open My claims, check the table has rows", Test name Expenses Portal,
         prefix EXPENSES, and the test account]

Claude:  [opens the sign-in page in its browser]
         I can see a sign-in form with "Email" and "Password" fields and a
         "Sign in" button. Signing in...
         Signed in: the header now shows "synthetic-monitor". Opening My claims...
         The claims table has 3 rows.
         [writes expenses/portal.spec.ts]
         Register it with:
           Name: Expenses Portal
           File: tests/expenses/portal.spec.ts
           Group: expenses-portal
           Settings: EXPENSES_URL, EXPENSES_USER, EXPENSES_PASSWORD
```

## Next

[0. Getting started](00-getting-started.md) · [5. Playwright and writing tests](05-playwright-and-writing-tests.md)
