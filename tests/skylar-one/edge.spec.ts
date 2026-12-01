/**
 * Skylar One Edge -- front-door availability of an SL1 (unauthenticated)
 *
 * Works against any SL1 with no account and no credentials: it measures
 * everything that can be measured without a session. That covers the outages
 * that actually happen at the edge:
 *
 *   - the box or its web server is down           -> "Origin responds" fails
 *   - the web server is up but the SL1 UI is not  -> "Reaches the SL1 login
 *                                                    page" fails
 *
 * Its certificate is not this test's job. The page it loads is a host this
 * test reaches, so the monitor's endpoint checks watch that certificate (chain,
 * expiry, name) and its DNS on their own schedule, beside this test, and raise
 * their own Skylar One events without failing it or spending its SLO budget.
 * A lab SL1 with a self-signed certificate is accepted on its endpoint page,
 * or its private CA is added there, once.
 *
 * What it cannot see: anything behind the login. A green result here means
 * the front door works, not that SL1 is healthy -- pair it with the Skylar One
 * Journey spec for that.
 *
 * Configuration comes from the environment, delivered only because this test
 * declares it in its env_scope:
 *
 *   SL1_URL                base URL of the SL1 UI, e.g. https://sl1.example.com
 */
import { test, expect } from '../../src/fixtures/http-errors.js';
import { connect } from 'node:tls';

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Required env var ${name} is not set.`);
  return value;
}

/**
 * Read lazily, not at module load: `playwright test --list` imports this file,
 * and a missing variable should fail the run, not the listing.
 */
function baseUrl(): string {
  return requireEnv('SL1_URL').replace(/\/+$/, '');
}

/**
 * Whether the served chain verifies, read directly rather than through the
 * browser's intermediate cache and AIA fetch, which hide an incomplete chain.
 *
 * The socket is opened with rejectUnauthorized: false so the handshake
 * completes either way; Node then records its verdict -- chain AND hostname --
 * in `authorized` instead of refusing the connection.
 */
async function chainVerifies(url: string): Promise<boolean> {
  const hostname = new URL(url).hostname;
  const port = Number(new URL(url).port) || 443;
  return new Promise((resolve) => {
    const socket = connect(
      { host: hostname, port, servername: hostname, rejectUnauthorized: false, timeout: 15_000 },
      () => {
        resolve(socket.authorized);
        socket.end();
      },
    );
    socket.on('timeout', () => { socket.destroy(); resolve(false); });
    socket.on('error', () => resolve(false));
  });
}

/** One handshake per run, shared by the fixture below and the request step. */
let chain: Promise<boolean> | undefined;
function servedChainVerifies(): Promise<boolean> {
  chain ??= chainVerifies(baseUrl());
  return chain;
}

/**
 * Browser steps tolerate certificate errors only when the served chain does
 * not verify; the endpoint checks report that finding.
 *
 * page.goto() has no per-call ignoreHTTPSErrors, so this has to be decided at
 * context level, before the page exists. Deriving it from the handshake --
 * rather than hard-coding it -- means a box with a sound chain is checked
 * strictly, and a box with a broken one still reports whether its origin and
 * login page are up, instead of turning one known TLS problem into an outage
 * on every run.
 */
test.use({
  ignoreHTTPSErrors: async ({}, use) => {
    await use(!(await servedChainVerifies()));
  },
});

test('Skylar One Edge', async ({ page, request }) => {
  const base = baseUrl();
  const tolerateTls = !(await servedChainVerifies());

  await test.step('Origin responds', async () => {
    // A bare request, no redirect following: this isolates "is the web server
    // answering at all" from "does the UI load", so a failure names the layer
    // that broke. SL1 answers / with a redirect to its UI; any non-error
    // status is a live origin.
    const res = await request.get(`${base}/`, { maxRedirects: 0, ignoreHTTPSErrors: tolerateTls });
    expect(res.status(), `origin answered ${res.status()} ${res.statusText()}`).toBeLessThan(400);
  });

  await test.step('Reaches the SL1 login page', async () => {
    // Follow the redirects from the base URL the way a user's browser does,
    // and require the login form to actually render. The SL1 UI is a
    // single-page app, so a 200 alone proves only that a static shell was
    // served; the login control appearing proves the app loaded and booted.
    //
    // Either login control counts. An SL1 with local accounts renders a
    // username/password form with "Log In"; an SL1 whose sign-in is delegated
    // to SAML renders only a "Single Sign On" button (verified on a live
    // 12.5 system). This spec is for any SL1, so it does not care which --
    // and it deliberately stops here rather than following SSO to an identity
    // provider it knows nothing about.
    await page.goto(`${base}/`, { waitUntil: 'domcontentloaded', timeout: 30_000 });

    await expect(
      page.getByRole('button', { name: /^(log in|single sign on)$/i }),
      'the SL1 login page did not render a "Log In" or "Single Sign On" control',
    ).toBeVisible({ timeout: 20_000 });
  });
});
