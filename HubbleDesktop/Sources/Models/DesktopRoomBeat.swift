import Foundation

enum DesktopRoomBeatPhase: Equatable {
    case available
    case starting
    case playing(eventID: String)
    case resolved(DesktopRoomReplayResult)
    case reacted(DesktopRoomReplayResult, RoomReaction)
    case failed(String)

    var result: DesktopRoomReplayResult? {
        switch self {
        case .resolved(let result), .reacted(let result, _):
            return result
        case .available, .starting, .playing, .failed:
            return nil
        }
    }

    var isInProgress: Bool {
        switch self {
        case .starting, .playing: return true
        case .available, .resolved, .reacted, .failed: return false
        }
    }

    var label: String {
        switch self {
        case .available: return "One short beat is waiting"
        case .starting: return "Opening today's beat"
        case .playing: return "Happening now"
        case .resolved: return "What stayed"
        case .reacted: return "Reaction noted"
        case .failed: return "Beat unavailable"
        }
    }
}
