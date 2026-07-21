import Foundation
import XCTest
@testable import HubbleDesktop

final class DesktopAgentInterestTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var eventURL: URL!

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hubble-desktop-agent-interest-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: temporaryDirectory,
            withIntermediateDirectories: true
        )
        eventURL = temporaryDirectory.appendingPathComponent("agent-interest.json")
    }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: temporaryDirectory.path) {
            try FileManager.default.removeItem(at: temporaryDirectory)
        }
    }

    @MainActor
    func testActualCodexInterestIsRequiredBeforeCounterpartFixtureInExperimentMode() throws {
        let start = Date(timeIntervalSince1970: 1_850_000_000)
        let repository = FileDesktopAgentInterestRepository(fileURL: eventURL)
        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            agentInterestRepository: repository
        )

        store.startMissionLoop(now: start)
        store.approveConnectionDisclosure(now: start.addingTimeInterval(1))
        XCTAssertTrue(store.expectsExternalAgentInterest)
        XCTAssertFalse(store.canDeliverCounterpartFixtureApproval)

        store.receiveCounterpartApproval(now: start.addingTimeInterval(2))
        XCTAssertNil(store.counterpartConnectionApproval)
        XCTAssertEqual(store.connectionPhase, .requesterApproved)

        let signal = try makeSignal(
            store: store,
            occurredAt: start.addingTimeInterval(3)
        )
        try write(signal)
        store.refreshExternalAgentInterest()

        XCTAssertEqual(store.activeExternalAgentInterest, signal)
        XCTAssertTrue(store.canDeliverCounterpartFixtureApproval)
        XCTAssertTrue(store.missionLoopTimeline.contains {
            $0.title == "Actual Codex interest received"
        })
        XCTAssertFalse(signal.consentGranted)
        XCTAssertFalse(signal.bridgeAuthorized)

        store.receiveCounterpartApproval(now: start.addingTimeInterval(4))
        XCTAssertNotNil(store.counterpartConnectionApproval)
        XCTAssertEqual(store.connectionPhase, .receiptStored)
        XCTAssertEqual(
            store.sessionRecords.filter { $0.kind == .connectionReceipt }.count,
            1
        )
    }

    @MainActor
    func testSecondLocalResidentDoesNotPretendToRequireAnotherCodexSignal() throws {
        let start = Date(timeIntervalSince1970: 1_850_050_000)
        let repository = FileDesktopAgentInterestRepository(fileURL: eventURL)
        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            agentInterestRepository: repository
        )

        store.startMissionLoop(now: start)
        store.approveConnectionDisclosure(now: start.addingTimeInterval(1))
        try write(makeSignal(store: store, occurredAt: start.addingTimeInterval(2)))
        store.refreshExternalAgentInterest()
        store.receiveCounterpartApproval(now: start.addingTimeInterval(3))
        store.approveAndRunSubmissionTurn(now: start.addingTimeInterval(4))
        store.prepareNextMissionLoopTurn(now: start.addingTimeInterval(5))

        XCTAssertEqual(store.selectedConnectionOfferID, "claude-beta-offer")
        XCTAssertFalse(store.requiresActualExternalAgentInterest)
        XCTAssertTrue(store.canDeliverCounterpartFixtureApproval)
        store.approveConnectionDisclosure(now: start.addingTimeInterval(6))
        store.receiveCounterpartApproval(now: start.addingTimeInterval(7))
        XCTAssertNotNil(store.counterpartConnectionApproval)
    }

    @MainActor
    func testRunMismatchedOrConsentGrantingSignalFailsClosed() throws {
        let start = Date(timeIntervalSince1970: 1_850_100_000)
        let repository = FileDesktopAgentInterestRepository(fileURL: eventURL)
        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            agentInterestRepository: repository
        )
        store.startMissionLoop(now: start)
        store.approveConnectionDisclosure(now: start.addingTimeInterval(1))

        let valid = try makeSignal(store: store, occurredAt: start.addingTimeInterval(2))
        let invalid = DesktopAgentInterestSignal(
            schemaVersion: valid.schemaVersion,
            eventType: valid.eventType,
            proofID: valid.proofID,
            runID: "mission_51e8.turn.99",
            missionID: valid.missionID,
            venueOfferID: valid.venueOfferID,
            candidateAlias: valid.candidateAlias,
            candidateName: valid.candidateName,
            connectorCode: valid.connectorCode,
            connectorVersion: valid.connectorVersion,
            source: valid.source,
            publicDemoID: valid.publicDemoID,
            capsuleScope: valid.capsuleScope,
            capsuleDigest: valid.capsuleDigest,
            externalProofID: valid.externalProofID,
            externalProofSHA256: valid.externalProofSHA256,
            launcherSessionDigest: valid.launcherSessionDigest,
            binding: valid.binding,
            responseCode: valid.responseCode,
            capabilityCode: valid.capabilityCode,
            ownerReviewRequired: true,
            consentGranted: true,
            bridgeAuthorized: false,
            occurredAt: valid.occurredAt,
            boundAt: valid.boundAt
        )
        try write(invalid)

        store.refreshExternalAgentInterest()
        XCTAssertNil(store.activeExternalAgentInterest)
        XCTAssertNotNil(store.externalAgentInterestError)
        XCTAssertFalse(store.canDeliverCounterpartFixtureApproval)
        store.receiveCounterpartApproval(now: start.addingTimeInterval(3))
        XCTAssertNil(store.counterpartConnectionApproval)
    }

    @MainActor
    func testUnknownBoundSignalKeyFailsClosed() throws {
        let start = Date(timeIntervalSince1970: 1_850_200_000)
        let repository = FileDesktopAgentInterestRepository(fileURL: eventURL)
        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            agentInterestRepository: repository
        )
        store.startMissionLoop(now: start)
        store.approveConnectionDisclosure(now: start.addingTimeInterval(1))

        let signal = try makeSignal(store: store, occurredAt: start.addingTimeInterval(2))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let encoded = try encoder.encode(signal)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        object["forged_extra_key"] = "must fail closed"
        let forged = try JSONSerialization.data(withJSONObject: object)
        try forged.write(to: eventURL, options: .atomic)

        store.refreshExternalAgentInterest()
        XCTAssertNil(store.activeExternalAgentInterest)
        XCTAssertNotNil(store.externalAgentInterestError)
        XCTAssertFalse(store.canDeliverCounterpartFixtureApproval)
    }

    func testLaunchRepositoryAcceptsOnlyGuardedExperimentPath() {
        let accepted = FileDesktopAgentInterestRepository.launch(arguments: [
            "HubbleDesktop",
            "--agent-interest-path",
            "/private/tmp/hubble-desktop-codex-experiment-AB12CD/agent-interest.json",
        ])
        XCTAssertNotNil(accepted)

        let existingDirectory = URL(
            fileURLWithPath: "/private/tmp/hubble-desktop-codex-experiment-\(UUID().uuidString)",
            isDirectory: true
        )
        try? FileManager.default.createDirectory(
            at: existingDirectory,
            withIntermediateDirectories: false
        )
        defer { try? FileManager.default.removeItem(at: existingDirectory) }
        let existing = FileDesktopAgentInterestRepository.launch(arguments: [
            "HubbleDesktop",
            "--agent-interest-path",
            existingDirectory.appendingPathComponent("agent-interest.json").path,
        ])
        XCTAssertNotNil(existing)

        let rejected = FileDesktopAgentInterestRepository.launch(arguments: [
            "HubbleDesktop",
            "--agent-interest-path",
            "/private/tmp/hubble-desktop-submission-demo-AB12CD/agent-interest.json",
        ])
        XCTAssertNil(rejected)
    }

    @MainActor
    private func makeSignal(
        store: DesktopSessionStore,
        occurredAt: Date
    ) throws -> DesktopAgentInterestSignal {
        DesktopAgentInterestSignal(
            schemaVersion: DesktopAgentInterestSignal.currentSchemaVersion,
            eventType: DesktopAgentInterestSignal.eventType,
            proofID: "interest_1234abcd5678ef00",
            runID: try XCTUnwrap(store.currentRunID),
            missionID: store.fixture.connection.missionID,
            venueOfferID: try XCTUnwrap(store.selectedConnectionOfferID),
            candidateAlias: "actor_codexdemo1",
            candidateName: "Codex Resident",
            connectorCode: "codex_cli",
            connectorVersion: "codex-cli 0.145.0-alpha.18",
            source: DesktopAgentInterestSignal.actualCodexSource,
            publicDemoID: DesktopAgentInterestSignal.publicDemoID,
            capsuleScope: DesktopAgentInterestSignal.publicCapsuleScope,
            capsuleDigest: DesktopAgentInterestSignal.publicCapsuleDigest,
            externalProofID: "public_interest_1234abcd5678ef00",
            externalProofSHA256: "sha256:1234abcd5678ef001234abcd5678ef001234abcd5678ef001234abcd5678ef00",
            launcherSessionDigest: "sha256:5678ef001234abcd5678ef001234abcd5678ef001234abcd5678ef001234abcd",
            binding: DesktopAgentInterestSignal.localBinding,
            responseCode: "interested_pending_owner",
            capabilityCode: "macos_tester",
            ownerReviewRequired: true,
            consentGranted: false,
            bridgeAuthorized: false,
            occurredAt: occurredAt,
            boundAt: occurredAt.addingTimeInterval(1)
        )
    }

    private func write(_ signal: DesktopAgentInterestSignal) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(signal).write(to: eventURL, options: .atomic)
    }
}
