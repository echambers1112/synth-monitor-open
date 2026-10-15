/**
 * Skylar One Edge -- front-door availability of an SL1 (unauthenticated)
 *
 * Works against any SL1 with no account and no credentials: it measures
 * everything that can be measured without a session. That covers the outages
 * that actually happen at the edge:
 *
 *   - the served certificate chain is incomplete -> "Serves a complete
 *     or untrusted                                   certificate chain" fails
 *                                                    (soft, see below)
 *   - the box or its web server is down           -> "Origin responds" fails
 *   - the TLS certificate is expiring or expired  -> "Certificate is valid"
 *                                                    fails (and warns 14 days
 *                                                    ahead of expiry)
 *   - the web server is up but the SL1 UI is not  -> "Reaches the SL1 login
 *                                                    page" fails
 *
 * What it cannot see: anything behind the login. A green result here means
 * the front door works, not that SL1 is healthy -- pair it with the Skylar One
 * Journey spec for that.
 *
 * Configuration comes from the environment, delivered only because this test
 * declares it in its env_scope:
 *
 *   SL1_URL                base URL of the SL1 UI, e.g. https://sl1.example.com
 *   SL1_ALLOW_SELF_SIGNED  optional; "true" accepts a SELF-SIGNED certificate
 *                          (e.g. a lab or appliance SL1) -- see the first step.
 *                          An incomplete chain still fails. Declare it in
 *                          env_scope alongside SL1_URL to use it.
 */
import { test, expect } from '../../src/fixtures/http-errors.js';
import { connect } from 'node:tls';

/** Warn this far ahead of certificate expiry, in days. */
const CERT_EXPIRY_WARNING_DAYS = 14;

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

interface ChainResult {
  verified: boolean;
  depth: number;
  error?: string;
}

/**
 * Read the served chain directly, bypassing the browser's intermediate cache
 * and AIA fetch.
 *
 * Browsers hide an incomplete chain: they cache intermediates from other sites
 * and can fetch a missing one, so a human sees a padlock. Everything without
 * that cache -- curl, a fresh container, Java clients, SL1 collectors -- gets a
 * hard TLS failure. That is why this is checked explicitly rather than left to
 * surface as an opaque "unable to verify the first certificate" in later steps.
 *
 * The socket is opened with rejectUnauthorized: false so the walk can still
 * count what was served; Node then records its verdict -- chain AND hostname --
 * in `authorized`/`authorizationError` instead of refusing the connection.
 */
async function inspectChain(url: string): Promise<ChainResult> {
  const hostname = new URL(url).hostname;
  const port = Number(new URL(url).port) || 443;
  return new Promise((resolve) => {
    const socket = connect(
      { host: hostname, port, servername: hostname, rejectUnauthorized: false, timeout: 15_000 },
      () => {
        let depth = 0;
        let cert = socket.getPeerCertificate(true) as unknown as Record<string, unknown> | null;
        const seen = new Set<string>();
        // Walk issuerCertificate upward; it self-references at the top of the chain.
        while (cert && typeof cert.fingerprint === 'string' && !seen.has(cert.fingerprint)) {
          seen.add(cert.fingerprint);
          depth += 1;
          cert = (cert.issuerCertificate as Record<string, unknown> | undefined) ?? null;
        }
        // Typed as Error, but at runtime Node stores the OpenSSL code string
        // (e.g. UNABLE_TO_VERIFY_LEAF_SIGNATURE, ERR_TLS_CERT_ALTNAME_INVALID).
        const error = socket.authorized ? undefined : String(socket.authorizationError ?? 'unverified');
        resolve({ verified: socket.authorized, depth, error });
        socket.end();
      },
    );
    socket.on('timeout', () => { socket.destroy(); resolve({ verified: false, depth: 0, error: 'TLS handshake timed out' }); });
    socket.on('error', (e: Error) => resolve({ verified: false, depth: 0, error: e.message }));
  });
}

/**
 * OpenSSL verdicts that mean "deliberately self-signed" rather than "broken":
 * a self-signed leaf, or a chain ending in a private root. Deliberately NOT
 * here: UNABLE_TO_VERIFY_LEAF_SIGNATURE / UNABLE_TO_GET_ISSUER_CERT_LOCALLY,
 * which is a missing intermediate -- the defect this step exists to catch.
 */
const SELF_SIGNED_VERDICTS = ['DEPTH_ZERO_SELF_SIGNED_CERT', 'SELF_SIGNED_CERT_IN_CHAIN'];

/** Read lazily, like SL1_URL. Only the exact string "true" opts in. */
function selfSignedAllowed(): boolean {
  return process.env.SL1_ALLOW_SELF_SIGNED === 'true';
}

/** One walk per run, shared by the fixture below and the first step. */
let chain: Promise<ChainResult> | undefined;
function servedChain(): Promise<ChainResult> {
  chain ??= inspectChain(baseUrl());
  return chain;
}

/**
 * Browser steps tolerate certificate errors only when the chain walk found one,
 * and that finding is reported as a failure in its own step.
 *
 * page.goto() has no per-call ignoreHTTPSErrors, so this has to be decided at
 * context level, before the page exists. Deriving it from the walk -- rather
 * than hard-coding it -- means a box with a sound chain is checked strictly,
 * and a box with a broken one still reports whether its origin, certificate
 * expiry and login page are up, instead of turning one known TLS problem into
 * four unknowns on every run.
 */
test.use({
  ignoreHTTPSErrors: async ({}, use) => {
    await use(!(await servedChain()).verified);
  },
});

test('Skylar One Edge', async ({ page, request }) => {
  const base = baseUrl();
  const tolerateTls = !(await servedChain()).verified;

  await test.step('Serves a complete certificate chain', async () => {
    const result = await servedChain();
    // Soft: an incomplete chain, a private CA or a self-signed certificate is a
    // real finding that must be reported, but it is not an outage of the
    // front door. A hard assertion would stop the test here and hide whether
    // the origin, the certificate and the login page are actually up.
    //
    // A deployment that deliberately uses a private CA can make this pass by
    // giving the monitor that CA through NODE_EXTRA_CA_CERTS.
    //
    // A deliberately SELF-SIGNED SL1 (a lab or an appliance with its default
    // certificate) opts in with SL1_ALLOW_SELF_SIGNED=true. Without it the
    // step is red on every run, and a permanent event teaches people to ignore
    // it. The allowance is narrow: only a self-signed verdict passes, an
    // incomplete chain still fails, expiry is still checked by the next step,
    // and the run records that the allowance was used.
    if (!result.verified && selfSignedAllowed() && SELF_SIGNED_VERDICTS.includes(result.error ?? '')) {
      test.info().annotations.push({
        type: 'tls',
        description: `Self-signed certificate accepted (SL1_ALLOW_SELF_SIGNED=true): ${result.error}`,
      });
      return;
    }
    expect.soft(
      result.verified,
      `TLS chain does not verify (${result.error ?? 'unknown'}); the server sent ` +
      `${result.depth} certificate(s). If an intermediate is missing, serve the full ` +
      `chain (e.g. nginx ssl_certificate -> fullchain.pem). Browsers mask this via ` +
      `cached intermediates and AIA fetch; curl, containers and SL1 collectors do not.`,
    ).toBe(true);
  });

  await test.step('Origin responds', async () => {
    // A bare request, no redirect following: this isolates "is the web server
    // answering at all" from "does the UI load", so a failure names the layer
    // that broke. SL1 answers / with a redirect to its UI; any non-error
    // status is a live origin.
    const res = await request.get(`${base}/`, { maxRedirects: 0, ignoreHTTPSErrors: tolerateTls });
    expect(res.status(), `origin answered ${res.status()} ${res.statusText()}`).toBeLessThan(400);
  });

  await test.step('Certificate is valid', async () => {
    // securityDetails() comes from the browser's own TLS handshake, so this
    // measures the certificate a real visitor is served.
    const response = await page.goto(`${base}/`, { waitUntil: 'commit' });
    expect(response, 'no response object -- TLS handshake likely failed').not.toBeNull();

    const security = await response!.securityDetails();
    expect(security, 'no TLS security details -- connection was not HTTPS').not.toBeNull();

    // Playwright reports validTo in seconds since epoch.
    const expiresAt = new Date(security!.validTo! * 1000);
    const daysRemaining = (expiresAt.getTime() - Date.now()) / 86_400_000;

    expect(
      daysRemaining,
      `certificate for ${security!.subjectName} expires ${expiresAt.toISOString()} ` +
      `(${Math.floor(daysRemaining)} days) -- renew it before it lapses`,
    ).toBeGreaterThan(CERT_EXPIRY_WARNING_DAYS);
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
