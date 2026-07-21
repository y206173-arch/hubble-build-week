import Foundation

enum HubbleRoot: String, CaseIterable, Codable, Identifiable {
    case home = "HOME"
    case world = "WORLD"
    case rooms = "ROOMS"
    case records = "RECORDS"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .world: return "globe.asia.australia"
        case .rooms: return "person.2"
        case .records: return "doc.text"
        }
    }

    var rendererKind: RendererKind? {
        switch self {
        case .home: return .home
        case .world: return .world
        case .rooms: return .rooms
        case .records: return nil
        }
    }
}

enum RendererKind: String, Codable, Equatable {
    case home
    case plaza
    case world
    case rooms

    var isCodeDriven: Bool {
        switch self {
        case .home: return false
        case .plaza, .world, .rooms: return true
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .home: return "Hubble Home local visual fixture"
        case .plaza: return "Hubble Commons local Three.js plaza runtime"
        case .world: return "Night Bazaar local Three.js world runtime"
        case .rooms: return "Friend Hideout real-time mesh runtime"
        }
    }
}

enum WorldDestination: String, CaseIterable, Codable, Identifiable {
    case plaza = "Plaza"
    case nightBazaar = "Night Bazaar"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .plaza: return "circle.grid.cross"
        case .nightBazaar: return "moon.stars"
        }
    }
}

enum SocialRoom: String, CaseIterable, Codable, Identifiable {
    case friendHideout = "Friend Hideout"
    case betaTestIntroduction = "Beta Test Introduction"
    case coupleHome = "Couple Home"
    case clubRoom = "Club Room"

    var id: String { rawValue }
}

enum RecordFilter: String, CaseIterable, Codable, Identifiable {
    case all = "All"
    case today = "Today"
    case memories = "Memories"
    case world = "World"
    case rooms = "Rooms"

    var id: String { rawValue }
}

enum RoomReaction: String, CaseIterable, Codable, Identifiable {
    case proud = "Proud"
    case curious = "Curious"
    case saySomething = "Say something"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .proud: return "star.fill"
        case .curious: return "magnifyingglass"
        case .saySomething: return "ellipsis.message.fill"
        }
    }
}
