import { test, expect, type Page } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";
import { readFileSync } from "node:fs";
import { OWNER_STATE, STAFF_STATE, IDS_FILE } from "./paths";

// Every core page, signed out and signed in (staff pages as staff), at
// 1280px and 320px wide (320px CSS = 1280px at 400% zoom, WCAG 1.4.10):
//   - zero axe violations for WCAG 2.0/2.1/2.2 A and AA rules
//   - no horizontal overflow (scrollWidth <= innerWidth)
// No axe rule is disabled and no page is skipped.
const WCAG_TAGS = ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"];
const WIDTHS = [1280, 320];

type Ids = { team_id: number; member_id: number; owner_id: number };
const ids = (): Ids => JSON.parse(readFileSync(IDS_FILE, "utf8"));

const PUBLIC_PAGES: Record<string, string> = {
  home: "/",
  "sign in": "/session/new",
  "sign up": "/registration/new",
  "password reset": "/passwords/new",
  "API docs": "/docs/api",
};

const SIGNED_IN_PAGES: Record<string, (ids: Ids) => string> = {
  account: () => "/account",
  accounts: () => "/accounts",
  "new account": () => "/accounts/new",
  "edit account": ({ team_id }) => `/accounts/${team_id}/edit`,
  members: () => "/account/members",
  invitations: () => "/account/invitations",
  "new invitation": () => "/account/invitations/new",
  billing: ({ team_id }) => `/accounts/${team_id}/billing`,
  notifications: () => "/notifications",
  "What's New": () => "/whats_new",
  "settings: sessions": () => "/settings/sessions",
  "settings: notifications": () => "/settings/notifications",
  "settings: two-factor": () => "/settings/two_factor",
  "settings: connected accounts": () => "/settings/connected_accounts",
  "settings: API tokens": () => "/settings/api_tokens",
  // Needs sudo, so this checks the password confirmation page it leads to.
  "settings: delete account": () => "/settings/account/delete",
};

const STAFF_PAGES: Record<string, (ids: Ids) => string> = {
  "staff dashboard": () => "/staff",
  "staff announcements": () => "/staff/announcements",
  "staff new announcement": () => "/staff/announcements/new",
  "staff users": () => "/staff/users",
  "staff user": ({ owner_id }) => `/staff/users/${owner_id}`,
  "staff audit log": () => "/staff/audit",
  "staff configuration": () => "/staff/config",
  "staff jobs": () => "/staff/jobs",
};

async function checkPage(page: Page, path: string, width: number) {
  await page.setViewportSize({ width, height: 900 });
  const response = await page.goto(path);
  expect(response?.status(), `${path} should load`).toBeLessThan(400);
  await page.waitForLoadState("networkidle");

  const results = await new AxeBuilder({ page }).withTags(WCAG_TAGS).analyze();
  const violations = results.violations.map((violation) => ({
    rule: violation.id,
    help: violation.help,
    nodes: violation.nodes.map((node) => node.target.join(" ")),
  }));
  expect(violations, `axe violations on ${path} at ${width}px`).toEqual([]);

  const overflow = await page.evaluate(() => {
    const viewport = window.innerWidth;
    const offenders = Array.from(document.querySelectorAll<HTMLElement>("body *"))
      .filter((el) => el.getBoundingClientRect().right > viewport + 0.5)
      .slice(0, 5)
      .map((el) => `${el.tagName.toLowerCase()}${el.id ? `#${el.id}` : ""}.${el.className}`);
    return { scrollWidth: document.documentElement.scrollWidth, innerWidth: viewport, offenders };
  });
  expect(overflow.scrollWidth, `horizontal overflow on ${path} at ${width}px: ${overflow.offenders.join(", ")}`)
    .toBeLessThanOrEqual(overflow.innerWidth);
}

test.describe("signed out", () => {
  for (const [name, path] of Object.entries(PUBLIC_PAGES)) {
    for (const width of WIDTHS) {
      test(`${name} at ${width}px`, async ({ page }) => {
        await checkPage(page, path, width);
      });
    }
  }
});

test.describe("signed in", () => {
  test.use({ storageState: OWNER_STATE });

  for (const [name, path] of Object.entries(SIGNED_IN_PAGES)) {
    for (const width of WIDTHS) {
      test(`${name} at ${width}px`, async ({ page }) => {
        await checkPage(page, path(ids()), width);
      });
    }
  }
});

test.describe("staff", () => {
  test.use({ storageState: STAFF_STATE });

  for (const [name, path] of Object.entries(STAFF_PAGES)) {
    for (const width of WIDTHS) {
      test(`${name} at ${width}px`, async ({ page }) => {
        await checkPage(page, path(ids()), width);
      });
    }
  }
});
