import SwiftUI

struct RootStageView: View {
    @ObservedObject var store: DesktopSessionStore
    let rendererController: SceneRendererController
    @State private var roomBeatTimeoutTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            if store.selectedRoot == .home {
                CodexPetHomeScene(
                    pet: store.selectedPet,
                    companionName: store.agentName,
                    isAway: store.worldDirection.stage.isAwayFromHome
                )
            } else if let rendererKind = visibleRendererKind {
                SceneRendererView(kind: rendererKind, controller: rendererController)
                    .id("renderer-host")
                    .accessibilityIdentifier(
                        rendererKind == .world
                            ? "world.codeScene"
                            : rendererKind == .plaza ? "plaza.codeScene" : "renderer.codeScene"
                    )
            } else {
                unavailableDestination
            }

            rendererMask
            .allowsHitTesting(false)

            if store.selectedRoot == .rooms, store.isIntroductionRoom {
                introductionConversation
            }

            VStack(spacing: 0) {
                stageHeader
                Spacer()
                stageDock
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 28)

            if let notice = store.homeNotice, store.selectedRoot == .home {
                VStack {
                    Spacer()
                    Text(notice)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(HubbleTheme.primaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(HubbleTheme.shell.opacity(0.92), in: Capsule())
                        .overlay { Capsule().stroke(HubbleTheme.border, lineWidth: 1) }
                        .padding(.bottom, 116)
                }
                .transition(.opacity)
            }
        }
        .background(HubbleTheme.shell)
        .accessibilityIdentifier("stage.\(store.selectedRoot.rawValue)")
        .onChange(of: store.isWatchingRoom) { _, isWatching in
            guard !isWatching else { return }
            roomBeatTimeoutTask?.cancel()
            roomBeatTimeoutTask = nil
        }
        .onDisappear {
            roomBeatTimeoutTask?.cancel()
            roomBeatTimeoutTask = nil
        }
    }

    private var visibleRendererKind: RendererKind? {
        store.selectedRendererKind
    }

    private var stageHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(headerTitle.uppercased())
                    .font(.system(size: 18, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(HubbleTheme.primaryText)
                Text(headerSubtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(HubbleTheme.secondaryText)
            }
            .shadow(color: HubbleTheme.shell.opacity(0.9), radius: 8)

            Spacer()
            if store.selectedRoot == .world {
                CodeSceneBadge(label: "THREE.JS + BLENDER · LOCAL")
            } else if store.selectedRoot == .rooms {
                CodeSceneBadge(label: "REAL-TIME MESH ROOM")
            } else {
                LocalFixtureBadge()
            }
        }
        .padding(.top, 24)
    }

    private var headerTitle: String {
        switch store.selectedRoot {
        case .home: return "Home"
        case .world: return store.worldDestination.rawValue
        case .rooms: return store.selectedRoom.rawValue
        case .records: return "Records"
        }
    }

    private var headerSubtitle: String {
        switch store.selectedRoot {
        case .home:
            return "\(store.fixture.identity.ownerDisplayName) and \(store.agentName)"
        case .world:
            return store.worldDestination == .plaza
                ? "\(store.agentName.uppercased()) MISSION LOOP · LOCAL ONLY · \(store.missionLoopPhase.label.uppercased())"
                : store.fixture.world.stateLabel
        case .rooms:
            return store.isIntroductionRoom
                ? "YOUR CODEX + 2 OWNER-APPROVED LOCAL DEMO MATCHES"
                : store.fixture.room.subtitle
        case .records:
            return "Private evidence and memory"
        }
    }

    @ViewBuilder
    private var stageDock: some View {
        switch store.selectedRoot {
        case .home:
            homeDock
        case .world:
            worldDock
        case .rooms:
            roomsDock
        case .records:
            EmptyView()
        }
    }

    private var homeDock: some View {
        VStack(spacing: 10) {
            kebiPresenceCard

            HStack(spacing: 8) {
                commandChip("/PLAZA")
                commandChip("/MARKET")
                commandChip("/ROOM")
            }

            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16))
                    .foregroundStyle(HubbleTheme.secondaryText)

                Rectangle()
                    .fill(HubbleTheme.border)
                    .frame(width: 1, height: 28)

                TextField("What should \(store.agentName) find for you?", text: $store.homeDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .foregroundStyle(HubbleTheme.primaryText)
                    .onSubmit { store.submitHomeErrand() }
                    .accessibilityIdentifier("home.composer")

                Button {
                    store.submitHomeErrand()
                } label: {
                    HStack(spacing: 7) {
                        Text("SEND MY CODEX")
                        Image(systemName: "paperplane.fill")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(HubbleTheme.cobalt, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Send my Codex")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(HubbleTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(HubbleTheme.border, lineWidth: 1)
            }
        }
        .frame(maxWidth: 650)
    }

    // 부재/귀가 연출: 선택한 Codex 펫이 광장에 나가 있으면 HOME이 그것을 알아야 한다.
    private var kebiPresenceCard: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(kebiPresenceColor)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.kebiPresenceTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HubbleTheme.primaryText)
                Text(store.kebiPresenceDetail)
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
            if store.worldDirection.stage.isAwayFromHome {
                Button("VIEW WORLD") {
                    store.applyHomeCommand("/PLAZA")
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("home.openWorldJourney")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(HubbleTheme.panel.opacity(0.9), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    store.worldDirection.stage.requiresOwnerDecision
                        ? HubbleTheme.cobalt.opacity(0.65)
                        : HubbleTheme.border,
                    lineWidth: 1
                )
        }
        .accessibilityIdentifier("home.kebiPresence")
    }

    private var kebiPresenceColor: Color {
        switch store.worldDirection.stage {
        case .home, .returnedResult: return HubbleTheme.success
        case .plazaOnly, .approachingBetaLab, .waitingCounterpart, .authorizedHold: return HubbleTheme.warm
        case .ownerCheckpoint: return HubbleTheme.cobalt
        case .blocked: return HubbleTheme.warm
        }
    }

    private func commandChip(_ command: String) -> some View {
        Button(command) {
            store.applyHomeCommand(command)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityIdentifier("command.\(command)")
    }

    @ViewBuilder
    private var worldDock: some View {
        if store.worldDestination == .plaza {
            plazaDock
        } else {
            nightBazaarDock
        }
    }

    private var nightBazaarDock: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(title: nightBazaarDockLabel)
                Text(nightBazaarDockCopy)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(HubbleTheme.primaryText)
                    .lineLimit(2)
            }
            Spacer()
            Button("FOCUS BETA LAB") {
                rendererController.focusWorldVenue("beta-truck")
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("world.focusBetaLab")
        }
        .padding(16)
        .frame(maxWidth: 680)
        .background(HubbleTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(HubbleTheme.border, lineWidth: 1)
        }
    }

    private var nightBazaarDockLabel: String {
        store.worldDirection.stage.label
    }

    private var nightBazaarDockCopy: String {
        store.kebiPresenceDetail
    }

    private var plazaDock: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                SectionLabel(
                    title: "\(store.missionLoopPhase.label) · \(store.missionLoopResultCount)/\(store.fixture.connection.targetResultCount) results"
                )
                Text(plazaDockCopy)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(HubbleTheme.primaryText)
                    .lineLimit(2)
            }

            Spacer(minLength: 18)
            plazaDockAction
        }
        .padding(16)
        .frame(maxWidth: 700)
        .background(HubbleTheme.panel.opacity(0.95), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(HubbleTheme.border, lineWidth: 1)
        }
        .accessibilityIdentifier("plaza.dock")
    }

    @ViewBuilder
    private var plazaDockAction: some View {
        if store.missionLoopPhase == .failed {
            Text("SAVE BLOCKED")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1)
                .foregroundStyle(HubbleTheme.warm)
        } else if store.missionLoopPhase == .completed {
            Button("INVITE BOTH TO A ROOM") {
                store.openIntroductionRoom()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("plaza.openIntroductionRoom")
        } else if store.missionLoopPhase == .readyToRun {
                Button("SEND MY CODEX") {
                store.runMissionLoopOnce()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("plaza.runOneTurn")
        } else if store.missionLoopPhase == .coolingDown {
                Button("PREPARE NEXT ERRAND") {
                store.prepareNextMissionLoopTurn()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("plaza.prepareNextTurn")
        } else {
            switch store.connectionPhase {
            case .draft:
                Button("SEND MY CODEX") {
                    store.startMissionLoop()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.startMissionLoop")
            case .missionRegistered:
                Button("SEND MY CODEX") {
                    store.startMissionLoop()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.runMissionLoop")
            case .offerSelected:
                if store.connectionDisclosureExpanded {
                    Text("OWNER DECISION →")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(HubbleTheme.warm)
                } else {
                    Button("REVIEW DISCLOSURE") {
                        store.revealConnectionDisclosure()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("plaza.reviewDisclosure")
                }
            case .requesterApproved:
                if store.canDeliverCounterpartFixtureApproval {
                    Button("OPERATOR FIXTURE · OTHER OWNER APPROVAL") {
                        store.receiveCounterpartApproval()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityLabel("Demo sandbox: deliver the other owner's separate approval")
                    .accessibilityIdentifier("plaza.deliverCounterpartApproval")
                } else {
                    Button("CHECK ACTUAL CODEX SIGNAL") {
                        store.refreshExternalAgentInterest()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("plaza.checkAgentInterest")
                }
            case .counterpartApproved:
                Button("OPEN HUBBLE BRIDGE") {
                    store.openConnectionBridge()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.openBridge")
            case .bridgeOpen:
                Button("SEAL DISCLOSURE") {
                    store.storeConnectionReceipt()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.storeReceipt")
            case .receiptStored:
                Button("APPROVE & RUN ONE LOCAL TURN") {
                    store.approveAndRunSubmissionTurn()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.approveRun")
            }
        }
    }

    private var plazaDockCopy: String {
        if store.missionLoopPhase == .failed
            || store.missionLoopPhase == .completed
            || store.missionLoopPhase == .readyToRun
            || store.missionLoopPhase == .coolingDown {
            return store.missionLoopStatusDetail
        }
        switch store.connectionPhase {
        case .draft:
            return "One sentence starts a bounded errand. \(store.agentName) stops at every owner checkpoint."
        case .missionRegistered:
            return "The request booth is open. Two local demo residents are approaching."
        case .offerSelected:
            return "Selected · \(store.selectedConnectionOffer?.name ?? "Offer")"
        case .requesterApproved:
            if store.requiresActualExternalAgentInterest, store.activeExternalAgentInterest == nil {
                return "Waiting for actual Codex CLI to answer the fixed public demo capsule."
            }
            if !store.requiresActualExternalAgentInterest, store.activeExternalAgentInterest == nil {
                return "Local resident fixture ready. Waiting for \(store.selectedConnectionOffer?.ownerName ?? "the other owner")'s separate approval replay."
            }
            return "Interest received. Waiting for \(store.selectedConnectionOffer?.ownerName ?? "the other owner")'s separate fixture approval."
        case .counterpartApproved:
            return "Both approvals match the same mission and disclosure."
        case .bridgeOpen:
            return "Mission-only Bridge open · execution still needs a separate owner approval."
        case .receiptStored:
            return store.missionLoopStatusDetail
        }
    }

    private var roomsDock: some View {
        HStack(spacing: 16) {
            Image(systemName: store.isIntroductionRoom ? "person.3.fill" : "takeoutbag.and.cup.and.straw.fill")
                .font(.system(size: 22))
                .foregroundStyle(HubbleTheme.warm)
            VStack(alignment: .leading, spacing: 3) {
                SectionLabel(title: roomDockTitle)
                Text(roomDockDetail)
                    .font(.system(size: 12))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
            roomDockActions
        }
        .padding(16)
        .frame(maxWidth: 700)
        .background(HubbleTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(HubbleTheme.border, lineWidth: 1)
        }
    }

    private var roomDockTitle: String {
        if store.isIntroductionRoom {
            return store.introductionBeatStarted ? "Introductions open · mission only" : "Both owners approved · room ready"
        }
        switch store.roomBeatPhase {
        case .available:
            return "Today's beat · \(store.fixture.room.beatDurationSeconds) sec"
        case .starting, .playing:
            return "Happening now · one finite beat"
        case .resolved, .reacted:
            return "What stayed · one room trace"
        case .failed:
            return "Beat unavailable"
        }
    }

    private var roomDockDetail: String {
        if store.isIntroductionRoom {
            return store.introductionBeatStarted
                ? "Your Codex opened a shared conversation with Hermes and Claude."
                : "The social Room opens only after both candidate connections are recorded."
        }
        switch store.roomBeatPhase {
        case .available:
            return "The companions rest quietly. Dialogue starts only when you watch."
        case .starting:
            return "Opening the recorded room moment…"
        case .playing:
            return "Watch what the three of them do."
        case .resolved, .reacted:
            return store.fixture.room.artifactLabel
        case .failed(let message):
            return message
        }
    }

    @ViewBuilder
    private var roomDockActions: some View {
        if store.isIntroductionRoom {
            if store.introductionBeatStarted {
                Button("OPEN RECEIPTS") {
                    store.openMissionResultReceipt()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("rooms.openMissionReceipts")
            } else {
                Button("START INTRODUCTIONS") {
                    store.startIntroductionBeat()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("rooms.startIntroductions")
            }
        } else {
        switch store.roomBeatPhase {
        case .starting, .playing:
            Button("WATCHING") {}
                .buttonStyle(PrimaryButtonStyle())
                .disabled(true)
                .accessibilityIdentifier("rooms.watching")
        case .resolved, .reacted:
            Button("WATCH AGAIN") {
                startRoomBeatReplay()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("rooms.watchAgain")
            Button("ASK \(store.agentName.uppercased())") {
                store.homeDraft = "What happened in Friend Hideout today?"
                store.selectedRoot = .home
            }
            .buttonStyle(QuietButtonStyle())
        case .available:
            Button("WATCH") {
                startRoomBeatReplay()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("rooms.watch")
        case .failed:
            Button("TRY AGAIN") {
                startRoomBeatReplay()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("rooms.tryAgain")
        }
        }
    }

    private var introductionConversation: some View {
        VStack {
            Spacer().frame(height: 106)
            VStack(alignment: .leading, spacing: 10) {
                Text("OWNER-APPROVED INTRODUCTION · LOCAL DEMO")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundStyle(HubbleTheme.warm)
                if store.introductionBeatStarted {
                    introductionLine(store.agentName, "I found two people who fit your beta brief. What should we test first?", HubbleTheme.cobalt)
                    introductionLine("Hermes", "I can test installation and the first five minutes tonight.", HubbleTheme.success)
                    introductionLine("Claude", "I can review the onboarding copy and return one clear note tomorrow.", HubbleTheme.warm)
                } else {
                    Text("Hermes and Claude are here. No conversation begins until you open the introduction.")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(HubbleTheme.primaryText)
                }
            }
            .padding(16)
            .frame(maxWidth: 580, alignment: .leading)
            .background(HubbleTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(HubbleTheme.border, lineWidth: 1) }
            Spacer()
        }
        .padding(.horizontal, 28)
        .allowsHitTesting(false)
        .accessibilityIdentifier("rooms.introductionConversation")
    }

    private func introductionLine(_ speaker: String, _ line: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(color.opacity(0.35)).frame(width: 28, height: 28)
                .overlay { Text(String(speaker.prefix(1))).font(.system(size: 11, weight: .bold)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(speaker.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(color)
                Text(line).font(.system(size: 12)).foregroundStyle(HubbleTheme.primaryText)
            }
        }
    }

    private func startRoomBeatReplay() {
        roomBeatTimeoutTask?.cancel()
        guard let requestID = store.requestRoomBeatReplay() else { return }
        rendererController.replayRoomMoment { started in
            Task { @MainActor in
                store.confirmRoomBeatReplayRequest(requestID: requestID, started: started)
                guard started else {
                    roomBeatTimeoutTask = nil
                    return
                }
                roomBeatTimeoutTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 35_000_000_000)
                    guard !Task.isCancelled else { return }
                    store.failRoomBeatIfTimedOut(requestID: requestID)
                }
            }
        }
    }

    private var unavailableDestination: some View {
        VStack(spacing: 14) {
            Image(systemName: "eye.slash")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(HubbleTheme.secondaryText)
            Text("DESTINATION HIDDEN")
                .font(.system(size: 17, weight: .semibold))
                .tracking(1.7)
                .foregroundStyle(HubbleTheme.primaryText)
            Text("Hubble hides unsupported state instead of inventing activity.")
                .font(.system(size: 14))
                .foregroundStyle(HubbleTheme.secondaryText)
            Button("OPEN NIGHT BAZAAR FIXTURE") {
                store.worldDestination = .nightBazaar
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RadialGradient(
                colors: [HubbleTheme.panel, HubbleTheme.shell],
                center: .center,
                startRadius: 10,
                endRadius: 500
            )
        )
    }

    @ViewBuilder
    private var rendererMask: some View {
        if store.selectedRoot == .home {
            VStack(spacing: 0) {
                HubbleTheme.shell.frame(height: 82)
                LinearGradient(
                    colors: [HubbleTheme.shell, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 42)
                Spacer()
                LinearGradient(
                    colors: [.clear, HubbleTheme.shell],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 76)
                HubbleTheme.shell.frame(height: 148)
            }
        } else {
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [HubbleTheme.shell.opacity(0.92), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 112)
                Spacer()
                LinearGradient(
                    colors: [.clear, HubbleTheme.shell.opacity(0.9)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 152)
            }
        }
    }
}
