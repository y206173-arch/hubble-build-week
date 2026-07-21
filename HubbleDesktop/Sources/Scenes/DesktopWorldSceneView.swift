import SwiftUI

public struct DesktopWorldSceneView: View {
    private let pet: InstalledCodexPet?
    private let companionName: String
    private let onDestinationSelected: (String) -> Void

    @State private var kebiPoint = CGPoint(x: 0.18, y: 0.78)
    @State private var motion: CodexPetAtlasMotion = .idle
    @State private var selectedStop: NightBazaarStop? = .betaLab
    @State private var patrolIndex = 0
    @State private var movementRevision = 0
    @State private var movementDuration: Double = 0
    @State private var lastManualMove = Date.distantPast

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        pet: InstalledCodexPet? = nil,
        companionName: String = "Your Codex",
        onDestinationSelected: @escaping (String) -> Void = { _ in }
    ) {
        self.pet = pet
        self.companionName = companionName
        self.onDestinationSelected = onDestinationSelected
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            ZStack {
                NightBazaarArtwork()

                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { value in
                                let target = normalizedStreetPoint(value.location, in: size)
                                lastManualMove = Date()
                                selectedStop = nil
                                moveKebi(to: target, duration: 1.15)
                            }
                    )
                    .accessibilityHidden(true)

                ForEach(NightBazaarStop.allCases) { stop in
                    BazaarDestinationButton(stop: stop, isSelected: selectedStop == stop) {
                        lastManualMove = Date()
                        selectedStop = stop
                        onDestinationSelected(stop.rawValue)
                        moveKebi(to: stop.kebiPoint, duration: 1.25)
                    }
                    .position(
                        x: stop.buttonPoint.x * size.width,
                        y: stop.buttonPoint.y * size.height
                    )
                }

                kebiActor(height: kebiHeight(for: size))
                    .position(
                        x: kebiPoint.x * size.width,
                        y: kebiPoint.y * size.height
                    )

                VStack {
                    Spacer()
                    HStack {
                        Label("Click the street to send \(companionName)", systemImage: "cursorarrow.click.2")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(HubbleTheme.secondaryText)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(HubbleTheme.shell.opacity(0.82), in: Capsule())
                            .overlay { Capsule().stroke(HubbleTheme.border.opacity(0.85), lineWidth: 1) }
                            .accessibilityLabel("Click anywhere on the street to move \(companionName)")
                        Spacer()
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 18)
                }
            }
            .clipped()
        }
        .background(HubbleTheme.shell)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Night Bazaar interactive city")
        .accessibilityIdentifier("world.nativeNightBazaar")
        .task {
            await runPatrol()
        }
        .task(id: movementRevision) {
            guard movementDuration > 0, !reduceMotion else { return }
            let nanoseconds = UInt64(movementDuration * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            motion = .idle
        }
    }

    private func kebiActor(height: CGFloat) -> some View {
        VStack(spacing: -4) {
            CodexPetAtlasView(pet: pet, motion: motion, height: height)
                .shadow(color: HubbleTheme.cobalt.opacity(0.24), radius: 10, y: 4)

            Text(companionName.uppercased())
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(HubbleTheme.primaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(HubbleTheme.shell.opacity(0.82), in: Capsule())
                .overlay { Capsule().stroke(HubbleTheme.border, lineWidth: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(motion.accessibilityLabel(petName: companionName))
        .accessibilityIdentifier("world.kebiActor")
    }

    private func kebiHeight(for size: CGSize) -> CGFloat {
        min(98, max(70, size.height * 0.14))
    }

    private func normalizedStreetPoint(_ location: CGPoint, in size: CGSize) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return kebiPoint }
        return CGPoint(
            x: min(0.91, max(0.09, location.x / size.width)),
            y: min(0.86, max(0.52, location.y / size.height))
        )
    }

    @MainActor
    private func moveKebi(to target: CGPoint, duration: Double) {
        let horizontalDelta = target.x - kebiPoint.x
        let verticalDelta = target.y - kebiPoint.y

        if abs(horizontalDelta) >= abs(verticalDelta) {
            motion = horizontalDelta >= 0 ? .walkRight : .walkLeft
        } else {
            motion = verticalDelta >= 0 ? .walkDown : .walkUp
        }

        movementDuration = reduceMotion ? 0 : duration
        movementRevision += 1

        if reduceMotion {
            kebiPoint = target
            motion = .idle
        } else {
            withAnimation(.linear(duration: duration)) {
                kebiPoint = target
            }
        }
    }

    @MainActor
    private func runPatrol() async {
        try? await Task.sleep(nanoseconds: 900_000_000)

        while !Task.isCancelled {
            if Date().timeIntervalSince(lastManualMove) > 4.5 {
                let stops = NightBazaarStop.allCases
                let stop = stops[patrolIndex % stops.count]
                patrolIndex = (patrolIndex + 1) % stops.count
                selectedStop = stop
                moveKebi(to: stop.kebiPoint, duration: 1.45)
            }

            try? await Task.sleep(nanoseconds: 3_200_000_000)
        }
    }
}

private struct BazaarDestinationButton: View {
    let stop: NightBazaarStop
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: stop.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? HubbleTheme.warm : HubbleTheme.cobalt)
                Text(stop.rawValue.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.05)
                    .lineLimit(1)
            }
            .foregroundStyle(HubbleTheme.primaryText)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(HubbleTheme.shell.opacity(isSelected ? 0.94 : 0.82), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? HubbleTheme.warm.opacity(0.8) : HubbleTheme.border, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Send your Codex to \(stop.rawValue)")
        .accessibilityHint("Moves your Codex through Night Bazaar")
        .accessibilityIdentifier("world.destination.\(stop.id)")
    }
}
