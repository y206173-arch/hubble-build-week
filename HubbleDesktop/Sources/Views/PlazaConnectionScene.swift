import SwiftUI

struct PlazaConnectionScene: View {
    @ObservedObject var store: DesktopSessionStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowPulse = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size

            ZStack {
                PlazaBackdrop()
                connectionLines

                missionCapsule
                    .position(x: size.width * 0.5, y: size.height * 0.27)

                ForEach(Array(store.fixture.connection.offers.prefix(2).enumerated()), id: \.element.id) { index, offer in
                    offerNode(offer)
                        .position(
                            x: size.width * (index == 0 ? 0.27 : 0.73),
                            y: size.height * 0.51
                        )
                }

                kebiDelegate
                    .position(
                        x: size.width * kebiPoint.x,
                        y: size.height * kebiPoint.y
                    )
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.82),
                        value: store.connectionPhase
                    )

                bridgeStatus
                    .position(x: size.width * 0.5, y: size.height * 0.72)
            }
            .clipped()
        }
        .background(HubbleTheme.shell)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plaza local connection proof with registered mission and offers")
        .accessibilityIdentifier("world.plazaConnectionScene")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) {
                glowPulse = true
            }
        }
    }

    private var missionCapsule: some View {
        VStack(spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: "scope")
                    .foregroundStyle(HubbleTheme.warm)
                Text("MISSION CAPSULE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.25)
            }

            Text(store.missionDisplayTitle.uppercased())
                .font(.system(size: 15, weight: .semibold))
                .tracking(0.5)

            Text(store.connectionPhase == .draft ? "NOT REGISTERED" : "REGISTERED IN PLAZA")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(store.connectionPhase == .draft ? HubbleTheme.tertiaryText : HubbleTheme.success)
        }
        .foregroundStyle(HubbleTheme.primaryText)
        .padding(.horizontal, 24)
        .padding(.vertical, 17)
        .background(HubbleTheme.panel.opacity(0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    store.connectionPhase == .draft ? HubbleTheme.border : HubbleTheme.cobalt.opacity(0.88),
                    lineWidth: 1.5
                )
        }
        .shadow(
            color: store.connectionPhase == .draft ? .clear : HubbleTheme.cobalt.opacity(glowPulse ? 0.30 : 0.14),
            radius: glowPulse ? 22 : 12
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plaza.missionCapsule")
    }

    private func offerNode(_ offer: ConnectionOfferFixture) -> some View {
        let isUsed = store.completedConnectionOfferIDs.contains(offer.id)
        let isAvailable = store.connectionPhase.rawValue >= ConnectionJourneyPhase.missionRegistered.rawValue
            && !isUsed
        let isSelected = store.selectedConnectionOfferID == offer.id

        return Button {
            store.selectConnectionOffer(offer.id)
        } label: {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: offer.kind == .person ? 22 : 12, style: .continuous)
                        .fill(isSelected ? HubbleTheme.cobalt.opacity(0.30) : HubbleTheme.raised)
                        .frame(width: 62, height: 62)
                    Image(systemName: offer.kind.symbol)
                        .font(.system(size: 25, weight: .medium))
                        .foregroundStyle(isSelected ? HubbleTheme.primaryText : HubbleTheme.secondaryText)
                }

                VStack(spacing: 3) {
                    Text(offer.name.uppercased())
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(0.8)
                    Text(offer.headline)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(HubbleTheme.secondaryText)
                        .lineLimit(1)
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(isAvailable ? HubbleTheme.success : HubbleTheme.tertiaryText)
                        .frame(width: 6, height: 6)
                    Text(
                        isUsed
                            ? "TURN ALREADY RECORDED"
                            : isAvailable
                                ? "OWNER \(offer.ownerName.uppercased()) · REGISTERED"
                                : "WAITING FOR MISSION"
                    )
                        .font(.system(size: 8, weight: .semibold))
                        .tracking(0.65)
                }
                .foregroundStyle(HubbleTheme.tertiaryText)
            }
            .foregroundStyle(HubbleTheme.primaryText)
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .frame(width: 178)
            .background(HubbleTheme.shell.opacity(0.90), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? HubbleTheme.cobalt : HubbleTheme.border, lineWidth: isSelected ? 2 : 1)
            }
            .shadow(color: isSelected ? HubbleTheme.cobalt.opacity(0.24) : .black.opacity(0.18), radius: 16, y: 7)
            .opacity(isAvailable ? 1 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable || store.connectionPhase.rawValue > ConnectionJourneyPhase.offerSelected.rawValue)
        .accessibilityLabel("\(offer.name), \(offer.kind.label), \(offer.passportLabel)")
        .accessibilityHint(
            isUsed
                ? "This offer already produced a result receipt"
                : isAvailable ? "Select this offer" : "Register the mission first"
        )
        .accessibilityIdentifier("plaza.offer.\(offer.id)")
    }

    private var kebiDelegate: some View {
        VStack(spacing: -4) {
            CodexPetAtlasView(pet: store.selectedPet, motion: .idle, height: 78)
                .shadow(color: HubbleTheme.cobalt.opacity(0.28), radius: 12, y: 5)
            Text("OWNER-LINKED \(store.agentName.uppercased())")
                .font(.system(size: 8, weight: .bold))
                .tracking(0.9)
                .foregroundStyle(HubbleTheme.primaryText)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(HubbleTheme.shell.opacity(0.90), in: Capsule())
                .overlay { Capsule().stroke(HubbleTheme.border, lineWidth: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Owner-linked \(store.agentName) is carrying the mission capsule")
        .accessibilityIdentifier("plaza.kebiDelegate")
    }

    private var bridgeStatus: some View {
        HStack(spacing: 14) {
            approvalEndpoint(
                initials: "YOU",
                approved: store.connectionConsentCount >= 1
            )

            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(0..<9, id: \.self) { index in
                        Capsule()
                            .fill(bridgeSegmentColor(index))
                            .frame(width: 10, height: 3)
                    }
                }
                Text(bridgeLabel)
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .tracking(0.75)
                    .foregroundStyle(bridgeIsOpen ? HubbleTheme.success : HubbleTheme.secondaryText)
            }

            approvalEndpoint(
                initials: String((store.selectedConnectionOffer?.name ?? "?").prefix(3)).uppercased(),
                approved: store.connectionConsentCount >= 2
            )
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background(HubbleTheme.panel.opacity(0.94), in: Capsule())
        .overlay { Capsule().stroke(bridgeIsOpen ? HubbleTheme.success.opacity(0.72) : HubbleTheme.border, lineWidth: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(bridgeLabel), \(store.connectionConsentCount) of 2 owners approved")
        .accessibilityIdentifier("plaza.bridgeStatus")
    }

    private func approvalEndpoint(initials: String, approved: Bool) -> some View {
        Text(initials)
            .font(.system(size: 8, weight: .bold, design: .monospaced))
            .foregroundStyle(approved ? HubbleTheme.primaryText : HubbleTheme.tertiaryText)
            .frame(width: 38, height: 38)
            .background(approved ? HubbleTheme.success.opacity(0.24) : HubbleTheme.raised, in: Circle())
            .overlay { Circle().stroke(approved ? HubbleTheme.success : HubbleTheme.border, lineWidth: 1) }
    }

    private var connectionLines: some View {
        Canvas { context, canvasSize in
            let mission = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.31)
            let bridge = CGPoint(x: canvasSize.width * 0.5, y: canvasSize.height * 0.72)

            for (index, offer) in store.fixture.connection.offers.prefix(2).enumerated() {
                let endpoint = CGPoint(
                    x: canvasSize.width * (index == 0 ? 0.27 : 0.73),
                    y: canvasSize.height * 0.51
                )
                drawPath(from: mission, to: endpoint, color: pathColor(for: offer.id), in: &context)
            }

            if store.selectedConnectionOfferID != nil {
                drawPath(
                    from: mission,
                    to: bridge,
                    color: bridgeIsOpen ? HubbleTheme.success.opacity(0.75) : HubbleTheme.cobalt.opacity(0.36),
                    in: &context
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawPath(
        from start: CGPoint,
        to end: CGPoint,
        color: Color,
        in context: inout GraphicsContext
    ) {
        var path = Path()
        path.move(to: start)
        let midpointY = (start.y + end.y) / 2
        path.addCurve(
            to: end,
            control1: CGPoint(x: start.x, y: midpointY),
            control2: CGPoint(x: end.x, y: midpointY)
        )
        context.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [7, 9])
        )
    }

    private func pathColor(for offerID: String) -> Color {
        guard store.connectionPhase.rawValue >= ConnectionJourneyPhase.missionRegistered.rawValue else {
            return HubbleTheme.border.opacity(0.34)
        }
        return store.selectedConnectionOfferID == offerID
            ? HubbleTheme.cobalt.opacity(0.92)
            : HubbleTheme.secondaryText.opacity(0.25)
    }

    private var bridgeIsOpen: Bool {
        store.connectionPhase == .bridgeOpen || store.connectionPhase == .receiptStored
    }

    private func bridgeSegmentColor(_ index: Int) -> Color {
        if bridgeIsOpen { return HubbleTheme.success }
        if store.connectionConsentCount == 2 { return HubbleTheme.cobalt }
        if store.connectionConsentCount == 1, index < 5 { return HubbleTheme.cobalt }
        return HubbleTheme.border
    }

    private var bridgeLabel: String {
        switch store.connectionPhase {
        case .bridgeOpen: return "MISSION BRIDGE OPEN"
        case .receiptStored: return "RECEIPT SEALED"
        default: return "OWNER APPROVAL \(store.connectionConsentCount)/2"
        }
    }

    private var kebiPoint: CGPoint {
        switch store.connectionPhase {
        case .draft:
            return CGPoint(x: 0.13, y: 0.68)
        case .missionRegistered:
            return CGPoint(x: 0.40, y: 0.42)
        case .offerSelected, .requesterApproved:
            return CGPoint(x: 0.47, y: 0.49)
        case .counterpartApproved, .bridgeOpen, .receiptStored:
            return CGPoint(x: 0.50, y: 0.61)
        }
    }
}

private struct PlazaBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x071321), Color(hex: 0x0B1824), Color(hex: 0x111A22)],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas(rendersAsynchronously: true) { context, size in
                let horizon = size.height * 0.34

                for index in 0..<11 {
                    let width = size.width * (0.055 + CGFloat(index % 4) * 0.011)
                    let height = size.height * (0.11 + CGFloat((index * 3) % 5) * 0.025)
                    let x = CGFloat(index) * size.width / 10.5 - width * 0.3
                    let rect = CGRect(x: x, y: horizon - height, width: width, height: height)
                    context.fill(
                        RoundedRectangle(cornerRadius: 4).path(in: rect),
                        with: .color(Color(hex: index.isMultiple(of: 2) ? 0x102131 : 0x0D1A27))
                    )
                }

                var floor = Path()
                floor.move(to: CGPoint(x: 0, y: horizon))
                floor.addLine(to: CGPoint(x: size.width, y: horizon))
                floor.addLine(to: CGPoint(x: size.width, y: size.height))
                floor.addLine(to: CGPoint(x: 0, y: size.height))
                floor.closeSubpath()
                context.fill(floor, with: .color(Color(hex: 0x121D25)))

                let vanishingPoint = CGPoint(x: size.width * 0.5, y: horizon)
                for fraction in stride(from: 0.0, through: 1.0, by: 0.08) {
                    var line = Path()
                    line.move(to: vanishingPoint)
                    line.addLine(to: CGPoint(x: size.width * fraction, y: size.height))
                    context.stroke(line, with: .color(Color.white.opacity(0.035)), lineWidth: 1)
                }
                for y in stride(from: horizon + 28, through: size.height, by: 38) {
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(line, with: .color(Color.white.opacity(0.035)), lineWidth: 1)
                }
            }

            RadialGradient(
                colors: [HubbleTheme.cobalt.opacity(0.10), .clear],
                center: .center,
                startRadius: 10,
                endRadius: 420
            )
        }
        .accessibilityHidden(true)
    }
}
