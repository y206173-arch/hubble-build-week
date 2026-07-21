import Foundation
import WebKit

/// Serves one pinned renderer bundle from a same-origin local URL.
/// Three.js TextureLoader rejects `file:` atlas reads in the macOS WebContent
/// process, so each isolated scene receives a narrow custom-scheme boundary.
class DesktopLocalBundleSchemeHandler: NSObject, WKURLSchemeHandler {
    private let supportedScheme: String
    private let resourceSubdirectory: String
    private let petAssetSource: DesktopPetAssetSource?

    private let stateLock = NSLock()
    private var taskStates: [ObjectIdentifier: TaskState] = [:]

    init(
        scheme: String,
        resourceSubdirectory: String,
        petAssetSource: DesktopPetAssetSource? = nil
    ) {
        self.supportedScheme = scheme
        self.resourceSubdirectory = resourceSubdirectory
        self.petAssetSource = petAssetSource
        super.init()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let taskID = ObjectIdentifier(urlSchemeTask)
        guard let url = urlSchemeTask.request.url,
              let fileURL = fileURL(for: url) else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        registerActive(taskID)

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe)
            DispatchQueue.main.async {
                guard let self, self.claimActiveTask(taskID) else { return }
                guard let data else {
                    urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
                    return
                }

                let headers = [
                    "Content-Type": Self.mimeType(for: fileURL.pathExtension),
                    "Content-Length": String(data.count),
                    "Cache-Control": "no-store",
                    "X-Content-Type-Options": "nosniff"
                ]
                guard let response = HTTPURLResponse(
                    url: url,
                    statusCode: 200,
                    httpVersion: "HTTP/1.1",
                    headerFields: headers
                ) else {
                    urlSchemeTask.didFailWithError(URLError(.cannotParseResponse))
                    return
                }

                urlSchemeTask.didReceive(response)
                urlSchemeTask.didReceive(data)
                urlSchemeTask.didFinish()
            }
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        cancelAndRemove(ObjectIdentifier(urlSchemeTask))
    }

    private func registerActive(_ taskID: ObjectIdentifier) {
        stateLock.lock()
        taskStates[taskID] = .active
        stateLock.unlock()
    }

    private func claimActiveTask(_ taskID: ObjectIdentifier) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard taskStates.removeValue(forKey: taskID) == .active else { return false }
        return true
    }

    private func cancelAndRemove(_ taskID: ObjectIdentifier) {
        stateLock.lock()
        if taskStates[taskID] == .active { taskStates[taskID] = .cancelled }
        taskStates.removeValue(forKey: taskID)
        stateLock.unlock()
    }

    private enum TaskState {
        case active
        case cancelled
    }

    private func fileURL(for url: URL) -> URL? {
        guard url.scheme == supportedScheme,
              url.host == "local",
              url.query == nil,
              url.fragment == nil else {
            return nil
        }

        let encodedPath = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .percentEncodedPath.lowercased() ?? ""
        guard !encodedPath.contains("%2e"),
              !encodedPath.contains("%2f"),
              !encodedPath.contains("%5c") else {
            return nil
        }

        let components = url.path
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
        let relativePath = components.isEmpty ? "index.html" : components.joined(separator: "/")
        guard !relativePath.isEmpty,
              !relativePath.contains("\\"),
              !relativePath.hasPrefix("/"),
              !components.contains("."),
              !components.contains("..") else {
            return nil
        }

        if relativePath == "current-pet.webp",
           let currentPetURL = petAssetSource?.currentPetURL?.standardizedFileURL,
           ["png", "webp"].contains(currentPetURL.pathExtension.lowercased()),
           FileManager.default.fileExists(atPath: currentPetURL.path) {
            return currentPetURL
        }

        guard let baseURL = resourceBaseURL() else { return nil }

        let standardizedBase = baseURL.standardizedFileURL
        let candidate = standardizedBase.appendingPathComponent(relativePath).standardizedFileURL
        let basePrefix = standardizedBase.path.hasSuffix("/")
            ? standardizedBase.path
            : standardizedBase.path + "/"
        guard candidate.path.hasPrefix(basePrefix),
              FileManager.default.fileExists(atPath: candidate.path) else {
            return nil
        }
        return candidate
    }

    private func resourceBaseURL() -> URL? {
        if let indexURL = Bundle.main.url(
            forResource: "index",
            withExtension: "html",
            subdirectory: resourceSubdirectory
        ) {
            return indexURL.deletingLastPathComponent()
        }

        guard let candidate = Bundle.main.resourceURL?
            .appendingPathComponent(resourceSubdirectory, isDirectory: true),
              FileManager.default.fileExists(atPath: candidate.path) else {
            return nil
        }
        return candidate
    }

    private static func mimeType(for pathExtension: String) -> String {
        switch pathExtension.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        case "svg": return "image/svg+xml"
        case "glb": return "model/gltf-binary"
        case "gltf": return "model/gltf+json"
        case "bin": return "application/octet-stream"
        case "wasm": return "application/wasm"
        default: return "application/octet-stream"
        }
    }
}

final class DesktopRoomSchemeHandler: DesktopLocalBundleSchemeHandler {
    static let scheme = "hubbleroomdesktop"

    init(petAssetSource: DesktopPetAssetSource? = nil) {
        super.init(
            scheme: Self.scheme,
            resourceSubdirectory: "hubble_room_v0_desktop",
            petAssetSource: petAssetSource
        )
    }
}

final class DesktopWorldSchemeHandler: DesktopLocalBundleSchemeHandler {
    static let scheme = "hubbleworlddesktop"

    init(petAssetSource: DesktopPetAssetSource? = nil) {
        super.init(
            scheme: Self.scheme,
            resourceSubdirectory: "hubble_world_v1_desktop",
            petAssetSource: petAssetSource
        )
    }
}
