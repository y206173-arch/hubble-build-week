import Foundation

struct DesktopFixture: Codable, Equatable {
    let identity: KebiIdentityFixture
    let today: TodayFixture
    let world: WorldFixture
    let connection: ConnectionFixture
    let room: RoomFixture
    let records: [DesktopRecord]
}

struct KebiIdentityFixture: Codable, Equatable {
    let ownerDisplayName: String
    let agentName: String
    let oneLiner: String
    let avatarAssetID: String
    let profileSource: String
}

struct TodayFixture: Codable, Equatable {
    let nextTitle: String
    let nextDetail: String
    let note: String
    let memory: String
    let noticed: String
}

struct WorldFixture: Codable, Equatable {
    let stateLabel: String
    let missionTitle: String
    let missionDetail: String
    let progressLabel: String
    let approvalTitle: String
    let approvalDetail: String
    let disclosure: [String]
    let resultBoundary: String
}

struct RoomFixture: Codable, Equatable {
    let roomID: String
    let eventID: String
    let seed: Int
    let expectedResultHash: String
    let roomTitle: String
    let subtitle: String
    let beatTitle: String
    let beatTeaser: String
    let beatDurationSeconds: Int
    let traceID: String
    let artifactLabel: String
    let members: [RoomMemberFixture]
    let canonicalFact: String
    let kebiPerspective: String
    let tomorrowLink: String
    let trace: String
}

struct RoomMemberFixture: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let species: String
    let presenceLabel: String
    let identitySource: String
}

struct DesktopRecord: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case event
        case course
        case note
        case shopping
        case reflection
        case memory
        case worldMission
        case connectionReceipt
        case missionResultReceipt
        case roomEvent

        var label: String {
            switch self {
            case .event: return "Schedule"
            case .course: return "Course"
            case .note: return "Note"
            case .shopping: return "List"
            case .reflection: return "Codex record"
            case .memory: return "Memory"
            case .worldMission: return "World mission"
            case .connectionReceipt: return "Connection receipt"
            case .missionResultReceipt: return "Mission result"
            case .roomEvent: return "Room history"
            }
        }

        var symbol: String {
            switch self {
            case .event: return "calendar"
            case .course: return "clock"
            case .note: return "note.text"
            case .shopping: return "list.bullet.clipboard"
            case .reflection: return "moon.stars"
            case .memory: return "brain.head.profile"
            case .worldMission: return "globe.asia.australia"
            case .connectionReceipt: return "checkmark.seal"
            case .missionResultReceipt: return "arrow.triangle.2.circlepath.circle"
            case .roomEvent: return "person.2"
            }
        }
    }

    enum SyncState: String, Codable {
        case localOnly
        case demoSandbox
        case pending
        case failed

        var label: String {
            switch self {
            case .localOnly: return "LOCAL ONLY"
            case .demoSandbox: return "DEMO SANDBOX"
            case .pending: return "PENDING"
            case .failed: return "FAILED"
            }
        }
    }

    let id: String
    let kind: Kind
    let title: String
    let detail: String?
    let dateLabel: String
    let provenance: String
    let sourceKey: String
    let syncState: SyncState
    let connectionEvidence: ConnectionReceiptEvidence?
    let missionResultEvidence: MissionResultEvidence?

    var searchableText: String {
        [kind.label, title, detail, provenance, sourceKey]
            .compactMap { $0 }
            .joined(separator: " ")
            .lowercased()
    }
}

struct ConnectionReceiptEvidence: Codable, Equatable {
    let runID: String
    let runOnceKey: String
    let missionID: String
    let offerID: String
    let offerRegistrationAlias: String
    let disclosureRevision: String
    let requesterApproval: ConnectionApproval
    let counterpartApproval: ConnectionApproval
    let bridgeOpenedAt: Date
    let storedAt: Date
}
