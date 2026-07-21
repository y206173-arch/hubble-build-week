import AppKit
import SwiftUI

struct SceneRendererView: NSViewRepresentable {
    let kind: RendererKind
    let controller: SceneRendererController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        container.setAccessibilityElement(false)
        controller.attach(kind, to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        controller.attach(kind, to: nsView)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.controller.destroy()
    }

    final class Coordinator {
        let controller: SceneRendererController

        init(controller: SceneRendererController) {
            self.controller = controller
        }
    }
}
