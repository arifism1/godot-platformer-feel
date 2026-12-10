import { test, expect, Page } from '@playwright/test';

// Set REVIEW_DIR to also save review screenshots (title, gameplay, level complete).
const REVIEW_DIR = process.env.REVIEW_DIR;
const game = (page: Page) => page.evaluate(() => (window as any).__game);
const waitScene = (page: Page, scene: string) =>
  page.waitForFunction((s) => (window as any).__game?.scene === s, scene, { timeout: 30_000 });

test('boots to the title, starts level 1-1 from the menus, no page errors', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto('/');
  await expect(page.locator('canvas')).toBeVisible({ timeout: 20_000 });
  await waitScene(page, 'title');
  await page.waitForTimeout(800);
  if (REVIEW_DIR) await page.screenshot({ path: `${REVIEW_DIR}/m1-title.png` });
  await page.keyboard.press('Enter');
  await waitScene(page, 'level_select');
  await page.waitForTimeout(500);
  await page.keyboard.press('Enter');
  await waitScene(page, 'play');
  const first = (await game(page)).frames;
  await page.keyboard.down('ArrowRight');
  await page.waitForTimeout(900);
  await page.keyboard.down('Space');
  await page.waitForTimeout(250);
  if (REVIEW_DIR) await page.screenshot({ path: `${REVIEW_DIR}/m1-gameplay.png` });
  await page.keyboard.up('Space');
  await page.keyboard.up('ArrowRight');
  expect((await game(page)).frames).toBeGreaterThan(first);
  expect(errors).toEqual([]);
});

test('level complete screen after the solver demo run of 1-1', async ({ page }) => {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.goto('/#complete');
  await page.waitForFunction(() => (window as any).__game?.complete === true, null, { timeout: 45_000 });
  await page.waitForTimeout(600);
  if (REVIEW_DIR) await page.screenshot({ path: `${REVIEW_DIR}/m1-complete.png` });
  expect(errors).toEqual([]);
});
