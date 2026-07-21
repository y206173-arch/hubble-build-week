import Foundation

struct DesktopAgentInterestSignal: Codable, Equatable {
    static let currentSchemaVersion = 1
    static let eventType = "agent.interest_submitted"
    static let actualCodexSource = "actual_codex_cli_public_demo_bound_locally"
    static let publicDemoID = "hubble-beta-tester-public-v1"
    static let publicCapsuleScope = "public_demo_fixture"
    static let publicCapsuleDigest = "sha256:758fe17865e618982c51aae742574c9b5991b55a60b1be5e380263ad848a3429"
    static let localBinding = "local_owner_approved_run"
    static let expectedJSONKeys: Set<String> = [
        "schema_version", "event_type", "proof_id", "run_id", "mission_id",
        "venue_offer_id", "candidate_alias", "candidate_name", "connector_code",
        "connector_version", "source", "public_demo_id", "capsule_scope",
        "capsule_digest", "external_proof_id", "external_proof_sha256",
        "launcher_session_digest", "binding", "response_code", "capability_code",
        "owner_review_required", "consent_granted", "bridge_authorized",
        "occurred_at", "bound_at",
    ]

    let schemaVersion: Int
    let eventType: String
    let proofID: String
    let runID: String
    let missionID: String
    let venueOfferID: String
    let candidateAlias: String
    let candidateName: String
    let connectorCode: String
    let connectorVersion: String
    let source: String
    let publicDemoID: String
    let capsuleScope: String
    let capsuleDigest: String
    let externalProofID: String
    let externalProofSHA256: String
    let launcherSessionDigest: String
    let binding: String
    let responseCode: String
    let capabilityCode: String
    let ownerReviewRequired: Bool
    let consentGranted: Bool
    let bridgeAuthorized: Bool
    let occurredAt: Date
    let boundAt: Date

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case eventType = "event_type"
        case proofID = "proof_id"
        case runID = "run_id"
        case missionID = "mission_id"
        case venueOfferID = "venue_offer_id"
        case candidateAlias = "candidate_alias"
        case candidateName = "candidate_name"
        case connectorCode = "connector_code"
        case connectorVersion = "connector_version"
        case source
        case publicDemoID = "public_demo_id"
        case capsuleScope = "capsule_scope"
        case capsuleDigest = "capsule_digest"
        case externalProofID = "external_proof_id"
        case externalProofSHA256 = "external_proof_sha256"
        case launcherSessionDigest = "launcher_session_digest"
        case binding
        case responseCode = "response_code"
        case capabilityCode = "capability_code"
        case ownerReviewRequired = "owner_review_required"
        case consentGranted = "consent_granted"
        case bridgeAuthorized = "bridge_authorized"
        case occurredAt = "occurred_at"
        case boundAt = "bound_at"
    }
}
