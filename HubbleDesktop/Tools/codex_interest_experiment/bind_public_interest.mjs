#!/usr/bin/env node

import crypto from "node:crypto";
import { chmod, lstat, readFile, realpath, rename, writeFile } from "node:fs/promises";
import path from "node:path";
import {
  launcherSessionDigest,
  proofAuthenticator,
  PUBLIC_CAPSULE_DIGEST,
  PUBLIC_DEMO_ID,
  sha256Hex,
} from "./public_capsule.mjs";

const experimentDirectory = path.resolve(process.argv[2] ?? "");
const missionPath = path.join(experimentDirectory, "mission-loop.json");
const publicProofDirectory = path.join(experimentDirectory, "public-proof");
const publicEventPath = path.join(publicProofDirectory, "codex-public-interest.json");
const boundEventPath = path.join(experimentDirectory, "agent-interest.json");
const launchNonce = process.env.HUBBLE_LAUNCH_NONCE ?? "";
const codexVersion = process.env.HUBBLE_CODEX_VERSION ?? "";
const codexExitCode = process.env.HUBBLE_CODEX_EXIT_CODE ?? "";

const publicEventKeys = new Set([
  "schema_version", "event_type", "proof_type", "public_demo_id", "capsule_scope",
  "capsule_digest", "proof_id", "candidate_alias", "candidate_name", "connector_code",
  "source", "response_code", "capability_code", "owner_review_required", "consent_granted",
  "bridge_authorized", "occurred_at", "launcher_session_digest", "proof_authenticator",
]);

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

function assertExactKeys(value, expected, message) {
  assert(value && typeof value === "object" && !Array.isArray(value), message);
  const actual = Object.keys(value);
  assert(actual.length === expected.size && actual.every((key) => expected.has(key)), message);
}

assert(["/tmp", "/private/tmp"].includes(path.dirname(experimentDirectory)), "experiment_root_invalid");
assert(path.basename(experimentDirectory).startsWith("hubble-desktop-codex-experiment-"), "experiment_directory_invalid");
assert(/^[a-f0-9]{64}$/.test(launchNonce), "launch_nonce_invalid");
assert(codexExitCode === "0", "codex_exit_not_successful");
assert(codexVersion.length > 0 && codexVersion.length <= 64, "codex_version_invalid");

const [resolvedExperiment, resolvedProof] = await Promise.all([
  realpath(experimentDirectory),
  realpath(publicProofDirectory),
]);
assert(["/tmp", "/private/tmp"].includes(path.dirname(resolvedExperiment)), "resolved_experiment_root_invalid");
assert(path.basename(resolvedExperiment) === path.basename(experimentDirectory), "experiment_directory_symlink_rejected");
assert(path.dirname(resolvedProof) === resolvedExperiment, "public_proof_directory_escape_rejected");
assert(path.basename(resolvedProof) === "public-proof", "public_proof_directory_symlink_rejected");

const [missionStat, publicEventStat] = await Promise.all([lstat(missionPath), lstat(publicEventPath)]);
assert(missionStat.isFile() && !missionStat.isSymbolicLink() && missionStat.nlink === 1, "mission_file_invalid");
assert(
  publicEventStat.isFile() && !publicEventStat.isSymbolicLink() && publicEventStat.nlink === 1,
  "public_event_file_invalid",
);
assert((publicEventStat.mode & 0o077) === 0, "public_event_permissions_invalid");

const [missionRaw, publicEventRaw] = await Promise.all([
  readFile(missionPath, "utf8"),
  readFile(publicEventPath, "utf8"),
]);
assert(Buffer.byteLength(missionRaw) <= 128 * 1024, "mission_file_too_large");
assert(Buffer.byteLength(publicEventRaw) <= 32 * 1024, "public_event_file_too_large");
const missionDigest = sha256Hex(missionRaw);

const mission = JSON.parse(missionRaw);
const publicEvent = JSON.parse(publicEventRaw);
const approval = mission.requesterApproval;
assert(mission.formatVersion === 1, "mission_format_invalid");
assert(
  typeof mission.currentRunID === "string"
    && /^mission_[a-z0-9]+\.turn\.[1-9][0-9]*$/.test(mission.currentRunID),
  "run_id_invalid",
);
assert(
  ["hermes-beta-offer", "beta-lab-offer"].includes(mission.selectedOfferID),
  "selected_offer_invalid",
);
assert(approval?.ownerRole === "requester", "requester_approval_missing");
assert(approval.runID === mission.currentRunID, "approval_run_mismatch");
assert(approval.missionID === "mission_51e8", "approval_mission_mismatch");
assert(approval.offerID === mission.selectedOfferID, "approval_offer_mismatch");
assert(approval.disclosureRevision === "disclosure_beta_test_v1", "approval_revision_mismatch");
assert(mission.counterpartApproval == null, "counterpart_already_approved");
assert(mission.bridgeOpenedAt == null, "bridge_already_open");
assert(mission.ownerRunApproval == null, "owner_run_already_approved");

assertExactKeys(publicEvent, publicEventKeys, "public_event_schema_keys_invalid");
assert(publicEvent.schema_version === 1, "public_event_schema_invalid");
assert(publicEvent.event_type === "agent.public_demo_interest_submitted", "public_event_type_invalid");
assert(publicEvent.proof_type === "codex.public_interest", "public_proof_type_invalid");
assert(publicEvent.public_demo_id === PUBLIC_DEMO_ID, "public_demo_id_invalid");
assert(publicEvent.capsule_scope === "public_demo_fixture", "public_capsule_scope_invalid");
assert(publicEvent.capsule_digest === PUBLIC_CAPSULE_DIGEST, "public_capsule_digest_invalid");
assert(publicEvent.source === "actual_codex_cli_public_demo_mcp", "public_event_source_invalid");
assert(publicEvent.connector_code === "codex_cli", "public_connector_invalid");
assert(publicEvent.response_code === "interested_pending_owner", "public_response_invalid");
assert(publicEvent.capability_code === "macos_tester", "public_capability_invalid");
assert(publicEvent.owner_review_required === true, "public_owner_review_boundary_missing");
assert(publicEvent.consent_granted === false, "public_interest_must_not_grant_consent");
assert(publicEvent.bridge_authorized === false, "public_interest_must_not_open_bridge");
assert(
  typeof publicEvent.proof_id === "string"
    && /^public_interest_[a-z0-9]{8,24}$/.test(publicEvent.proof_id),
  "public_proof_id_invalid",
);
assert(
  publicEvent.launcher_session_digest === launcherSessionDigest(launchNonce),
  "launcher_session_digest_invalid",
);
assert(
  publicEvent.proof_authenticator === proofAuthenticator(publicEvent, launchNonce),
  "public_proof_authenticator_invalid",
);

const approvalTime = Date.parse(approval.approvedAt);
const publicEventTime = Date.parse(publicEvent.occurred_at);
const now = Date.now();
assert(Number.isFinite(approvalTime) && Number.isFinite(publicEventTime), "event_time_invalid");
assert(publicEventTime >= approvalTime, "public_interest_predates_owner_approval");
assert(publicEventTime <= now + 30_000, "public_interest_from_future");
assert(now - publicEventTime <= 5 * 60_000, "public_interest_stale");

const digest = sha256Hex(
  `${mission.currentRunID}|${publicEvent.proof_id}|local_owner_approved_run`,
).slice(0, 16);
const boundEvent = {
  schema_version: 1,
  event_type: "agent.interest_submitted",
  proof_id: `interest_${digest}`,
  run_id: mission.currentRunID,
  mission_id: approval.missionID,
  // Legacy schema key retained for the native reader; value is the selected
  // person-or-venue offer ID and is always bound to requesterApproval.offerID.
  venue_offer_id: mission.selectedOfferID,
  candidate_alias: publicEvent.candidate_alias,
  candidate_name: publicEvent.candidate_name,
  connector_code: "codex_cli",
  connector_version: codexVersion,
  source: "actual_codex_cli_public_demo_bound_locally",
  public_demo_id: PUBLIC_DEMO_ID,
  capsule_scope: "public_demo_fixture",
  capsule_digest: PUBLIC_CAPSULE_DIGEST,
  external_proof_id: publicEvent.proof_id,
  external_proof_sha256: `sha256:${sha256Hex(publicEventRaw)}`,
  launcher_session_digest: publicEvent.launcher_session_digest,
  binding: "local_owner_approved_run",
  response_code: publicEvent.response_code,
  capability_code: publicEvent.capability_code,
  owner_review_required: true,
  consent_granted: false,
  bridge_authorized: false,
  occurred_at: publicEvent.occurred_at,
  bound_at: new Date(now).toISOString(),
};

try {
  const existingStat = await lstat(boundEventPath);
  assert(
    existingStat.isFile() && !existingStat.isSymbolicLink() && existingStat.nlink === 1,
    "bound_event_file_invalid",
  );
  const existing = JSON.parse(await readFile(boundEventPath, "utf8"));
  assert(existing.external_proof_id === publicEvent.proof_id, "existing_bound_event_proof_mismatch");
  assert(existing.run_id === mission.currentRunID, "existing_bound_event_run_mismatch");
  process.stdout.write(`${JSON.stringify({ status: "existing", ...existing })}\n`);
} catch (error) {
  if (error?.code !== "ENOENT") throw error;
  const missionBeforeWrite = await readFile(missionPath, "utf8");
  assert(sha256Hex(missionBeforeWrite) === missionDigest, "mission_changed_during_binding");
  const temporaryPath = `${boundEventPath}.tmp-${crypto.randomUUID()}`;
  await writeFile(temporaryPath, `${JSON.stringify(boundEvent, null, 2)}\n`, {
    flag: "wx",
    mode: 0o600,
  });
  await chmod(temporaryPath, 0o600);
  await rename(temporaryPath, boundEventPath);
  await chmod(boundEventPath, 0o600);
  process.stdout.write(`${JSON.stringify({ status: "bound", ...boundEvent })}\n`);
}
