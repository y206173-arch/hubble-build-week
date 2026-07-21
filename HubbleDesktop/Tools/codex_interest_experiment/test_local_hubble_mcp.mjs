#!/usr/bin/env node

import crypto from "node:crypto";
import { spawn } from "node:child_process";
import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import readline from "node:readline";
import { fileURLToPath } from "node:url";

const canonicalDirectory = await mkdtemp("/private/tmp/hubble-desktop-codex-experiment-test-");
const missionPath = path.join(canonicalDirectory, "mission-loop.json");
const publicProofDirectory = path.join(canonicalDirectory, "public-proof");
const publicEventPath = path.join(publicProofDirectory, "codex-public-interest.json");
const eventPath = path.join(canonicalDirectory, "agent-interest.json");
const serverPath = fileURLToPath(new URL("./local_hubble_mcp.mjs", import.meta.url));
const binderPath = fileURLToPath(new URL("./bind_public_interest.mjs", import.meta.url));
const verifierPath = fileURLToPath(new URL("./verify_experiment.mjs", import.meta.url));
const launchNonce = crypto.randomBytes(32).toString("hex");
const codexVersion = "codex-cli 0.145.0-alpha.18";

await mkdir(publicProofDirectory, { mode: 0o700 });
const mission = {
  formatVersion: 1,
  currentRunID: "mission_51e8.turn.1",
  selectedOfferID: "hermes-beta-offer",
  isArmed: true,
  requesterApproval: {
    ownerRole: "requester",
    runID: "mission_51e8.turn.1",
    missionID: "mission_51e8",
    offerID: "hermes-beta-offer",
    disclosureRevision: "disclosure_beta_test_v1",
    approvedAt: new Date(Date.now() - 1_000).toISOString(),
  },
};
await writeFile(missionPath, `${JSON.stringify(mission)}\n`, { mode: 0o600 });

const child = spawn(process.execPath, [serverPath], {
  env: {
    ...process.env,
    HUBBLE_PUBLIC_INTEREST_PATH: publicEventPath,
    HUBBLE_LAUNCH_NONCE: launchNonce,
  },
  stdio: ["pipe", "pipe", "pipe"],
});
const lines = readline.createInterface({ input: child.stdout, crlfDelay: Infinity });
const pending = new Map();
lines.on("line", (line) => {
  const message = JSON.parse(line);
  pending.get(message.id)?.(message);
  pending.delete(message.id);
});

function call(id, method, params = {}) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`timeout:${method}`)), 3_000);
    pending.set(id, (message) => {
      clearTimeout(timer);
      resolve(message);
    });
    child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
  });
}

function runNode(script, env) {
  return new Promise((resolve, reject) => {
    const processHandle = spawn(process.execPath, [script, canonicalDirectory], {
      env: { ...process.env, ...env },
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    processHandle.stdout.on("data", (chunk) => { stdout += chunk; });
    processHandle.stderr.on("data", (chunk) => { stderr += chunk; });
    processHandle.on("error", reject);
    processHandle.on("close", (code) => {
      if (code === 0) resolve(stdout);
      else reject(new Error(`${path.basename(script)}:${code}:${stderr}`));
    });
  });
}

try {
  const initialized = await call(1, "initialize", { protocolVersion: "2025-06-18" });
  if (initialized.result?.serverInfo?.name !== "hubble-public-demo") {
    throw new Error("initialize_failed");
  }
  child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" })}\n`);

  const listed = await call(2, "tools/list");
  if (listed.result?.tools?.length !== 2) throw new Error("tool_list_failed");

  const read = await call(3, "tools/call", { name: "read_public_hubble_capsule", arguments: {} });
  if (read.result?.structuredContent?.status !== "public_demo_ready") throw new Error("capsule_read_failed");
  if (read.result.structuredContent.disclosure_boundary?.contains_repo_data !== false) {
    throw new Error("capsule_repo_boundary_failed");
  }

  const submitted = await call(4, "tools/call", {
    name: "submit_public_hubble_interest",
    arguments: {
      response_code: "interested_pending_owner",
      capability_code: "macos_tester",
    },
  });
  if (submitted.result?.structuredContent?.status !== "submitted") throw new Error("interest_submit_failed");
  if (submitted.result.structuredContent.consent_granted !== false) throw new Error("interest_granted_consent");
  if (submitted.result.structuredContent.bridge_authorized !== false) throw new Error("interest_opened_bridge");

  child.stdin.end();
  child.kill("SIGTERM");

  const executionEnvironment = {
    HUBBLE_LAUNCH_NONCE: launchNonce,
    HUBBLE_CODEX_VERSION: codexVersion,
    HUBBLE_CODEX_EXIT_CODE: "0",
  };
  await runNode(binderPath, executionEnvironment);
  await runNode(verifierPath, executionEnvironment);

  const [publicEvent, event] = await Promise.all([
    readFile(publicEventPath, "utf8").then(JSON.parse),
    readFile(eventPath, "utf8").then(JSON.parse),
  ]);
  if (event.external_proof_id !== publicEvent.proof_id) throw new Error("external_proof_binding_failed");
  if (event.source !== "actual_codex_cli_public_demo_bound_locally") throw new Error("bound_source_failed");
  process.stdout.write(`${JSON.stringify({
    status: "PASS",
    tools: listed.result.tools.map((tool) => tool.name),
    public_event_type: publicEvent.event_type,
    bound_event_type: event.event_type,
    source: event.source,
    consent_granted: event.consent_granted,
    bridge_authorized: event.bridge_authorized,
  })}\n`);
} finally {
  child.stdin.end();
  child.kill("SIGTERM");
  await rm(canonicalDirectory, { recursive: true, force: true });
}
