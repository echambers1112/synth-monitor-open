/**
 * Skylar One Login Page -- the simplest useful check: does the SL1 sign-in page load?
 *
 * NO ACCOUNT NEEDED. This test never signs in. It opens your Skylar One's
 * address in a real browser and passes when the sign-in control appears:
 * "Log In" on an SL1 with local accounts, or "Single Sign On" on an SL1 whose
 * sign-in goes through an identity provider. Either one proves the web server
 * answered and the SL1 user interface actually started.
 *
 * It is also the TEMPLATE for your first test of your own application. To copy
 * it, keep the file one folder below tests/ (so the import line below still
 * works), then change three things:
 *
 *   1. the name in test('...') -- register the test under exactly this name
 *   2. the address it opens
 *   3. what it expects to see
 *
 * Configuration comes from the environment, delivered only because this test
 * declares it in its env_scope:
 *
 *   SL1_URL   base URL of the SL1 UI, e.g. https://sl1.example.com
 */
import { test, expect } from '../../src/fixtures/http-errors.js';

function requireEnv(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`Required env var ${name} is not set.`);
  return value;
}

test('Skylar One Login Page', async ({ page }) => {
  // Read inside the test, not at the top of the file: `playwright test --list`
  // loads this file, and a missing variable should fail the run, not the listing.
  const BASE_URL = requireEnv('SL1_URL').replace(/\/+$/, '');

  await test.step('Sign-in page is shown', async () => {
    await page.goto(`${BASE_URL}/`, { waitUntil: 'domcontentloaded', timeout: 30_000 });

    await expect(
      page.getByRole('button', { name: /^(log in|single sign on)$/i }),
      'the SL1 sign-in page did not show a "Log In" or "Single Sign On" button',
    ).toBeVisible({ timeout: 20_000 });
  });
});
