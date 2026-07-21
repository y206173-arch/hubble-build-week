import Foundation

enum ConnectionJourneyPhase: Int, CaseIterable, Codable, Equatable {
    case draft = 0
    case missionRegistered
    case offerSelected
    case requesterApproved
    case counterpartApproved
    case bridgeOpen
    case receiptStored

    var progressValue: Double {
        Double(rawValue) / Double(Self.receiptStored.rawValue)
    }

    var label: String {
        switch self {
        case .draft: return "Draft"
        case .missionRegistered: return "Mission registered"
        case .offerSelected: return "Offer selected"
        case .requesterApproved: return "Owner 1 approved"
        case .counterpartApproved: return "Both owners approved"
        case .bridgeOpen: return "Bridge open"
        case .receiptStored: return "Receipt stored"
        }
    }
}

enum ConnectionOfferKind: String, Codable, Equatable {
    case person
    case venue

    var label: String {
        switch self {
        case .person: return "Person offer"
        case .venue: return "Registered venue"
        }
    }

    var symbol: String {
        switch self {
        case .person: return "person.crop.square"
        case .venue: return "storefront"
        }
    }
}

struct ConnectionFixture: Codable, Equatable {
    let missionID: String
    let missionTitle: String
    let missionDetail: String
    let requesterPassport: String
    let scopeLabel: String
    let disclosureRevision: String
    let targetResultCount: Int
    let cadenceMinutes: Int
    let actionID: String
    let actionRevision: String
    let actionTitle: String
    let actionDetail: String
    let localResultSummary: String
    let offers: [ConnectionOfferFixture]
    let disclosure: [String]
    let withheld: [String]
    let resultBoundary: String
}

struct ConnectionOfferFixture: Codable, Equatable, Identifiable {
    let id: String
    let kind: ConnectionOfferKind
    let name: String
    let ownerName: String
    let headline: String
    let detail: String
    let passportLabel: String
    let registrationAlias: String
    let terms: String
}

struct ConnectionApproval: Codable, Equatable {
    enum OwnerRole: String, Codable, Equatable {
        case requester
        case counterpart
    }

    let ownerRole: OwnerRole
    let runID: String
    let missionID: String
    let offerID: ConnectionOfferFixture.ID
    let disclosureRevision: String
    let approvedAt: Date
}

/// Read-only projection for the Plaza renderer. Native Swift state remains the
/// authority for mission, approval, execution, and Receipt truth.
struct DesktopPlazaDirection: Codable, Equatable {
    static let currentContractVersion = 1

    struct Candidate: Codable, Equatable, Identifiable {
        enum Status: String, Codable, Equatable {
            case approaching
            case reviewing
            case connected
        }

        let id: String
        let name: String
        let ownerName: String
        let headline: String
        let status: Status

        enum CodingKeys: String, CodingKey {
            case id, name, headline, status
            case ownerName = "owner_name"
        }
    }

    let contractVersion: Int
    let revision: String
    let missionTitle: String
    let boothVisible: Bool
    let resultCount: Int
    let resultTarget: Int
    let candidates: [Candidate]
    let demoSandbox: Bool

    enum CodingKeys: String, CodingKey {
        case revision, candidates
        case contractVersion = "contract_version"
        case missionTitle = "mission_title"
        case boothVisible = "booth_visible"
        case resultCount = "result_count"
        case resultTarget = "result_target"
        case demoSandbox = "demo_sandbox"
    }
}
