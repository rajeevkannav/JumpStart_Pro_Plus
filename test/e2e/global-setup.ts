import { chromium, type FullConfig } from "@playwright/test";
import { execFileSync } from "node:child_process";
import { randomBytes } from "node:crypto";
import { mkdirSync, writeFileSync } from "node:fs";
import { STATE_DIR, OWNER_STATE, STAFF_STATE, IDS_FILE } from "./paths";

// Seeds a confirmed owner (with a team account) and a staff user through
// `bin/rails runner -e test`, then signs each in once through the real sign-in
// form and saves the session cookie for the specs. The password is generated
// here, passed through the environment and never written to the repository.
export default async function globalSetup(config: FullConfig) {
  const baseURL = config.projects[0].use.baseURL as string;
  const suffix = randomBytes(6).toString("hex");
  const password = randomBytes(24).toString("base64url");
  const ownerEmail = `e2e-owner-${suffix}@example.com`;
  const staffEmail = `e2e-staff-${suffix}@example.com`;

  execFileSync("bin/rails", ["runner", "-e", "test", "script/e2e_reset.rb"], {
    env: { ...process.env, RAILS_ENV: "test" },
    stdio: "inherit",
  });
  const output = execFileSync("bin/rails", ["runner", "-e", "test", "script/e2e_setup.rb"], {
    env: {
      ...process.env,
      RAILS_ENV: "test",
      E2E_USER_EMAIL: ownerEmail,
      E2E_STAFF_EMAIL: staffEmail,
      E2E_PASSWORD: password,
    },
    encoding: "utf8",
  });
  const ids = JSON.parse(output.trim().split("\n").pop() as string);

  mkdirSync(STATE_DIR, { recursive: true });
  writeFileSync(IDS_FILE, JSON.stringify(ids));

  const browser = await chromium.launch();
  try {
    for (const [email, statePath] of [
      [ownerEmail, OWNER_STATE],
      [staffEmail, STAFF_STATE],
    ]) {
      const context = await browser.newContext({ baseURL });
      const page = await context.newPage();
      await page.goto("/session/new");
      await page.getByLabel("Email address").fill(email);
      await page.getByLabel("Password", { exact: true }).fill(password);
      await page.getByRole("button", { name: "Sign in" }).click();
      await page.waitForURL((url) => !url.pathname.startsWith("/session"));

      // Work in the team account, so team-only pages (invitations) render.
      if (statePath === OWNER_STATE) {
        const response = await page.request.post(`/accounts/${ids.team_id}/switch`, { maxRedirects: 0 });
        if (response.status() >= 400) throw new Error(`Switching to the team account failed: ${response.status()}`);
      }

      await context.storageState({ path: statePath });
      await context.close();
    }
  } finally {
    await browser.close();
  }
}
