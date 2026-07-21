import SwiftUI

struct ContextInspectorView: View {
    @ObservedObject var store: DesktopSessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(inspectorTitle)
                .font(.system(size: 17, weight: .semibold))
                .tracking(1.7)
                .foregroundStyle(HubbleTheme.primaryText)
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 18)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    inspectorContent
                    RendererStatusView(lifecycle: store.rendererLifecycle)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .frame(width: 312)
        .background(HubbleTheme.shell)
        .accessibilityIdentifier("inspector.\(store.selectedRoot.rawValue)")
    }

    private var inspectorTitle: String {
        switch store.selectedRoot {
        case .home: return "TODAY"
        case .world: return store.worldDestination == .nightBazaar ? "\(store.agentName.uppercased()) IS WORKING" : "CONNECTION CONTRACT"
        case .rooms: return store.isIntroductionRoom ? "APPROVED INTRODUCTION" : "TODAY IN THIS ROOM"
        case .records: return "PROVENANCE"
        }
    }

    @ViewBuilder
    private var inspectorContent: some View {
        switch store.selectedRoot {
        case .home:
            homeInspector
        case .world:
            worldInspector
        case .rooms:
            roomsInspector
        case .records:
            recordsInspector
        }
    }

    private var homeInspector: some View {
        VStack(alignment: .leading, spacing: 18) {
            InspectorCard("Identity") {
                HStack(spacing: 12) {
                    CodexPetAvatar(pet: store.selectedPet, size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.agentName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(HubbleTheme.primaryText)
                        Text(store.fixture.identity.profileSource)
                            .font(.system(size: 10))
                            .foregroundStyle(HubbleTheme.tertiaryText)
                            .lineLimit(2)
                    }
                }
            }

            labeledFact(
                "Next",
                symbol: "calendar",
                title: store.fixture.today.nextTitle,
                detail: store.fixture.today.nextDetail
            )
            labeledFact(
                "Note",
                symbol: "note.text",
                title: store.fixture.today.note,
                detail: "notebook.items.v2"
            )
            labeledFact(
                "Memory",
                symbol: "brain.head.profile",
                title: store.fixture.today.memory,
                detail: "Read-only local record"
            )

            Button {
                store.recordFilter = .all
                store.selectedRoot = .records
            } label: {
                HStack {
                    Image(systemName: "doc.text")
                    Text("OPEN RECORDS")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(1.1)
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .foregroundStyle(HubbleTheme.primaryText)
                .padding(14)
                .background(HubbleTheme.raised.opacity(0.76), in: RoundedRectangle(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).stroke(HubbleTheme.border, lineWidth: 1) }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.openRecords")

            InspectorCard("\(store.agentName) noticed") {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "sparkle")
                        .foregroundStyle(HubbleTheme.secondaryText)
                    Text(store.fixture.today.noticed)
                        .font(.system(size: 13))
                        .foregroundStyle(HubbleTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var worldInspector: some View {
        if store.worldDestination == .plaza {
            plazaConnectionInspector
        } else {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Circle().fill(HubbleTheme.warm).frame(width: 8, height: 8)
                    Text(store.fixture.world.stateLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(HubbleTheme.secondaryText)
                }

                InspectorCard("Current mission") {
                    Text(store.worldDirection.stage.label)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(0.7)
                        .foregroundStyle(
                            store.worldDirection.stage.requiresOwnerDecision
                                ? HubbleTheme.cobalt
                                : HubbleTheme.warm
                        )
                    Text(store.fixture.world.missionTitle.uppercased())
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(HubbleTheme.primaryText)
                    Text(store.fixture.world.missionDetail)
                        .font(.system(size: 12))
                        .foregroundStyle(HubbleTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    ProgressView(value: store.missionLoopProgress)
                        .tint(HubbleTheme.cobalt)
                    Text(
                        "Native results · \(store.missionLoopResultCount) of "
                            + "\(store.fixture.connection.targetResultCount) local demo signals"
                    )
                        .font(.system(size: 10))
                        .foregroundStyle(HubbleTheme.tertiaryText)
                }

                InspectorCard("Owner boundary") {
                    Text(store.fixture.world.approvalTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(HubbleTheme.primaryText)
                    Text(store.fixture.world.approvalDetail)
                        .font(.system(size: 12))
                        .foregroundStyle(HubbleTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    if store.worldDisclosureExpanded {
                        Divider().overlay(HubbleTheme.border)
                        ForEach(store.fixture.world.disclosure, id: \.self) { item in
                            Label(item, systemImage: "checkmark.circle")
                                .font(.system(size: 11))
                                .foregroundStyle(HubbleTheme.secondaryText)
                        }
                    }

                    Button(store.worldDisclosureExpanded ? "HIDE PREVIEW" : "PREVIEW DISCLOSURE") {
                        store.worldDisclosureExpanded.toggle()
                    }
                    .buttonStyle(QuietButtonStyle())
                }

                InspectorCard("Hard stop") {
                    Text(store.fixture.world.resultBoundary)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(HubbleTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("NO LIVE ACTION · NO PAYMENT")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(HubbleTheme.warm)
                }
            }
        }
    }

    private var plazaConnectionInspector: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Circle()
                    .fill(HubbleTheme.warm)
                    .frame(width: 7, height: 7)
                Text("\(store.agentName.uppercased()) MISSION LOOP · LOCAL")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(HubbleTheme.secondaryText)
                Spacer()
                Text(store.connectionPhase.label.uppercased())
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(HubbleTheme.tertiaryText)
            }

            ProgressView(value: store.connectionPhase.progressValue)
                .tint(store.connectionPhase == .receiptStored ? HubbleTheme.success : HubbleTheme.cobalt)

            plazaDivider
            plazaLoopSummary

            plazaDivider
            plazaMissionSummary

            if let offer = store.selectedConnectionOffer {
                plazaDivider
                plazaOfferSummary(offer)
            }

            if store.expectsExternalAgentInterest {
                plazaDivider
                plazaExternalAgentSignal
            }

            if store.connectionPhase == .offerSelected {
                plazaDivider
                plazaDisclosureControls
            }

            if store.connectionPhase.rawValue >= ConnectionJourneyPhase.requesterApproved.rawValue {
                plazaDivider
                plazaApprovalStatus
            }

            if store.connectionPhase.rawValue >= ConnectionJourneyPhase.bridgeOpen.rawValue {
                plazaDivider
                plazaBridgeResult
            }

            if store.connectionPhase == .receiptStored {
                plazaDivider
                plazaRunBoundary
            }

            plazaDivider
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel(title: "Hard stop")
                Text(store.fixture.connection.resultBoundary)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("NO LIVE CONTACT · NO PAYMENT")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(HubbleTheme.warm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(HubbleTheme.raised.opacity(0.68))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(HubbleTheme.border, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("plaza.connectionInspector")
    }

    private var plazaLoopSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionLabel(title: store.missionLoopPhase.label)
                Spacer()
                Text("\(store.missionLoopResultCount)/\(store.fixture.connection.targetResultCount) RESULTS")
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(HubbleTheme.warm)
            }
            ProgressView(value: store.missionLoopProgress)
                .tint(store.missionLoopPhase == .completed ? HubbleTheme.success : HubbleTheme.cobalt)
            Text(store.missionLoopStatusDetail)
                .font(.system(size: 10))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if store.missionLoopIsArmed {
                Label("APP-OPEN LOOP ARMED · \(store.fixture.connection.cadenceMinutes) MIN CADENCE", systemImage: "repeat")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(HubbleTheme.success)
            }

            ForEach(store.missionLoopTimeline.suffix(2).reversed()) { event in
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(HubbleTheme.primaryText)
                    Text(event.detail)
                        .font(.system(size: 8))
                        .foregroundStyle(HubbleTheme.tertiaryText)
                        .lineLimit(2)
                }
            }
        }
    }

    private var plazaMissionSummary: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(title: "Mission")
            Text(store.missionDisplayTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(HubbleTheme.primaryText)
            Text(store.fixture.connection.missionDetail)
                .font(.system(size: 11))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(store.fixture.connection.missionID)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(HubbleTheme.tertiaryText)
                .textSelection(.enabled)

            if store.connectionPhase == .draft {
                Button("SEND MY CODEX") {
                    store.startMissionLoop()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.inspector.startMissionLoop")
            } else {
                Label(store.fixture.connection.scopeLabel, systemImage: "scope")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(HubbleTheme.warm)
            }
        }
    }

    private func plazaOfferSummary(_ offer: ConnectionOfferFixture) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(title: "Selected offer")
            HStack(spacing: 9) {
                Image(systemName: offer.kind.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(HubbleTheme.cobalt)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(HubbleTheme.primaryText)
                    Text(offer.kind.label.uppercased())
                        .font(.system(size: 8, weight: .semibold))
                        .tracking(0.7)
                        .foregroundStyle(HubbleTheme.secondaryText)
                    Text("OPERATED BY \(offer.ownerName.uppercased())")
                        .font(.system(size: 8, weight: .semibold))
                        .tracking(0.55)
                        .foregroundStyle(HubbleTheme.warm)
                }
            }
            Text(offer.detail)
                .font(.system(size: 11))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(offer.passportLabel)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(HubbleTheme.success)
            Text(offer.registrationAlias)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(HubbleTheme.tertiaryText)
                .textSelection(.enabled)
            Text(offer.terms)
                .font(.system(size: 10))
                .foregroundStyle(HubbleTheme.secondaryText)

            if offer.kind == .venue,
               store.connectionPhase.rawValue <= ConnectionJourneyPhase.offerSelected.rawValue {
                Button("VIEW REGISTERED VENUE") {
                    store.worldDestination = .nightBazaar
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
    }

    private var plazaDisclosureControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title: "Owner boundary")
            Text("What \(store.selectedConnectionOffer?.ownerName ?? "the other owner") will receive")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(HubbleTheme.primaryText)

            if store.connectionDisclosureExpanded {
                disclosureList(
                    title: "Shared once",
                    items: store.fixture.connection.disclosure,
                    symbol: "checkmark.circle",
                    color: HubbleTheme.success
                )
                disclosureList(
                    title: "Stays private",
                    items: store.fixture.connection.withheld,
                    symbol: "lock",
                    color: HubbleTheme.secondaryText
                )

                VStack(spacing: 8) {
                    Button("APPROVE MY SIDE") {
                        store.approveConnectionDisclosure()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("plaza.approveRequester")

                    Button("DECLINE AND CHOOSE AGAIN") {
                        store.declineConnectionOffer()
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("plaza.declineOffer")
                }
            } else {
                Text("Preview the exact capsule before approving. Opening this preview grants nothing.")
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Button("REVIEW DISCLOSURE") {
                    store.revealConnectionDisclosure()
                }
                .buttonStyle(QuietButtonStyle())
            }
        }
    }

    private func disclosureList(title: String, items: [String], symbol: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(HubbleTheme.tertiaryText)
            ForEach(items, id: \.self) { item in
                Label(item, systemImage: symbol)
                    .font(.system(size: 10))
                    .foregroundStyle(color)
            }
        }
    }

    private var plazaApprovalStatus: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionLabel(title: "Two-owner consent")
            approvalRow(
                title: "You",
                approval: store.requesterConnectionApproval
            )
            approvalRow(
                title: store.selectedConnectionOffer?.ownerName ?? "Counterpart",
                approval: store.counterpartConnectionApproval
            )

            if store.connectionPhase == .requesterApproved {
                Text(counterpartWaitingCopy)
                    .font(.system(size: 10))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if store.canDeliverCounterpartFixtureApproval {
                    Button("OPERATOR FIXTURE · OTHER OWNER APPROVAL") {
                        store.receiveCounterpartApproval()
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("plaza.inspector.deliverCounterpartApproval")
                } else {
                    Button("CHECK ACTUAL CODEX SIGNAL") {
                        store.refreshExternalAgentInterest()
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityIdentifier("plaza.inspector.checkAgentInterest")
                }
            } else if store.connectionPhase == .counterpartApproved {
                Label("Same mission + same disclosure revision", systemImage: "equal.circle")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(HubbleTheme.success)
            }
        }
    }

    private var counterpartWaitingCopy: String {
        if store.requiresActualExternalAgentInterest, store.activeExternalAgentInterest == nil {
            return "Waiting for actual Codex CLI to answer the fixed public demo capsule through isolated local MCP. Interest is not owner consent."
        }
        if !store.requiresActualExternalAgentInterest, store.activeExternalAgentInterest == nil {
            return "This second resident is an explicit local demo fixture. The operator button stands in for Jun's separate approval; no live Claude account is connected."
        }
        return "Interest arrived. The separate operator fixture now stands in only for the other human owner's approval; no hidden timer is running."
    }

    private var plazaExternalAgentSignal: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "External agent signal")

            if let signal = store.activeExternalAgentInterest {
                Label("ACTUAL CODEX · PUBLIC DEMO CAPSULE", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(HubbleTheme.success)
                Text("\(signal.candidateName) is interested")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(HubbleTheme.primaryText)
                Text("\(signal.responseCode) · \(signal.capabilityCode)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(HubbleTheme.secondaryText)
                Text(signal.connectorVersion)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(HubbleTheme.tertiaryText)
                Text("Proof \(signal.proofID) · owner review still required")
                    .font(.system(size: 9))
                    .foregroundStyle(HubbleTheme.tertiaryText)
                    .textSelection(.enabled)
                Text("External proof \(signal.externalProofID) · locally bound to this approved demo mission")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(HubbleTheme.tertiaryText)
                    .textSelection(.enabled)
            } else if store.requiresActualExternalAgentInterest {
                Label("WAITING · ACTUAL CODEX CLI", systemImage: "bolt.horizontal.circle")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(HubbleTheme.warm)
                Text("The Hubble MCP discloses only a fixed public demo capsule. Hubble binds the returned proof to the approved local run without passing HOME memory, contacts, or repo data through that MCP.")
                    .font(.system(size: 10))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("LOCAL RESIDENT FIXTURE", systemImage: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.7)
                    .foregroundStyle(HubbleTheme.warm)
                Text("Claude is a pre-registered demo resident for this walkthrough. No Claude CLI or external owner account is connected.")
                    .font(.system(size: 10))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let error = store.externalAgentInterestError {
                Text(error)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(HubbleTheme.warm)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("NO CONSENT · NO BRIDGE · NO EXTERNAL CONTACT")
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.55)
                .foregroundStyle(HubbleTheme.tertiaryText)
        }
    }

    private func approvalRow(title: String, approval: ConnectionApproval?) -> some View {
        HStack(spacing: 9) {
            Image(systemName: approval == nil ? "circle" : "checkmark.circle.fill")
                .foregroundStyle(approval == nil ? HubbleTheme.tertiaryText : HubbleTheme.success)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(HubbleTheme.primaryText)
                Text(approval.map { "Approved · \($0.approvedAt.formatted(date: .omitted, time: .standard))" } ?? "Not approved")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(HubbleTheme.tertiaryText)
            }
        }
    }

    private var plazaBridgeResult: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionLabel(title: store.connectionPhase == .receiptStored ? "Disclosure Receipt" : "Hubble Bridge")
            Label(
                store.connectionPhase == .receiptStored ? "Receipt sealed in RECORDS" : "Mission-only Bridge authorized",
                systemImage: store.connectionPhase == .receiptStored ? "checkmark.seal.fill" : "link"
            )
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(HubbleTheme.success)
            Text("This handoff remains inside WORLD. It authorizes no mission action and creates no social Room.")
                .font(.system(size: 10))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var plazaRunBoundary: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionLabel(title: "One-turn execution")
            Text(store.fixture.connection.actionTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(HubbleTheme.primaryText)
            Text(store.fixture.connection.actionDetail)
                .font(.system(size: 10))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if store.missionLoopPhase == .awaitingRunApproval {
                Button("APPROVE & RUN ONE LOCAL TURN") {
                    store.approveAndRunSubmissionTurn()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.inspector.approveRun")
            } else if store.missionLoopPhase == .readyToRun {
                Label("Owner run approval matches this exact action revision", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(HubbleTheme.success)
                Button("RUN APPROVED TURN") {
                    store.runMissionLoopOnce()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("plaza.inspector.runOnce")
            } else if store.missionLoopPhase == .coolingDown || store.missionLoopPhase == .completed {
                Label("Result Receipt stored in RECORDS", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(HubbleTheme.success)
                Button("OPEN RESULT RECEIPT") {
                    store.openMissionResultReceipt()
                }
                .buttonStyle(QuietButtonStyle())
            }

            Text("NO NETWORK · NO TESTER CONTACT · NO PAYMENT")
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.65)
                .foregroundStyle(HubbleTheme.warm)
        }
    }

    private var plazaDivider: some View {
        Divider().overlay(HubbleTheme.border)
    }

    private var roomsInspector: some View {
        Group {
            if store.isIntroductionRoom {
                introductionRoomInspector
            } else {
        VStack(alignment: .leading, spacing: 18) {
            InspectorCard {
                HStack(spacing: 12) {
                    ForEach(store.fixture.room.members) { member in
                        let displayName = roomMemberDisplayName(member)
                        VStack(spacing: 5) {
                            Circle()
                                .fill(member.id == "kebi" ? HubbleTheme.cobalt.opacity(0.35) : HubbleTheme.panel)
                                .frame(width: 42, height: 42)
                                .overlay {
                                    Text(String(displayName.prefix(1)))
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(HubbleTheme.primaryText)
                                }
                            Text(displayName.uppercased())
                                .font(.system(size: 9, weight: .medium))
                                .tracking(0.7)
                                .foregroundStyle(HubbleTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                Divider().overlay(HubbleTheme.border)
                ForEach(store.fixture.room.members) { member in
                    let displayName = roomMemberDisplayName(member)
                    HStack(alignment: .top, spacing: 9) {
                        Circle()
                            .fill(HubbleTheme.success)
                            .frame(width: 6, height: 6)
                            .padding(.top, 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(displayName) · \(member.presenceLabel)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(HubbleTheme.primaryText)
                            Text(member.identitySource)
                                .font(.system(size: 9))
                                .foregroundStyle(HubbleTheme.tertiaryText)
                        }
                    }
                }
            }

            InspectorCard(store.roomBeatPhase.label) {
                roomBeatInspectorBody
            }

            if store.roomBeatPhase.result != nil {
                Button {
                    store.recordFilter = .rooms
                    store.selectedRecordID = "room-shared-snack"
                    store.selectedRoot = .records
                } label: {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                        Text("OPEN ROOM HISTORY")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .foregroundStyle(HubbleTheme.primaryText)
                    .padding(14)
                    .background(HubbleTheme.raised.opacity(0.76), in: RoundedRectangle(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).stroke(HubbleTheme.border, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("rooms.openHistory")
            }
        }
            }
        }
    }

    private var introductionRoomInspector: some View {
        VStack(alignment: .leading, spacing: 18) {
            InspectorCard("Who is here") {
                roomIdentityRow(store.agentName, "Your owner-linked Codex")
                roomIdentityRow("Hermes", "Mina approved this introduction")
                roomIdentityRow("Claude", "Jun approved this introduction")
            }
            InspectorCard("Shared purpose") {
                Text("Test the macOS app built with Codex")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(HubbleTheme.primaryText)
                Text("The Room carries only the approved mission capsule. HOME memory, contact details, and payment authority stay private.")
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            InspectorCard("Connection evidence") {
                Label("2 / 2 local demo matches recorded", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(HubbleTheme.success)
                Text("This is an isolated local fixture. No real person was contacted.")
                    .font(.system(size: 10))
                    .foregroundStyle(HubbleTheme.tertiaryText)
            }
        }
    }

    private func roomIdentityRow(_ name: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Circle().fill(HubbleTheme.cobalt.opacity(0.35)).frame(width: 28, height: 28)
                .overlay { Text(String(name.prefix(1))).font(.system(size: 10, weight: .bold)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 11, weight: .semibold)).foregroundStyle(HubbleTheme.primaryText)
                Text(detail).font(.system(size: 9)).foregroundStyle(HubbleTheme.tertiaryText)
            }
        }
    }

    private func roomMemberDisplayName(_ member: RoomMemberFixture) -> String {
        member.id == "kebi" ? store.agentName : member.name
    }

    @ViewBuilder
    private var roomBeatInspectorBody: some View {
        switch store.roomBeatPhase {
        case .available:
            Text(store.fixture.room.beatTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(HubbleTheme.primaryText)
            Text(store.fixture.room.beatTeaser)
                .font(.system(size: 11))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Label("The room reveals no conclusion until this finite beat finishes.", systemImage: "eye.slash")
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(HubbleTheme.tertiaryText)

        case .starting:
            ProgressView()
                .controlSize(.small)
                .tint(HubbleTheme.cobalt)
            Text("Opening the recorded room moment. No generated conversation is running.")
                .font(.system(size: 11))
                .foregroundStyle(HubbleTheme.secondaryText)

        case .playing:
            Label("ONE BEAT · \(store.fixture.room.beatDurationSeconds) SEC", systemImage: "play.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(HubbleTheme.cobalt)
            Text("Watch what the three companions do. The shared fact remains hidden until replay evidence arrives.")
                .font(.system(size: 11))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

        case .failed(let message):
            Label("The room stayed unchanged", systemImage: "exclamationmark.triangle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(HubbleTheme.warm)
            Text(message)
                .font(.system(size: 10))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

        case .resolved(let result), .reacted(let result, _):
            SectionLabel(title: "Canonical fact")
            Text(store.fixture.room.canonicalFact)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(HubbleTheme.primaryText)

            Divider().overlay(HubbleTheme.border)
            SectionLabel(title: "\(store.agentName)'s perspective")
            HStack(alignment: .top, spacing: 10) {
                CodexPetAvatar(pet: store.selectedPet, size: 34)
                Text(store.fixture.room.kebiPerspective)
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(HubbleTheme.border)
            Label(store.fixture.room.artifactLabel, systemImage: "note.text")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(HubbleTheme.success)
            Text("EVENT \(result.eventID) · TRACE \(store.fixture.room.traceID)")
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(HubbleTheme.tertiaryText)

            Divider().overlay(HubbleTheme.border)
            SectionLabel(title: "Your reaction")
            HStack(spacing: 8) {
                ForEach(RoomReaction.allCases) { reaction in
                    reactionButton(reaction)
                }
            }
            if store.selectedReaction != nil {
                Text("Saved for this local app session. No backend behavior was changed.")
                    .font(.system(size: 9))
                    .foregroundStyle(HubbleTheme.tertiaryText)
            }
            Label(store.fixture.room.tomorrowLink, systemImage: "calendar")
                .font(.system(size: 10))
                .foregroundStyle(HubbleTheme.secondaryText)
        }
    }

    @ViewBuilder
    private var recordsInspector: some View {
        if let record = store.selectedRecord {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text(record.syncState.label)
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(record.syncState == .demoSandbox ? HubbleTheme.warm : HubbleTheme.success)
                    Spacer()
                    Image(systemName: "lock.fill")
                        .foregroundStyle(HubbleTheme.tertiaryText)
                }

                InspectorCard("Record") {
                    Label(record.kind.label, systemImage: record.kind.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(HubbleTheme.secondaryText)
                    Text(record.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(HubbleTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if let detail = record.detail {
                        Text(detail)
                            .font(.system(size: 12))
                            .foregroundStyle(HubbleTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                InspectorCard("Provenance") {
                    Text(record.provenance)
                        .font(.system(size: 12))
                        .foregroundStyle(HubbleTheme.secondaryText)
                    Text(record.sourceKey)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(HubbleTheme.tertiaryText)
                        .textSelection(.enabled)
                }

                if record.kind == .connectionReceipt {
                    InspectorCard("Consent boundary") {
                        Label("Two owner approvals matched", systemImage: "person.2")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(HubbleTheme.success)
                        Text("Mission-only Bridge checkpoint. It did not execute the mission or create a social Room, external contact, or payment.")
                            .font(.system(size: 11))
                            .foregroundStyle(HubbleTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)

                        if let evidence = record.connectionEvidence {
                            Divider().overlay(HubbleTheme.border)
                            receiptEvidenceRow("Run", value: evidence.runID)
                            receiptEvidenceRow("Mission", value: evidence.missionID)
                            receiptEvidenceRow("Offer", value: evidence.offerID)
                            receiptEvidenceRow("Alias", value: evidence.offerRegistrationAlias)
                            receiptEvidenceRow("Disclosure", value: evidence.disclosureRevision)
                            receiptEvidenceRow(
                                "You approved",
                                value: evidence.requesterApproval.approvedAt.formatted(date: .omitted, time: .standard)
                            )
                            receiptEvidenceRow(
                                "Counterpart approved",
                                value: evidence.counterpartApproval.approvedAt.formatted(date: .omitted, time: .standard)
                            )
                            receiptEvidenceRow(
                                "Bridge opened",
                                value: evidence.bridgeOpenedAt.formatted(date: .omitted, time: .standard)
                            )
                        }
                    }
                }

                if record.kind == .missionResultReceipt,
                   let evidence = record.missionResultEvidence {
                    InspectorCard("One-turn result") {
                        Label("Owner-approved local turn completed", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(HubbleTheme.success)
                        Text("This proves one idempotent local fixture commit. It does not prove a real tester, message, payment, or external action.")
                            .font(.system(size: 11))
                            .foregroundStyle(HubbleTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)

                        Divider().overlay(HubbleTheme.border)
                        receiptEvidenceRow("Run", value: evidence.runID)
                        receiptEvidenceRow("Mission", value: evidence.missionID)
                        receiptEvidenceRow("Offer", value: evidence.offerID)
                        receiptEvidenceRow("Action", value: evidence.actionID)
                        receiptEvidenceRow("Action revision", value: evidence.actionRevision)
                        receiptEvidenceRow(
                            "Owner approved",
                            value: evidence.ownerRunApproval.approvedAt.formatted(date: .omitted, time: .standard)
                        )
                        receiptEvidenceRow(
                            "Executed",
                            value: evidence.executedAt.formatted(date: .omitted, time: .standard)
                        )
                    }
                }

                Text("This Alpha 0 surface is read-only. Edit, delete, export, and sync controls are intentionally not connected.")
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Select a record to inspect its source.")
                .font(.system(size: 13))
                .foregroundStyle(HubbleTheme.secondaryText)
        }
    }

    private func labeledFact(_ label: String, symbol: String, title: String, detail: String) -> some View {
        InspectorCard(label) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(HubbleTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(HubbleTheme.tertiaryText)
                }
            }
        }
    }

    private func receiptEvidenceRow(_ label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .semibold))
                .tracking(0.65)
                .foregroundStyle(HubbleTheme.tertiaryText)
            Text(value)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(HubbleTheme.secondaryText)
                .textSelection(.enabled)
        }
    }

    private func reactionButton(_ reaction: RoomReaction) -> some View {
        let selected = store.selectedReaction == reaction
        return Button {
            store.selectRoomReaction(reaction)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: reaction.symbol)
                    .font(.system(size: 17))
                    .foregroundStyle(reaction == .proud ? .yellow : HubbleTheme.cobalt)
                Text(reaction.rawValue.uppercased())
                    .font(.system(size: 8, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(selected ? HubbleTheme.cobalt.opacity(0.2) : HubbleTheme.panel)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(selected ? HubbleTheme.cobalt : HubbleTheme.border, lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("rooms.reaction.\(reaction.rawValue)")
    }
}
