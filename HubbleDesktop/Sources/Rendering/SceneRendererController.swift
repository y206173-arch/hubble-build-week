import AppKit
import Combine
import Foundation
import WebKit

struct DesktopRoomReplayResult: Equatable {
    let roomID: String
    let eventID: String
    let seed: Int
    let resultHash: String
    let traceIDs: [String]
}

enum DesktopRoomBeatEvent: Equatable {
    case replayStarted(roomID: String, eventID: String, seed: Int)
    case replayFinished(DesktopRoomReplayResult)
}

enum DesktopWorldDirectionPresentation: String, Equatable {
    case transition
    case settled
}

struct DesktopWorldDirectionPresentationTracker {
    private(set) var hasObservedDirection = false
    private(set) var presentedResultReceiptIDs: Set<String> = []

    mutating func presentation(for direction: DesktopWorldDirection) -> DesktopWorldDirectionPresentation {
        defer { hasObservedDirection = true }
        guard direction.stage == .returnedResult,
              let resultReceiptID = direction.resultReceiptID,
              hasObservedDirection,
              !presentedResultReceiptIDs.contains(resultReceiptID) else {
            return .settled
        }
        return .transition
    }

    mutating func markPresented(_ direction: DesktopWorldDirection) {
        guard direction.stage == .returnedResult,
              let resultReceiptID = direction.resultReceiptID else { return }
        presentedResultReceiptIDs.insert(resultReceiptID)
    }
}

@MainActor
final class SceneRendererController: ObservableObject {
    private static let roomMessageHandlerName = "hubbleScene"

    private let lifecycle: RendererLifecycleStore
    private let petAssetSource: DesktopPetAssetSource
    private let roomBeatEventSubject = PassthroughSubject<DesktopRoomBeatEvent, Never>()
    private weak var container: NSView?
    private var webView: WKWebView?
    private var currentKind: RendererKind?
    private var roomMessageHandlerProxy: WeakRoomScriptMessageHandler?
    private var pendingWorldDirection: DesktopWorldDirection?
    private var pendingWorldDirectionPresentation: DesktopWorldDirectionPresentation = .settled
    private var worldDirectionPresentationTracker = DesktopWorldDirectionPresentationTracker()
    private var appliedWorldDirectionRevision: String?
    private var applyingWorldDirectionRevision: String?
    private var worldDocumentEpoch: UInt = 0
    private var readyWorldDocumentEpoch: UInt?
    private var pendingPlazaDirection: DesktopPlazaDirection?
    private var appliedPlazaDirectionRevision: String?
    private var plazaDocumentEpoch: UInt = 0
    private var readyPlazaDocumentEpoch: UInt?
    private var pendingRoomIntroductionMode = false
    private var appliedRoomIntroductionMode: Bool?
    private var roomDocumentEpoch: UInt = 0
    private var readyRoomDocumentEpoch: UInt?
    private var petDisplayName = "Your Codex"

    var roomBeatEvents: AnyPublisher<DesktopRoomBeatEvent, Never> {
        roomBeatEventSubject.eraseToAnyPublisher()
    }

    init(
        lifecycle: RendererLifecycleStore,
        petAssetSource: DesktopPetAssetSource = DesktopPetAssetSource()
    ) {
        self.lifecycle = lifecycle
        self.petAssetSource = petAssetSource
    }

    func setPetPresentation(pet: InstalledCodexPet?, displayName: String) {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextName = trimmedName.isEmpty ? "Your Codex" : trimmedName
        let nextURL = pet?.spritesheetURL
        let didChange = petAssetSource.currentPetURL != nextURL || petDisplayName != nextName
        petAssetSource.setPetURL(nextURL)
        petDisplayName = nextName
        if didChange, webView != nil {
            destroy()
        }
    }

    func attach(_ kind: RendererKind, to container: NSView) {
        self.container = container

        let renderer: WKWebView
        if let webView {
            renderer = webView
        } else {
            renderer = makeWebView()
            webView = renderer
        }

        if renderer.superview !== container {
            renderer.removeFromSuperview()
            renderer.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(renderer)
            NSLayoutConstraint.activate([
                renderer.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                renderer.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                renderer.topAnchor.constraint(equalTo: container.topAnchor),
                renderer.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }

        guard currentKind != kind else { return }
        suspendCurrentDocument()
        currentKind = kind
        load(kind, into: renderer)
        lifecycle.activate(kind)
    }

    func destroy() {
        guard let webView else {
            roomMessageHandlerProxy = nil
            currentKind = nil
            applyingWorldDirectionRevision = nil
            readyWorldDocumentEpoch = nil
            readyRoomDocumentEpoch = nil
            lifecycle.destroyActiveRenderer()
            return
        }

        suspendCurrentDocument()
        webView.configuration.userContentController.removeScriptMessageHandler(
            forName: Self.roomMessageHandlerName
        )
        roomMessageHandlerProxy = nil
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.removeFromSuperview()
        self.webView = nil
        currentKind = nil
        appliedWorldDirectionRevision = nil
        applyingWorldDirectionRevision = nil
        readyWorldDocumentEpoch = nil
        appliedPlazaDirectionRevision = nil
        readyPlazaDocumentEpoch = nil
        appliedRoomIntroductionMode = nil
        readyRoomDocumentEpoch = nil
        lifecycle.destroyActiveRenderer()
    }

    func resumeIfPossible(_ kind: RendererKind?) {
        guard let kind, let container else { return }
        if currentKind == kind, webView != nil {
            resumeCurrentDocument()
            return
        }
        attach(kind, to: container)
    }

    private func resumeCurrentDocument() {
        webView?.evaluateJavaScript(
            """
            document.documentElement.dataset.suspended = 'false';
            if (window.HubbleScene?.setPaused) window.HubbleScene.setPaused(false);
            if (window.HubblePlaza?.setPaused) window.HubblePlaza.setPaused(false);
            if (window.HubbleWorld?.setPaused) window.HubbleWorld.setPaused(false);
            if (window.HubbleDesktopRoom?.setPaused) window.HubbleDesktopRoom.setPaused(false);
            else if (window.HubbleRoom?.setPaused) window.HubbleRoom.setPaused(false);
            """
        )
    }

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.isElementFullscreenEnabled = false
        configuration.allowsAirPlayForMediaPlayback = false
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: petBootstrapScript(),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        configuration.setURLSchemeHandler(
            DesktopRoomSchemeHandler(petAssetSource: petAssetSource),
            forURLScheme: DesktopRoomSchemeHandler.scheme
        )
        configuration.setURLSchemeHandler(
            DesktopWorldSchemeHandler(petAssetSource: petAssetSource),
            forURLScheme: DesktopWorldSchemeHandler.scheme
        )
        let messageHandlerProxy = WeakRoomScriptMessageHandler(receiver: self)
        configuration.userContentController.add(
            messageHandlerProxy,
            name: Self.roomMessageHandlerName
        )
        roomMessageHandlerProxy = messageHandlerProxy

        let view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsMagnification = false
        view.isInspectable = false
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel("Hubble local scene renderer")
        return view
    }

    private func petBootstrapScript() -> String {
        let payload: [String: String] = [
            "name": petDisplayName,
            "atlasURL": "current-pet.webp"
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            return "window.HUBBLE_PET = {name: 'Your Codex', atlasURL: 'current-pet.webp'};"
        }
        return "window.HUBBLE_PET = \(json);"
    }

    private func suspendCurrentDocument() {
        guard let webView, currentKind != nil else { return }
        if currentKind == .world {
            worldDocumentEpoch &+= 1
            appliedWorldDirectionRevision = nil
            applyingWorldDirectionRevision = nil
            readyWorldDocumentEpoch = nil
        } else if currentKind == .plaza {
            plazaDocumentEpoch &+= 1
            appliedPlazaDirectionRevision = nil
            readyPlazaDocumentEpoch = nil
        } else if currentKind == .rooms {
            roomDocumentEpoch &+= 1
            appliedRoomIntroductionMode = nil
            readyRoomDocumentEpoch = nil
        }
        webView.evaluateJavaScript(
            """
            window.dispatchEvent(new Event('hubble-suspend'));
            if (window.HubbleScene?.setPaused) window.HubbleScene.setPaused(true);
            if (window.HubblePlaza?.setPaused) window.HubblePlaza.setPaused(true);
            if (window.HubbleWorld?.setPaused) window.HubbleWorld.setPaused(true);
            if (window.HubbleDesktopRoom?.setPaused) window.HubbleDesktopRoom.setPaused(true);
            else if (window.HubbleRoom?.setPaused) window.HubbleRoom.setPaused(true);
            document.documentElement.dataset.suspended = 'true';
            """
        )
        webView.stopLoading()
    }

    private func load(_ kind: RendererKind, into webView: WKWebView) {
        webView.setAccessibilityLabel(kind.accessibilityLabel)
        switch kind {
        case .home:
            loadHomeFixture(into: webView)
        case .plaza:
            loadPlazaRuntime(into: webView)
        case .world:
            loadWorldRuntime(into: webView)
        case .rooms:
            loadRoomRuntime(into: webView)
        }
    }

    private func loadHomeFixture(into webView: WKWebView) {
        guard let imageURL = Bundle.main.url(forResource: "scene-home", withExtension: "png") else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.home), baseURL: nil)
            return
        }
        let html = SceneHTMLFactory.homeDocument(imageFileName: imageURL.lastPathComponent)
        webView.loadHTMLString(html, baseURL: imageURL.deletingLastPathComponent())
    }

    private func loadRoomRuntime(into webView: WKWebView) {
        roomDocumentEpoch &+= 1
        appliedRoomIntroductionMode = nil
        readyRoomDocumentEpoch = nil
        let directURL = Bundle.main.url(
            forResource: "index",
            withExtension: "html",
            subdirectory: "hubble_room_v0_desktop"
        )
        let fallbackURL = Bundle.main.resourceURL?
            .appendingPathComponent("hubble_room_v0_desktop/index.html")
        guard let indexURL = directURL ?? fallbackURL,
              FileManager.default.fileExists(atPath: indexURL.path) else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.rooms), baseURL: nil)
            return
        }
        guard let runtimeURL = URL(
            string: "\(DesktopRoomSchemeHandler.scheme)://local/index.html"
        ) else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.rooms), baseURL: nil)
            return
        }
        webView.load(URLRequest(url: runtimeURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    private func loadPlazaRuntime(into webView: WKWebView) {
        plazaDocumentEpoch &+= 1
        appliedPlazaDirectionRevision = nil
        readyPlazaDocumentEpoch = nil
        let directURL = Bundle.main.url(
            forResource: "plaza",
            withExtension: "html",
            subdirectory: "hubble_world_v1_desktop"
        )
        let fallbackURL = Bundle.main.resourceURL?
            .appendingPathComponent("hubble_world_v1_desktop/plaza.html")
        guard let indexURL = directURL ?? fallbackURL,
              FileManager.default.fileExists(atPath: indexURL.path) else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.plaza), baseURL: nil)
            return
        }
        guard let runtimeURL = URL(
            string: "\(DesktopWorldSchemeHandler.scheme)://local/plaza.html"
        ) else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.plaza), baseURL: nil)
            return
        }
        webView.load(URLRequest(url: runtimeURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    private func loadWorldRuntime(into webView: WKWebView) {
        worldDocumentEpoch &+= 1
        appliedWorldDirectionRevision = nil
        applyingWorldDirectionRevision = nil
        readyWorldDocumentEpoch = nil
        let directURL = Bundle.main.url(
            forResource: "index",
            withExtension: "html",
            subdirectory: "hubble_world_v1_desktop"
        )
        let fallbackURL = Bundle.main.resourceURL?
            .appendingPathComponent("hubble_world_v1_desktop/index.html")
        guard let indexURL = directURL ?? fallbackURL,
              FileManager.default.fileExists(atPath: indexURL.path) else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.world), baseURL: nil)
            return
        }
        guard let runtimeURL = URL(
            string: "\(DesktopWorldSchemeHandler.scheme)://local/index.html"
        ) else {
            webView.loadHTMLString(SceneHTMLFactory.missingResource(.world), baseURL: nil)
            return
        }
        webView.load(URLRequest(url: runtimeURL, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    func setWorldDirection(_ direction: DesktopWorldDirection) {
        if pendingWorldDirection?.revision != direction.revision {
            pendingWorldDirectionPresentation = worldDirectionPresentationTracker.presentation(
                for: direction
            )
        }
        pendingWorldDirection = direction
        applyPendingWorldDirectionIfPossible()
    }

    func setPlazaDirection(_ direction: DesktopPlazaDirection) {
        pendingPlazaDirection = direction
        applyPendingPlazaDirectionIfPossible()
    }

    func setRoomIntroductionMode(_ enabled: Bool) {
        pendingRoomIntroductionMode = enabled
        applyPendingRoomIntroductionModeIfPossible()
    }

    private func applyPendingRoomIntroductionModeIfPossible() {
        guard currentKind == .rooms,
              let webView,
              readyRoomDocumentEpoch == roomDocumentEpoch,
              appliedRoomIntroductionMode != pendingRoomIntroductionMode else { return }
        let enabled = pendingRoomIntroductionMode
        let documentEpoch = roomDocumentEpoch
        webView.callAsyncJavaScript(
            "return window.HubbleDesktopRoom?.applyIntroductionMode(enabled) ?? false;",
            arguments: ["enabled": enabled],
            in: nil,
            in: .page
        ) { [weak self] result in
            Task { @MainActor in
                guard let self,
                      self.currentKind == .rooms,
                      self.roomDocumentEpoch == documentEpoch,
                      self.pendingRoomIntroductionMode == enabled,
                      case .success(let value) = result else { return }
                let applied = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
                if applied { self.appliedRoomIntroductionMode = enabled }
            }
        }
    }

    private func applyPendingPlazaDirectionIfPossible() {
        guard currentKind == .plaza,
              let webView,
              let direction = pendingPlazaDirection,
              readyPlazaDocumentEpoch == plazaDocumentEpoch,
              appliedPlazaDirectionRevision != direction.revision,
              let data = try? JSONEncoder().encode(direction),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        let documentEpoch = plazaDocumentEpoch
        webView.callAsyncJavaScript(
            "return window.HubblePlaza?.applyDirection(direction) ?? false;",
            arguments: ["direction": payload],
            in: nil,
            in: .page
        ) { [weak self] result in
            Task { @MainActor in
                guard let self,
                      self.currentKind == .plaza,
                      self.plazaDocumentEpoch == documentEpoch,
                      self.pendingPlazaDirection?.revision == direction.revision,
                      case .success(let value) = result else { return }
                let applied = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
                if applied { self.appliedPlazaDirectionRevision = direction.revision }
            }
        }
    }

    private func applyPendingWorldDirectionIfPossible() {
        guard currentKind == .world,
              let webView,
              let direction = pendingWorldDirection,
              readyWorldDocumentEpoch == worldDocumentEpoch,
              appliedWorldDirectionRevision != direction.revision,
              applyingWorldDirectionRevision != direction.revision,
              let data = try? JSONEncoder().encode(direction),
              var payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        payload["presentation_mode"] = pendingWorldDirectionPresentation.rawValue
        let documentEpoch = worldDocumentEpoch

        // A live Result is presented at most once per app session. Consume the
        // presentation when it is handed to a ready WORLD document so leaving
        // mid-animation can never replay it on the next renderer instance.
        if direction.stage == .returnedResult {
            worldDirectionPresentationTracker.markPresented(direction)
            pendingWorldDirectionPresentation = .settled
        }
        applyingWorldDirectionRevision = direction.revision

        webView.callAsyncJavaScript(
            "return window.HubbleWorld?.applyDirection(direction) ?? false;",
            arguments: ["direction": payload],
            in: nil,
            in: .page
        ) { [weak self] result in
            Task { @MainActor in
                guard let self,
                      self.currentKind == .world,
                      self.worldDocumentEpoch == documentEpoch else { return }
                if self.applyingWorldDirectionRevision == direction.revision {
                    self.applyingWorldDirectionRevision = nil
                }
                guard self.pendingWorldDirection?.revision == direction.revision,
                      case .success(let value) = result else { return }
                let applied = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
                if applied {
                    self.appliedWorldDirectionRevision = direction.revision
                }
            }
        }
    }

    func focusWorldVenue(_ venueID: String) {
        guard currentKind == .world, let webView else { return }
        let safeVenueID = venueID
            .replacingOccurrences(of: "\\", with: "")
            .replacingOccurrences(of: "'", with: "")
        webView.evaluateJavaScript("window.HubbleWorld?.focus('\(safeVenueID)') ?? false;")
    }

    func worldDebugState(completion: @escaping (String?) -> Void) {
        guard currentKind == .world, let webView else {
            completion(nil)
            return
        }
        webView.evaluateJavaScript(
            "JSON.stringify(window.HubbleWorld?.debugState?.() ?? null)"
        ) { value, _ in
            completion(value as? String)
        }
    }

    func replayRoomMoment() {
        replayRoomMoment { _ in }
    }

    func replayRoomMoment(completion: @escaping (Bool) -> Void) {
        guard currentKind == .rooms, let webView else {
            completion(false)
            return
        }
        webView.evaluateJavaScript(
            """
            (() => {
                if (window.HubbleDesktopRoom?.setPaused) {
                    window.HubbleDesktopRoom.setPaused(false);
                } else if (window.HubbleRoom?.setPaused) {
                    window.HubbleRoom.setPaused(false);
                }
                return window.HubbleDesktopRoom?.replay() ?? window.HubbleRoom?.replay() ?? false;
            })();
            """
        ) { value, error in
            guard error == nil else {
                completion(false)
                return
            }
            let started = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
            completion(started)
        }
    }

    func roomDebugState(completion: @escaping (String?) -> Void) {
        guard currentKind == .rooms, let webView else {
            completion(nil)
            return
        }
        webView.evaluateJavaScript(
            "JSON.stringify(window.HubbleDesktopRoom?.debugState?.() ?? window.HubbleRoom?.debugState?.() ?? null)"
        ) { value, _ in
            completion(value as? String)
        }
    }

    fileprivate func receiveRoomScriptMessage(_ message: WKScriptMessage) {
        guard message.name == Self.roomMessageHandlerName,
              message.webView === webView,
              message.frameInfo.isMainFrame else {
            return
        }
        let scheme = message.frameInfo.request.url?.scheme

        if currentKind == .rooms,
           scheme == DesktopRoomSchemeHandler.scheme,
           let event = DesktopRoomBridgeParser.parse(message.body) {
            roomBeatEventSubject.send(event)
            return
        }

        if currentKind == .rooms,
           scheme == DesktopRoomSchemeHandler.scheme,
           DesktopRoomRuntimeBridgeParser.isReady(message.body) {
            readyRoomDocumentEpoch = roomDocumentEpoch
            applyPendingRoomIntroductionModeIfPossible()
            return
        }

        if currentKind == .world,
           scheme == DesktopWorldSchemeHandler.scheme,
           DesktopWorldRuntimeBridgeParser.isReady(message.body) {
            readyWorldDocumentEpoch = worldDocumentEpoch
            applyPendingWorldDirectionIfPossible()
            return
        }

        if currentKind == .plaza,
           scheme == DesktopWorldSchemeHandler.scheme,
           DesktopPlazaRuntimeBridgeParser.isReady(message.body) {
            readyPlazaDocumentEpoch = plazaDocumentEpoch
            applyPendingPlazaDirectionIfPossible()
        }
    }
}

private enum DesktopRoomRuntimeBridgeParser {
    static func isReady(_ body: Any) -> Bool {
        guard let envelope = body as? [String: Any],
              envelope["type"] as? String == "scene_ready",
              let payload = envelope["payload"] as? [String: Any],
              payload["scene"] as? String == "rooms",
              let version = payload["schema_version"] as? NSNumber else { return false }
        return version.intValue == 1 && version.doubleValue.rounded(.towardZero) == version.doubleValue
    }
}

private enum DesktopPlazaRuntimeBridgeParser {
    static func isReady(_ body: Any) -> Bool {
        guard let envelope = body as? [String: Any],
              envelope["type"] as? String == "plaza_runtime_ready",
              let payload = envelope["payload"] as? [String: Any],
              let version = payload["contract_version"] as? NSNumber else { return false }
        return version.intValue == DesktopPlazaDirection.currentContractVersion
            && version.doubleValue.rounded(.towardZero) == version.doubleValue
    }
}

private final class WeakRoomScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var receiver: SceneRendererController?

    init(receiver: SceneRendererController) {
        self.receiver = receiver
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        receiver?.receiveRoomScriptMessage(message)
    }
}

private enum DesktopWorldRuntimeBridgeParser {
    static func isReady(_ body: Any) -> Bool {
        guard let envelope = body as? [String: Any],
              envelope["type"] as? String == "world_runtime_ready",
              let payload = envelope["payload"] as? [String: Any],
              let version = payload["contract_version"] as? NSNumber else {
            return false
        }
        return version.intValue == DesktopWorldDirection.currentContractVersion
            && version.doubleValue.rounded(.towardZero) == version.doubleValue
    }
}

private enum DesktopRoomBridgeParser {
    private static let identifierPattern = "^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$"
    private static let resultHashPattern = "^[0-9a-f]{8}$"

    static func parse(_ body: Any) -> DesktopRoomBeatEvent? {
        guard let envelope = body as? [String: Any],
              let type = envelope["type"] as? String,
              let payload = envelope["payload"] as? [String: Any] else {
            return nil
        }

        switch type {
        case "replay_started":
            guard let roomID = payload["room_id"] as? String,
                  isIdentifier(roomID),
                  let eventID = payload["event_id"] as? String,
                  isIdentifier(eventID),
                  let seed = safeNonnegativeInteger(payload["seed"]) else {
                return nil
            }
            return .replayStarted(roomID: roomID, eventID: eventID, seed: seed)

        case "replay_finished":
            guard let roomID = payload["room_id"] as? String,
                  isIdentifier(roomID),
                  let eventID = payload["event_id"] as? String,
                  isIdentifier(eventID),
                  let seed = safeNonnegativeInteger(payload["seed"]),
                  let resultHash = payload["result_hash"] as? String,
                  matches(resultHash, pattern: resultHashPattern),
                  let traceIDs = payload["trace_ids"] as? [String],
                  (1...64).contains(traceIDs.count),
                  Set(traceIDs).count == traceIDs.count,
                  traceIDs.allSatisfy({ isIdentifier($0) }) else {
                return nil
            }
            return .replayFinished(
                DesktopRoomReplayResult(
                    roomID: roomID,
                    eventID: eventID,
                    seed: seed,
                    resultHash: resultHash,
                    traceIDs: traceIDs
                )
            )

        default:
            return nil
        }
    }

    private static func isIdentifier(_ value: String) -> Bool {
        matches(value, pattern: identifierPattern)
    }

    private static func safeNonnegativeInteger(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              number.doubleValue >= 0,
              number.doubleValue.rounded(.towardZero) == number.doubleValue,
              number.doubleValue <= Double(Int.max) else { return nil }
        return number.intValue
    }

    private static func matches(_ value: String, pattern: String) -> Bool {
        value.range(of: pattern, options: .regularExpression) != nil
    }
}

private enum SceneHTMLFactory {
    static func homeDocument(imageFileName: String) -> String {
        """
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <style>
            * { box-sizing: border-box; }
            html, body {
              width: 100%; height: 100%; margin: 0; overflow: hidden;
              background: #07111b;
            }
            body { position: relative; }
            .scene {
              position: absolute;
              top: 0;
              left: -23.70%;
              width: 156.56%;
              height: 100%;
              object-fit: fill;
              user-select: none;
              -webkit-user-drag: none;
            }
            .vignette {
              position: absolute; inset: 0; pointer-events: none;
              box-shadow: inset 0 0 72px rgba(2, 8, 14, .34);
              background: linear-gradient(180deg, rgba(5,12,20,.03), rgba(5,12,20,.18));
            }
            html[data-suspended="true"] .scene { visibility: hidden; }
          </style>
        </head>
        <body aria-label="home local visual fixture">
          <img class="scene" src="\(imageFileName)" alt="" aria-hidden="true">
          <div class="vignette"></div>
        </body>
        </html>
        """
    }

    static func missingResource(_ kind: RendererKind) -> String {
        """
        <!doctype html><html><body style="margin:0;background:#07111b;color:#f2f4f6;
        display:grid;place-items:center;font:14px -apple-system;">
        Missing local \(kind.rawValue) scene resource.</body></html>
        """
    }
}
