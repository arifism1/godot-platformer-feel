import { test } from '@playwright/test';

// Review screenshots for milestones; runs only when REVIEW_DIR is set.
const DIR = process.env.REVIEW_DIR;
const PREFIX = process.env.REVIEW_PREFIX ?? 'm2';
test.skip(!DIR, 'set REVIEW_DIR to capture review screenshots');

test('loading screen', async ({ page }) => {
  await page.route('**/*.wasm', async (route) => {
    await new Promise((r) => setTimeout(r, 2500));
    await route.continue();
  });
  await page.goto('/');
  await page.waitForTimeout(1200);
  await page.screenshot({ path: `${DIR}/${PREFIX}-loading.png` });
});

test('world map', async ({ page }) => {
  await page.goto('/');
  await page.waitForFunction(() => (window as any).__game?.scene === 'title', null, { timeout: 30_000 });
  await page.keyboard.press('Enter');
  await page.waitForFunction(() => (window as any).__game?.scene === 'level_select', null, { timeout: 30_000 });
  await page.waitForTimeout(800);
  await page.screenshot({ path: `${DIR}/${PREFIX}-world-map.png` });
});

for (const [name, level, wait] of [['world1-vertical', 1, 2600], ['world2-desert', 6, 4300]] as const) {
  test(name, async ({ page }) => {
    await page.goto(`/#demo=${level}`);
    await page.waitForFunction(() => (window as any).__game?.scene === 'play', null, { timeout: 30_000 });
    await page.waitForTimeout(wait);
    await page.screenshot({ path: `${DIR}/${PREFIX}-${name}.png` });
  });
}

test.describe('touch', () => {
  test.use({ hasTouch: true, isMobile: true, viewport: { width: 960, height: 540 } });
  test('touch controls on a phone-sized screen', async ({ page }) => {
    await page.goto('/#demo=0');
    await page.waitForFunction(() => (window as any).__game?.scene === 'play', null, { timeout: 30_000 });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: `${DIR}/${PREFIX}-touch.png` });
  });
});

test.describe('touch, small embed', () => {
  test.use({ hasTouch: true, isMobile: true, viewport: { width: 568, height: 320 } });
  test('touch controls in a small phone-landscape embed', async ({ page }) => {
    await page.goto('/#demo=6');
    await page.waitForFunction(() => (window as any).__game?.scene === 'play', null, { timeout: 30_000 });
    await page.waitForTimeout(2500);
    await page.screenshot({ path: `${DIR}/${PREFIX}-touch-small.png` });
  });
});

test('attract mode opens on the desert saws', async ({ page }) => {
  await page.goto('/#attract');
  await page.waitForFunction(() => (window as any).__game?.scene === 'play', null, { timeout: 30_000 });
  await page.waitForTimeout(5000);
  await page.screenshot({ path: `${DIR}/${PREFIX}-attract.png` });
});
