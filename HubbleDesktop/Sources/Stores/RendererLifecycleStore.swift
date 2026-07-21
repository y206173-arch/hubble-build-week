import Combine
import Foundation

@MainActor
final class RendererLifecycleStore: ObservableObject {
    @Published private(set) var activeRenderer: RendererKind?
    @Published private(set) var activeWebViewCount = 0
    @Published private(set) var peakWebViewCount = 0
    @Published private(set) var suspendedRendererCount = 0
    @Published private(set) var destroyedWebViewCount = 0
    @Published private(set) var generation = 0

    func activate(_ renderer: RendererKind) {
        if activeRenderer == renderer, activeWebViewCount == 1 { return }

        if activeWebViewCount == 1 {
            suspendedRendererCount += 1
        }

        activeRenderer = renderer
        activeWebViewCount = 1
        peakWebViewCount = max(peakWebViewCount, activeWebViewCount)
        generation += 1
        assert(activeWebViewCount <= 1, "HubbleDesktop must never own more than one WKWebView")
    }

    func destroyActiveRenderer() {
        guard activeWebViewCount > 0 else {
            activeRenderer = nil
            return
        }
        activeRenderer = nil
        activeWebViewCount = 0
        destroyedWebViewCount += 1
        generation += 1
    }
}
