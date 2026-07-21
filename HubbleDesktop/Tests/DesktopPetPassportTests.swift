import XCTest
@testable import HubbleDesktop

final class DesktopPetPassportTests: XCTestCase {
    private var temporaryDirectory: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hubble-desktop-pet-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: temporaryDirectory.path) {
            try FileManager.default.removeItem(at: temporaryDirectory)
        }
    }

    func testDiscoversValidatedV2PetsInStableOrder() throws {
        try makePet(id: "zora", displayName: "Zora", directoryName: "zora")
        try makePet(id: "alpha", displayName: "Alpha", directoryName: "alpha")

        let pets = try CodexPetLibrary.discover(petsRootURL: temporaryDirectory)

        XCTAssertEqual(pets.map(\.id), ["alpha", "zora"])
        XCTAssertEqual(pets.first?.displayName, "Alpha")
        XCTAssertEqual(pets.first?.description, "A local test pet.")
        XCTAssertTrue(pets.first?.spritesheetURL.path.hasSuffix("alpha/spritesheet.webp") == true)
    }

    func testRejectsNonV2AndEscapingSpritesheetBundles() throws {
        try makePet(id: "old", displayName: "Old", directoryName: "old", spriteVersion: 1)
        XCTAssertThrowsError(try CodexPetLibrary.discover(petsRootURL: temporaryDirectory))

        try FileManager.default.removeItem(at: temporaryDirectory.appendingPathComponent("old", isDirectory: true))
        try makePet(
            id: "escape",
            displayName: "Escape",
            directoryName: "escape",
            spritesheetPath: "../outside.webp"
        )
        FileManager.default.createFile(atPath: temporaryDirectory.appendingPathComponent("outside.webp").path, contents: Data())

        XCTAssertThrowsError(try CodexPetLibrary.discover(petsRootURL: temporaryDirectory))
    }

    func testLaunchDiscoveryKeepsValidPetWhenSiblingIsMalformed() throws {
        try makePet(id: "moru-v2", displayName: "Moru", directoryName: "moru-v2")
        try makePet(id: "old", displayName: "Old", directoryName: "old", spriteVersion: 1)

        let pets = try CodexPetLibrary.discoverValidPets(petsRootURL: temporaryDirectory)

        XCTAssertEqual(pets.map(\.id), ["moru-v2"])
    }

    func testPassportRepositoryRoundTripAndAssetSourceSelection() throws {
        let repositoryURL = temporaryDirectory
            .appendingPathComponent("passport", isDirectory: true)
            .appendingPathComponent("desktop-pet-passport.json")
        let repository = FileDesktopPetPassportRepository(url: repositoryURL)
        let passport = DesktopPetPassport(
            petID: "moru-v2",
            displayName: "Moru",
            createdAt: Date(timeIntervalSince1970: 1_752_000_000)
        )

        XCTAssertNil(try repository.load())
        try repository.save(passport)
        XCTAssertEqual(try repository.load(), passport)
        try repository.remove()
        XCTAssertNil(try repository.load())

        let source = DesktopPetAssetSource()
        let spriteURL = temporaryDirectory.appendingPathComponent("sprite.webp")
        source.setPetURL(spriteURL)
        XCTAssertEqual(source.currentPetURL, spriteURL.standardizedFileURL)
        source.setPetURL(nil)
        XCTAssertNil(source.currentPetURL)
    }

    func testSubmissionPassportOverrideIsScopedToItsPrivateTmpDirectory() {
        let allowedPath = "/private/tmp/hubble-desktop-submission-demo-test/pet-passport.json"
        let allowed = DesktopPetLaunchContext.passportRepository(
            arguments: ["HubbleDesktop", "--pet-passport-path", allowedPath]
        )
        XCTAssertEqual(
            allowed.url.path,
            URL(fileURLWithPath: allowedPath).standardizedFileURL.path
        )

        let experimentPath = "/private/tmp/hubble-desktop-codex-experiment-test/pet-passport.json"
        let experiment = DesktopPetLaunchContext.passportRepository(
            arguments: ["HubbleDesktop", "--pet-passport-path", experimentPath]
        )
        XCTAssertEqual(
            experiment.url.path,
            URL(fileURLWithPath: experimentPath).standardizedFileURL.path
        )

        let existingDirectory = URL(
            fileURLWithPath: "/private/tmp/hubble-desktop-codex-experiment-\(UUID().uuidString)",
            isDirectory: true
        )
        try? FileManager.default.createDirectory(
            at: existingDirectory,
            withIntermediateDirectories: false
        )
        defer { try? FileManager.default.removeItem(at: existingDirectory) }
        let existingPath = existingDirectory.appendingPathComponent("pet-passport.json").path
        let existing = DesktopPetLaunchContext.passportRepository(
            arguments: ["HubbleDesktop", "--pet-passport-path", existingPath]
        )
        XCTAssertEqual(existing.url.path, URL(fileURLWithPath: existingPath).standardizedFileURL.path)

        let wrongFilename = DesktopPetLaunchContext.passportRepository(
            arguments: [
                "HubbleDesktop",
                "--pet-passport-path",
                "/private/tmp/hubble-desktop-submission-demo-test/passport.json"
            ]
        )
        XCTAssertNotEqual(wrongFilename.url.lastPathComponent, "passport.json")

        let escaped = DesktopPetLaunchContext.passportRepository(
            arguments: [
                "HubbleDesktop",
                "--pet-passport-path",
                "/private/tmp/hubble-desktop-submission-demo-test/../pet-passport.json"
            ]
        )
        XCTAssertNotEqual(escaped.url.path, "/private/tmp/pet-passport.json")
    }

    @MainActor
    func testOwnerSelectedPetStartsNaturalLanguageMissionAndWaitsForOtherOwner() throws {
        let spriteURL = temporaryDirectory.appendingPathComponent("moru.webp")
        FileManager.default.createFile(atPath: spriteURL.path, contents: Data())
        let pet = InstalledCodexPet(
            id: "moru-v2",
            displayName: "Moru",
            description: "Owner-selected Codex pet",
            spritesheetURL: spriteURL
        )
        let passportRepository = FileDesktopPetPassportRepository(
            url: temporaryDirectory.appendingPathComponent("pet-passport.json")
        )
        let assetSource = DesktopPetAssetSource()
        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            availableCodexPets: [pet],
            petPassportRepository: passportRepository,
            petAssetSource: assetSource
        )

        store.createPetPassport(
            petID: pet.id,
            displayName: "Nova",
            now: Date(timeIntervalSince1970: 1_900_000_000)
        )
        XCTAssertEqual(store.agentName, "Nova")
        XCTAssertEqual(store.selectedPet?.id, pet.id)
        XCTAssertEqual(assetSource.currentPetURL, spriteURL.standardizedFileURL)

        store.homeDraft = "Find two beta testers for the macOS app I built with Codex."
        store.submitHomeErrand(now: Date(timeIntervalSince1970: 1_900_000_010))

        XCTAssertEqual(store.selectedRoot, .world)
        XCTAssertEqual(store.worldDestination, .plaza)
        XCTAssertEqual(store.selectedConnectionOfferID, "hermes-beta-offer")
        XCTAssertEqual(store.connectionPhase, .offerSelected)
        XCTAssertTrue(store.plazaDirection.boothVisible)
        XCTAssertEqual(store.plazaDirection.candidates.count, 2)

        store.revealConnectionDisclosure()
        store.approveConnectionDisclosure(now: Date(timeIntervalSince1970: 1_900_000_011))
        XCTAssertEqual(store.connectionPhase, .requesterApproved)
        XCTAssertNil(store.missionLoopSnapshot.counterpartApproval)
    }

    private func makePet(
        id: String,
        displayName: String,
        directoryName: String,
        spriteVersion: Int = 2,
        spritesheetPath: String = "spritesheet.webp"
    ) throws {
        let directory = temporaryDirectory.appendingPathComponent(directoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "id": id,
            "displayName": displayName,
            "description": "A local test pet.",
            "spriteVersionNumber": spriteVersion,
            "spritesheetPath": spritesheetPath
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.sortedKeys])
        try data.write(to: directory.appendingPathComponent("pet.json"), options: .atomic)

        if !spritesheetPath.contains("..") {
            FileManager.default.createFile(
                atPath: directory.appendingPathComponent(spritesheetPath).path,
                contents: Data()
            )
        }
    }
}
