/**
 * Skylar One Journey -- a signed-in user's path through the SL1 UI
 *
 *   1. Log in at /ap2 with a local SL1 account
 *   2. The device inventory loads
 *   3. The dashboards page renders
 *   4. Log out, and the login form comes back
 *
 * Nothing here names a device, a device id, a dashboard or an account, so it
 * runs unchanged against any SL1.
 *
 * NEEDS A LOCAL SL1 ACCOUNT. The login step drives SL1's own username/password
 * form; it cannot drive a SAML or other SSO identity provider, and scripting
 * one would break on the first MFA or IdP policy change. An SL1 whose users
 * all sign in through SSO needs a local account created for this spec. Give it
 * the least privilege that can see the device inventory and dashboards.
 *
 * Credentials come from the environment, delivered only because this test
 * declares them in its env_scope -- never write them into this file:
 *
 *   SL1_URL        base URL of the SL1 UI, e.g. https://sl1.example.com
 *   SL1_USER       the local account's username
 *   SL1_PASSWORD   its password
 *
 * If the SL1 uses a self-signed or private-CA certificate, turn on "ignore
 * HTTPS errors" for this test; the Skylar One Edge spec is what reports on the
 * certificate itself.
 */
import { test, expect } from '../../src/fixtures/http-errors.js';

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Required env var ${name} is not set.`);
  return value;
}

/** The slice of Playwright's APIRequestContext that logging off needs. */
interface Requester<R> {
  get(url: string): Promise<R>;
}

/**
 * End the SL1 UI session -- the first of the two requests the SL1 UI makes
 * from its own "Log out" menu. Calling it directly avoids depending on the
 * layout of the user menu. `page.request` shares the browser context's
 * cookies, so this ends the page's session.
 *
 * Returns the response, and the classic-UI logout address it names (the
 * second request), or null when it names none.
 */
async function logOff<R extends { ok(): boolean; json(): Promise<unknown> }>(
  request: Requester<R>,
  baseUrl: string,
): Promise<{ res: R; classicLogout: string | null }> {
  const res = await request.get(`${baseUrl}/authenticate/logoff?expired=false`);
  let classicLogout: string | null = null;
  if (res.ok()) {
    const { url } = ((await res.json().catch(() => ({}))) ?? {}) as { url?: string };
    if (url) {
      classicLogout =
        `${new URL(url, baseUrl).href}?logout=1&sl1Location=${encodeURIComponent(`${baseUrl}/ap2`)}`;
    }
  }
  return { res, classicLogout };
}

/**
 * A session that may be open and has not been logged off yet, or null.
 *
 * SL1 limits concurrent sessions per user, so a run that fails between
 * logging in and the "Log out" step must still log off -- otherwise every
 * failed run leaks a session and the monitor eventually locks itself out,
 * turning one real failure into a permanent one. The test sets this as soon as
 * the credentials are submitted (a session can exist even if the signed-in
 * check then times out) and clears it the moment "Log out" sends its request,
 * so the cleanup below never logs off twice.
 */
let openSession: { baseUrl: string } | null = null;

test.afterEach(async ({ page }, testInfo) => {
  if (!openSession) return;
  const { baseUrl } = openSession;
  openSession = null;
  // Best effort, and never a new failure: the run has already failed for its
  // own reason, and a cleanup error must not replace that reason.
  // Requests only, no navigation: the page is in whatever state the failure
  // left it, and a navigation here would add its own HTTP errors to the run.
  try {
    const { classicLogout } = await logOff(page.request, baseUrl);
    if (classicLogout) await page.request.get(classicLogout);
  } catch (err) {
    testInfo.annotations.push({
      type: 'warning',
      description: `cleanup logoff failed: ${err instanceof Error ? err.message : String(err)}`,
    });
  }
});

test('Skylar One Journey', async ({ page }) => {
  // Read inside the test, not at module load: `playwright test --list` imports
  // this file, and a missing variable should fail the run, not the listing.
  const BASE_URL = requireEnv('SL1_URL').replace(/\/+$/, '');
  const USERNAME = requireEnv('SL1_USER');
  const PASSWORD = requireEnv('SL1_PASSWORD');

  const loginButton = page.getByRole('button', { name: 'Log In' });

  await test.step('Log in', async () => {
    await page.goto(`${BASE_URL}/ap2`);
    await page.getByRole('textbox', { name: /username/i }).fill(USERNAME);
    await page.getByRole('textbox', { name: /password/i }).fill(PASSWORD);
    openSession = { baseUrl: BASE_URL };
    await loginButton.click();

    // Signed in when the UI shows the account's own name -- a positive signal,
    // not merely the form going away. A rejected password, a concurrent-
    // session prompt or an unaccepted EULA never render it, so this fails
    // rather than passing on a login that did not happen.
    await expect(
      page.getByText(USERNAME, { exact: true }).first(),
      'not signed in -- check the credentials, a "session already active" prompt, or an unaccepted EULA',
    ).toBeVisible({ timeout: 15_000 });
    await expect(loginButton).toBeHidden();
  });

  await test.step('Device inventory loads', async () => {
    await page.goto(`${BASE_URL}/inventory/devices`);
    // The grid's column header renders once the inventory query has answered.
    await expect(page.getByText('Device name')).toBeVisible({ timeout: 15_000 });
  });

  await test.step('Dashboards page renders', async () => {
    // THE STEP MOST WORTH TAILORING. Which dashboard matters is specific to
    // each deployment, and a dashboard id differs between SL1 systems, so the
    // starter checks the dashboards list -- which every SL1 has -- rather than
    // guessing one. To watch a specific dashboard, go to /dashboards/<id> and
    // assert on a widget title that must be present when it is healthy.
    await page.goto(`${BASE_URL}/dashboards`);
    await expect(page.getByRole('columnheader', { name: 'Visibility' }))
      .toBeVisible({ timeout: 15_000 });
    await expect(loginButton, 'bounced back to the login form').toBeHidden();
  });

  await test.step('Log out', async () => {
    // Measured on the happy path; afterEach covers every other path. Cleared
    // before the request, so a logoff that errors is not retried by cleanup.
    openSession = null;
    // Ending both sessions matters: SL1 counts each against the user's limit.
    const { res, classicLogout } = await logOff(page.request, BASE_URL);
    expect(res.ok(), `logoff answered ${res.status()} ${res.statusText()}`).toBe(true);
    if (classicLogout) await page.goto(classicLogout);

    // Proof the session is really gone: the UI asks for credentials again.
    await page.goto(`${BASE_URL}/ap2`);
    await expect(page.getByRole('textbox', { name: /username/i })).toBeVisible({ timeout: 15_000 });
  });
});
