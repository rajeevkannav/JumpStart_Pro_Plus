import { defineConfig, devices } from "@playwright/test";
import { randomBytes } from "node:crypto";

// Accessibility (axe, WCAG 2.2 AA) and 320px reflow checks for every core
// page. The app runs in the test environment against the test database on
// a spare port; test/e2e/global-setup.ts seeds and signs in the test users.
const port = Number(process.env.E2E_PORT || 3217);
const baseURL = `http://127.0.0.1:${port}`;

// Billing is switched on with random test-mode keys (generated per run, never
// stored) so the billing page renders; nothing ever calls Stripe.
const random = () => randomBytes(12).toString("hex");
const serverEnv = {
  RAILS_ENV: "test",
  STRIPE_PUBLIC_KEY: process.env.STRIPE_PUBLIC_KEY || `pk_test_${random()}`,
  STRIPE_SECRET_KEY: process.env.STRIPE_SECRET_KEY || `sk_test_${random()}`,
  STRIPE_PRICE_PRO_MONTHLY: process.env.STRIPE_PRICE_PRO_MONTHLY || `price_${random()}`,
  STRIPE_PRICE_PRO_YEARLY: process.env.STRIPE_PRICE_PRO_YEARLY || `price_${random()}`,
};

export default defineConfig({
  testDir: "./test/e2e",
  outputDir: "./tmp/e2e/results",
  globalSetup: "./test/e2e/global-setup.ts",
  globalTeardown: "./test/e2e/global-teardown.ts",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: 0,
  workers: process.env.CI ? 2 : undefined,
  timeout: 60_000,
  reporter: process.env.CI ? [["list"], ["html", { open: "never", outputFolder: "tmp/e2e/report" }]] : "list",
  use: {
    baseURL,
    trace: "retain-on-failure",
  },
  projects: [
    {
      name: "chromium",
      use: { ...devices["Desktop Chrome"] },
    },
  ],
  webServer: {
    command:
      "npm run build && npm run build:css && bin/rails db:prepare && " +
      `bin/rails server -p ${port} -b 127.0.0.1 -P tmp/pids/e2e-server.pid`,
    url: `${baseURL}/up`,
    env: serverEnv,
    reuseExistingServer: false,
    timeout: 180_000,
    stdout: "ignore",
    stderr: "pipe",
  },
});
