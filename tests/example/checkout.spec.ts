/**
 * Example multi-step checkout transaction test.
 *
 * This uses page.setContent() to create a self-contained demo that exercises
 * the test.step() → SQLiteReporter pipeline. Replace with real site navigation
 * when configuring for production use.
 */
import { test, expect } from '../../src/fixtures/http-errors.js';

test('Checkout Transaction', async ({ page }) => {

  await test.step('Login', async () => {
    await page.setContent(`
      <h1>Welcome</h1>
      <form>
        <label for="email">Email</label>
        <input id="email" type="email" />
        <label for="password">Password</label>
        <input id="password" type="password" />
        <button type="button">Sign in</button>
      </form>
    `);
    await page.getByLabel('Email').fill('user@example.com');
    await page.getByLabel('Password').fill('password123');
    await page.getByRole('button', { name: 'Sign in' }).click();
    await expect(page.getByText('Welcome')).toBeVisible();
  });

  await test.step('Navigate to inventory', async () => {
    await page.setContent(`
      <h1>Products</h1>
      <div class="product-card">
        <span>Widget A - $29.99</span>
        <button>Add to Cart</button>
      </div>
      <div class="product-card">
        <span>Widget B - $49.99</span>
        <button>Add to Cart</button>
      </div>
    `);
    await expect(page.getByRole('heading', { name: 'Products' })).toBeVisible();
  });

  await test.step('Add item to cart', async () => {
    await page.locator('.product-card').first()
      .getByRole('button', { name: 'Add to Cart' }).click();
    // Simulate the button updating after click
    await page.locator('.product-card').first().evaluate(el => {
      el.querySelector('button')!.textContent = 'Added';
    });
    await expect(page.locator('.product-card').first().getByText('Added')).toBeVisible();
  });

  await test.step('Checkout', async () => {
    await page.setContent(`
      <h1>Checkout</h1>
      <div class="subtotal">$29.99</div>
      <div class="tax">$2.40</div>
      <div class="total">$32.39</div>
      <button>Place Order</button>
      <button>Cancel Order</button>
    `);
    await expect(page.getByRole('heading', { name: 'Checkout' })).toBeVisible();
  });

  await test.step('Verify sales tax', async () => {
    const subtotal = parseFloat(
      (await page.locator('.subtotal').textContent())!.replace('$', '')
    );
    const tax = parseFloat(
      (await page.locator('.tax').textContent())!.replace('$', '')
    );
    const total = parseFloat(
      (await page.locator('.total').textContent())!.replace('$', '')
    );
    expect(total).toBeCloseTo(subtotal + tax, 2);
  });

  await test.step('Cleanup', async () => {
    await page.getByRole('button', { name: 'Cancel Order' }).click();
  });
});
