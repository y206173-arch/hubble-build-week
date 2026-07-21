import SwiftUI

struct RootRailView: View {
    @ObservedObject var store: DesktopSessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand
                .padding(.horizontal, 24)
                .padding(.top, 26)
                .padding(.bottom, 44)

            VStack(spacing: 8) {
                ForEach(Array(HubbleRoot.allCases.enumerated()), id: \.element.id) { index, root in
                    rootButton(root, shortcutIndex: index + 1)
                }
            }
            .padding(.horizontal, 14)

            localDestinations
                .padding(.horizontal, 14)
                .padding(.top, 28)

            Spacer(minLength: 18)

            ownerStatus
                .padding(22)
        }
        .frame(width: 224)
        .background(HubbleTheme.shell)
    }

    private var brand: some View {
        HStack(spacing: 12) {
            CodexPetAvatar(pet: store.selectedPet, size: 42)
            Text("HUBBLE")
                .font(.system(size: 15, weight: .semibold))
                .tracking(2.2)
                .foregroundStyle(HubbleTheme.primaryText)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Hubble Desktop")
    }

    private func rootButton(_ root: HubbleRoot, shortcutIndex: Int) -> some View {
        let isSelected = store.selectedRoot == root
        return Button {
            store.selectRoot(root)
        } label: {
            HStack(spacing: 15) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isSelected ? HubbleTheme.cobalt : .clear)
                    .frame(width: 4, height: 34)

                Image(systemName: root.symbol)
                    .font(.system(size: 18, weight: .regular))
                    .frame(width: 22)

                Text(root.rawValue)
                    .font(.system(size: 14, weight: .medium))
                    .tracking(1.4)
                    .lineLimit(1)
                    .fixedSize()

                Spacer()

                if root == .world, store.worldDirection.stage.requiresOwnerDecision {
                    Circle()
                        .fill(HubbleTheme.cobalt)
                        .frame(width: 7, height: 7)
                        .accessibilityLabel("Approval pending")
                }

                Text("⌘\(shortcutIndex)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(isSelected ? HubbleTheme.secondaryText : HubbleTheme.tertiaryText)
            }
            .foregroundStyle(isSelected ? HubbleTheme.primaryText : HubbleTheme.secondaryText)
            .padding(.trailing, 12)
            .frame(height: 56)
            .background(isSelected ? HubbleTheme.raised.opacity(0.82) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character(String(shortcutIndex))), modifiers: .command)
        .accessibilityIdentifier("root.\(root.rawValue)")
    }

    @ViewBuilder
    private var localDestinations: some View {
        if store.selectedRoot == .world {
            destinationDivider(title: "DESTINATIONS")
            ForEach(WorldDestination.allCases) { destination in
                smallDestinationButton(
                    destination.rawValue,
                    selected: store.worldDestination == destination
                ) {
                    store.worldDestination = destination
                }
            }
        } else if store.selectedRoot == .rooms {
            destinationDivider(title: "YOUR ROOMS")
            ForEach(SocialRoom.allCases) { room in
                smallDestinationButton(
                    room.rawValue,
                    selected: store.selectedRoom == room,
                    enabled: room == .friendHideout || (room == .betaTestIntroduction && store.canOpenIntroductionRoom)
                ) {
                    store.selectedRoom = room
                }
            }
        }
    }

    private func destinationDivider(title: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Rectangle()
                .fill(HubbleTheme.border)
                .frame(height: 1)
            SectionLabel(title: title)
                .padding(.leading, 10)
        }
        .padding(.bottom, 8)
    }

    private func smallDestinationButton(
        _ title: String,
        selected: Bool,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Circle()
                    .fill(selected ? HubbleTheme.cobalt : HubbleTheme.tertiaryText)
                    .frame(width: 8, height: 8)
                Text(title.uppercased())
                    .font(.system(size: 12, weight: .medium))
                    .tracking(1.1)
                Spacer()
                if !enabled {
                    Text("SOON")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(HubbleTheme.tertiaryText)
                }
            }
            .foregroundStyle(enabled ? HubbleTheme.secondaryText : HubbleTheme.tertiaryText)
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(selected ? HubbleTheme.raised.opacity(0.72) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private var ownerStatus: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(HubbleTheme.success)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 3) {
                Text("OWNER LOCAL")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(HubbleTheme.secondaryText)
                Text("No live connection")
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.tertiaryText)
            }
            Spacer()
            Image(systemName: "gearshape")
                .font(.system(size: 17))
                .foregroundStyle(HubbleTheme.secondaryText)
        }
    }
}
