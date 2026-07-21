import Foundation

enum FixtureStoreError: Error, LocalizedError {
    case missingResource
    case unreadableResource(Error)

    var errorDescription: String? {
        switch self {
        case .missingResource:
            return "desktop-fixture.json is missing from the HubbleDesktop bundle."
        case .unreadableResource(let error):
            return "desktop-fixture.json could not be decoded: \(error.localizedDescription)"
        }
    }
}

enum FixtureStore {
    private final class BundleToken {}

    static func loadBundled() throws -> DesktopFixture {
        let bundle = Bundle(for: BundleToken.self)
        guard let url = bundle.url(forResource: "desktop-fixture", withExtension: "json") else {
            throw FixtureStoreError.missingResource
        }
        return try load(from: url)
    }

    static func load(from url: URL) throws -> DesktopFixture {
        do {
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            return try JSONDecoder().decode(DesktopFixture.self, from: data)
        } catch {
            throw FixtureStoreError.unreadableResource(error)
        }
    }
}
