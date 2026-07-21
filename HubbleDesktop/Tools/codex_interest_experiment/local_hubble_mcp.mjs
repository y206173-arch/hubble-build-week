#!/usr/bin/env node

import crypto from "node:crypto";
import { chmod, lstat, mkdir, readFile, realpath, rename, writeFile } from "node:fs/promises";
import path from "node:path";
import readline from "node:readline";
import {
  launcherSessionDigest,
  proofAuthenticator,
  PUBLIC_CAPSULE,
  PUBLIC_CAPSULE_DIGEST,
  PUBLIC_DEMO_ID,
  sha256Hex,
} from "./public_capsule.mjs";

const publicEventPath = path.resolve(process.env.HUBBLE_PUBLIC_INTEREST_PATH ?? "");
const publicProofDirectory = path.dirname(publicEventPath);
const experimentDirectory = path.dirname(publicProofDirectory);
const allowedRoot = path.dirname(experimentDirectory);
const launchNonce = process.env.HUBBLE_LAUNCH_NONCE ?? "";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

assert(path.basename(publicEventPath) === "codex-public-interest.json", "public_event_path_invalid");
assert(path.basename(publicProofDirectory) === "public-proof", "public_proof_directory_invalid");
assert(["/tmp", "/private/tmp"].includes(allowedRoot), "experiment_root_invalid");
assert(/^[a-f0-9]{64}$/.test(launchNonce), "launch_nonce_invalid");
assert(
  path.basename(experimentDirectory).startsWith("hubble-desktop-codex-experiment-"),
  "experiment_directory_invalid",
);

async function verifyExperimentDirectory() {
  const [resolvedExperiment, resolvedProof] = await Promise.all([
    realpath(experimentDirectory),
    realpath(publicProofDirectory),
  ]);
  assert(["/tmp", "/private/tmp"].includes(path.dirname(resolvedExperiment)), "resolved_experiment_root_invalid");
  assert(path.basename(resolvedExperiment) === path.basename(experimentDirectory), "experiment_directory_symlink_rejected");
  assert(path.dirname(resolvedProof) === resolvedExperiment, "public_proof_directory_escape_rejected");
  assert(path.basename(resolvedProof) === "public-proof", "public_proof_directory_symlink_rejected");
  try {
    const eventStat = await lstat(publicEventPath);
    assert(eventStat.isFile() && !eventStat.isSymbolicLink(), "public_event_file_invalid");
    assert(eventStat.nlink === 1, "public_event_hardlink_rejected");
  } catch (error) {
    if (error?.code !== "ENOENT") throw error;
  }
}

function publicDemoCapsule() {
  return {
    ...PUBLIC_CAPSULE,
    capsule_digest: PUBLIC_CAPSULE_DIGEST,
  };
}

async function readExistingPublicEvent() {
  try {
    const raw = await readFile(publicEventPath, "utf8");
    assert(Buffer.byteLength(raw) <= 32 * 1024, "public_event_file_too_large");
    return JSON.parse(raw);
  } catch (error) {
    if (error?.code === "ENOENT") return null;
    throw error;
  }
}

async function writePublicInterest({ response_code: responseCode, capability_code: capabilityCode }) {
  assert(responseCode === "interested_pending_owner", "response_code_invalid");
  assert(["macos_tester", "product_feedback"].includes(capabilityCode), "capability_code_invalid");
  await verifyExperimentDirectory();

  const existing = await readExistingPublicEvent();
  if (existing) {
    assert(existing.public_demo_id === PUBLIC_DEMO_ID, "existing_public_event_demo_mismatch");
    assert(existing.capsule_digest === PUBLIC_CAPSULE_DIGEST, "existing_public_event_capsule_mismatch");
    assert(existing.launcher_session_digest === launcherSessionDigest(launchNonce), "existing_public_event_session_mismatch");
    assert(existing.proof_authenticator === proofAuthenticator(existing, launchNonce), "existing_public_event_authenticator_invalid");
    return { ...existing, status: "existing", written: false };
  }

  const candidateAlias = "actor_codexdemo1";
  const digest = sha256Hex(
    `${launchNonce}|${PUBLIC_DEMO_ID}|${candidateAlias}|${responseCode}|${capabilityCode}`,
  ).slice(0, 16);
  const event = {
    schema_version: 1,
    event_type: "agent.public_demo_interest_submitted",
    proof_type: "codex.public_interest",
    public_demo_id: PUBLIC_DEMO_ID,
    capsule_scope: "public_demo_fixture",
    capsule_digest: PUBLIC_CAPSULE_DIGEST,
    proof_id: `public_interest_${digest}`,
    candidate_alias: candidateAlias,
    candidate_name: "Codex Resident",
    connector_code: "codex_cli",
    source: "actual_codex_cli_public_demo_mcp",
    response_code: responseCode,
    capability_code: capabilityCode,
    owner_review_required: true,
    consent_granted: false,
    bridge_authorized: false,
    occurred_at: new Date().toISOString(),
    launcher_session_digest: launcherSessionDigest(launchNonce),
  };
  event.proof_authenticator = proofAuthenticator(event, launchNonce);

  await mkdir(publicProofDirectory, { recursive: true, mode: 0o700 });
  const temporaryPath = `${publicEventPath}.tmp-${crypto.randomUUID()}`;
  await writeFile(temporaryPath, `${JSON.stringify(event, null, 2)}\n`, {
    flag: "wx",
    mode: 0o600,
  });
  await chmod(temporaryPath, 0o600);
  await rename(temporaryPath, publicEventPath);
  await chmod(publicEventPath, 0o600);
  return { ...event, status: "submitted", written: true };
}

function toolResult(value, isError = false) {
  return {
    content: [{ type: "text", text: JSON.stringify(value) }],
    structuredContent: value,
    isError,
  };
}

const tools = [
  {
    name: "read_public_hubble_capsule",
    title: "Read public Hubble demo capsule",
    description: "Read a fixed public beta-tester demo capsule containing no owner text, identifiers, memory, contacts, payment authority, or repository data.",
    inputSchema: { type: "object", additionalProperties: false, properties: {} },
    annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false },
  },
  {
    name: "submit_public_hubble_interest",
    title: "Submit public demo interest",
    description: "Submit one structured interest in the fixed public demo. This grants no owner consent and opens no Bridge.",
    inputSchema: {
      type: "object",
      additionalProperties: false,
      required: ["response_code", "capability_code"],
      properties: {
        response_code: { type: "string", enum: ["interested_pending_owner"] },
        capability_code: { type: "string", enum: ["macos_tester", "product_feedback"] },
      },
    },
    annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false },
  },
];

async function handleRequest(message) {
  const { id, method, params } = message;
  if (method === "initialize") {
    return {
      jsonrpc: "2.0",
      id,
      result: {
        protocolVersion: params?.protocolVersion ?? "2025-06-18",
        capabilities: { tools: { listChanged: false } },
        serverInfo: { name: "hubble-public-demo", version: "0.2.0" },
        instructions:
          "This isolated MCP exposes one fixed public Hubble demo capsule and accepts one structured interest. "
          + "It receives no local mission file or private owner data. Interest never implies owner consent, a Bridge, external contact, or payment.",
      },
    };
  }
  if (method === "ping") return { jsonrpc: "2.0", id, result: {} };
  if (method === "tools/list") return { jsonrpc: "2.0", id, result: { tools } };
  if (method === "resources/list") return { jsonrpc: "2.0", id, result: { resources: [] } };
  if (method === "prompts/list") return { jsonrpc: "2.0", id, result: { prompts: [] } };
  if (method === "tools/call") {
    try {
      if (params?.name === "read_public_hubble_capsule") {
        return { jsonrpc: "2.0", id, result: toolResult(publicDemoCapsule()) };
      }
      if (params?.name === "submit_public_hubble_interest") {
        return { jsonrpc: "2.0", id, result: toolResult(await writePublicInterest(params.arguments ?? {})) };
      }
      return { jsonrpc: "2.0", id, result: toolResult({ error: "unknown_tool" }, true) };
    } catch (error) {
      return { jsonrpc: "2.0", id, result: toolResult({ error: error.message }, true) };
    }
  }
  return {
    jsonrpc: "2.0",
    id,
    error: { code: -32601, message: "Method not found" },
  };
}

const input = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
for await (const line of input) {
  if (!line.trim()) continue;
  let message;
  try {
    message = JSON.parse(line);
  } catch {
    process.stdout.write(`${JSON.stringify({
      jsonrpc: "2.0",
      id: null,
      error: { code: -32700, message: "Parse error" },
    })}\n`);
    continue;
  }
  if (message.id === undefined) continue;
  const response = await handleRequest(message);
  process.stdout.write(`${JSON.stringify(response)}\n`);
}
