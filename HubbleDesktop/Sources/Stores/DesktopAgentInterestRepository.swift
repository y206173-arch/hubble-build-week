import Foundation

protocol DesktopAgentInterestReading: AnyObject {
    func load() throws -> DesktopAgentInterestSignal?
}

final class FileDesktopAgentInterestRepository: DesktopAgentInterestReading {
    private enum RepositoryError: Error {
        case invalidSchema
    }

    let fileURL: URL
    private let fileManager: FileManager

    init(fileURL: URL, fileManager: FileManager = .default) {
        self.fileURL = fileURL
        self.fileManager = fileManager
    }

    static func launch(
        arguments: [String] = CommandLine.arguments,
        fileManager: FileManager = .default
    ) -> FileDesktopAgentInterestRepository? {
#if DEBUG
        guard let flagIndex = arguments.firstIndex(of: "--agent-interest-path"),
              arguments.indices.contains(flagIndex + 1) else { return nil }

        let candidate = URL(fileURLWithPath: arguments[flagIndex + 1]).standardizedFileURL
        let experimentDirectory = candidate.deletingLastPathComponent()
        let resolvedDirectory = experimentDirectory.resolvingSymlinksInPath().standardizedFileURL
        let temporaryRoot = experimentDirectory.deletingLastPathComponent().path
        let resolvedTemporaryRoot = resolvedDirectory.deletingLastPathComponent().path
        guard candidate.lastPathComponent == "agent-interest.json",
              ["/tmp", "/private/tmp"].contains(temporaryRoot),
              ["/tmp", "/private/tmp"].contains(resolvedTemporaryRoot),
              resolvedDirectory.lastPathComponent == experimentDirectory.lastPathComponent,
              experimentDirectory.lastPathComponent.hasPrefix("hubble-desktop-codex-experiment-"),
              experimentDirectory.lastPathComponent.count > "hubble-desktop-codex-experiment-".count else {
            return nil
        }
        return FileDesktopAgentInterestRepository(fileURL: candidate, fileManager: fileManager)
#else
        return nil
#endif
    }

    func load() throws -> DesktopAgentInterestSignal? {
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }
        let data = try Data(contentsOf: fileURL)
        guard data.count <= 32 * 1_024,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys) == DesktopAgentInterestSignal.expectedJSONKeys else {
            throw RepositoryError.invalidSchema
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DesktopAgentInterestSignal.self, from: data)
    }
}
