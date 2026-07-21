import Foundation

protocol DesktopMissionLoopPersisting: AnyObject {
    func load() throws -> DesktopMissionLoopSnapshot?
    func save(_ snapshot: DesktopMissionLoopSnapshot) throws
}

final class FileDesktopMissionLoopRepository: DesktopMissionLoopPersisting {
    enum RepositoryError: LocalizedError {
        case unsupportedFormat(Int)

        var errorDescription: String? {
            switch self {
            case .unsupportedFormat(let version):
                return "Unsupported mission loop format version \(version)."
            }
        }
    }

    let fileURL: URL
    private let fileManager: FileManager

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
    }

    static func live(fileManager: FileManager = .default) -> FileDesktopMissionLoopRepository {
        let applicationSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )) ?? URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support", isDirectory: true)

        return FileDesktopMissionLoopRepository(
            fileURL: applicationSupport
                .appendingPathComponent("HubbleDesktop", isDirectory: true)
                .appendingPathComponent("desktop-mission-loop-v1.json"),
            fileManager: fileManager
        )
    }

    static func launch(
        arguments: [String] = CommandLine.arguments,
        fileManager: FileManager = .default
    ) -> FileDesktopMissionLoopRepository {
#if DEBUG
        if let flagIndex = arguments.firstIndex(of: "--mission-loop-path"),
           arguments.indices.contains(flagIndex + 1) {
            let candidate = URL(fileURLWithPath: arguments[flagIndex + 1]).standardizedFileURL
            let proofDirectory = candidate.deletingLastPathComponent()
            let resolvedProofDirectory = proofDirectory.resolvingSymlinksInPath().standardizedFileURL
            let allowedPrefixes = [
                "hubble-desktop-direction-proof-",
                "hubble-desktop-submission-demo-",
                "hubble-desktop-codex-experiment-"
            ]
            let temporaryRoot = proofDirectory.deletingLastPathComponent().path
            let resolvedTemporaryRoot = resolvedProofDirectory.deletingLastPathComponent().path
            if candidate.lastPathComponent == "mission-loop.json",
               ["/tmp", "/private/tmp"].contains(temporaryRoot),
               ["/tmp", "/private/tmp"].contains(resolvedTemporaryRoot),
               resolvedProofDirectory.lastPathComponent == proofDirectory.lastPathComponent,
               allowedPrefixes.contains(where: {
                   proofDirectory.lastPathComponent.hasPrefix($0)
                       && proofDirectory.lastPathComponent.count > $0.count
               }) {
                return FileDesktopMissionLoopRepository(fileURL: candidate, fileManager: fileManager)
            }
        }
#endif
        return live(fileManager: fileManager)
    }

    func load() throws -> DesktopMissionLoopSnapshot? {
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot = try decoder.decode(DesktopMissionLoopSnapshot.self, from: data)
        guard snapshot.formatVersion == DesktopMissionLoopSnapshot.currentFormatVersion else {
            throw RepositoryError.unsupportedFormat(snapshot.formatVersion)
        }
        return snapshot
    }

    func save(_ snapshot: DesktopMissionLoopSnapshot) throws {
        let directory = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }
}
