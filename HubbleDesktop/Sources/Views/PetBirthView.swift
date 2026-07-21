import SwiftUI

struct PetBirthView: View {
    let pets: [InstalledCodexPet]
    let onBringIntoHubble: (InstalledCodexPet, String) -> Void

    @State private var selectedPetID: String?
    @State private var companionName = ""

    init(
        pets: [InstalledCodexPet],
        onBringIntoHubble: @escaping (InstalledCodexPet, String) -> Void
    ) {
        self.pets = pets
        self.onBringIntoHubble = onBringIntoHubble
        let first = pets.first
        _selectedPetID = State(initialValue: first?.id)
        _companionName = State(initialValue: first?.displayName ?? "")
    }

    private var selectedPet: InstalledCodexPet? {
        pets.first { $0.id == selectedPetID }
    }

    var body: some View {
        ZStack {
            birthBackdrop

            HStack(spacing: 64) {
                thesis
                    .frame(width: 430, alignment: .leading)

                passportCard
                    .frame(width: 480)
            }
            .padding(56)
        }
        .frame(minWidth: 1_120, minHeight: 700)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("petBirth.stage")
    }

    private var birthBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x050A12), Color(hex: 0x081423), Color(hex: 0x050912)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [HubbleTheme.cobalt.opacity(0.22), .clear],
                center: UnitPoint(x: 0.72, y: 0.46),
                startRadius: 20,
                endRadius: 500
            )
        }
        .ignoresSafeArea()
    }

    private var thesis: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(HubbleTheme.cobalt)
                Text("HUBBLE")
                    .font(.system(size: 13, weight: .bold))
                    .tracking(2.4)
            }
            .foregroundStyle(HubbleTheme.primaryText)

            Text("YOUR CODEX\nGOES OUTSIDE.")
                .font(.system(size: 42, weight: .semibold, design: .rounded))
                .tracking(-0.8)
                .foregroundStyle(HubbleTheme.primaryText)

            Text("Give the AI you already work with a face. Then ask for a person, an opportunity, or a first customer in one sentence.")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(HubbleTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(5)

            VStack(alignment: .leading, spacing: 12) {
                birthPromise("Your private context stays HOME", symbol: "lock.fill")
                birthPromise("Every material action asks first", symbol: "hand.raised.fill")
                birthPromise("Your Codex returns with a Receipt", symbol: "checkmark.seal.fill")
            }
        }
    }

    private func birthPromise(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(HubbleTheme.secondaryText)
    }

    private var passportCard: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    SectionLabel(title: "Create my pet")
                    Text("Choose a Codex companion already on this Mac.")
                        .font(.system(size: 13))
                        .foregroundStyle(HubbleTheme.secondaryText)
                }
                Spacer()
                Text("LOCAL IMPORT")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(HubbleTheme.success)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(HubbleTheme.success.opacity(0.10), in: Capsule())
            }

            if pets.isEmpty {
                emptyLibrary
            } else {
                petPicker

                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(title: "What should we call your companion?")
                    TextField("Pet name", text: $companionName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 16, weight: .medium))
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(HubbleTheme.shell.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
                        .overlay { RoundedRectangle(cornerRadius: 10).stroke(HubbleTheme.border) }
                        .accessibilityIdentifier("petBirth.name")
                }

                Button("BRING MY CODEX INTO HUBBLE") {
                    guard let selectedPet else { return }
                    onBringIntoHubble(selectedPet, companionName)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selectedPet == nil || companionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("petBirth.confirm")
            }

            Text("DEMO SANDBOX · The atlas stays on this Mac. Hubble does not upload it or claim live Codex account access.")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(HubbleTheme.tertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .background(HubbleTheme.panel.opacity(0.92), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(HubbleTheme.border, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.34), radius: 40, y: 18)
    }

    private var petPicker: some View {
        HStack(spacing: 12) {
            ForEach(pets) { pet in
                let isSelected = selectedPetID == pet.id
                Button {
                    selectedPetID = pet.id
                    companionName = pet.displayName
                } label: {
                    VStack(spacing: 10) {
                        CodexPetAtlasView(pet: pet, motion: .idle, height: 112)
                            .frame(height: 116)
                        Text(pet.displayName.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1)
                    }
                    .foregroundStyle(HubbleTheme.primaryText)
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .background(
                        isSelected ? HubbleTheme.cobalt.opacity(0.18) : HubbleTheme.raised.opacity(0.62),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isSelected ? HubbleTheme.cobalt : HubbleTheme.border, lineWidth: isSelected ? 2 : 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("petBirth.pet.\(pet.id)")
            }
        }
    }

    private var emptyLibrary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("No compatible Codex Pet v2 atlas was found.", systemImage: "tray")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(HubbleTheme.primaryText)
            Text("Create or install a pet under ~/.codex/pets, then reopen this local demo.")
                .font(.system(size: 12))
                .foregroundStyle(HubbleTheme.secondaryText)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HubbleTheme.raised.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct CodexPetHomeScene: View {
    let pet: InstalledCodexPet?
    let companionName: String
    let isAway: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x07111D), Color(hex: 0x0B1723), Color(hex: 0x08101A)],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [HubbleTheme.cobalt.opacity(0.18), .clear],
                center: .center,
                startRadius: 10,
                endRadius: 390
            )

            VStack(spacing: 18) {
                Spacer(minLength: 100)

                ZStack(alignment: .bottom) {
                    Ellipse()
                        .fill(Color.black.opacity(0.30))
                        .frame(width: 210, height: 54)
                        .blur(radius: 12)

                    if isAway {
                        VStack(spacing: 12) {
                            Image(systemName: "door.left.hand.open")
                                .font(.system(size: 38, weight: .light))
                            Text("\(companionName) is out in WORLD")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(HubbleTheme.secondaryText)
                        .padding(.bottom, 40)
                    } else {
                        CodexPetAtlasView(pet: pet, motion: .idle, height: 220)
                            .shadow(color: HubbleTheme.cobalt.opacity(0.28), radius: 30, y: 14)
                            .padding(.bottom, 14)
                    }
                }

                Text(isAway ? "YOUR CODEX IS WORKING" : "YOUR CODEX IS HOME")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(HubbleTheme.secondaryText)

                Spacer(minLength: 180)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isAway ? "\(companionName) is working in World" : "\(companionName) is home")
    }
}
