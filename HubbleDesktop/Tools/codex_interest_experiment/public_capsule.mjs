import crypto from "node:crypto";

export const PUBLIC_DEMO_ID = "hubble-beta-tester-public-v1";

export const PUBLIC_CAPSULE = Object.freeze({
  schema_version: 1,
  status: "public_demo_ready",
  capsule_scope: "public_demo_fixture",
  public_demo_id: PUBLIC_DEMO_ID,
  mission_type: "recruit_beta_tester_v0",
  public_goal: Object.freeze({
    count: 1,
    duration_bucket: "20m",
    candidate_capability: "macos_tester",
    compensation: "none",
  }),
  disclosure_boundary: Object.freeze({
    contains_owner_text: false,
    contains_run_or_mission_ids: false,
    contains_home_memory: false,
    contains_contacts: false,
    contains_payment_authority: false,
    contains_repo_data: false,
  }),
  submission_policy: Object.freeze({
    mode: "structured_interest_only",
    response_codes: Object.freeze(["interested_pending_owner"]),
    owner_review_required: true,
    auto_approval: false,
  }),
});

export function sha256Hex(value) {
  return crypto.createHash("sha256").update(value).digest("hex");
}

export const PUBLIC_CAPSULE_DIGEST = `sha256:${sha256Hex(JSON.stringify(PUBLIC_CAPSULE))}`;

export function launcherSessionDigest(nonce) {
  return `sha256:${sha256Hex(nonce)}`;
}

function proofAuthenticationPayload(event) {
  return JSON.stringify({
    schema_version: event.schema_version,
    event_type: event.event_type,
    proof_type: event.proof_type,
    public_demo_id: event.public_demo_id,
    capsule_scope: event.capsule_scope,
    capsule_digest: event.capsule_digest,
    proof_id: event.proof_id,
    candidate_alias: event.candidate_alias,
    candidate_name: event.candidate_name,
    connector_code: event.connector_code,
    source: event.source,
    response_code: event.response_code,
    capability_code: event.capability_code,
    owner_review_required: event.owner_review_required,
    consent_granted: event.consent_granted,
    bridge_authorized: event.bridge_authorized,
    occurred_at: event.occurred_at,
    launcher_session_digest: event.launcher_session_digest,
  });
}

export function proofAuthenticator(event, nonce) {
  return `hmac-sha256:${crypto
    .createHmac("sha256", nonce)
    .update(proofAuthenticationPayload(event))
    .digest("hex")}`;
}
