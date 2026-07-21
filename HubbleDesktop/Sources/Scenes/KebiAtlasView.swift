import AppKit
import SwiftUI

enum CodexPetAtlasMotion: Equatable {
    case idle
    case walkRight
    case walkLeft
    case walkDown
    case walkUp

    var row: Int {
        switch self {
        case .idle: return 0
        case .walkRight: return 1
        case .walkLeft: return 2
        case .walkDown, .walkUp: return 7
        }
    }

    var frameCount: Int {
        switch self {
        case .walkRight, .walkLeft: return 8
        case .idle, .walkDown, .walkUp: return 6
        }
    }

    var framesPerSecond: Double {
        switch self {
        case .idle: return 2
        case .walkRight, .walkLeft: return 10
        case .walkDown, .walkUp: return 6
        }
    }

    func accessibilityLabel(petName: String) -> String {
        switch self {
        case .idle: return "\(petName) is waiting"
        case .walkRight, .walkLeft, .walkDown, .walkUp: return "\(petName) is walking"
        }
    }
}

/// Renders the same Codex Pet v2 atlas that the user already owns locally.
/// The atlas is presentation only; native mission state remains authoritative.
struct CodexPetAtlasView: View {
    let pet: InstalledCodexPet?
    let motion: CodexPetAtlasMotion
    var height: CGFloat = 92

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / motion.framesPerSecond, paused: reduceMotion)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            let frame = reduceMotion
                ? 0
                : Int(elapsed * motion.framesPerSecond) % motion.frameCount

            CodexPetAtlasFrame(pet: pet, row: motion.row, column: frame)
                .frame(width: height * (192 / 208), height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(motion.accessibilityLabel(petName: pet?.displayName ?? "Your Codex"))
    }
}

private struct CodexPetAtlasFrame: View {
    let pet: InstalledCodexPet?
    let row: Int
    let column: Int

    var body: some View {
        Group {
            if let pet,
               let frame = CodexPetAtlasFrameCache.shared.frame(
                spritesheetURL: pet.spritesheetURL,
                row: row,
                column: column
               ) {
                Image(decorative: frame, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .antialiased(false)
                    .scaledToFit()
            } else {
                Image(systemName: "sparkles")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(HubbleTheme.cobalt)
                    .padding(20)
            }
        }
    }
}

private final class CodexPetAtlasFrameCache {
    static let shared = CodexPetAtlasFrameCache()

    private static let columns = 8
    private static let rows = 11

    private struct FrameKey: Hashable {
        let spritesheetPath: String
        let row: Int
        let column: Int
    }

    private var sources: [String: CGImage] = [:]
    private var frames: [FrameKey: CGImage] = [:]
    private let lock = NSLock()

    private init() {}

    func frame(spritesheetURL: URL, row: Int, column: Int) -> CGImage? {
        guard row >= 0, row < Self.rows,
              column >= 0, column < Self.columns else {
            return nil
        }

        let standardizedPath = spritesheetURL.standardizedFileURL.path
        let key = FrameKey(spritesheetPath: standardizedPath, row: row, column: column)

        lock.lock()
        defer { lock.unlock() }

        if let cached = frames[key] {
            return cached
        }

        let source: CGImage
        if let cachedSource = sources[standardizedPath] {
            source = cachedSource
        } else {
            guard let image = NSImage(contentsOf: spritesheetURL),
                  let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  cgImage.width.isMultiple(of: Self.columns),
                  cgImage.height.isMultiple(of: Self.rows) else {
                return nil
            }
            sources[standardizedPath] = cgImage
            source = cgImage
        }

        let cellWidth = source.width / Self.columns
        let cellHeight = source.height / Self.rows
        let crop = CGRect(
            x: column * cellWidth,
            y: row * cellHeight,
            width: cellWidth,
            height: cellHeight
        )
        guard let frame = source.cropping(to: crop) else { return nil }
        frames[key] = frame
        return frame
    }
}
