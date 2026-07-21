import Foundation

/// Native-owned presentation direction for the Night Bazaar renderer.
///
/// This contract describes only what the stage may perform. Mission truth,
/// approvals, execution, and Receipts remain in `DesktopMissionLoopSnapshot`.
enum DesktopWorldDirectionStage: String, Codable, CaseIterable, Equatable {
    case home
    case plazaOnly = "plaza_only"
    case approachingBetaLab = "approaching_beta_lab"
    case waitingCounterpart = "waiting_counterpart"
    case ownerCheckpoint = "owner_checkpoint"
    case authorizedHold = "authorized_hold"
    case returnedResult = "returned_result"
    case blocked

    var label: String {
        switch self {
        case .home: return "READY AT HOME"
        case .plazaOnly: return "PLAZA MISSION · NO BAZAAR VENUE"
        case .approachingBetaLab: return "APPROACHING BETA LAB"
        case .waitingCounterpart: return "WAITING AT BETA LAB"
        case .ownerCheckpoint: return "OWNER CHECKPOINT"
        case .authorizedHold: return "APPROVED · WAITING FOR RESULT"
        case .returnedResult: return "RETURNED WITH RESULT"
        case .blocked: return "LOCAL STATE BLOCKED"
        }
    }

    var requiresOwnerDecision: Bool {
        self == .approachingBetaLab || self == .ownerCheckpoint
    }

    var isAwayFromHome: Bool {
        switch self {
        case .plazaOnly, .approachingBetaLab, .waitingCounterpart, .ownerCheckpoint, .authorizedHold:
            return true
        case .home, .returnedResult, .blocked:
            return false
        }
    }
}

struct DesktopWorldDirection: Codable, Equatable {
    static let currentContractVersion = 1
    static let betaLabOfferID = "beta-lab-offer"
    static let betaLabVenueID = "beta-truck"

    let contractVersion: Int
    let revision: String
    let stage: DesktopWorldDirectionStage
    let runID: String?
    let missionID: String
    let offerID: String?
    let disclosureRevision: String
    let actionRevision: String
    let connectionReceiptID: String?
    let venueID: String?
    let resultReceiptID: String?
    let resultCount: Int
    let resultTarget: Int
    let demoSandbox: Bool

    enum CodingKeys: String, CodingKey {
        case contractVersion = "contract_version"
        case revision
        case stage
        case runID = "run_id"
        case missionID = "mission_id"
        case offerID = "offer_id"
        case disclosureRevision = "disclosure_revision"
        case actionRevision = "action_revision"
        case connectionReceiptID = "connection_receipt_id"
        case venueID = "venue_id"
        case resultReceiptID = "result_receipt_id"
        case resultCount = "result_count"
        case resultTarget = "result_target"
        case demoSandbox = "demo_sandbox"
    }
}
