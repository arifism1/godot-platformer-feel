import { defineConfig } from '@playwright/test';

export default defineConfig({
  testDir: 'e2e',
  timeout: 60_000,
  use: { baseURL: 'http://localhost:4173', viewport: { width: 960, height: 540 } },
  webServer: { command: 'node e2e/serve.mjs', port: 4173, reuseExistingServer: false },
  reporter: 'list',
});
