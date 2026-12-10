import { test, expect } from '@playwright/test';

test('web build boots: canvas, frames advance, no page errors', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto('/');
  await expect(page.locator('canvas')).toBeVisible({ timeout: 20_000 });
  await page.waitForFunction(() => (window as any).__game?.frames > 30, null, { timeout: 20_000 });
  const first = await page.evaluate(() => (window as any).__game.frames);
  await page.waitForTimeout(500);
  const later = await page.evaluate(() => (window as any).__game.frames);
  expect(later).toBeGreaterThan(first);
  await page.waitForTimeout(1500);
  await page.screenshot({ path: 'docs/screenshot.png' });
  expect(errors).toEqual([]);
});
