import AppKit
import SwiftUI

@main
struct HubbleDesktopApp: App {
    @NSApplicationDelegateAdaptor(HubbleDesktopAppDelegate.self) private var appDelegate

    private let fixture: DesktopFixture
    private let missionLoopRepository: FileDesktopMissionLoopRepository
    private let installedCodexPets: [InstalledCodexPet]
    private let petPassportRepository: FileDesktopPetPassportRepository
    private let agentInterestRepository: FileDesktopAgentInterestRepository?

    init() {
        missionLoopRepository = .launch()
        installedCodexPets = DesktopPetLaunchContext.installedPets()
        petPassportRepository = DesktopPetLaunchContext.passportRepository()
        agentInterestRepository = FileDesktopAgentInterestRepository.launch()
        do {
            fixture = try FixtureStore.loadBundled()
        } catch {
            fatalError("HubbleDesktop fixture bootstrap failed: \(error.localizedDescription)")
        }
    }

    var body: some Scene {
        Window("Hubble", id: "main") {
            DesktopShellView(
                fixture: fixture,
                missionLoopRepository: missionLoopRepository,
                installedCodexPets: installedCodexPets,
                petPassportRepository: petPassportRepository,
                agentInterestRepository: agentInterestRepository
            )
        }
        .defaultSize(width: 1_420, height: 860)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
    }
}

final class HubbleDesktopAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
