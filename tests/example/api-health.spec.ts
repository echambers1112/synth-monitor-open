/**
 * API health check: a monitoring test that calls an HTTP API and opens no
 * browser. It calls this monitor's own health endpoint, so it needs no
 * credentials and runs on every install, in every role.
 *
 * Add it on the monitor through Tests > Add a test, starting from this file;
 * it declares no values. For writing your own API tests (tokens, chaining one
 * call into the next, what is recorded), see the manual, chapter 5, "API tests".
 *
 * The address assumes the monitor listens on 127.0.0.1 port 8000: PORT is
 * 8000 and HOST is unset or 0.0.0.0, as in every shipped compose file. If your
 * deployment changes either, change the address below to match.
 */
import { test, expect } from '@synth/fixtures/http-errors.js';

const base = 'http://127.0.0.1:8000';

test('API Health', async ({ request }) => {
  let body: unknown;

  await test.step('Health endpoint answers', async () => {
    const response = await request.get(`${base}/api/health`);
    expect(response.status()).toBe(200);
    body = await response.json();
  });

  await test.step('Reports ok', async () => {
    expect(body).toMatchObject({ status: 'ok' });
  });
});
