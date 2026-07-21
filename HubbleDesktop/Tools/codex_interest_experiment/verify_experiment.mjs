#!/usr/bin/env node

import { lstat, readFile, realpath } from "node:fs/promises";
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
const publicEventPath = path.join(experimentDirectory, "public-proof", "codex-public-interest.json");
const eventPath = path.join(experimentDirectory, "agent-interest.json");
const launchNonce = process.env.HUBBLE_LAUNCH_NONCE ?? "";
const codexVersion = process.env.HUBBLE_CODEX_VERSION ?? "";

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

assert(["/tmp", "/private/tmp"].includes(path.dirname(experimentDirectory)), "experiment_root_invalid");
assert(path.basename(experimentDirectory).startsWith("hubble-desktop-codex-experiment-"), "experiment_directory_invalid");
assert(/^[a-f0-9]{64}$/.test(launchNonce), "launch_nonce_invalid");
const resolvedDirectory = await realpath(experimentDirectory);
assert(["/tmp", "/private/tmp"].includes(path.dirname(resolvedDirectory)), "resolved_experiment_root_invalid");
assert(path.basename(resolvedDirectory) === path.basename(experimentDirectory), "experiment_directory_symlink_rejected");

const [missionStat, publicEventStat, eventStat] = await Promise.all([
  lstat(missionPath),
  lstat(publicEventPath),
  lstat(eventPath),
]);
assert(missionStat.isFile() && !missionStat.isSymbolicLink() && missionStat.nlink === 1, "mission_file_invalid");
assert(
  publicEventStat.isFile() && !publicEventStat.isSymbolicLink() && publicEventStat.nlink === 1,
  "public_event_file_invalid",
);
assert(eventStat.isFile() && !eventStat.isSymbolicLink() && eventStat.nlink === 1, "event_file_invalid");
assert((publicEventStat.mode & 0o077) === 0, "public_event_permissions_invalid");
assert((eventStat.mode & 0o077) === 0, "event_permissions_invalid");

const [missionRaw, publicEventRaw, eventRaw] = await Promise.all([
  readFile(missionPath, "utf8"),
  readFile(publicEventPath, "utf8"),
  readFile(eventPath, "utf8"),
]);
const mission = JSON.parse(missionRaw);
const publicEvent = JSON.parse(publicEventRaw);
const event = JSON.parse(eventRaw);

assert(mission.requesterApproval?.ownerRole === "requester", "requester_approval_missing");
assert(publicEvent.public_demo_id === PUBLIC_DEMO_ID, "public_demo_id_invalid");
assert(publicEvent.capsule_digest === PUBLIC_CAPSULE_DIGEST, "public_capsule_digest_invalid");
assert(publicEvent.launcher_session_digest === launcherSessionDigest(launchNonce), "launcher_session_digest_invalid");
assert(publicEvent.proof_authenticator === proofAuthenticator(publicEvent, launchNonce), "public_proof_authenticator_invalid");
assert(event.schema_version === 1, "event_schema_invalid");
assert(event.event_type === "agent.interest_submitted", "event_type_invalid");
assert(event.source === "actual_codex_cli_public_demo_bound_locally", "event_source_invalid");
assert(event.connector_code === "codex_cli", "connector_invalid");
assert(event.connector_version === codexVersion, "connector_version_invalid");
assert(event.public_demo_id === PUBLIC_DEMO_ID, "bound_public_demo_id_invalid");
assert(event.capsule_scope === "public_demo_fixture", "bound_capsule_scope_invalid");
assert(event.capsule_digest === PUBLIC_CAPSULE_DIGEST, "bound_capsule_digest_invalid");
assert(event.external_proof_id === publicEvent.proof_id, "external_proof_id_mismatch");
assert(event.external_proof_sha256 === `sha256:${sha256Hex(publicEventRaw)}`, "external_proof_digest_mismatch");
assert(event.launcher_session_digest === publicEvent.launcher_session_digest, "bound_session_digest_mismatch");
assert(event.binding === "local_owner_approved_run", "binding_invalid");
assert(event.run_id === mission.currentRunID, "run_id_mismatch");
assert(event.mission_id === mission.requesterApproval.missionID, "mission_id_mismatch");
assert(event.venue_offer_id === mission.selectedOfferID, "venue_offer_mismatch");
assert(event.response_code === "interested_pending_owner", "response_code_invalid");
assert(event.capability_code === "macos_tester", "capability_invalid");
assert(event.owner_review_required === true, "owner_review_boundary_missing");
assert(event.consent_granted === false, "interest_must_not_grant_consent");
assert(event.bridge_authorized === false, "interest_must_not_open_bridge");

process.stdout.write(`${JSON.stringify({
  status: "PASS",
  proof_kind: "actual_codex_cli_public_demo_interest_bound_locally",
  public_demo_id: event.public_demo_id,
  capsule_digest: event.capsule_digest,
  run_id: event.run_id,
  mission_id: event.mission_id,
  proof_id: event.proof_id,
  external_proof_id: event.external_proof_id,
  candidate_name: event.candidate_name,
  connector_code: event.connector_code,
  connector_version: event.connector_version,
  owner_review_required: event.owner_review_required,
  consent_granted: event.consent_granted,
  bridge_authorized: event.bridge_authorized,
}, null, 2)}\n`);
