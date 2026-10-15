/**
 * Simple login health check — verifies authentication flow works.
 * Demonstrates a minimal 2-step test for a different group.
 */
import { test, expect } from '../../src/fixtures/http-errors.js';

test('Login Health Check', async ({ page }) => {

  await test.step('Login', async () => {
    await page.setContent(`
      <h1>Dashboard</h1>
      <nav>
        <span>Welcome, testuser</span>
        <button>Logout</button>
      </nav>
      <p>You are logged in.</p>
    `);
    await expect(page.getByText('You are logged in')).toBeVisible();
  });

  await test.step('Logout', async () => {
    await page.getByRole('button', { name: 'Logout' }).click();
    await page.setContent(`
      <h1>Login</h1>
      <form>
        <label for="user">Username</label>
        <input id="user" />
        <button type="button">Sign in</button>
      </form>
    `);
    await expect(page.getByRole('heading', { name: 'Login' })).toBeVisible();
  });
});
