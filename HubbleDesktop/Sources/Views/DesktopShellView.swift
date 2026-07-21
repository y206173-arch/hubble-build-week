import SwiftUI

struct DesktopShellView: View {
    @Environment(\.scenePhase) private var scenePhase
    @SceneStorage("hubble.desktop.selectedRoot") private var persistedRootRaw = HubbleRoot.home.rawValue

    @StateObject private var store: DesktopSessionStore
    @StateObject private var rendererController: SceneRendererController
    @State private var didStartProofCycle = false

    init(
        fixture: DesktopFixture,
        missionLoopRepository: DesktopMissionLoopPersisting? = nil,
        installedCodexPets: [InstalledCodexPet] = [],
        petPassportRepository: DesktopPetPassportPersisting? = nil,
        agentInterestRepository: DesktopAgentInterestReading? = nil
    ) {
        let lifecycle = RendererLifecycleStore()
        let petAssetSource = DesktopPetAssetSource()
        _store = StateObject(
            wrappedValue: DesktopSessionStore(
                fixture: fixture,
                rendererLifecycle: lifecycle,
                missionLoopRepository: missionLoopRepository,
                availableCodexPets: installedCodexPets,
                petPassportRepository: petPassportRepository,
                petAssetSource: petAssetSource,
                agentInterestRepository: agentInterestRepository
            )
        )
        _rendererController = StateObject(
            wrappedValue: SceneRendererController(
                lifecycle: lifecycle,
                petAssetSource: petAssetSource
            )
        )
    }

    var body: some View {
        Group {
            if store.petPassport == nil {
                PetBirthView(pets: store.availableCodexPets) { pet, name in
                    store.createPetPassport(petID: pet.id, displayName: name)
                }
            } else {
                desktopShell
            }
        }
        .frame(minWidth: 1_120, minHeight: 700)
        .background(HubbleTheme.shell)
        .preferredColorScheme(.dark)
        .onAppear {
            syncPetPresentation()
            restoreInitialRoot()
            resumeDesiredRenderer()
            startProofCycleIfRequested()
        }
        .onDisappear {
            rendererController.destroy()
        }
        .onChange(of: store.petPassport) { _, _ in
            syncPetPresentation()
            resumeDesiredRenderer()
        }
        .onChange(of: store.selectedRoot) { _, newRoot in
            persistedRootRaw = newRoot.rawValue
            if newRoot != .rooms {
                store.cancelRoomBeatForNavigation()
            }
            resumeDesiredRenderer()
        }
        .onChange(of: store.worldDestination) { _, _ in
            resumeDesiredRenderer()
        }
        .onChange(of: store.selectedRoom) { _, _ in
            resumeDesiredRenderer()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                resumeDesiredRenderer()
            } else {
                store.cancelRoomBeatForNavigation()
                rendererController.destroy()
            }
        }
        .onReceive(rendererController.roomBeatEvents) { event in
            store.receiveRoomBeatEvent(event)
        }
        .onChange(of: store.worldDirection) { _, direction in
            rendererController.setWorldDirection(direction)
        }
        .onChange(of: store.plazaDirection) { _, direction in
            rendererController.setPlazaDirection(direction)
        }
        .task {
            store.runMissionLoopIfDue()
            while !Task.isCancelled {
                store.refreshExternalAgentInterest()
                try? await Task.sleep(
                    nanoseconds: store.requiresActualExternalAgentInterest
                        ? 500_000_000
                        : 15_000_000_000
                )
                guard !Task.isCancelled else { return }
                if scenePhase == .active {
                    store.runMissionLoopIfDue()
                }
            }
        }
    }

    private var desktopShell: some View {
        HStack(spacing: 0) {
            RootRailView(store: store)

            Rectangle()
                .fill(HubbleTheme.border)
                .frame(width: 1)

            Group {
                if store.selectedRoot == .records {
                    RecordsCenterView(store: store)
                } else {
                    RootStageView(store: store, rendererController: rendererController)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle()
                .fill(HubbleTheme.border)
                .frame(width: 1)

            ContextInspectorView(store: store)
        }
    }

    private var desiredRenderer: RendererKind? {
        guard store.petPassport != nil else { return nil }
        return store.selectedRendererKind
    }

    private func syncPetPresentation() {
        rendererController.setPetPresentation(
            pet: store.selectedPet,
            displayName: store.agentName
        )
    }

    private func resumeDesiredRenderer() {
        // Native HOME/RECORDS and pet birth release WebKit immediately.
        guard let desiredRenderer else {
            rendererController.destroy()
            return
        }

        guard scenePhase == .active else { return }
        rendererController.resumeIfPossible(desiredRenderer)
        if desiredRenderer == .world {
            rendererController.setWorldDirection(store.worldDirection)
        } else if desiredRenderer == .plaza {
            rendererController.setPlazaDirection(store.plazaDirection)
        } else if desiredRenderer == .rooms {
            rendererController.setRoomIntroductionMode(store.isIntroductionRoom)
        }
    }

    private func restoreInitialRoot() {
        let arguments = CommandLine.arguments
        if let rootFlagIndex = arguments.firstIndex(of: "--root"),
           arguments.indices.contains(rootFlagIndex + 1),
           let requested = HubbleRoot(rawValue: arguments[rootFlagIndex + 1].uppercased()) {
            store.selectedRoot = requested
            return
        }

        if let restored = HubbleRoot(rawValue: persistedRootRaw) {
            store.selectedRoot = restored
        }
    }

    private func startProofCycleIfRequested() {
        guard CommandLine.arguments.contains("--proof-cycle"), !didStartProofCycle else { return }
        didStartProofCycle = true
        Task { @MainActor in
            store.homeDraft = "State survives root changes"
            for root in HubbleRoot.allCases {
                store.selectedRoot = root
                print(
                    "HUBBLE_DESKTOP_PROOF root=\(root.rawValue) " +
                    "renderer=\(store.rendererLifecycle.activeRenderer?.rawValue ?? "none") " +
                    "active=\(store.rendererLifecycle.activeWebViewCount) " +
                    "peak=\(store.rendererLifecycle.peakWebViewCount)"
                )
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
            assert(store.homeDraft == "State survives root changes")
        }
    }
}
