import { join } from "node:path";

// Signed-in browser state and seeded ids live under tmp/ (git-ignored).
export const STATE_DIR = join(__dirname, "..", "..", "tmp", "e2e");
export const OWNER_STATE = join(STATE_DIR, "owner.json");
export const STAFF_STATE = join(STATE_DIR, "staff.json");
export const IDS_FILE = join(STATE_DIR, "ids.json");
