import Foundation

enum MissionLoopPhase: Equatable {
    case idle
    case awaitingConnectionApproval
    case awaitingCounterpartReplay
    case awaitingRunApproval
    case readyToRun
    case coolingDown
    case completed
    case failed

    var label: String {
        switch self {
        case .idle: return "Ready"
        case .awaitingConnectionApproval: return "Owner checkpoint"
        case .awaitingCounterpartReplay: return "Counterpart replay"
        case .awaitingRunApproval: return "Run approval"
        case .readyToRun: return "One turn ready"
        case .coolingDown: return "Turn recorded"
        case .completed: return "Demo loop complete"
        case .failed: return "Local save blocked"
        }
    }
}

struct DesktopOwnerRunApproval: Codable, Equatable {
    let runID: String
    let runOnceKey: String
    let actionRevision: String
    let approvedAt: Date
}

struct MissionResultEvidence: Codable, Equatable {
    let runID: String
    let runOnceKey: String
    let missionID: String
    let offerID: String
    let disclosureReceiptID: String
    let actionID: String
    let actionRevision: String
    let ownerRunApproval: DesktopOwnerRunApproval
    let executedAt: Date
    let resultCode: String
}

struct DesktopMissionLoopEvent: Codable, Equatable, Identifiable {
    let id: String
    let runID: String
    let occurredAt: Date
    let title: String
    let detail: String
}

struct DesktopMissionLoopSnapshot: Codable, Equatable {
    static let currentFormatVersion = 1

    let formatVersion: Int
    var missionRegisteredAt: Date?
    var currentRunID: String?
    var attemptNumber: Int
    var selectedOfferID: ConnectionOfferFixture.ID?
    var disclosureExpanded: Bool
    var requesterApproval: ConnectionApproval?
    var counterpartApproval: ConnectionApproval?
    var bridgeOpenedAt: Date?
    var ownerRunApproval: DesktopOwnerRunApproval?
    var sessionRecords: [DesktopRecord]
    var isArmed: Bool
    var nextRunAt: Date?
    var timeline: [DesktopMissionLoopEvent]

    static var fresh: DesktopMissionLoopSnapshot {
        DesktopMissionLoopSnapshot(
            formatVersion: currentFormatVersion,
            missionRegisteredAt: nil,
            currentRunID: nil,
            attemptNumber: 0,
            selectedOfferID: nil,
            disclosureExpanded: false,
            requesterApproval: nil,
            counterpartApproval: nil,
            bridgeOpenedAt: nil,
            ownerRunApproval: nil,
            sessionRecords: [],
            isArmed: false,
            nextRunAt: nil,
            timeline: []
        )
    }
}
