import { execFileSync } from "node:child_process";

// Empties the test database again, so nothing seeded for the specs is left
// for Minitest (fixtures only replace the tables they cover).
export default async function globalTeardown() {
  execFileSync("bin/rails", ["runner", "-e", "test", "script/e2e_reset.rb"], {
    env: { ...process.env, RAILS_ENV: "test" },
    stdio: "inherit",
  });
}
