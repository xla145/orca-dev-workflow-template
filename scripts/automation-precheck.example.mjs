#!/usr/bin/env node
/**
 * Example zero-token precheck script for Orca scheduled automations.
 * - Exit 0 when upstream items changed since last snapshot (Orca launches the LLM turn).
 * - Exit 1 when nothing changed (Orca skips the LLM turn -> 0 tokens).
 * - Never print secrets, tokens, or cookies to stdout/stderr.
 */

import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const STATE_FILE = path.join(os.homedir(), ".orca", "cache", "example-precheck-fingerprint.json");

async function fetchUpstreamSummary() {
  // Replace with your lightweight read-only API call (e.g., Jira/Teambition/Linear/GitLab)
  // Return an array of minimal deterministic objects: [{ id, updated, status }]
  return [];
}

async function main() {
  const rows = (await fetchUpstreamSummary()).sort((a, b) => String(a.id).localeCompare(String(b.id)));
  const fingerprint = crypto.createHash("sha256").update(JSON.stringify(rows)).digest("hex");

  let prev = null;
  if (fs.existsSync(STATE_FILE)) {
    try {
      prev = JSON.parse(fs.readFileSync(STATE_FILE, "utf8"));
    } catch {
      prev = null;
    }
  }

  if (prev && prev.fingerprint === fingerprint) {
    console.log(`precheck: unchanged (${rows.length} items, fp=${fingerprint.slice(0, 12)}), skip LLM run`);
    process.exit(1);
  }

  fs.mkdirSync(path.dirname(STATE_FILE), { recursive: true });
  fs.writeFileSync(
    STATE_FILE,
    JSON.stringify({ updatedAt: new Date().toISOString(), count: rows.length, fingerprint }, null, 2) + "\n",
    "utf8"
  );
  console.log(`precheck: changed (${rows.length} items, fp=${fingerprint.slice(0, 12)}), proceed`);
  process.exit(0);
}

main().catch((err) => {
  console.error(`precheck error: ${err.message}`);
  process.exit(0);
});
