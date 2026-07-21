import Combine
import Foundation

@MainActor
final class DesktopSessionStore: ObservableObject {
    let fixture: DesktopFixture
    let rendererLifecycle: RendererLifecycleStore
    let availableCodexPets: [InstalledCodexPet]

    @Published var selectedRoot: HubbleRoot
    @Published var homeDraft = ""
    @Published var homeNotice: String?
    @Published var worldDestination: WorldDestination = .nightBazaar
    @Published var worldDisclosureExpanded = false
    @Published private(set) var missionLoopSnapshot: DesktopMissionLoopSnapshot
    @Published private(set) var missionLoopPersistenceError: String?
    @Published var selectedRoom: SocialRoom = .friendHideout
    @Published private(set) var introductionBeatStarted = false
    @Published private(set) var roomBeatPhase: DesktopRoomBeatPhase = .available
    @Published var recordFilter: RecordFilter = .all
    @Published var recordsSearch = ""
    @Published var selectedRecordID: DesktopRecord.ID?
    @Published private(set) var petPassport: DesktopPetPassport?
    @Published private(set) var petPassportError: String?
    @Published private(set) var externalAgentInterest: DesktopAgentInterestSignal?
    @Published private(set) var externalAgentInterestError: String?
    private let missionLoopRepository: DesktopMissionLoopPersisting?
    private let petPassportRepository: DesktopPetPassportPersisting?
    private let petAssetSource: DesktopPetAssetSource
    private let agentInterestRepository: DesktopAgentInterestReading?
    private let missionLoopRestoreBlocked: Bool
    private var activeRoomBeatRequestID: UUID?

    init(
        fixture: DesktopFixture,
        selectedRoot: HubbleRoot = .home,
        rendererLifecycle: RendererLifecycleStore? = nil,
        missionLoopRepository: DesktopMissionLoopPersisting? = nil,
        availableCodexPets: [InstalledCodexPet] = [],
        petPassportRepository: DesktopPetPassportPersisting? = nil,
        petAssetSource: DesktopPetAssetSource = DesktopPetAssetSource(),
        agentInterestRepository: DesktopAgentInterestReading? = nil
    ) {
        self.fixture = fixture
        self.selectedRoot = selectedRoot
        self.rendererLifecycle = rendererLifecycle ?? RendererLifecycleStore()
        self.missionLoopRepository = missionLoopRepository
        self.availableCodexPets = availableCodexPets
        self.petPassportRepository = petPassportRepository
        self.petAssetSource = petAssetSource
        self.agentInterestRepository = agentInterestRepository
        self.externalAgentInterest = nil
        self.externalAgentInterestError = nil
        self.selectedRecordID = fixture.records.first?.id

        var loadedPetPassport: DesktopPetPassport?
        var petLoadError: String?
        if let petPassportRepository {
            do {
                if let candidate = try petPassportRepository.load(),
                   availableCodexPets.contains(where: { $0.id == candidate.petID }) {
                    loadedPetPassport = candidate
                }
            } catch {
                petLoadError = "Your local pet passport could not be restored. Choose the pet again."
            }
        }
        self.petPassport = loadedPetPassport
        self.petPassportError = petLoadError
        self.petAssetSource.setPetURL(
            loadedPetPassport.flatMap { passport in
                availableCodexPets.first { $0.id == passport.petID }?.spritesheetURL
            }
        )

        var loadedSnapshot = DesktopMissionLoopSnapshot.fresh
        var loadError: String?
        if let missionLoopRepository {
            do {
                if let candidate = try missionLoopRepository.load() {
                    guard Self.isValid(candidate, for: fixture) else {
                        throw MissionLoopStateError.invalidSnapshot
                    }
                    loadedSnapshot = candidate
                }
            } catch {
                loadError = "Mission loop restore failed. Automatic execution is blocked until a valid local snapshot is available."
            }
        }
        self.missionLoopSnapshot = loadedSnapshot
        self.missionLoopPersistenceError = loadError
        self.missionLoopRestoreBlocked = loadError != nil
    }

    func selectRoot(_ root: HubbleRoot) {
        selectedRoot = root
    }

    var selectedPet: InstalledCodexPet? {
        guard let petPassport else { return nil }
        return availableCodexPets.first { $0.id == petPassport.petID }
    }

    var agentName: String {
        petPassport?.displayName ?? fixture.identity.agentName
    }

    func createPetPassport(
        petID: InstalledCodexPet.ID,
        displayName: String,
        now: Date = Date()
    ) {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty,
              trimmedName.count <= 32,
              let pet = availableCodexPets.first(where: { $0.id == petID }) else {
            petPassportError = "Choose a local Codex pet and give it a short name."
            return
        }
        let passport = DesktopPetPassport(
            petID: pet.id,
            displayName: trimmedName,
            createdAt: now
        )
        do {
            try petPassportRepository?.save(passport)
            petPassport = passport
            petPassportError = nil
            petAssetSource.setPetURL(pet.spritesheetURL)
            selectedRoot = .home
        } catch {
            petPassportError = "The local pet passport could not be saved."
        }
    }

    /// HOME 부재/귀가 연출의 문구 — 선택한 Codex 펫이 어디에 있고 무엇을 기다리는지.
    var kebiPresenceTitle: String {
        switch worldDirection.stage {
        case .home:
            return "\(agentName) is home"
        case .plazaOnly, .approachingBetaLab, .waitingCounterpart:
            return "\(agentName) is out in the Plaza"
        case .ownerCheckpoint:
            return "\(agentName) came back with a question"
        case .authorizedHold:
            return "Waiting for the approved result"
        case .returnedResult:
            return "\(agentName) brought the result home"
        case .blocked:
            return "\(agentName) stopped safely"
        }
    }

    var kebiPresenceDetail: String {
        switch worldDirection.stage {
        case .home:
            return "Ask for a person, an opportunity, or your first customer in one sentence."
        case .plazaOnly:
            return "This offer has no Night Bazaar venue evidence, so it stays in the Plaza."
        case .approachingBetaLab:
            return "Stopped at the disclosure checkpoint outside Beta Lab."
        case .waitingCounterpart:
            return "Waiting for the other owner's separate local replay."
        case .ownerCheckpoint:
            return "No action runs before the exact owner approval."
        case .authorizedHold:
            return "Approval is recorded; return waits for a Result Receipt."
        case .returnedResult:
            return worldDirection.resultReceiptID.map { "RESULT RECEIPT · \($0)" }
                ?? "Result saved in native RECORDS."
        case .blocked:
            return missionLoopPersistenceError ?? "A valid local snapshot is required."
        }
    }

    func applyHomeCommand(_ command: String) {
        homeNotice = nil
        switch command {
        case "/NOTE":
            recordFilter = .all
            selectedRoot = .records
        case "/SCHEDULE", "/TODAY":
            recordFilter = .today
            selectedRoot = .records
        case "/FIND":
            recordFilter = .all
            selectedRoot = .records
        case "/PLAZA":
            worldDestination = .plaza
            selectedRoot = .world
        case "/MARKET":
            worldDestination = .nightBazaar
            selectedRoot = .world
        case "/PLAYGROUND", "/ROOM":
            selectedRoom = .friendHideout
            selectedRoot = .rooms
        default:
            homeDraft = command
        }
    }

    var missionDisplayTitle: String {
        let sentence = homeDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return sentence.isEmpty ? fixture.connection.missionTitle : sentence
    }

    func submitHomeErrand(now: Date = Date()) {
        guard !homeDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        homeNotice = nil
        registerConnectionMission(now: now)
        startMissionLoop(now: now.addingTimeInterval(0.2))
        worldDestination = .plaza
        selectedRoot = .world
    }

    var selectedRendererKind: RendererKind? {
        switch selectedRoot {
        case .home:
            return nil
        case .world:
            return worldDestination == .nightBazaar ? .world : .plaza
        case .rooms:
            return selectedRoom == .friendHideout || selectedRoom == .betaTestIntroduction ? .rooms : nil
        case .records:
            return nil
        }
    }

    var connectionMissionRegisteredAt: Date? { missionLoopSnapshot.missionRegisteredAt }
    var selectedConnectionOfferID: ConnectionOfferFixture.ID? { missionLoopSnapshot.selectedOfferID }
    var connectionDisclosureExpanded: Bool { missionLoopSnapshot.disclosureExpanded }
    var requesterConnectionApproval: ConnectionApproval? { missionLoopSnapshot.requesterApproval }
    var counterpartConnectionApproval: ConnectionApproval? { missionLoopSnapshot.counterpartApproval }
    var connectionBridgeOpenedAt: Date? { missionLoopSnapshot.bridgeOpenedAt }
    var sessionRecords: [DesktopRecord] { missionLoopSnapshot.sessionRecords }
    var missionLoopIsArmed: Bool { missionLoopSnapshot.isArmed }
    var missionLoopTimeline: [DesktopMissionLoopEvent] { missionLoopSnapshot.timeline }
    var expectsExternalAgentInterest: Bool { agentInterestRepository != nil }
    var requiresActualExternalAgentInterest: Bool {
        expectsExternalAgentInterest && selectedConnectionOfferID == "hermes-beta-offer"
    }

    var activeExternalAgentInterest: DesktopAgentInterestSignal? {
        guard let signal = externalAgentInterest,
              signal.runID == currentRunID,
              signal.missionID == fixture.connection.missionID,
              signal.venueOfferID == selectedConnectionOfferID else { return nil }
        return signal
    }

    var canDeliverCounterpartFixtureApproval: Bool {
        !requiresActualExternalAgentInterest || activeExternalAgentInterest != nil
    }
    var completedConnectionOfferIDs: Set<ConnectionOfferFixture.ID> {
        Set(sessionRecords.compactMap { record in
            guard record.kind == .missionResultReceipt else { return nil }
            return record.missionResultEvidence?.offerID
        })
    }

    var canOpenIntroductionRoom: Bool {
        missionLoopResultCount >= fixture.connection.targetResultCount
    }

    var isIntroductionRoom: Bool {
        selectedRoom == .betaTestIntroduction
    }

    func openIntroductionRoom() {
        guard canOpenIntroductionRoom else { return }
        selectedRoom = .betaTestIntroduction
        introductionBeatStarted = false
        selectedRoot = .rooms
    }

    func startIntroductionBeat() {
        guard isIntroductionRoom, canOpenIntroductionRoom else { return }
        introductionBeatStarted = true
    }
    var isWatchingRoom: Bool { roomBeatPhase.isInProgress }
    var selectedReaction: RoomReaction? {
        if case .reacted(_, let reaction) = roomBeatPhase { return reaction }
        return nil
    }

    var selectedConnectionOffer: ConnectionOfferFixture? {
        guard let selectedConnectionOfferID else { return nil }
        return fixture.connection.offers.first { $0.id == selectedConnectionOfferID }
    }

    var currentRunID: String? { missionLoopSnapshot.currentRunID }

    var currentRunOnceKey: String? {
        guard let currentRunID, let selectedConnectionOfferID else { return nil }
        return [
            currentRunID,
            fixture.connection.missionID,
            selectedConnectionOfferID,
            fixture.connection.disclosureRevision,
            fixture.connection.actionID,
            fixture.connection.actionRevision
        ].joined(separator: "|")
    }

    var currentConnectionReceiptID: String? {
        currentRunID.map { "connection-receipt-\($0)" }
    }

    var currentMissionResultReceiptID: String? {
        currentRunID.map { "mission-result-\($0)" }
    }

    private var currentConnectionReceipt: DesktopRecord? {
        guard let currentRunID,
              let selectedConnectionOfferID,
              let currentConnectionReceiptID,
              let currentRunOnceKey else { return nil }
        return sessionRecords.first { record in
            guard record.id == currentConnectionReceiptID,
                  record.kind == .connectionReceipt,
                  record.missionResultEvidence == nil,
                  let evidence = record.connectionEvidence else { return false }
            return evidence.runID == currentRunID
                && evidence.offerID == selectedConnectionOfferID
                && evidence.runOnceKey == currentRunOnceKey
        }
    }

    private var currentMissionResultReceipt: DesktopRecord? {
        guard let currentRunID,
              let selectedConnectionOfferID,
              let currentMissionResultReceiptID,
              let currentRunOnceKey else { return nil }
        return sessionRecords.first { record in
            guard record.id == currentMissionResultReceiptID,
                  record.kind == .missionResultReceipt,
                  record.connectionEvidence == nil,
                  let evidence = record.missionResultEvidence else { return false }
            return evidence.runID == currentRunID
                && evidence.offerID == selectedConnectionOfferID
                && evidence.runOnceKey == currentRunOnceKey
        }
    }

    var connectionPhase: ConnectionJourneyPhase {
        if currentConnectionReceipt != nil {
            return .receiptStored
        }
        if connectionBridgeOpenedAt != nil { return .bridgeOpen }
        if connectionApprovalsMatch { return .counterpartApproved }
        if requesterConnectionApproval != nil { return .requesterApproved }
        if selectedConnectionOfferID != nil { return .offerSelected }
        if connectionMissionRegisteredAt != nil { return .missionRegistered }
        return .draft
    }

    var connectionApprovalsMatch: Bool {
        guard let currentRunID,
              let selectedConnectionOfferID,
              let requesterConnectionApproval,
              let counterpartConnectionApproval else { return false }
        return requesterConnectionApproval.ownerRole == .requester
            && counterpartConnectionApproval.ownerRole == .counterpart
            && requesterConnectionApproval.runID == currentRunID
            && counterpartConnectionApproval.runID == currentRunID
            && requesterConnectionApproval.missionID == fixture.connection.missionID
            && requesterConnectionApproval.missionID == counterpartConnectionApproval.missionID
            && requesterConnectionApproval.offerID == selectedConnectionOfferID
            && requesterConnectionApproval.offerID == counterpartConnectionApproval.offerID
            && requesterConnectionApproval.disclosureRevision == fixture.connection.disclosureRevision
            && requesterConnectionApproval.disclosureRevision == counterpartConnectionApproval.disclosureRevision
    }

    var connectionConsentCount: Int {
        if connectionApprovalsMatch { return 2 }
        if requesterConnectionApproval?.ownerRole == .requester { return 1 }
        return 0
    }

    var missionLoopResultCount: Int {
        sessionRecords.filter { $0.kind == .missionResultReceipt }.count
    }

    var missionLoopProgress: Double {
        let target = max(fixture.connection.targetResultCount, 1)
        return min(Double(missionLoopResultCount) / Double(target), 1)
    }

    /// The renderer receives this native-derived direction and nothing that can
    /// mutate Mission, approval, execution, or Receipt truth.
    var worldDirection: DesktopWorldDirection {
        let stage: DesktopWorldDirectionStage
        let hasBetaLabVenue = selectedConnectionOffer?.id == DesktopWorldDirection.betaLabOfferID
            && selectedConnectionOffer?.kind == .venue
        if missionLoopPersistenceError != nil {
            stage = .blocked
        } else if selectedConnectionOffer == nil {
            stage = .home
        } else if !hasBetaLabVenue {
            stage = .plazaOnly
        } else if currentMissionResultReceipt != nil
                    || missionLoopResultCount >= fixture.connection.targetResultCount {
            stage = .returnedResult
        } else if missionLoopRunApprovalIsValid {
            stage = .authorizedHold
        } else {
            switch connectionPhase {
            case .draft:
                stage = .home
            case .missionRegistered:
                stage = .plazaOnly
            case .offerSelected:
                stage = .approachingBetaLab
            case .requesterApproved:
                stage = .waitingCounterpart
            case .counterpartApproved, .bridgeOpen, .receiptStored:
                stage = .ownerCheckpoint
            }
        }

        let nativeResultReceiptID = currentMissionResultReceipt?.id
        let nativeConnectionReceiptID = currentConnectionReceipt?.id
        let resultReceiptID = stage == .returnedResult ? nativeResultReceiptID : nil
        let connectionReceiptID: String?
        switch stage {
        case .ownerCheckpoint, .authorizedHold, .returnedResult:
            connectionReceiptID = nativeConnectionReceiptID
        case .home, .plazaOnly, .approachingBetaLab, .waitingCounterpart, .blocked:
            connectionReceiptID = nil
        }
        let usesBetaLabVenue: Bool
        switch stage {
        case .approachingBetaLab, .waitingCounterpart, .ownerCheckpoint, .authorizedHold, .returnedResult:
            usesBetaLabVenue = true
        case .home, .plazaOnly, .blocked:
            usesBetaLabVenue = false
        }
        let revision = [
            currentRunID ?? "no-run",
            stage.rawValue,
            selectedConnectionOfferID ?? "no-offer",
            fixture.connection.disclosureRevision,
            fixture.connection.actionRevision,
            nativeConnectionReceiptID ?? "no-connection-receipt",
            nativeResultReceiptID ?? "no-result",
            String(missionLoopResultCount)
        ].joined(separator: "|")

        return DesktopWorldDirection(
            contractVersion: DesktopWorldDirection.currentContractVersion,
            revision: revision,
            stage: stage,
            runID: currentRunID,
            missionID: fixture.connection.missionID,
            offerID: selectedConnectionOfferID,
            disclosureRevision: fixture.connection.disclosureRevision,
            actionRevision: fixture.connection.actionRevision,
            connectionReceiptID: connectionReceiptID,
            venueID: usesBetaLabVenue ? DesktopWorldDirection.betaLabVenueID : nil,
            resultReceiptID: resultReceiptID,
            resultCount: missionLoopResultCount,
            resultTarget: max(fixture.connection.targetResultCount, 1),
            demoSandbox: true
        )
    }

    var plazaDirection: DesktopPlazaDirection {
        let candidates = fixture.connection.offers.filter { $0.kind == .person }.map { offer in
            let status: DesktopPlazaDirection.Candidate.Status
            if completedConnectionOfferIDs.contains(offer.id) {
                status = .connected
            } else if selectedConnectionOfferID == offer.id {
                status = .reviewing
            } else {
                status = .approaching
            }
            return DesktopPlazaDirection.Candidate(
                id: offer.id,
                name: offer.name,
                ownerName: offer.ownerName,
                headline: offer.headline,
                status: status
            )
        }
        let revision = [
            currentRunID ?? "no-run",
            selectedConnectionOfferID ?? "no-offer",
            String(missionLoopResultCount),
            String(connectionConsentCount),
            String(connectionMissionRegisteredAt?.timeIntervalSince1970 ?? 0)
        ].joined(separator: "|")
        return DesktopPlazaDirection(
            contractVersion: DesktopPlazaDirection.currentContractVersion,
            revision: revision,
            missionTitle: missionDisplayTitle,
            boothVisible: connectionMissionRegisteredAt != nil,
            resultCount: missionLoopResultCount,
            resultTarget: max(fixture.connection.targetResultCount, 1),
            candidates: candidates,
            demoSandbox: true
        )
    }

    var missionLoopRunApprovalIsValid: Bool {
        guard let approval = missionLoopSnapshot.ownerRunApproval,
              let currentRunID,
              let currentRunOnceKey else { return false }
        return approval.runID == currentRunID
            && approval.runOnceKey == currentRunOnceKey
            && approval.actionRevision == fixture.connection.actionRevision
    }

    var missionLoopPhase: MissionLoopPhase {
        if missionLoopPersistenceError != nil { return .failed }
        if missionLoopResultCount >= fixture.connection.targetResultCount { return .completed }
        if currentMissionResultReceipt != nil {
            return .coolingDown
        }
        if connectionPhase == .receiptStored {
            return missionLoopRunApprovalIsValid ? .readyToRun : .awaitingRunApproval
        }
        if requesterConnectionApproval != nil { return .awaitingCounterpartReplay }
        if selectedConnectionOfferID != nil { return .awaitingConnectionApproval }
        return .idle
    }

    var missionLoopStatusDetail: String {
        switch missionLoopPhase {
        case .idle:
            return "\(agentName) can prepare one safe local turn."
        case .awaitingConnectionApproval:
            return "\(agentName) stopped before sharing the mission capsule."
        case .awaitingCounterpartReplay:
            return "Waiting for the separately timestamped local counterpart replay."
        case .awaitingRunApproval:
            return "Bridge is recorded. Approve the exact local action before execution."
        case .readyToRun:
            return "One idempotent local turn is approved and ready."
        case .coolingDown:
            return "Result stored. The next turn waits for the cadence or RUN NEXT TURN."
        case .completed:
            return "The local demo result is stored. No real tester was contacted."
        case .failed:
            return missionLoopPersistenceError ?? "Local save failed."
        }
    }

    var allRecords: [DesktopRecord] {
        sessionRecords + fixture.records
    }

    func startMissionLoop(now: Date = Date()) {
        worldDestination = .plaza
        selectedRoot = .world

        var draft = missionLoopSnapshot
        draft.isArmed = true
        if draft.missionRegisteredAt == nil {
            draft.missionRegisteredAt = now
        }
        if draft.currentRunID == nil || currentRunHasResult(in: draft) {
            guard prepareNextTurn(in: &draft, now: now) else {
                draft.isArmed = false
                _ = commit(draft)
                return
            }
        } else if draft.selectedOfferID == nil {
            guard selectNextUnusedOfferForCurrentRun(in: &draft, now: now) else { return }
        }
        _ = commit(draft)
    }

    func pauseMissionLoop() {
        var draft = missionLoopSnapshot
        draft.isArmed = false
        draft.nextRunAt = nil
        _ = commit(draft)
    }

    func registerConnectionMission(now: Date = Date()) {
        worldDestination = .plaza
        selectedRoot = .world
        guard connectionMissionRegisteredAt == nil else { return }
        var draft = missionLoopSnapshot
        draft.missionRegisteredAt = now
        appendTimeline(
            to: &draft,
            runID: "mission",
            at: now,
            title: "Mission registered",
            detail: "Only the approved fixture sentence entered Plaza."
        )
        _ = commit(draft)
    }

    func selectConnectionOffer(_ offerID: ConnectionOfferFixture.ID, now: Date = Date()) {
        guard connectionPhase == .missionRegistered || connectionPhase == .offerSelected,
              fixture.connection.offers.contains(where: { $0.id == offerID }),
              !completedConnectionOfferIDs.contains(offerID) else { return }
        var draft = missionLoopSnapshot
        externalAgentInterest = nil
        externalAgentInterestError = nil
        if draft.currentRunID == nil {
            draft.attemptNumber += 1
            draft.currentRunID = runID(for: draft.attemptNumber)
        }
        draft.selectedOfferID = offerID
        draft.disclosureExpanded = false
        draft.requesterApproval = nil
        draft.counterpartApproval = nil
        draft.bridgeOpenedAt = nil
        draft.ownerRunApproval = nil
        draft.nextRunAt = nil
        appendTimeline(
            to: &draft,
            runID: draft.currentRunID ?? "unknown",
            at: now,
            title: "Offer selected",
            detail: "\(agentName) stopped at the disclosure checkpoint."
        )
        _ = commit(draft)
    }

    func revealConnectionDisclosure() {
        guard connectionPhase == .offerSelected else { return }
        var draft = missionLoopSnapshot
        draft.disclosureExpanded = true
        _ = commit(draft)
    }

    func declineConnectionOffer() {
        guard connectionPhase == .offerSelected else { return }
        var draft = missionLoopSnapshot
        externalAgentInterest = nil
        externalAgentInterestError = nil
        let declinedRunID = draft.currentRunID
        draft.selectedOfferID = nil
        draft.disclosureExpanded = false
        draft.requesterApproval = nil
        draft.counterpartApproval = nil
        draft.bridgeOpenedAt = nil
        draft.ownerRunApproval = nil
        draft.isArmed = false
        draft.nextRunAt = nil
        if let declinedRunID {
            draft.timeline.removeAll { $0.runID == declinedRunID }
        }
        _ = commit(draft)
    }

    func approveConnectionDisclosure(now: Date = Date()) {
        guard connectionPhase == .offerSelected,
              selectedConnectionOffer != nil,
              let selectedConnectionOfferID,
              let currentRunID,
              connectionDisclosureExpanded else { return }
        var draft = missionLoopSnapshot
        draft.requesterApproval = ConnectionApproval(
            ownerRole: .requester,
            runID: currentRunID,
            missionID: fixture.connection.missionID,
            offerID: selectedConnectionOfferID,
            disclosureRevision: fixture.connection.disclosureRevision,
            approvedAt: now
        )
        _ = commit(draft)
    }

    func receiveCounterpartApproval(now: Date = Date()) {
        guard connectionPhase == .requesterApproved,
              canDeliverCounterpartFixtureApproval,
              let selectedConnectionOfferID,
              let currentRunID else { return }
        var draft = missionLoopSnapshot
        draft.counterpartApproval = ConnectionApproval(
            ownerRole: .counterpart,
            runID: currentRunID,
            missionID: fixture.connection.missionID,
            offerID: selectedConnectionOfferID,
            disclosureRevision: fixture.connection.disclosureRevision,
            approvedAt: now
        )

        if draft.isArmed {
            draft.bridgeOpenedAt = now
            insertConnectionReceiptIfNeeded(into: &draft, storedAt: now)
            appendTimeline(
                to: &draft,
                runID: currentRunID,
                at: now,
                title: "Bridge checkpoint recorded",
                detail: "Both local fixture approvals matched. Execution still needs owner run approval."
            )
        }
        _ = commit(draft)
    }

    func refreshExternalAgentInterest() {
        guard requiresActualExternalAgentInterest, let agentInterestRepository else {
            externalAgentInterestError = nil
            return
        }
        do {
            guard let candidate = try agentInterestRepository.load() else { return }
            guard isValidExternalAgentInterest(candidate) else {
                externalAgentInterestError = "The external Codex signal did not match this approved run. Nothing advanced."
                return
            }
            guard externalAgentInterest?.proofID != candidate.proofID else { return }

            var draft = missionLoopSnapshot
            let timelineID = "\(candidate.runID).external-interest.\(candidate.proofID)"
            if !draft.timeline.contains(where: { $0.id == timelineID }) {
                draft.timeline.append(
                    DesktopMissionLoopEvent(
                        id: timelineID,
                        runID: candidate.runID,
                        occurredAt: candidate.occurredAt,
                        title: "Actual Codex interest received",
                        detail: "\(candidate.candidateName) responded to the fixed public demo capsule through actual Codex CLI. Hubble bound that proof to this approved local run; owner review is still required."
                    )
                )
                if draft.timeline.count > 12 {
                    draft.timeline.removeFirst(draft.timeline.count - 12)
                }
                guard commit(draft) else { return }
            }
            externalAgentInterest = candidate
            externalAgentInterestError = nil
        } catch {
            externalAgentInterestError = "The external Codex signal could not be decoded. Nothing advanced."
        }
    }

    func openConnectionBridge(now: Date = Date()) {
        guard connectionPhase == .counterpartApproved,
              connectionApprovalsMatch else { return }
        var draft = missionLoopSnapshot
        draft.bridgeOpenedAt = now
        _ = commit(draft)
    }

    func storeConnectionReceipt(now: Date = Date()) {
        guard connectionPhase == .bridgeOpen else { return }
        var draft = missionLoopSnapshot
        insertConnectionReceiptIfNeeded(into: &draft, storedAt: now)
        _ = commit(draft)
    }

    func approveMissionLoopRun(now: Date = Date()) {
        guard connectionPhase == .receiptStored,
              let currentRunID,
              let currentRunOnceKey,
              currentMissionResultReceipt == nil else { return }
        var draft = missionLoopSnapshot
        draft.isArmed = true
        draft.ownerRunApproval = DesktopOwnerRunApproval(
            runID: currentRunID,
            runOnceKey: currentRunOnceKey,
            actionRevision: fixture.connection.actionRevision,
            approvedAt: now
        )
        draft.nextRunAt = now
        appendTimeline(
            to: &draft,
            runID: currentRunID,
            at: now,
            title: "Owner approved one turn",
            detail: fixture.connection.actionTitle
        )
        _ = commit(draft)
    }

    func approveAndRunSubmissionTurn(now: Date = Date()) {
        approveMissionLoopRun(now: now)
        runMissionLoopOnce(now: now.addingTimeInterval(0.1))
    }

    func runMissionLoopOnce(now: Date = Date()) {
        guard missionLoopRunApprovalIsValid,
              let currentRunID,
              let currentRunOnceKey,
              let selectedConnectionOffer,
              let currentConnectionReceiptID,
              currentConnectionReceipt != nil,
              let ownerRunApproval = missionLoopSnapshot.ownerRunApproval,
              let currentMissionResultReceiptID,
              currentMissionResultReceipt == nil else { return }

        var draft = missionLoopSnapshot
        let evidence = MissionResultEvidence(
            runID: currentRunID,
            runOnceKey: currentRunOnceKey,
            missionID: fixture.connection.missionID,
            offerID: selectedConnectionOffer.id,
            disclosureReceiptID: currentConnectionReceiptID,
            actionID: fixture.connection.actionID,
            actionRevision: fixture.connection.actionRevision,
            ownerRunApproval: ownerRunApproval,
            executedAt: now,
            resultCode: "local_demo_signal_recorded"
        )
        draft.sessionRecords.insert(
            DesktopRecord(
                id: currentMissionResultReceiptID,
                kind: .missionResultReceipt,
                title: "Local turn completed with \(selectedConnectionOffer.name)",
                detail: "\(fixture.connection.localResultSummary) No message was sent and no tester was contacted.",
                dateLabel: "Today",
                provenance: "WORLD · Plaza · \(agentName) local fixture",
                sourceKey: "desktop.mission.loop.result.fixture.v1",
                syncState: .demoSandbox,
                connectionEvidence: nil,
                missionResultEvidence: evidence
            ),
            at: 0
        )

        let resultCount = draft.sessionRecords.filter { $0.kind == .missionResultReceipt }.count
        if resultCount >= fixture.connection.targetResultCount {
            draft.isArmed = false
            draft.nextRunAt = nil
        } else {
            draft.nextRunAt = now.addingTimeInterval(TimeInterval(fixture.connection.cadenceMinutes * 60))
        }
        appendTimeline(
            to: &draft,
            runID: currentRunID,
            at: now,
            title: "Result receipt stored · \(resultCount)/\(fixture.connection.targetResultCount)",
            detail: "One idempotent local turn finished."
        )
        _ = commit(draft)
    }

    func prepareNextMissionLoopTurn(now: Date = Date()) {
        guard missionLoopResultCount < fixture.connection.targetResultCount,
              currentRunHasResult(in: missionLoopSnapshot) else { return }
        var draft = missionLoopSnapshot
        guard prepareNextTurn(in: &draft, now: now) else { return }
        draft.nextRunAt = nil
        _ = commit(draft)
    }

    func runMissionLoopIfDue(now: Date = Date()) {
        guard missionLoopIsArmed, missionLoopPersistenceError == nil else { return }
        if missionLoopPhase == .readyToRun,
           missionLoopSnapshot.nextRunAt.map({ $0 <= now }) ?? true {
            runMissionLoopOnce(now: now)
        } else if missionLoopPhase == .coolingDown,
                  missionLoopSnapshot.nextRunAt.map({ $0 <= now }) == true {
            prepareNextMissionLoopTurn(now: now)
        } else if missionLoopPhase == .idle {
            startMissionLoop(now: now)
        }
    }

    @discardableResult
    func requestRoomBeatReplay() -> UUID? {
        guard !roomBeatPhase.isInProgress else { return nil }
        let requestID = UUID()
        activeRoomBeatRequestID = requestID
        roomBeatPhase = .starting
        return requestID
    }

    func confirmRoomBeatReplayRequest(requestID: UUID, started: Bool) {
        guard activeRoomBeatRequestID == requestID else { return }
        if !started, case .starting = roomBeatPhase {
            activeRoomBeatRequestID = nil
            roomBeatPhase = .failed("The renderer did not start the beat. The room stayed unchanged.")
        }
    }

    func receiveRoomBeatEvent(_ event: DesktopRoomBeatEvent) {
        switch event {
        case .replayStarted(let roomID, let eventID, let seed):
            guard case .starting = roomBeatPhase else { return }
            guard roomID == fixture.room.roomID,
                  eventID == fixture.room.eventID,
                  seed == fixture.room.seed else {
                activeRoomBeatRequestID = nil
                roomBeatPhase = .failed("The renderer returned a different event. The result stayed hidden.")
                return
            }
            roomBeatPhase = .playing(eventID: eventID)

        case .replayFinished(let result):
            let expectedPlaying: Bool
            if case .playing(let eventID) = roomBeatPhase {
                expectedPlaying = eventID == result.eventID
            } else {
                expectedPlaying = false
            }
            guard expectedPlaying,
                  result.roomID == fixture.room.roomID,
                  result.eventID == fixture.room.eventID,
                  result.seed == fixture.room.seed,
                  result.resultHash == fixture.room.expectedResultHash,
                  result.traceIDs.contains(fixture.room.traceID) else {
                if roomBeatPhase.isInProgress {
                    activeRoomBeatRequestID = nil
                    roomBeatPhase = .failed("The replay evidence did not match this room. The result stayed hidden.")
                }
                return
            }
            activeRoomBeatRequestID = nil
            roomBeatPhase = .resolved(result)
        }
    }

    func failRoomBeatIfTimedOut(requestID: UUID) {
        guard activeRoomBeatRequestID == requestID, roomBeatPhase.isInProgress else { return }
        activeRoomBeatRequestID = nil
        roomBeatPhase = .failed("The beat did not finish in time. The room stayed unchanged.")
    }

    func cancelRoomBeatForNavigation() {
        guard roomBeatPhase.isInProgress else { return }
        activeRoomBeatRequestID = nil
        roomBeatPhase = .failed("The replay stopped when the Room left the screen.")
    }

    func selectRoomReaction(_ reaction: RoomReaction) {
        switch roomBeatPhase {
        case .resolved(let result):
            roomBeatPhase = .reacted(result, reaction)
        case .reacted(let result, let selected):
            roomBeatPhase = selected == reaction ? .resolved(result) : .reacted(result, reaction)
        case .available, .starting, .playing, .failed:
            return
        }
    }

    func openConnectionReceipt() {
        guard let currentConnectionReceiptID, currentConnectionReceipt != nil else { return }
        recordsSearch = ""
        recordFilter = .world
        selectedRecordID = currentConnectionReceiptID
        selectedRoot = .records
    }

    func openMissionResultReceipt() {
        guard let currentMissionResultReceiptID, currentMissionResultReceipt != nil else { return }
        recordsSearch = ""
        recordFilter = .world
        selectedRecordID = currentMissionResultReceiptID
        selectedRoot = .records
    }

    var filteredRecords: [DesktopRecord] {
        let query = recordsSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let source = query.isEmpty
            ? allRecords.filter(matchesSelectedFilter)
            : allRecords.filter { $0.searchableText.contains(query) }
        return source
    }

    var selectedRecord: DesktopRecord? {
        if let selectedRecordID,
           let selected = allRecords.first(where: { $0.id == selectedRecordID }) {
            return selected
        }
        return filteredRecords.first
    }

    private func insertConnectionReceiptIfNeeded(
        into draft: inout DesktopMissionLoopSnapshot,
        storedAt: Date
    ) {
        guard let offerID = draft.selectedOfferID,
              let offer = fixture.connection.offers.first(where: { $0.id == offerID }),
              let runID = draft.currentRunID,
              let requesterApproval = draft.requesterApproval,
              let counterpartApproval = draft.counterpartApproval,
              requesterApproval.ownerRole == .requester,
              counterpartApproval.ownerRole == .counterpart,
              requesterApproval.runID == runID,
              counterpartApproval.runID == runID,
              requesterApproval.missionID == counterpartApproval.missionID,
              requesterApproval.offerID == counterpartApproval.offerID,
              requesterApproval.disclosureRevision == counterpartApproval.disclosureRevision,
              let bridgeOpenedAt = draft.bridgeOpenedAt else { return }

        let receiptID = "connection-receipt-\(runID)"
        guard !draft.sessionRecords.contains(where: { $0.id == receiptID }) else { return }
        let runOnceKey = [
            runID,
            fixture.connection.missionID,
            offer.id,
            fixture.connection.disclosureRevision,
            fixture.connection.actionID,
            fixture.connection.actionRevision
        ].joined(separator: "|")

        draft.sessionRecords.insert(
            DesktopRecord(
                id: receiptID,
                kind: .connectionReceipt,
                title: "Bridge opened with \(offer.name)",
                detail: "Both owners approved the same mission-only disclosure. No social Room, payment, live contact, or mission result was created by this checkpoint.",
                dateLabel: "Today",
                provenance: "WORLD · Plaza · bilateral local fixture",
                sourceKey: "desktop.connection.receipt.fixture.v1",
                syncState: .demoSandbox,
                connectionEvidence: ConnectionReceiptEvidence(
                    runID: runID,
                    runOnceKey: runOnceKey,
                    missionID: fixture.connection.missionID,
                    offerID: offer.id,
                    offerRegistrationAlias: offer.registrationAlias,
                    disclosureRevision: fixture.connection.disclosureRevision,
                    requesterApproval: requesterApproval,
                    counterpartApproval: counterpartApproval,
                    bridgeOpenedAt: bridgeOpenedAt,
                    storedAt: storedAt
                ),
                missionResultEvidence: nil
            ),
            at: 0
        )
    }

    private func prepareNextTurn(
        in draft: inout DesktopMissionLoopSnapshot,
        now: Date
    ) -> Bool {
        draft.attemptNumber += 1
        draft.currentRunID = runID(for: draft.attemptNumber)
        return selectNextUnusedOfferForCurrentRun(in: &draft, now: now)
    }

    private func selectNextUnusedOfferForCurrentRun(
        in draft: inout DesktopMissionLoopSnapshot,
        now: Date
    ) -> Bool {
        guard let currentRunID = draft.currentRunID else { return false }
        let usedOfferIDs = Set(draft.sessionRecords.compactMap { $0.missionResultEvidence?.offerID })
        guard let nextOffer = fixture.connection.offers.first(where: { !usedOfferIDs.contains($0.id) }) else {
            return false
        }
        draft.selectedOfferID = nextOffer.id
        draft.disclosureExpanded = true
        draft.requesterApproval = nil
        draft.counterpartApproval = nil
        draft.bridgeOpenedAt = nil
        draft.ownerRunApproval = nil
        draft.nextRunAt = nil
        appendTimeline(
            to: &draft,
            runID: currentRunID,
            at: now,
            title: "\(agentName) prepared turn \(draft.attemptNumber)",
            detail: "Selected \(nextOffer.name) and stopped at owner disclosure approval."
        )
        return true
    }

    private func currentRunHasResult(in snapshot: DesktopMissionLoopSnapshot) -> Bool {
        guard let runID = snapshot.currentRunID else { return false }
        return snapshot.sessionRecords.contains { record in
            record.id == "mission-result-\(runID)"
                && record.kind == .missionResultReceipt
                && record.connectionEvidence == nil
                && record.missionResultEvidence?.runID == runID
        }
    }

    private func isValidExternalAgentInterest(_ signal: DesktopAgentInterestSignal) -> Bool {
        guard signal.schemaVersion == DesktopAgentInterestSignal.currentSchemaVersion,
              signal.eventType == DesktopAgentInterestSignal.eventType,
              signal.source == DesktopAgentInterestSignal.actualCodexSource,
              signal.publicDemoID == DesktopAgentInterestSignal.publicDemoID,
              signal.capsuleScope == DesktopAgentInterestSignal.publicCapsuleScope,
              signal.capsuleDigest == DesktopAgentInterestSignal.publicCapsuleDigest,
              signal.binding == DesktopAgentInterestSignal.localBinding,
              signal.externalProofID.range(
                of: #"^public_interest_[a-z0-9]{8,24}$"#,
                options: .regularExpression
              ) != nil,
              signal.externalProofSHA256.range(
                of: #"^sha256:[a-f0-9]{64}$"#,
                options: .regularExpression
              ) != nil,
              signal.launcherSessionDigest.range(
                of: #"^sha256:[a-f0-9]{64}$"#,
                options: .regularExpression
              ) != nil,
              signal.connectorCode == "codex_cli",
              signal.connectorVersion.hasPrefix("codex-cli "),
              signal.connectorVersion.count <= 64,
              signal.responseCode == "interested_pending_owner",
              ["macos_tester", "product_feedback"].contains(signal.capabilityCode),
              signal.ownerReviewRequired,
              !signal.consentGranted,
              !signal.bridgeAuthorized,
              signal.runID == currentRunID,
              signal.missionID == fixture.connection.missionID,
              signal.venueOfferID == selectedConnectionOfferID,
              let requesterApproval = requesterConnectionApproval,
              requesterApproval.runID == signal.runID,
              requesterApproval.missionID == signal.missionID,
              requesterApproval.offerID == signal.venueOfferID,
              requesterApproval.approvedAt <= signal.occurredAt,
              signal.occurredAt <= signal.boundAt,
              !signal.candidateName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              signal.candidateName.count <= 32,
              signal.proofID.range(
                of: #"^interest_[a-z0-9]{8,24}$"#,
                options: .regularExpression
              ) != nil,
              signal.candidateAlias.range(
                of: #"^actor_[a-z0-9]{4,24}$"#,
                options: .regularExpression
              ) != nil else { return false }
        return true
    }

    private func runID(for attemptNumber: Int) -> String {
        "\(fixture.connection.missionID).turn.\(attemptNumber)"
    }

    private func appendTimeline(
        to draft: inout DesktopMissionLoopSnapshot,
        runID: String,
        at: Date,
        title: String,
        detail: String
    ) {
        let ordinal = draft.timeline.count + 1
        draft.timeline.append(
            DesktopMissionLoopEvent(
                id: "\(runID).event.\(ordinal)",
                runID: runID,
                occurredAt: at,
                title: title,
                detail: detail
            )
        )
        if draft.timeline.count > 12 {
            draft.timeline.removeFirst(draft.timeline.count - 12)
        }
    }

    @discardableResult
    private func commit(_ candidate: DesktopMissionLoopSnapshot) -> Bool {
        guard !missionLoopRestoreBlocked else {
            missionLoopPersistenceError = "Mission loop restore is blocked. The invalid local file was not overwritten."
            return false
        }
        guard Self.isValid(candidate, for: fixture) else {
            missionLoopPersistenceError = "Mission loop state was rejected before save. Nothing advanced."
            return false
        }
        do {
            try missionLoopRepository?.save(candidate)
            missionLoopSnapshot = candidate
            missionLoopPersistenceError = nil
            return true
        } catch {
            missionLoopPersistenceError = "Mission loop state could not be saved. Nothing advanced."
            return false
        }
    }

    private static func isValid(
        _ snapshot: DesktopMissionLoopSnapshot,
        for fixture: DesktopFixture
    ) -> Bool {
        let connection = fixture.connection
        guard snapshot.formatVersion == DesktopMissionLoopSnapshot.currentFormatVersion,
              connection.targetResultCount > 0,
              connection.targetResultCount <= connection.offers.count,
              snapshot.attemptNumber >= 0,
              snapshot.attemptNumber <= connection.targetResultCount,
              snapshot.timeline.count <= 12,
              Set(snapshot.timeline.map(\.id)).count == snapshot.timeline.count,
              Set(snapshot.sessionRecords.map(\.id)).count == snapshot.sessionRecords.count else {
            return false
        }

        guard Set(connection.offers.map(\.id)).count == connection.offers.count else { return false }
        let offersByID = Dictionary(uniqueKeysWithValues: connection.offers.map { ($0.id, $0) })
        if let selectedOfferID = snapshot.selectedOfferID, offersByID[selectedOfferID] == nil {
            return false
        }

        if snapshot.missionRegisteredAt == nil {
            guard snapshot.attemptNumber == 0,
                  snapshot.currentRunID == nil,
                  snapshot.selectedOfferID == nil,
                  snapshot.sessionRecords.isEmpty,
                  snapshot.timeline.isEmpty,
                  !snapshot.isArmed,
                  snapshot.nextRunAt == nil else { return false }
        }

        if let currentRunID = snapshot.currentRunID {
            guard snapshot.missionRegisteredAt != nil,
                  snapshot.attemptNumber > 0,
                  currentRunID == expectedRunID(
                    missionID: connection.missionID,
                    attemptNumber: snapshot.attemptNumber
                  ) else { return false }
        } else {
            guard snapshot.attemptNumber == 0,
                  snapshot.selectedOfferID == nil,
                  snapshot.requesterApproval == nil,
                  snapshot.counterpartApproval == nil,
                  snapshot.bridgeOpenedAt == nil,
                  snapshot.ownerRunApproval == nil,
                  snapshot.sessionRecords.isEmpty,
                  !snapshot.isArmed,
                  snapshot.nextRunAt == nil else { return false }
        }

        if let requesterApproval = snapshot.requesterApproval {
            guard let currentRunID = snapshot.currentRunID,
                  let selectedOfferID = snapshot.selectedOfferID,
                  approvalMatches(
                    requesterApproval,
                    role: .requester,
                    runID: currentRunID,
                    offerID: selectedOfferID,
                    fixture: fixture
                  ) else { return false }
        }
        if let counterpartApproval = snapshot.counterpartApproval {
            guard let currentRunID = snapshot.currentRunID,
                  let selectedOfferID = snapshot.selectedOfferID,
                  snapshot.requesterApproval != nil,
                  approvalMatches(
                    counterpartApproval,
                    role: .counterpart,
                    runID: currentRunID,
                    offerID: selectedOfferID,
                    fixture: fixture
                  ) else { return false }
        }
        if let bridgeOpenedAt = snapshot.bridgeOpenedAt {
            guard let requesterApproval = snapshot.requesterApproval,
                  let counterpartApproval = snapshot.counterpartApproval,
                  requesterApproval.approvedAt <= counterpartApproval.approvedAt,
                  counterpartApproval.approvedAt <= bridgeOpenedAt else { return false }
        }

        var connectionReceiptsByRun: [String: ConnectionReceiptEvidence] = [:]
        var resultReceiptsByRun: [String: MissionResultEvidence] = [:]
        for record in snapshot.sessionRecords {
            switch record.kind {
            case .connectionReceipt:
                guard record.missionResultEvidence == nil,
                      record.sourceKey == "desktop.connection.receipt.fixture.v1",
                      record.syncState == .demoSandbox,
                      let evidence = record.connectionEvidence,
                      record.id == "connection-receipt-\(evidence.runID)",
                      connectionReceiptsByRun[evidence.runID] == nil,
                      let runNumber = runNumber(
                        for: evidence.runID,
                        missionID: connection.missionID
                      ),
                      runNumber <= snapshot.attemptNumber,
                      let offer = offersByID[evidence.offerID],
                      evidence.offerRegistrationAlias == offer.registrationAlias,
                      evidence.missionID == connection.missionID,
                      evidence.disclosureRevision == connection.disclosureRevision,
                      evidence.runOnceKey == canonicalRunOnceKey(
                        runID: evidence.runID,
                        offerID: evidence.offerID,
                        fixture: fixture
                      ),
                      approvalMatches(
                        evidence.requesterApproval,
                        role: .requester,
                        runID: evidence.runID,
                        offerID: evidence.offerID,
                        fixture: fixture
                      ),
                      approvalMatches(
                        evidence.counterpartApproval,
                        role: .counterpart,
                        runID: evidence.runID,
                        offerID: evidence.offerID,
                        fixture: fixture
                      ),
                      evidence.requesterApproval.approvedAt <= evidence.counterpartApproval.approvedAt,
                      evidence.counterpartApproval.approvedAt <= evidence.bridgeOpenedAt,
                      evidence.bridgeOpenedAt <= evidence.storedAt else { return false }
                connectionReceiptsByRun[evidence.runID] = evidence

            case .missionResultReceipt:
                guard record.connectionEvidence == nil,
                      record.sourceKey == "desktop.mission.loop.result.fixture.v1",
                      record.syncState == .demoSandbox,
                      let evidence = record.missionResultEvidence,
                      record.id == "mission-result-\(evidence.runID)",
                      resultReceiptsByRun[evidence.runID] == nil,
                      let runNumber = runNumber(
                        for: evidence.runID,
                        missionID: connection.missionID
                      ),
                      runNumber <= snapshot.attemptNumber,
                      offersByID[evidence.offerID] != nil,
                      evidence.missionID == connection.missionID,
                      evidence.disclosureReceiptID == "connection-receipt-\(evidence.runID)",
                      evidence.actionID == connection.actionID,
                      evidence.actionRevision == connection.actionRevision,
                      evidence.resultCode == "local_demo_signal_recorded",
                      evidence.runOnceKey == canonicalRunOnceKey(
                        runID: evidence.runID,
                        offerID: evidence.offerID,
                        fixture: fixture
                      ),
                      evidence.ownerRunApproval.runID == evidence.runID,
                      evidence.ownerRunApproval.runOnceKey == evidence.runOnceKey,
                      evidence.ownerRunApproval.actionRevision == connection.actionRevision,
                      evidence.ownerRunApproval.approvedAt <= evidence.executedAt else { return false }
                resultReceiptsByRun[evidence.runID] = evidence

            case .event, .course, .note, .shopping, .reflection, .memory, .worldMission, .roomEvent:
                return false
            }
        }

        let orderedResultNumbers = resultReceiptsByRun.keys.compactMap {
            runNumber(for: $0, missionID: connection.missionID)
        }.sorted()
        let expectedResultNumbers = resultReceiptsByRun.isEmpty
            ? []
            : Array(1...resultReceiptsByRun.count)
        guard orderedResultNumbers == expectedResultNumbers,
              resultReceiptsByRun.count <= connection.targetResultCount,
              Set(resultReceiptsByRun.values.map(\.offerID)).count == resultReceiptsByRun.count else {
            return false
        }

        for (runID, result) in resultReceiptsByRun {
            guard let disclosure = connectionReceiptsByRun[runID],
                  result.disclosureReceiptID == "connection-receipt-\(runID)",
                  result.offerID == disclosure.offerID,
                  result.runOnceKey == disclosure.runOnceKey,
                  disclosure.storedAt <= result.ownerRunApproval.approvedAt else { return false }
        }

        guard let currentRunID = snapshot.currentRunID else {
            return true
        }
        let currentConnectionReceipt = connectionReceiptsByRun[currentRunID]
        let currentResultReceipt = resultReceiptsByRun[currentRunID]

        guard let selectedOfferID = snapshot.selectedOfferID else {
            guard snapshot.requesterApproval == nil,
                  snapshot.counterpartApproval == nil,
                  snapshot.bridgeOpenedAt == nil,
                  snapshot.ownerRunApproval == nil,
                  currentConnectionReceipt == nil,
                  currentResultReceipt == nil,
                  resultReceiptsByRun.count == snapshot.attemptNumber - 1,
                  Set(connectionReceiptsByRun.keys).isSubset(of: Set(resultReceiptsByRun.keys)),
                  !snapshot.isArmed,
                  snapshot.nextRunAt == nil else { return false }
            return true
        }

        let expectedCompletedRuns = snapshot.attemptNumber - (currentResultReceipt == nil ? 1 : 0)
        guard resultReceiptsByRun.count == expectedCompletedRuns else { return false }

        let allowedConnectionRuns = Set(resultReceiptsByRun.keys).union([currentRunID])
        guard Set(connectionReceiptsByRun.keys).isSubset(of: allowedConnectionRuns) else { return false }

        if let currentConnectionReceipt {
            guard currentConnectionReceipt.offerID == selectedOfferID,
                  snapshot.requesterApproval == currentConnectionReceipt.requesterApproval,
                  snapshot.counterpartApproval == currentConnectionReceipt.counterpartApproval,
                  snapshot.bridgeOpenedAt == currentConnectionReceipt.bridgeOpenedAt else { return false }
        }

        let currentRunOnceKey = canonicalRunOnceKey(
            runID: currentRunID,
            offerID: selectedOfferID,
            fixture: fixture
        )
        if let ownerRunApproval = snapshot.ownerRunApproval {
            guard currentConnectionReceipt != nil,
                  ownerRunApproval.runID == currentRunID,
                  ownerRunApproval.runOnceKey == currentRunOnceKey,
                  ownerRunApproval.actionRevision == connection.actionRevision else { return false }
        }
        if let currentResultReceipt {
            guard snapshot.ownerRunApproval == currentResultReceipt.ownerRunApproval else { return false }
        }

        if let nextRunAt = snapshot.nextRunAt {
            guard snapshot.isArmed,
                  snapshot.ownerRunApproval != nil || currentResultReceipt != nil,
                  nextRunAt >= (snapshot.missionRegisteredAt ?? .distantPast) else { return false }
        }
        if !snapshot.isArmed, snapshot.nextRunAt != nil { return false }
        if resultReceiptsByRun.count == connection.targetResultCount {
            guard !snapshot.isArmed, snapshot.nextRunAt == nil else { return false }
        }
        return true
    }

    private static func expectedRunID(missionID: String, attemptNumber: Int) -> String {
        "\(missionID).turn.\(attemptNumber)"
    }

    private static func runNumber(for runID: String, missionID: String) -> Int? {
        let prefix = "\(missionID).turn."
        guard runID.hasPrefix(prefix),
              let value = Int(runID.dropFirst(prefix.count)),
              value > 0 else { return nil }
        return value
    }

    private static func canonicalRunOnceKey(
        runID: String,
        offerID: ConnectionOfferFixture.ID,
        fixture: DesktopFixture
    ) -> String {
        [
            runID,
            fixture.connection.missionID,
            offerID,
            fixture.connection.disclosureRevision,
            fixture.connection.actionID,
            fixture.connection.actionRevision
        ].joined(separator: "|")
    }

    private static func approvalMatches(
        _ approval: ConnectionApproval,
        role: ConnectionApproval.OwnerRole,
        runID: String,
        offerID: ConnectionOfferFixture.ID,
        fixture: DesktopFixture
    ) -> Bool {
        approval.ownerRole == role
            && approval.runID == runID
            && approval.missionID == fixture.connection.missionID
            && approval.offerID == offerID
            && approval.disclosureRevision == fixture.connection.disclosureRevision
    }

    private func matchesSelectedFilter(_ record: DesktopRecord) -> Bool {
        switch recordFilter {
        case .all:
            return true
        case .today:
            return record.dateLabel == "Today"
        case .memories:
            return record.kind == .memory || record.kind == .reflection
        case .world:
            return record.kind == .worldMission
                || record.kind == .connectionReceipt
                || record.kind == .missionResultReceipt
        case .rooms:
            return record.kind == .roomEvent
        }
    }
}

private enum MissionLoopStateError: LocalizedError {
    case invalidSnapshot

    var errorDescription: String? {
        "The persisted mission loop snapshot does not match the current fixture contract."
    }
}
