import Foundation

/// A locally installed Codex Pet v2 asset bundle that Hubble may present.
/// This is an asset identity only; it contains no private conversation or agent state.
struct InstalledCodexPet: Hashable, Identifiable, Sendable {
    let id: String
    let displayName: String
    let description: String
    let spritesheetURL: URL
}

/// A deliberately small, persistent reference to the pet the desktop owner selected.
struct DesktopPetPassport: Codable, Equatable, Sendable {
    let petID: String
    let displayName: String
    let createdAt: Date
}

enum CodexPetLibrary {
    enum DiscoveryError: LocalizedError, Equatable {
        case petsRootIsNotDirectory(URL)
        case missingManifest(URL)
        case invalidManifest(URL, String)
        case unsupportedSpriteVersion(URL, Int)
        case invalidSpritesheetPath(URL, String)
        case missingSpritesheet(URL)

        var errorDescription: String? {
            switch self {
            case .petsRootIsNotDirectory(let url):
                return "Codex pets root is not a directory: \(url.path)"
            case .missingManifest(let url):
                return "Codex pet is missing pet.json: \(url.path)"
            case .invalidManifest(let url, let reason):
                return "Invalid Codex pet manifest at \(url.path): \(reason)"
            case .unsupportedSpriteVersion(let url, let version):
                return "Unsupported Codex pet sprite version \(version) at \(url.path)"
            case .invalidSpritesheetPath(let url, let path):
                return "Codex pet spritesheet must stay inside \(url.path): \(path)"
            case .missingSpritesheet(let url):
                return "Codex pet spritesheet is missing: \(url.path)"
            }
        }
    }

    /// Discovers only local Codex Pet v2 bundles. Every pet directory must include a valid
    /// `pet.json`; malformed bundles fail discovery rather than being silently selected.
    static func discover(
        petsRootURL: URL,
        fileManager: FileManager = .default
    ) throws -> [InstalledCodexPet] {
        try petDirectories(at: petsRootURL, fileManager: fileManager).map { petDirectory in
            try loadPet(at: petDirectory, fileManager: fileManager)
        }
    }

    /// Launch-time discovery keeps valid owner pets available even if an unrelated local
    /// experiment left an incomplete sibling directory behind.
    static func discoverValidPets(
        petsRootURL: URL,
        fileManager: FileManager = .default
    ) throws -> [InstalledCodexPet] {
        try petDirectories(at: petsRootURL, fileManager: fileManager).compactMap { petDirectory in
            try? loadPet(at: petDirectory, fileManager: fileManager)
        }
    }

    private static func petDirectories(
        at petsRootURL: URL,
        fileManager: FileManager
    ) throws -> [URL] {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: petsRootURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw DiscoveryError.petsRootIsNotDirectory(petsRootURL)
        }

        let directoryKeys: Set<URLResourceKey> = [.isDirectoryKey]
        let candidates = try fileManager.contentsOfDirectory(
            at: petsRootURL,
            includingPropertiesForKeys: Array(directoryKeys),
            options: [.skipsHiddenFiles]
        )
        .filter { url in
            (try? url.resourceValues(forKeys: directoryKeys).isDirectory) == true
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        return candidates
    }

    private static func loadPet(
        at petDirectory: URL,
        fileManager: FileManager
    ) throws -> InstalledCodexPet {
        let manifestURL = petDirectory.appendingPathComponent("pet.json", isDirectory: false)
        guard fileManager.fileExists(atPath: manifestURL.path) else {
            throw DiscoveryError.missingManifest(petDirectory)
        }

        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
        } catch {
            throw DiscoveryError.invalidManifest(manifestURL, error.localizedDescription)
        }

        guard !manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DiscoveryError.invalidManifest(manifestURL, "id must not be empty")
        }
        guard !manifest.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DiscoveryError.invalidManifest(manifestURL, "displayName must not be empty")
        }
        guard !manifest.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DiscoveryError.invalidManifest(manifestURL, "description must not be empty")
        }
        guard manifest.spriteVersionNumber == 2 else {
            throw DiscoveryError.unsupportedSpriteVersion(manifestURL, manifest.spriteVersionNumber)
        }

        let spritesheetURL = try validatedSpritesheetURL(
            path: manifest.spritesheetPath,
            petDirectory: petDirectory,
            fileManager: fileManager
        )

        return InstalledCodexPet(
            id: manifest.id,
            displayName: manifest.displayName,
            description: manifest.description,
            spritesheetURL: spritesheetURL
        )
    }

    private static func validatedSpritesheetURL(
        path: String,
        petDirectory: URL,
        fileManager: FileManager
    ) throws -> URL {
        let pathComponents = URL(fileURLWithPath: path).pathComponents
        guard !path.isEmpty,
              !path.hasPrefix("/"),
              !pathComponents.contains("..") else {
            throw DiscoveryError.invalidSpritesheetPath(petDirectory, path)
        }

        let resolvedDirectory = petDirectory.resolvingSymlinksInPath().standardizedFileURL
        let resolvedSpritesheet = resolvedDirectory
            .appendingPathComponent(path, isDirectory: false)
            .resolvingSymlinksInPath()
            .standardizedFileURL
        let directoryPrefix = resolvedDirectory.path.hasSuffix("/")
            ? resolvedDirectory.path
            : resolvedDirectory.path + "/"

        guard resolvedSpritesheet.path.hasPrefix(directoryPrefix) else {
            throw DiscoveryError.invalidSpritesheetPath(petDirectory, path)
        }

        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: resolvedSpritesheet.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            throw DiscoveryError.missingSpritesheet(resolvedSpritesheet)
        }
        return resolvedSpritesheet
    }

    private struct Manifest: Decodable {
        let id: String
        let displayName: String
        let description: String
        let spriteVersionNumber: Int
        let spritesheetPath: String
    }
}

protocol DesktopPetPassportPersisting: AnyObject {
    func load() throws -> DesktopPetPassport?
    func save(_ passport: DesktopPetPassport) throws
    func remove() throws
}

final class FileDesktopPetPassportRepository: DesktopPetPassportPersisting {
    let url: URL
    private let fileManager: FileManager

    init(url: URL, fileManager: FileManager = .default) {
        self.url = url
        self.fileManager = fileManager
    }

    func load() throws -> DesktopPetPassport? {
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(DesktopPetPassport.self, from: Data(contentsOf: url))
    }

    func save(_ passport: DesktopPetPassport) throws {
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(passport).write(to: url, options: .atomic)
    }

    func remove() throws {
        guard fileManager.fileExists(atPath: url.path) else { return }
        try fileManager.removeItem(at: url)
    }
}

enum DesktopPetLaunchContext {
    static func installedPets(
        homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true),
        fileManager: FileManager = .default
    ) -> [InstalledCodexPet] {
        let petsRoot = homeDirectory
            .appendingPathComponent(".codex", isDirectory: true)
            .appendingPathComponent("pets", isDirectory: true)
        guard let pets = try? CodexPetLibrary.discoverValidPets(
            petsRootURL: petsRoot,
            fileManager: fileManager
        ) else {
            return []
        }

        // The submission intentionally retires the old Hubble Kebi actor.
        // Other local Codex Pet v2 packages remain owner-controlled choices.
        return pets.filter { $0.id.lowercased() != "kebi" }
    }

    static func passportRepository(
        arguments: [String] = CommandLine.arguments,
        fileManager: FileManager = .default
    ) -> FileDesktopPetPassportRepository {
#if DEBUG
        if let flagIndex = arguments.firstIndex(of: "--pet-passport-path"),
           arguments.indices.contains(flagIndex + 1) {
            let candidate = URL(fileURLWithPath: arguments[flagIndex + 1]).standardizedFileURL
            let demoDirectory = candidate.deletingLastPathComponent()
            let resolvedDemoDirectory = demoDirectory.resolvingSymlinksInPath().standardizedFileURL
            let allowedPrefixes = [
                "hubble-desktop-submission-demo-",
                "hubble-desktop-codex-experiment-"
            ]
            let temporaryRoot = demoDirectory.deletingLastPathComponent().path
            let resolvedTemporaryRoot = resolvedDemoDirectory.deletingLastPathComponent().path
            if candidate.lastPathComponent == "pet-passport.json",
               ["/tmp", "/private/tmp"].contains(temporaryRoot),
               ["/tmp", "/private/tmp"].contains(resolvedTemporaryRoot),
               resolvedDemoDirectory.lastPathComponent == demoDirectory.lastPathComponent,
               allowedPrefixes.contains(where: {
                   demoDirectory.lastPathComponent.hasPrefix($0)
                       && demoDirectory.lastPathComponent.count > $0.count
               }) {
                return FileDesktopPetPassportRepository(url: candidate, fileManager: fileManager)
            }
        }
#endif
        let applicationSupport = (try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        )) ?? URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        return FileDesktopPetPassportRepository(
            url: applicationSupport
                .appendingPathComponent("HubbleDesktop", isDirectory: true)
                .appendingPathComponent("desktop-pet-passport-v1.json"),
            fileManager: fileManager
        )
    }
}

/// Keeps the asset hand-off thread-safe without making renderer or session state authoritative.
final class DesktopPetAssetSource: @unchecked Sendable {
    private let lock = NSLock()
    private var selectedURL: URL?

    var currentPetURL: URL? {
        lock.lock()
        defer { lock.unlock() }
        return selectedURL
    }

    func setPetURL(_ url: URL?) {
        lock.lock()
        selectedURL = url?.standardizedFileURL
        lock.unlock()
    }
}
