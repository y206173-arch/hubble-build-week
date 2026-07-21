import AppKit
import SwiftUI

struct SectionLabel: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 12, weight: .medium))
            .tracking(1.5)
            .foregroundStyle(HubbleTheme.secondaryText)
    }
}

struct BundleImage: View {
    let name: String
    let extensionName: String

    init(_ name: String, extension extensionName: String = "png") {
        self.name = name
        self.extensionName = extensionName
    }

    var body: some View {
        if let url = Bundle.main.url(forResource: name, withExtension: extensionName),
           let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
        } else {
            Image(systemName: "sparkles")
                .resizable()
                .foregroundStyle(HubbleTheme.secondaryText)
        }
    }
}

struct CodexPetAvatar: View {
    let pet: InstalledCodexPet?
    var size: CGFloat = 44

    var body: some View {
        CodexPetAtlasView(pet: pet, motion: .idle, height: size * 1.26)
            .frame(width: size, height: size)
            .background(HubbleTheme.raised)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay {
                Circle().stroke(HubbleTheme.border, lineWidth: 1)
            }
            .accessibilityLabel("\(pet?.displayName ?? "Codex pet") identity portrait")
    }
}

struct LocalFixtureBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(HubbleTheme.warm)
                .frame(width: 6, height: 6)
            Text("LOCAL FIXTURE · READ ONLY")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1)
        }
        .foregroundStyle(HubbleTheme.secondaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(HubbleTheme.shell.opacity(0.82), in: Capsule())
        .overlay { Capsule().stroke(HubbleTheme.border, lineWidth: 1) }
        .accessibilityLabel("Local fixture, read only")
    }
}

struct LocalSandboxBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(HubbleTheme.warm)
                .frame(width: 6, height: 6)
            Text("LOCAL CONTRACT REPLAY · NO NETWORK")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.9)
        }
        .foregroundStyle(HubbleTheme.secondaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(HubbleTheme.shell.opacity(0.82), in: Capsule())
        .overlay { Capsule().stroke(HubbleTheme.border, lineWidth: 1) }
        .accessibilityLabel("Local contract replay, no network")
    }
}

struct CodeSceneBadge: View {
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(HubbleTheme.success)
                .frame(width: 6, height: 6)
                .shadow(color: HubbleTheme.success.opacity(0.65), radius: 5)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .tracking(1)
        }
        .foregroundStyle(HubbleTheme.secondaryText)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(HubbleTheme.shell.opacity(0.82), in: Capsule())
        .overlay { Capsule().stroke(HubbleTheme.border, lineWidth: 1) }
        .accessibilityLabel(label)
    }
}

struct RendererStatusView: View {
    @ObservedObject var lifecycle: RendererLifecycleStore

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(lifecycle.activeWebViewCount == 1 ? HubbleTheme.success : HubbleTheme.tertiaryText)
                .frame(width: 7, height: 7)
            Text(lifecycle.activeWebViewCount == 1 ? "1 RENDERER ACTIVE" : "RENDERER DESTROYED")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1)
            Spacer()
            Text("PEAK \(lifecycle.peakWebViewCount)")
                .font(.system(size: 10, design: .monospaced))
        }
        .foregroundStyle(HubbleTheme.secondaryText)
        .accessibilityIdentifier("renderer.status")
    }
}

struct InspectorCard<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                SectionLabel(title: title)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hubbleSurface()
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                HubbleTheme.cobalt.opacity(configuration.isPressed ? 0.72 : 1),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(HubbleTheme.primaryText.opacity(configuration.isPressed ? 0.65 : 1))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(HubbleTheme.raised, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(HubbleTheme.border, lineWidth: 1)
            }
    }
}
