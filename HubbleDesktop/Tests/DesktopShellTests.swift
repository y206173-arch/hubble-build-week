import XCTest
@testable import HubbleDesktop

final class DesktopShellTests: XCTestCase {
    func testCanonicalRootGrammarIsExact() {
        XCTAssertEqual(
            HubbleRoot.allCases.map(\.rawValue),
            ["HOME", "WORLD", "ROOMS", "RECORDS"]
        )
        XCTAssertFalse(HubbleRoot.allCases.map(\.rawValue).contains("MARKET"))
        XCTAssertFalse(HubbleRoot.allCases.map(\.rawValue).contains("OPERATIONS"))
        XCTAssertEqual(WorldDestination.nightBazaar.rawValue, "Night Bazaar")
    }

    func testDesktopUsesSingleWindowSceneForGlobalRendererLimit() throws {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appEntry = try String(
            contentsOf: projectRoot.appendingPathComponent("Sources/App/HubbleDesktopApp.swift"),
            encoding: .utf8
        )

        XCTAssertTrue(appEntry.contains("Window(\"Hubble\", id: \"main\")"))
        XCTAssertFalse(appEntry.contains("WindowGroup"))
    }

    func testOnlyRendererControllerConstructsWKWebView() throws {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourcesRoot = projectRoot.appendingPathComponent("Sources", isDirectory: true)
        let enumerator = FileManager.default.enumerator(
            at: sourcesRoot,
            includingPropertiesForKeys: nil
        )
        var creationSites: [String] = []

        while let fileURL = enumerator?.nextObject() as? URL {
            guard fileURL.pathExtension == "swift" else { continue }
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            if source.contains("WKWebView(frame:") {
                creationSites.append(fileURL.path.replacingOccurrences(
                    of: projectRoot.path + "/",
                    with: ""
                ))
            }
        }

        XCTAssertEqual(
            creationSites,
            ["Sources/Rendering/SceneRendererController.swift"]
        )
    }

    @MainActor
    func testFourRootStatePreservation() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        store.homeDraft = "Keep this private draft"
        store.worldDestination = .nightBazaar
        store.worldDisclosureExpanded = true
        store.selectedRoom = .friendHideout
        store.requestRoomBeatReplay()
        store.receiveRoomBeatEvent(
            .replayStarted(
                roomID: store.fixture.room.roomID,
                eventID: store.fixture.room.eventID,
                seed: store.fixture.room.seed
            )
        )
        store.receiveRoomBeatEvent(
            .replayFinished(
                DesktopRoomReplayResult(
                    roomID: store.fixture.room.roomID,
                    eventID: store.fixture.room.eventID,
                    seed: store.fixture.room.seed,
                    resultHash: store.fixture.room.expectedResultHash,
                    traceIDs: [store.fixture.room.traceID]
                )
            )
        )
        store.selectRoomReaction(.curious)
        store.recordFilter = .rooms
        store.recordsSearch = "snack"
        store.selectedRecordID = "room-shared-snack"

        for root in HubbleRoot.allCases {
            store.selectRoot(root)
        }

        XCTAssertEqual(store.selectedRoot, .records)
        XCTAssertEqual(store.homeDraft, "Keep this private draft")
        XCTAssertEqual(store.worldDestination, .nightBazaar)
        XCTAssertTrue(store.worldDisclosureExpanded)
        XCTAssertEqual(store.selectedRoom, .friendHideout)
        XCTAssertEqual(store.selectedReaction, .curious)
        XCTAssertFalse(store.isWatchingRoom)
        XCTAssertNotNil(store.roomBeatPhase.result)
        XCTAssertEqual(store.recordFilter, .rooms)
        XCTAssertEqual(store.recordsSearch, "snack")
        XCTAssertEqual(store.selectedRecordID, "room-shared-snack")
    }

    @MainActor
    func testRendererLifecycleNeverExceedsOneWebView() {
        let lifecycle = RendererLifecycleStore()

        lifecycle.activate(.home)
        XCTAssertEqual(lifecycle.activeWebViewCount, 1)
        lifecycle.activate(.plaza)
        lifecycle.activate(.world)
        lifecycle.activate(.rooms)
        lifecycle.activate(.home)

        XCTAssertEqual(lifecycle.activeRenderer, .home)
        XCTAssertEqual(lifecycle.activeWebViewCount, 1)
        XCTAssertEqual(lifecycle.peakWebViewCount, 1)
        XCTAssertEqual(lifecycle.suspendedRendererCount, 4)

        lifecycle.destroyActiveRenderer()
        XCTAssertNil(lifecycle.activeRenderer)
        XCTAssertEqual(lifecycle.activeWebViewCount, 0)
        XCTAssertEqual(lifecycle.destroyedWebViewCount, 1)
    }

    func testWorldAndRoomUseSeparateCodeRuntimeKinds() {
        XCTAssertEqual(HubbleRoot.world.rendererKind, .world)
        XCTAssertEqual(HubbleRoot.rooms.rendererKind, .rooms)
        XCTAssertFalse(RendererKind.home.isCodeDriven)
        XCTAssertTrue(RendererKind.plaza.isCodeDriven)
        XCTAssertTrue(RendererKind.world.isCodeDriven)
        XCTAssertTrue(RendererKind.rooms.isCodeDriven)
    }

    func testDesktopWorldRuntimeIsPinnedLocalCodeAndDisposesWebGL() throws {
        XCTAssertEqual(DesktopWorldSchemeHandler.scheme, "hubbleworlddesktop")

        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let runtime = projectRoot
            .appendingPathComponent("Resources/hubble_world_v1_desktop", isDirectory: true)
        let index = try String(
            contentsOf: runtime.appendingPathComponent("index.html"),
            encoding: .utf8
        )
        let script = try String(
            contentsOf: runtime.appendingPathComponent("world.js"),
            encoding: .utf8
        )
        let styles = try String(
            contentsOf: runtime.appendingPathComponent("world.css"),
            encoding: .utf8
        )
        let loaderURL = runtime.appendingPathComponent("GLTFLoader.js")
        let loader = try String(contentsOf: loaderURL, encoding: .utf8)
        let authoredRuntime = [index, script, styles].joined(separator: "\n")

        XCTAssertTrue(index.contains("three.min.js"))
        XCTAssertTrue(index.contains("GLTFLoader.js"))
        XCTAssertTrue(index.contains("world.js"))
        XCTAssertFalse(index.contains("journey.js"), "Native UI owns mission, approval, and Receipt authority")
        XCTAssertFalse(index.contains("journey.css"))
        XCTAssertFalse(index.contains("journey-dock"))
        XCTAssertFalse(index.contains("gate-modal"))
        XCTAssertFalse(index.contains("receipt-modal"))
        XCTAssertTrue(script.contains("CatmullRomCurve3"))
        XCTAssertTrue(script.contains("buildCart"))
        XCTAssertTrue(script.contains("buildShop"))
        XCTAssertTrue(script.contains("VENUE_REGISTRY"))
        XCTAssertTrue(script.contains("FIDELITY_SPIKE_V0"))
        XCTAssertTrue(script.contains("visibleVenueIDs: Object.freeze([\"beta-truck\"])"))
        XCTAssertTrue(script.contains("closedSilhouetteVenueID: \"beta-shop\""))
        XCTAssertTrue(script.contains("includeAmbientNPCs: false"))
        XCTAssertTrue(script.contains("buildClosedShopSilhouette"))
        XCTAssertTrue(script.contains("assets/beta_lab_food_truck_v0.glb"))
        XCTAssertTrue(script.contains("BetaLabFoodTruckV0"))
        XCTAssertTrue(script.contains("assetReady"))
        XCTAssertTrue(script.contains("assetError"))
        XCTAssertTrue(script.contains("assetDrawCalls"))
        XCTAssertTrue(script.contains("ambientActorCount"))
        XCTAssertTrue(script.contains("disposeObjectResources"))
        XCTAssertTrue(loader.contains("THREE.GLTFLoader = GLTFLoader"))
        XCTAssertTrue(script.contains("createAtlasActor"))
        XCTAssertTrue(script.contains("cancelAnimationFrame"))
        XCTAssertTrue(script.contains("pagehide"))
        XCTAssertTrue(script.contains("renderer.dispose"))
        XCTAssertTrue(script.contains("forceContextLoss"))
        XCTAssertTrue(script.contains("window.HubbleWorld"))
        XCTAssertTrue(script.contains("applyDirection: applyWorldDirection"))
        XCTAssertTrue(script.contains("world_runtime_ready"))
        XCTAssertTrue(script.contains("validateWorldDirection"))
        XCTAssertTrue(script.contains("presentation_mode"))
        XCTAssertTrue(script.contains("beta-lab-offer"))
        XCTAssertTrue(script.contains("returned_result"))
        XCTAssertTrue(script.contains("authorized_hold"))
        XCTAssertFalse(script.contains("playMission: playMissionSegment"))
        XCTAssertFalse(script.contains("world_mission_state"))
        XCTAssertFalse(script.contains("fetch("))
        XCTAssertFalse(authoredRuntime.contains("http://"))
        XCTAssertFalse(authoredRuntime.contains("https://"))
        XCTAssertFalse(authoredRuntime.contains("XMLHttpRequest"))
        XCTAssertFalse(authoredRuntime.contains("WebSocket"))
        XCTAssertFalse(authoredRuntime.contains("EventSource"))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: runtime.appendingPathComponent("three.min.js").path
        ))
        XCTAssertTrue(FileManager.default.fileExists(atPath: loaderURL.path))
        let mobileLoaderURL = projectRoot
            .deletingLastPathComponent()
            .appendingPathComponent("HubbleApp/Resources/kebi_web/GLTFLoader.js")
        XCTAssertEqual(try Data(contentsOf: loaderURL), try Data(contentsOf: mobileLoaderURL))
        let heroURL = runtime.appendingPathComponent("assets/beta_lab_food_truck_v0.glb")
        let heroData = try Data(contentsOf: heroURL)
        XCTAssertEqual(String(decoding: heroData.prefix(4), as: UTF8.self), "glTF")
        XCTAssertLessThan(heroData.count, 3_000_000)
        XCTAssertNotNil(heroData.range(of: Data("BetaLabFoodTruckV0".utf8)))
        let jsonLength = (0..<4).reduce(0) { partial, byteOffset in
            partial | (Int(heroData[12 + byteOffset]) << (byteOffset * 8))
        }
        XCTAssertLessThanOrEqual(20 + jsonLength, heroData.count)
        let glTF = try XCTUnwrap(
            try JSONSerialization.jsonObject(
                with: heroData.subdata(in: 20..<(20 + jsonLength))
            ) as? [String: Any]
        )
        let meshEntries = try XCTUnwrap(glTF["meshes"] as? [[String: Any]])
        let accessorEntries = try XCTUnwrap(glTF["accessors"] as? [[String: Any]])
        let assetDrawCalls = meshEntries.reduce(0) { count, mesh in
            count + ((mesh["primitives"] as? [[String: Any]])?.count ?? 0)
        }
        let assetTriangles = meshEntries.reduce(0) { meshTotal, mesh in
            meshTotal + ((mesh["primitives"] as? [[String: Any]]) ?? []).reduce(0) { primitiveTotal, primitive in
                let mode = primitive["mode"] as? Int ?? 4
                guard mode == 4 else { return primitiveTotal }
                let attributes = primitive["attributes"] as? [String: Any]
                let accessorID = primitive["indices"] as? Int ?? attributes?["POSITION"] as? Int
                guard let accessorID,
                      accessorEntries.indices.contains(accessorID),
                      let count = accessorEntries[accessorID]["count"] as? Int else {
                    return primitiveTotal
                }
                return primitiveTotal + count / 3
            }
        }
        XCTAssertLessThanOrEqual(assetDrawCalls, 24)
        XCTAssertLessThanOrEqual(assetTriangles, 60_000)
        XCTAssertLessThanOrEqual((glTF["materials"] as? [[String: Any]])?.count ?? 0, 16)
        XCTAssertTrue((glTF["images"] as? [[String: Any]])?.isEmpty ?? true)
        XCTAssertTrue((glTF["textures"] as? [[String: Any]])?.isEmpty ?? true)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: runtime.appendingPathComponent("avatars/founder_kebi_v2_runtime.png").path
        ))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: runtime.appendingPathComponent("kebi_master_sheet.png").path
        ))

        let schemeHandler = try String(
            contentsOf: projectRoot.appendingPathComponent("Sources/Rendering/DesktopRoomSchemeHandler.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(schemeHandler.contains("case \"glb\": return \"model/gltf-binary\""))

        let rendererController = try String(
            contentsOf: projectRoot.appendingPathComponent("Sources/Rendering/SceneRendererController.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(rendererController.contains("readyWorldDocumentEpoch == worldDocumentEpoch"))
        XCTAssertTrue(rendererController.contains("applyingWorldDirectionRevision"))
        XCTAssertTrue(rendererController.contains("presentation_mode"))
    }

    func testDesktopPlazaRuntimeLoadsBoundedMeshSceneReusesTruckAndDisposesWebGL() throws {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let runtime = projectRoot
            .appendingPathComponent("Resources/hubble_world_v1_desktop", isDirectory: true)
        let index = try String(
            contentsOf: runtime.appendingPathComponent("plaza.html"),
            encoding: .utf8
        )
        let script = try String(
            contentsOf: runtime.appendingPathComponent("plaza.js"),
            encoding: .utf8
        )
        let styles = try String(
            contentsOf: runtime.appendingPathComponent("plaza.css"),
            encoding: .utf8
        )
        let authoredRuntime = [index, script, styles].joined(separator: "\n")

        XCTAssertTrue(index.contains("three.min.js"))
        XCTAssertTrue(index.contains("GLTFLoader.js"))
        XCTAssertTrue(index.contains("plaza.js"))
        XCTAssertTrue(script.contains("assets/hubble_commons_mesh_v1.glb"))
        XCTAssertTrue(script.contains("HubbleCommonsMeshV1"))
        XCTAssertTrue(script.contains("environmentMeshyDonors"))
        XCTAssertTrue(script.contains("textures/commons/lawn-albedo.jpg"))
        XCTAssertTrue(script.contains("textures/commons/limestone-normal.png"))
        XCTAssertTrue(script.contains("textures/commons/foliage-albedo.jpg"))
        XCTAssertTrue(script.contains("textures/commons/water-normal-a.png"))
        XCTAssertTrue(script.contains("textures/commons/water-normal-b.png"))
        XCTAssertTrue(script.contains("CommonsPBR-water-crosswave"))
        XCTAssertTrue(script.contains("surfaceReady"))
        XCTAssertTrue(script.contains("waterLayers"))
        XCTAssertTrue(script.contains("hubble_commons_reference_lock_v2"))
        XCTAssertTrue(script.contains("landmassBoundsAuthoringXY"))
        XCTAssertTrue(script.contains("canalBoundsAuthoringXY"))
        XCTAssertTrue(script.contains("worldAnchorsRuntimeXZ"))
        XCTAssertTrue(script.contains("viewHeight: 27.6"))
        XCTAssertTrue(script.contains("assets/beta_lab_food_truck_v0.glb"))
        XCTAssertTrue(script.contains("BetaLabFoodTruckV0"))
        XCTAssertTrue(script.contains("FounderKebi"))
        XCTAssertTrue(script.contains("CatmullRomCurve3"))
        XCTAssertTrue(script.contains("assetReady"))
        XCTAssertTrue(script.contains("remoteRequests: 0"))
        XCTAssertTrue(script.contains("pagehide"))
        XCTAssertTrue(script.contains("renderer.dispose"))
        XCTAssertTrue(script.contains("forceContextLoss"))
        XCTAssertTrue(script.contains("window.HubblePlaza"))
        XCTAssertFalse(script.contains("fetch("))
        XCTAssertFalse(authoredRuntime.contains("http://"))
        XCTAssertFalse(authoredRuntime.contains("https://"))
        XCTAssertFalse(authoredRuntime.contains("XMLHttpRequest"))
        XCTAssertFalse(authoredRuntime.contains("WebSocket"))
        XCTAssertFalse(authoredRuntime.contains("EventSource"))

        let meshScene = runtime.appendingPathComponent("assets/hubble_commons_mesh_v1.glb")
        let meshAttributes = try FileManager.default.attributesOfItem(atPath: meshScene.path)
        let meshBytes = try XCTUnwrap(meshAttributes[.size] as? NSNumber).intValue
        XCTAssertGreaterThan(meshBytes, 1_000_000)
        XCTAssertLessThan(meshBytes, 45_000_000)

        let repoRoot = projectRoot.deletingLastPathComponent()
        let manifestURL = repoRoot.appendingPathComponent(
            "docs/design/hubble-desktop-alpha0/plaza-mesh-v1/asset-manifest.json"
        )
        let manifestData = try Data(contentsOf: manifestURL)
        let manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        )
        XCTAssertEqual(manifest["reference_layout_version"] as? String, "hubble_commons_reference_lock_v2")
        XCTAssertEqual(
            try XCTUnwrap(manifest["reference_source_aspect"] as? NSNumber).doubleValue,
            1586.0 / 992.0,
            accuracy: 0.000_001
        )
        func numbers(_ value: Any?) throws -> [Double] {
            try XCTUnwrap(value as? [NSNumber]).map(\.doubleValue)
        }
        XCTAssertEqual(try numbers(manifest["landmass_bounds_authoring_xy"]), [-19.5, 19.5, -9.8, 14.2])
        XCTAssertEqual(try numbers(manifest["canal_bounds_authoring_xy"]), [-21.0, 21.0, -16.5, -9.9])
        let anchors = try XCTUnwrap(manifest["world_anchor_map_authoring_xy"] as? [String: Any])
        XCTAssertEqual(try numbers(anchors["notice-board"]), [-1.2, 8.2])
        XCTAssertEqual(try numbers(anchors["social-terrace"]), [-9.2, 5.0])
        XCTAssertEqual(try numbers(anchors["venue-pads"]), [10.4, 4.8])
        XCTAssertEqual(try numbers(anchors["beta-truck"]), [7.8, -3.6])
        let cameraContract = try XCTUnwrap(manifest["camera_contract"] as? [String: Any])
        let runtimeCamera = try XCTUnwrap(cameraContract["runtime"] as? [String: Any])
        XCTAssertEqual(try numbers(runtimeCamera["target_xyz"]), [-0.2, 0.5, 0.35])
        XCTAssertEqual(try numbers(runtimeCamera["offset_xyz"]), [8.8, 25.2, 29.0])
        XCTAssertEqual(
            try XCTUnwrap(runtimeCamera["view_height"] as? NSNumber).doubleValue,
            27.6,
            accuracy: 0.000_001
        )

        let surfaceFiles = [
            "lawn-albedo.jpg", "lawn-normal.png", "lawn-orm.png",
            "limestone-albedo.jpg", "limestone-normal.png", "limestone-orm.png",
            "foliage-albedo.jpg", "foliage-normal.png", "foliage-orm.png",
            "water-albedo.jpg", "water-normal-a.png", "water-normal-b.png", "water-orm.png"
        ]
        for name in surfaceFiles {
            let file = runtime.appendingPathComponent("textures/commons/\(name)")
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Missing Commons PBR texture: \(name)")
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            let bytes = try XCTUnwrap(attributes[.size] as? NSNumber).intValue
            XCTAssertGreaterThan(bytes, 10_000)
            XCTAssertLessThan(bytes, 1_000_000)
        }

        let addSceneStart = try XCTUnwrap(script.range(of: "function addScene()"))
        let addSceneEnd = try XCTUnwrap(
            script.range(of: "function focusPlace", range: addSceneStart.upperBound..<script.endIndex)
        )
        let activeSceneBody = String(script[addSceneStart.lowerBound..<addSceneEnd.lowerBound])
        XCTAssertTrue(activeSceneBody.contains("addLighting()"))
        XCTAssertTrue(activeSceneBody.contains("addKebi()"))
        XCTAssertFalse(activeSceneBody.contains("addGround()"))
        XCTAssertFalse(activeSceneBody.contains("addParkBuildings()"))
        XCTAssertFalse(activeSceneBody.contains("addTreesAndGardens()"))
    }

    func testDesktopRoomRuntimeUsesPinnedLocalMeshAndSuspendsVerifiedEngine() throws {
        XCTAssertEqual(DesktopRoomSchemeHandler.scheme, "hubbleroomdesktop")

        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let runtime = projectRoot
            .appendingPathComponent("Resources/hubble_room_v0_desktop", isDirectory: true)
        let index = try String(
            contentsOf: runtime.appendingPathComponent("index.html"),
            encoding: .utf8
        )
        let bridge = try String(
            contentsOf: runtime.appendingPathComponent("desktop_bridge.js"),
            encoding: .utf8
        )
        let script = try String(
            contentsOf: runtime.appendingPathComponent("room.js"),
            encoding: .utf8
        )

        XCTAssertTrue(index.contains("room_physics.js"))
        XCTAssertTrue(index.contains("GLTFLoader.js"))
        XCTAssertTrue(index.contains("room.js"))
        XCTAssertTrue(index.contains("desktop_bridge.js"))
        XCTAssertFalse(index.contains("stage_v2/warm_clubhouse_shell.webp"))
        XCTAssertFalse(index.contains("remote_avatar_loader.js"))
        XCTAssertTrue(bridge.contains("window.HubbleRoom.setPaused"))
        XCTAssertTrue(bridge.contains("window.HubbleRoom.replay"))
        XCTAssertTrue(bridge.contains("replay_finished"))
        XCTAssertTrue(bridge.contains("OUTBOUND_ALLOWLIST"))
        XCTAssertFalse(bridge.contains("fetch("))
        XCTAssertTrue(script.contains("const desktopNativeHandler"))
        XCTAssertTrue(script.contains("const ROOM_MESH_URL = \"assets/friend_room_shell_v0.glb\""))
        XCTAssertTrue(script.contains("model.getObjectByName(\"FriendRoomShellV0\")"))
        XCTAssertTrue(script.contains("antialias: false"))
        XCTAssertTrue(script.contains("renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.25))"))
        XCTAssertTrue(script.contains("moonLight.shadow.mapSize.set(512, 512)"))
        XCTAssertTrue(script.contains("disposeObjectResources(roomFallbackRoot)"))
        XCTAssertTrue(script.contains("function buildSemanticHitProxies()"))
        XCTAssertTrue(script.contains("SemanticHitProxy_"))
        XCTAssertTrue(script.contains("if (ROOM_MESH_ENABLED)"))
        XCTAssertTrue(script.contains("renderer.forceContextLoss"))
        XCTAssertTrue(script.contains("if (!nativeHost && window.HUBBLE_ROOM_FIXTURES"))
        XCTAssertFalse(script.contains("const AMBIENT_LINES"))
        let ambientStart = try XCTUnwrap(script.range(of: "function performAmbient()"))
        let ambientEnd = try XCTUnwrap(
            script.range(of: "function updateSemantic", range: ambientStart.upperBound..<script.endIndex)
        )
        let ambientBody = String(script[ambientStart.lowerBound..<ambientEnd.lowerBound])
        XCTAssertFalse(ambientBody.contains("showDialogue"))
        XCTAssertFalse(ambientBody.contains("action: \"talk\""))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: runtime.appendingPathComponent("three.min.js").path
        ))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: runtime.appendingPathComponent("GLTFLoader.js").path
        ))
        let meshURL = runtime.appendingPathComponent("assets/friend_room_shell_v0.glb")
        let meshAttributes = try FileManager.default.attributesOfItem(atPath: meshURL.path)
        let meshBytes = try XCTUnwrap(meshAttributes[.size] as? NSNumber).intValue
        XCTAssertGreaterThan(meshBytes, 100_000)

        let repoRoot = projectRoot.deletingLastPathComponent()
        let manifestURL = repoRoot.appendingPathComponent(
            "docs/design/hubble-desktop-alpha0/friend-room-mesh-v0/asset-manifest.json"
        )
        let manifestData = try Data(contentsOf: manifestURL)
        let manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: manifestData) as? [String: Any]
        )
        let isFullHybrid = manifest["hybrid_mode"] as? String == "full_discrete_assets_v1"
        XCTAssertLessThan(meshBytes, isFullHybrid ? 28 * 1_024 * 1_024 : 8_000_000)
        if isFullHybrid {
            XCTAssertEqual(
                try XCTUnwrap(manifest["external_uploads"] as? NSNumber).intValue,
                8
            )
            XCTAssertEqual(
                try XCTUnwrap(manifest["paid_generation_calls"] as? NSNumber).intValue,
                8
            )
            XCTAssertEqual(
                try XCTUnwrap(manifest["hybrid_donors"] as? [[String: Any]]).count,
                8
            )
        }
        XCTAssertEqual(
            manifest["reference_layout_version"] as? String,
            "friend_room_lantern_lodge_v1"
        )
        let footprint = try XCTUnwrap(manifest["footprint"] as? [String: Any])
        XCTAssertEqual(try XCTUnwrap(footprint["width"] as? NSNumber).doubleValue, 14.9)
        XCTAssertEqual(try XCTUnwrap(footprint["depth"] as? NSNumber).doubleValue, 9.4)
        XCTAssertGreaterThan(
            try XCTUnwrap(footprint["aspect"] as? NSNumber).doubleValue,
            1.5
        )
        XCTAssertLessThanOrEqual(
            try XCTUnwrap(manifest["draw_calls_estimate"] as? NSNumber).intValue,
            isFullHybrid ? 70 : 60
        )
        XCTAssertLessThanOrEqual(
            try XCTUnwrap(manifest["triangles"] as? NSNumber).intValue,
            isFullHybrid ? 150_000 : 90_000
        )
        XCTAssertGreaterThanOrEqual(
            try XCTUnwrap(manifest["embedded_images"] as? NSNumber).intValue,
            10
        )
        XCTAssertLessThan(
            try XCTUnwrap(manifest["gpu_texture_bytes_estimate"] as? NSNumber).intValue,
            (isFullHybrid ? 96 : 20) * 1_024 * 1_024
        )
        let landmarks = try XCTUnwrap(manifest["landmarks_world_xz"] as? [String: Any])
        for landmark in [
            "entry", "library", "fireplace", "kitchen", "window", "sofa",
            "central_table", "record_nook", "note_board"
        ] {
            XCTAssertNotNil(landmarks[landmark], "Missing reference landmark: \(landmark)")
        }
        let cameraContract = try XCTUnwrap(manifest["camera"] as? [String: Any])
        XCTAssertEqual(cameraContract["horizontal_mirror"] as? Bool, true)
        XCTAssertEqual(
            try XCTUnwrap(cameraContract["ortho_scale"] as? NSNumber).doubleValue,
            18.6,
            accuracy: 0.000_001
        )
        let runtimeCamera = try XCTUnwrap(cameraContract["runtime_three"] as? [String: Any])
        XCTAssertEqual(
            try XCTUnwrap(runtimeCamera["vertical_half_extent"] as? NSNumber).doubleValue,
            7.30,
            accuracy: 0.000_001
        )
        XCTAssertEqual(runtimeCamera["horizontal_mirror"] as? Bool, true)
        XCTAssertEqual(runtimeCamera["mirror_implementation"] as? String, "canvas_scale_x")
        XCTAssertEqual(
            try XCTUnwrap(runtimeCamera["authoring_x_to_runtime_x"] as? NSNumber).intValue,
            -1
        )
        XCTAssertTrue(script.contains("const ROOM_MESH_CAMERA_VERTICAL = 7.30"))
        XCTAssertFalse(script.contains("model.scale.x = -1"))
        XCTAssertFalse(script.contains("camera.scale.x = -1"))
        XCTAssertTrue(script.contains("propRoot.scale.x = -1"))
        XCTAssertTrue(script.contains("actorRoot.scale.x = -1"))
        XCTAssertTrue(script.contains("traceRoot.scale.x = -1"))
        XCTAssertTrue(script.contains("dom.canvas.style.transform = \"scaleX(-1)\""))
        XCTAssertTrue(script.contains("pointer.x *= -1"))
        XCTAssertTrue(script.contains("dialogueX = roomMeshAsset.status === \"ready\" ? -projected.x"))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: runtime.appendingPathComponent("avatars/founder_kebi_v2_runtime.png").path
        ))
    }

    @MainActor
    func testRoomBeatRevealsResultOnlyAfterMatchingReplayEvidence() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        let expectedEventID = store.fixture.room.eventID
        let expectedTraceID = store.fixture.room.traceID

        XCTAssertEqual(store.roomBeatPhase, .available)
        XCTAssertNil(store.roomBeatPhase.result)
        XCTAssertNil(store.selectedReaction)

        store.requestRoomBeatReplay()
        XCTAssertEqual(store.roomBeatPhase, .starting)
        store.receiveRoomBeatEvent(
            .replayStarted(
                roomID: store.fixture.room.roomID,
                eventID: "wrong_event",
                seed: store.fixture.room.seed
            )
        )
        guard case .failed = store.roomBeatPhase else {
            return XCTFail("Mismatched room event must fail closed")
        }
        XCTAssertNil(store.roomBeatPhase.result)

        store.requestRoomBeatReplay()
        store.receiveRoomBeatEvent(
            .replayStarted(
                roomID: store.fixture.room.roomID,
                eventID: expectedEventID,
                seed: store.fixture.room.seed
            )
        )
        XCTAssertEqual(store.roomBeatPhase, .playing(eventID: expectedEventID))
        store.receiveRoomBeatEvent(
            .replayFinished(
                DesktopRoomReplayResult(
                    roomID: store.fixture.room.roomID,
                    eventID: expectedEventID,
                    seed: store.fixture.room.seed,
                    resultHash: store.fixture.room.expectedResultHash,
                    traceIDs: ["wrong_trace"]
                )
            )
        )
        guard case .failed = store.roomBeatPhase else {
            return XCTFail("Mismatched room trace must fail closed")
        }

        store.requestRoomBeatReplay()
        store.receiveRoomBeatEvent(
            .replayStarted(
                roomID: store.fixture.room.roomID,
                eventID: expectedEventID,
                seed: store.fixture.room.seed
            )
        )
        let result = DesktopRoomReplayResult(
            roomID: store.fixture.room.roomID,
            eventID: expectedEventID,
            seed: store.fixture.room.seed,
            resultHash: store.fixture.room.expectedResultHash,
            traceIDs: [expectedTraceID]
        )
        store.receiveRoomBeatEvent(.replayFinished(result))
        XCTAssertEqual(store.roomBeatPhase, .resolved(result))
        XCTAssertEqual(store.roomBeatPhase.result, result)

        store.selectRoomReaction(.proud)
        XCTAssertEqual(store.roomBeatPhase, .reacted(result, .proud))
        XCTAssertEqual(store.selectedReaction, .proud)
        store.selectRoomReaction(.proud)
        XCTAssertEqual(store.roomBeatPhase, .resolved(result))
        XCTAssertNil(store.selectedReaction)
    }

    @MainActor
    func testRoomBeatTimeoutAndRejectedReplayKeepResultHidden() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())

        let rejectedRequestID = try XCTUnwrap(store.requestRoomBeatReplay())
        store.confirmRoomBeatReplayRequest(requestID: rejectedRequestID, started: false)
        guard case .failed = store.roomBeatPhase else {
            return XCTFail("Rejected renderer replay must fail")
        }
        XCTAssertNil(store.roomBeatPhase.result)

        let timedOutRequestID = try XCTUnwrap(store.requestRoomBeatReplay())
        store.receiveRoomBeatEvent(
            .replayStarted(
                roomID: store.fixture.room.roomID,
                eventID: store.fixture.room.eventID,
                seed: store.fixture.room.seed
            )
        )
        store.failRoomBeatIfTimedOut(requestID: timedOutRequestID)
        guard case .failed = store.roomBeatPhase else {
            return XCTFail("Timed-out replay must fail")
        }
        XCTAssertNil(store.roomBeatPhase.result)
    }

    @MainActor
    func testPreviousRoomBeatTimeoutCannotFailANewerReplay() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        let room = store.fixture.room
        let firstRequestID = try XCTUnwrap(store.requestRoomBeatReplay())
        store.receiveRoomBeatEvent(
            .replayStarted(roomID: room.roomID, eventID: room.eventID, seed: room.seed)
        )
        store.receiveRoomBeatEvent(
            .replayFinished(
                DesktopRoomReplayResult(
                    roomID: room.roomID,
                    eventID: room.eventID,
                    seed: room.seed,
                    resultHash: room.expectedResultHash,
                    traceIDs: [room.traceID]
                )
            )
        )

        let secondRequestID = try XCTUnwrap(store.requestRoomBeatReplay())
        store.receiveRoomBeatEvent(
            .replayStarted(roomID: room.roomID, eventID: room.eventID, seed: room.seed)
        )
        store.failRoomBeatIfTimedOut(requestID: firstRequestID)
        XCTAssertEqual(store.roomBeatPhase, .playing(eventID: room.eventID))

        store.failRoomBeatIfTimedOut(requestID: secondRequestID)
        guard case .failed = store.roomBeatPhase else {
            return XCTFail("Only the active replay generation may time out")
        }
    }

    func testBundledFixtureMirrorsExistingReadOnlySeams() throws {
        let fixture = try FixtureStore.loadBundled()

        XCTAssertTrue(fixture.identity.profileSource.contains("Profile.agent_name"))
        XCTAssertTrue(fixture.records.contains { $0.sourceKey == "notebook.items.v2" })
        XCTAssertTrue(fixture.records.contains { $0.sourceKey == "calendar.events.v1" })
        XCTAssertEqual(fixture.room.eventID, "shared_snack_v0")
        XCTAssertEqual(fixture.room.roomID, "friends_loft_v0")
        XCTAssertEqual(fixture.room.seed, 20_260_711)
        XCTAssertEqual(fixture.room.expectedResultHash, "67d1d6f1")
        XCTAssertTrue((3...5).contains(fixture.room.members.count))
        XCTAssertFalse(fixture.room.traceID.isEmpty)
        XCTAssertGreaterThan(fixture.room.beatDurationSeconds, 0)
        XCTAssertTrue(fixture.world.stateLabel.contains("DEMO SANDBOX"))
        XCTAssertEqual(fixture.connection.offers.count, 3)
        XCTAssertEqual(fixture.connection.targetResultCount, 2)
        XCTAssertEqual(Set(fixture.connection.offers.map(\.kind)), [.person, .venue])
        XCTAssertEqual(fixture.connection.offers.filter { $0.kind == .person }.map(\.name), ["Hermes", "Claude"])
        XCTAssertTrue(fixture.connection.offers.allSatisfy { !$0.ownerName.isEmpty })
        XCTAssertTrue(fixture.connection.offers.allSatisfy { !$0.registrationAlias.isEmpty })
    }

    func testSocialRoomFixtureContainsNoCommerceLanguage() throws {
        let room = try FixtureStore.loadBundled().room
        let roomText = ([
            room.eventID,
            room.roomTitle,
            room.subtitle,
            room.beatTitle,
            room.beatTeaser,
            room.traceID,
            room.artifactLabel,
            room.canonicalFact,
            room.kebiPerspective,
            room.tomorrowLink,
            room.trace
        ] + room.members.flatMap {
            [$0.name, $0.species, $0.presenceLabel, $0.identitySource]
        })
            .joined(separator: " ")
            .lowercased()

        let forbidden = [
            "price", "order", "settlement", "sales", "payment",
            "shop", "market", "approval", "receipt"
        ]
        for term in forbidden {
            XCTAssertFalse(roomText.contains(term), "Room fixture leaked commerce term: \(term)")
        }
    }

    @MainActor
    func testExplicitRoutesKeepMarketInsideWorld() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())

        store.applyHomeCommand("/MARKET")
        XCTAssertEqual(store.selectedRoot, .world)
        XCTAssertEqual(store.worldDestination, .nightBazaar)

        store.applyHomeCommand("/ROOM")
        XCTAssertEqual(store.selectedRoot, .rooms)
        XCTAssertEqual(store.selectedRoom, .friendHideout)
    }

    @MainActor
    func testPlazaAndOtherCodeRenderersRemainMutuallyExclusive() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())

        store.selectedRoot = .world
        store.worldDestination = .plaza
        XCTAssertEqual(store.selectedRendererKind, .plaza)

        store.worldDestination = .nightBazaar
        XCTAssertEqual(store.selectedRendererKind, .world)

        store.selectedRoot = .rooms
        XCTAssertEqual(store.selectedRendererKind, .rooms)

        store.selectedRoot = .records
        XCTAssertNil(store.selectedRendererKind)
    }

    @MainActor
    func testConnectionJourneyCannotSkipDisclosureOrEitherApproval() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        let offer = try XCTUnwrap(store.fixture.connection.offers.first)

        store.selectConnectionOffer(offer.id)
        store.approveConnectionDisclosure()
        store.receiveCounterpartApproval()
        store.openConnectionBridge()
        store.storeConnectionReceipt()
        XCTAssertEqual(store.connectionPhase, .draft)
        XCTAssertTrue(store.sessionRecords.isEmpty)

        store.registerConnectionMission()
        XCTAssertEqual(store.connectionPhase, .missionRegistered)

        store.selectConnectionOffer(offer.id)
        XCTAssertEqual(store.connectionPhase, .offerSelected)

        store.approveConnectionDisclosure()
        XCTAssertNil(store.requesterConnectionApproval)
        XCTAssertEqual(store.connectionPhase, .offerSelected)

        store.revealConnectionDisclosure()
        store.approveConnectionDisclosure()
        let requester = try XCTUnwrap(store.requesterConnectionApproval)
        XCTAssertEqual(store.connectionPhase, .requesterApproved)
        XCTAssertEqual(requester.ownerRole, .requester)
        XCTAssertEqual(requester.runID, store.currentRunID)
        XCTAssertEqual(requester.missionID, store.fixture.connection.missionID)
        XCTAssertEqual(requester.offerID, offer.id)
        XCTAssertEqual(requester.disclosureRevision, store.fixture.connection.disclosureRevision)

        store.openConnectionBridge()
        XCTAssertNil(store.connectionBridgeOpenedAt)

        store.receiveCounterpartApproval()
        let counterpart = try XCTUnwrap(store.counterpartConnectionApproval)
        XCTAssertEqual(store.connectionPhase, .counterpartApproved)
        XCTAssertEqual(counterpart.ownerRole, .counterpart)
        XCTAssertEqual(counterpart.runID, requester.runID)
        XCTAssertEqual(counterpart.missionID, requester.missionID)
        XCTAssertEqual(counterpart.offerID, requester.offerID)
        XCTAssertEqual(counterpart.disclosureRevision, requester.disclosureRevision)
        XCTAssertTrue(store.connectionApprovalsMatch)

        store.openConnectionBridge()
        XCTAssertEqual(store.connectionPhase, .bridgeOpen)
        XCTAssertNotNil(store.connectionBridgeOpenedAt)
    }

    @MainActor
    func testConnectionReceiptIsIdempotentAndStaysOutOfSocialRooms() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        let offer = try XCTUnwrap(store.fixture.connection.offers.first)

        store.registerConnectionMission()
        store.selectConnectionOffer(offer.id)
        store.revealConnectionDisclosure()
        store.approveConnectionDisclosure()
        store.receiveCounterpartApproval()
        store.openConnectionBridge()
        store.storeConnectionReceipt()
        store.storeConnectionReceipt()

        XCTAssertEqual(store.connectionPhase, .receiptStored)
        XCTAssertEqual(store.sessionRecords.count, 1)
        let receipt = try XCTUnwrap(store.sessionRecords.first)
        XCTAssertEqual(receipt.kind, .connectionReceipt)
        XCTAssertEqual(receipt.dateLabel, "Today")
        XCTAssertTrue(receipt.detail?.contains("No social Room") == true)
        let evidence = try XCTUnwrap(receipt.connectionEvidence)
        XCTAssertEqual(evidence.runID, store.currentRunID)
        XCTAssertEqual(evidence.missionID, store.fixture.connection.missionID)
        XCTAssertEqual(evidence.offerID, offer.id)
        XCTAssertEqual(evidence.offerRegistrationAlias, offer.registrationAlias)
        XCTAssertEqual(evidence.disclosureRevision, store.fixture.connection.disclosureRevision)
        XCTAssertEqual(evidence.requesterApproval.ownerRole, .requester)
        XCTAssertEqual(evidence.counterpartApproval.ownerRole, .counterpart)
        XCTAssertLessThanOrEqual(evidence.requesterApproval.approvedAt, evidence.counterpartApproval.approvedAt)
        XCTAssertLessThanOrEqual(evidence.counterpartApproval.approvedAt, evidence.bridgeOpenedAt)
        XCTAssertLessThanOrEqual(evidence.bridgeOpenedAt, evidence.storedAt)
        XCTAssertEqual(store.selectedRoom, .friendHideout)

        store.recordFilter = .today
        XCTAssertTrue(store.filteredRecords.contains(where: { $0.id == receipt.id }))
        store.recordFilter = .world
        XCTAssertTrue(store.filteredRecords.contains(where: { $0.id == receipt.id }))
        store.recordsSearch = "query that hides the receipt"
        store.openConnectionReceipt()
        XCTAssertEqual(store.selectedRoot, .records)
        XCTAssertEqual(store.recordsSearch, "")
        XCTAssertEqual(store.selectedRecordID, receipt.id)
        XCTAssertEqual(store.selectedRecord, receipt)
    }

    @MainActor
    func testHomeDraftNeverLeaksIntoConnectionDisclosureOrReceipt() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        let privateDraft = "private founder note 7B3E"
        let offer = try XCTUnwrap(store.fixture.connection.offers.first)
        store.homeDraft = privateDraft

        store.registerConnectionMission()
        store.selectConnectionOffer(offer.id)
        store.revealConnectionDisclosure()
        store.approveConnectionDisclosure()
        store.receiveCounterpartApproval()
        store.openConnectionBridge()
        store.storeConnectionReceipt()

        let disclosureText = (
            store.fixture.connection.disclosure
            + store.fixture.connection.withheld
            + store.sessionRecords.compactMap(\.detail)
        ).joined(separator: " ")
        XCTAssertFalse(disclosureText.contains(privateDraft))
        XCTAssertEqual(store.homeDraft, privateDraft)
    }

    @MainActor
    func testMissionLoopRequiresExactOwnerRunApprovalAndIsIdempotent() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        let start = Date(timeIntervalSince1970: 1_800_000_000)

        store.startMissionLoop(now: start)
        XCTAssertTrue(store.missionLoopIsArmed)
        XCTAssertEqual(store.connectionPhase, .offerSelected)
        XCTAssertTrue(store.connectionDisclosureExpanded)
        XCTAssertEqual(store.missionLoopPhase, .awaitingConnectionApproval)

        store.approveConnectionDisclosure(now: start.addingTimeInterval(1))
        store.receiveCounterpartApproval(now: start.addingTimeInterval(2))
        XCTAssertEqual(store.connectionPhase, .receiptStored)
        XCTAssertEqual(store.missionLoopPhase, .awaitingRunApproval)
        XCTAssertEqual(store.sessionRecords.filter { $0.kind == .connectionReceipt }.count, 1)

        store.runMissionLoopOnce(now: start.addingTimeInterval(3))
        XCTAssertEqual(store.missionLoopResultCount, 0)

        store.approveMissionLoopRun(now: start.addingTimeInterval(4))
        XCTAssertEqual(store.missionLoopPhase, .readyToRun)
        let approvedKey = try XCTUnwrap(store.currentRunOnceKey)
        XCTAssertEqual(store.missionLoopSnapshot.ownerRunApproval?.runOnceKey, approvedKey)

        store.runMissionLoopOnce(now: start.addingTimeInterval(5))
        store.runMissionLoopOnce(now: start.addingTimeInterval(6))
        XCTAssertEqual(store.missionLoopResultCount, 1)
        XCTAssertEqual(store.sessionRecords.filter { $0.kind == .missionResultReceipt }.count, 1)
        XCTAssertEqual(store.missionLoopPhase, .coolingDown)

        let result = try XCTUnwrap(store.sessionRecords.first { $0.kind == .missionResultReceipt })
        let evidence = try XCTUnwrap(result.missionResultEvidence)
        XCTAssertEqual(evidence.runOnceKey, approvedKey)
        XCTAssertEqual(evidence.ownerRunApproval.runOnceKey, approvedKey)
        XCTAssertEqual(evidence.actionID, store.fixture.connection.actionID)
        XCTAssertEqual(evidence.resultCode, "local_demo_signal_recorded")
    }

    @MainActor
    func testMissionLoopPersistsAcrossRelaunchAndCompletesTwoLocalTurns() throws {
        let fixture = try fixtureWithTargetResultCount(2)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HubbleDesktopTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory.appendingPathComponent("mission-loop.json")
        let repository = FileDesktopMissionLoopRepository(fileURL: fileURL)
        defer { try? FileManager.default.removeItem(at: directory) }
        let start = Date(timeIntervalSince1970: 1_810_000_000)

        var store = DesktopSessionStore(
            fixture: fixture,
            missionLoopRepository: repository
        )
        completeLocalTurn(in: store, start: start)
        let firstRunID = try XCTUnwrap(store.currentRunID)
        let firstResultID = try XCTUnwrap(store.currentMissionResultReceiptID)
        let firstExecutedAt = try XCTUnwrap(
            store.sessionRecords.first(where: { $0.id == firstResultID })?.missionResultEvidence?.executedAt
        )

        store = DesktopSessionStore(
            fixture: fixture,
            missionLoopRepository: repository
        )
        XCTAssertEqual(store.currentRunID, firstRunID)
        XCTAssertEqual(store.missionLoopResultCount, 1)
        XCTAssertEqual(
            store.sessionRecords.first(where: { $0.id == firstResultID })?.missionResultEvidence?.executedAt,
            firstExecutedAt
        )

        store.prepareNextMissionLoopTurn(now: start.addingTimeInterval(20))
        XCTAssertNotEqual(store.currentRunID, firstRunID)
        XCTAssertEqual(store.connectionPhase, .offerSelected)
        XCTAssertEqual(store.selectedConnectionOffer?.id, fixture.connection.offers[1].id)

        store.approveConnectionDisclosure(now: start.addingTimeInterval(21))
        store.receiveCounterpartApproval(now: start.addingTimeInterval(22))
        store.approveMissionLoopRun(now: start.addingTimeInterval(23))
        store.runMissionLoopOnce(now: start.addingTimeInterval(24))

        XCTAssertEqual(store.missionLoopResultCount, fixture.connection.targetResultCount)
        XCTAssertEqual(store.missionLoopPhase, .completed)
        XCTAssertFalse(store.missionLoopIsArmed)
        XCTAssertEqual(store.sessionRecords.filter { $0.kind == .connectionReceipt }.count, 2)
        XCTAssertEqual(store.sessionRecords.filter { $0.kind == .missionResultReceipt }.count, 2)
        XCTAssertTrue(store.canOpenIntroductionRoom)
        store.openIntroductionRoom()
        XCTAssertEqual(store.selectedRoot, .rooms)
        XCTAssertEqual(store.selectedRoom, .betaTestIntroduction)
        store.startIntroductionBeat()
        XCTAssertTrue(store.introductionBeatStarted)

        let restored = DesktopSessionStore(
            fixture: fixture,
            missionLoopRepository: repository
        )
        XCTAssertEqual(restored.missionLoopPhase, .completed)
        XCTAssertEqual(restored.sessionRecords, store.sessionRecords)
        restored.runMissionLoopOnce(now: start.addingTimeInterval(100))
        XCTAssertEqual(restored.sessionRecords, store.sessionRecords)
    }

    @MainActor
    func testSecondTurnDeclinePausesSafelyAndCompletedOfferCannotBeReused() throws {
        let store = DesktopSessionStore(fixture: try fixtureWithTargetResultCount(2))
        let start = Date(timeIntervalSince1970: 1_815_000_000)
        completeLocalTurn(in: store, start: start)
        let completedOfferID = try XCTUnwrap(store.selectedConnectionOfferID)

        store.prepareNextMissionLoopTurn(now: start.addingTimeInterval(10))
        let secondRunID = try XCTUnwrap(store.currentRunID)
        let secondOfferID = try XCTUnwrap(store.selectedConnectionOfferID)
        XCTAssertNotEqual(secondOfferID, completedOfferID)

        store.declineConnectionOffer()
        XCTAssertNil(store.missionLoopPersistenceError)
        XCTAssertEqual(store.currentRunID, secondRunID)
        XCTAssertEqual(store.missionLoopSnapshot.attemptNumber, 2)
        XCTAssertEqual(store.connectionPhase, .missionRegistered)
        XCTAssertEqual(store.missionLoopResultCount, 1)
        XCTAssertFalse(store.missionLoopIsArmed)
        XCTAssertNil(store.selectedConnectionOfferID)

        store.selectConnectionOffer(completedOfferID, now: start.addingTimeInterval(11))
        XCTAssertNil(store.selectedConnectionOfferID)
        XCTAssertNil(store.missionLoopPersistenceError)

        store.startMissionLoop(now: start.addingTimeInterval(12))
        XCTAssertEqual(store.currentRunID, secondRunID)
        XCTAssertEqual(store.selectedConnectionOfferID, secondOfferID)
        XCTAssertEqual(store.connectionPhase, .offerSelected)
        XCTAssertTrue(store.missionLoopIsArmed)
        XCTAssertNil(store.missionLoopPersistenceError)
    }

    @MainActor
    func testMissionLoopSaveFailureDoesNotAdvancePublishedState() throws {
        let repository = FailingMissionLoopRepository()
        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            missionLoopRepository: repository
        )

        store.startMissionLoop(now: Date(timeIntervalSince1970: 1_820_000_000))

        XCTAssertEqual(store.missionLoopSnapshot, .fresh)
        XCTAssertEqual(store.connectionPhase, .draft)
        XCTAssertEqual(store.missionLoopPhase, .failed)
        XCTAssertNotNil(store.missionLoopPersistenceError)
        XCTAssertEqual(repository.saveAttempts, 1)
    }

    @MainActor
    func testCorruptMissionLoopFileFailsClosedAndIsNotOverwritten() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HubbleDesktopCorrupt-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory.appendingPathComponent("mission-loop.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let corruptData = Data("not-json".utf8)
        try corruptData.write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = DesktopSessionStore(
            fixture: try FixtureStore.loadBundled(),
            missionLoopRepository: FileDesktopMissionLoopRepository(fileURL: fileURL)
        )
        XCTAssertEqual(store.missionLoopPhase, .failed)
        XCTAssertEqual(store.missionLoopSnapshot, .fresh)

        store.startMissionLoop(now: Date(timeIntervalSince1970: 1_825_000_000))
        XCTAssertEqual(store.missionLoopSnapshot, .fresh)
        XCTAssertEqual(try Data(contentsOf: fileURL), corruptData)
    }

    @MainActor
    func testSemanticallyForgedReceiptSnapshotFailsClosedAndIsNotOverwritten() throws {
        let fixture = try FixtureStore.loadBundled()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HubbleDesktopForged-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory.appendingPathComponent("mission-loop.json")
        let repository = FileDesktopMissionLoopRepository(fileURL: fileURL)
        defer { try? FileManager.default.removeItem(at: directory) }

        let source = DesktopSessionStore(fixture: fixture)
        let start = Date(timeIntervalSince1970: 1_826_000_000)
        source.startMissionLoop(now: start)
        source.approveConnectionDisclosure(now: start.addingTimeInterval(1))
        source.receiveCounterpartApproval(now: start.addingTimeInterval(2))
        let receiptID = try XCTUnwrap(source.currentConnectionReceiptID)

        var forged = source.missionLoopSnapshot
        forged.sessionRecords = [
            DesktopRecord(
                id: receiptID,
                kind: .note,
                title: "Forged receipt-shaped note",
                detail: nil,
                dateLabel: "Today",
                provenance: "LOCAL",
                sourceKey: "forged.note",
                syncState: .localOnly,
                connectionEvidence: nil,
                missionResultEvidence: nil
            )
        ]
        try repository.save(forged)
        let bytesBeforeRestore = try Data(contentsOf: fileURL)

        let restored = DesktopSessionStore(
            fixture: fixture,
            missionLoopRepository: repository
        )
        XCTAssertEqual(restored.missionLoopPhase, .failed)
        XCTAssertEqual(restored.missionLoopSnapshot, .fresh)
        restored.runMissionLoopIfDue(now: start.addingTimeInterval(10))
        XCTAssertEqual(try Data(contentsOf: fileURL), bytesBeforeRestore)
    }

    @MainActor
    func testMissionResultReceiptsStayInWorldRecordsAndOutOfSocialRoom() throws {
        let store = DesktopSessionStore(fixture: try FixtureStore.loadBundled())
        completeLocalTurn(
            in: store,
            start: Date(timeIntervalSince1970: 1_830_000_000)
        )
        let resultID = try XCTUnwrap(store.currentMissionResultReceiptID)

        store.recordFilter = .world
        XCTAssertTrue(store.filteredRecords.contains(where: { $0.id == resultID }))
        store.recordsSearch = "owner-approved local demo match"
        XCTAssertTrue(store.filteredRecords.contains(where: { $0.id == resultID }))
        XCTAssertEqual(store.selectedRoom, .friendHideout)

        let roomText = [
            store.fixture.room.roomTitle,
            store.fixture.room.canonicalFact,
            store.fixture.room.kebiPerspective,
            store.fixture.room.trace
        ].joined(separator: " ").lowercased()
        XCTAssertFalse(roomText.contains("mission"))
        XCTAssertFalse(roomText.contains("receipt"))
        XCTAssertFalse(roomText.contains("approval"))
    }

    @MainActor
    private func completeLocalTurn(
        in store: DesktopSessionStore,
        start: Date
    ) {
        store.startMissionLoop(now: start)
        store.approveConnectionDisclosure(now: start.addingTimeInterval(1))
        store.receiveCounterpartApproval(now: start.addingTimeInterval(2))
        store.approveMissionLoopRun(now: start.addingTimeInterval(3))
        store.runMissionLoopOnce(now: start.addingTimeInterval(4))
    }

    // MARK: - Native Mission -> World Direction

    @MainActor
    func testWorldDirectionDefaultsHomeAndDeclineReturnsHome() throws {
        let fixture = try FixtureStore.loadBundled()
        let store = DesktopSessionStore(fixture: fixture)
        XCTAssertEqual(store.worldDirection.stage, .home)
        XCTAssertNil(store.worldDirection.venueID)
        XCTAssertEqual(store.kebiPresenceTitle, "\(store.agentName) is home")

        store.registerConnectionMission(now: Date(timeIntervalSince1970: 1_840_000_000))
        XCTAssertEqual(store.worldDirection.stage, .home)

        let betaLab = try XCTUnwrap(
            fixture.connection.offers.first { $0.id == DesktopWorldDirection.betaLabOfferID }
        )
        store.selectConnectionOffer(betaLab.id)
        XCTAssertEqual(store.worldDirection.stage, .approachingBetaLab)
        store.declineConnectionOffer()
        XCTAssertEqual(store.worldDirection.stage, .home)
        XCTAssertNil(store.worldDirection.venueID)
    }

    @MainActor
    func testOnlyRegisteredBetaLabOfferMapsToNightBazaarVenue() throws {
        let fixture = try FixtureStore.loadBundled()
        let danbi = try XCTUnwrap(fixture.connection.offers.first { $0.id == "hermes-beta-offer" })
        let betaLab = try XCTUnwrap(
            fixture.connection.offers.first { $0.id == DesktopWorldDirection.betaLabOfferID }
        )

        let personStore = DesktopSessionStore(fixture: fixture)
        personStore.registerConnectionMission()
        personStore.selectConnectionOffer(danbi.id)
        XCTAssertEqual(personStore.worldDirection.stage, .plazaOnly)
        XCTAssertNil(personStore.worldDirection.venueID)

        let venueStore = DesktopSessionStore(fixture: fixture)
        venueStore.registerConnectionMission()
        venueStore.selectConnectionOffer(betaLab.id)
        XCTAssertEqual(venueStore.worldDirection.stage, .approachingBetaLab)
        XCTAssertEqual(venueStore.worldDirection.venueID, DesktopWorldDirection.betaLabVenueID)
        XCTAssertEqual(venueStore.worldDirection.offerID, betaLab.id)

        let snapshotBeforeRead = venueStore.missionLoopSnapshot
        _ = venueStore.worldDirection
        _ = venueStore.worldDirection
        XCTAssertEqual(venueStore.missionLoopSnapshot, snapshotBeforeRead)
    }

    @MainActor
    func testWorldDirectionHoldsAtNativeGatesAndReturnsOnlyAfterResult() throws {
        let fixture = try FixtureStore.loadBundled()
        let store = DesktopSessionStore(fixture: fixture)
        let start = Date(timeIntervalSince1970: 1_841_000_000)
        let betaLab = try XCTUnwrap(
            fixture.connection.offers.first { $0.id == DesktopWorldDirection.betaLabOfferID }
        )

        store.registerConnectionMission(now: start)
        store.selectConnectionOffer(betaLab.id, now: start.addingTimeInterval(1))
        XCTAssertEqual(store.worldDirection.stage, .approachingBetaLab)

        store.revealConnectionDisclosure()
        store.approveConnectionDisclosure(now: start.addingTimeInterval(2))
        XCTAssertEqual(store.worldDirection.stage, .waitingCounterpart)

        store.receiveCounterpartApproval(now: start.addingTimeInterval(3))
        XCTAssertEqual(store.worldDirection.stage, .ownerCheckpoint)
        XCTAssertNil(store.worldDirection.resultReceiptID)

        store.openConnectionBridge(now: start.addingTimeInterval(4))
        store.storeConnectionReceipt(now: start.addingTimeInterval(5))
        XCTAssertEqual(store.worldDirection.stage, .ownerCheckpoint)
        XCTAssertNotNil(store.worldDirection.connectionReceiptID)

        store.approveMissionLoopRun(now: start.addingTimeInterval(6))
        XCTAssertEqual(store.worldDirection.stage, .authorizedHold)
        XCTAssertNil(store.worldDirection.resultReceiptID)

        store.runMissionLoopOnce(now: start.addingTimeInterval(7))
        XCTAssertEqual(store.worldDirection.stage, .returnedResult)
        XCTAssertEqual(store.worldDirection.venueID, DesktopWorldDirection.betaLabVenueID)
        XCTAssertNotNil(store.worldDirection.connectionReceiptID)
        XCTAssertNotNil(store.worldDirection.resultReceiptID)
        XCTAssertEqual(store.kebiPresenceTitle, "\(store.agentName) brought the result home")
    }

    @MainActor
    func testWorldDirectionRevisionRestoresFromPersistedNativeSnapshot() throws {
        let fixture = try FixtureStore.loadBundled()
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("HubbleDesktopDirection-\(UUID().uuidString)", isDirectory: true)
        let repository = FileDesktopMissionLoopRepository(
            fileURL: directory.appendingPathComponent("mission-loop.json")
        )
        defer { try? FileManager.default.removeItem(at: directory) }
        let start = Date(timeIntervalSince1970: 1_842_000_000)
        let betaLab = try XCTUnwrap(
            fixture.connection.offers.first { $0.id == DesktopWorldDirection.betaLabOfferID }
        )

        var store = DesktopSessionStore(fixture: fixture, missionLoopRepository: repository)
        store.registerConnectionMission(now: start)
        store.selectConnectionOffer(betaLab.id, now: start.addingTimeInterval(1))
        store.revealConnectionDisclosure()
        store.approveConnectionDisclosure(now: start.addingTimeInterval(2))
        store.receiveCounterpartApproval(now: start.addingTimeInterval(3))
        store.openConnectionBridge(now: start.addingTimeInterval(4))
        store.storeConnectionReceipt(now: start.addingTimeInterval(5))
        store.approveMissionLoopRun(now: start.addingTimeInterval(6))
        store.runMissionLoopOnce(now: start.addingTimeInterval(7))
        let directionBeforeRelaunch = store.worldDirection

        store = DesktopSessionStore(fixture: fixture, missionLoopRepository: repository)
        XCTAssertEqual(store.worldDirection, directionBeforeRelaunch)
        XCTAssertEqual(store.worldDirection.stage, .returnedResult)
        XCTAssertEqual(store.missionLoopResultCount, 1)
    }

    @MainActor
    func testWorldDirectionPayloadContainsNoHomePrivateDraft() throws {
        let fixture = try FixtureStore.loadBundled()
        let store = DesktopSessionStore(fixture: fixture)
        let privateDraft = "PRIVATE HOME DRAFT MUST NOT LEAVE"
        store.homeDraft = privateDraft
        let data = try JSONEncoder().encode(store.worldDirection)
        let payload = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(payload.contains(privateDraft))
        XCTAssertTrue(payload.contains("contract_version"))
        XCTAssertFalse(payload.contains("payment"))
    }

    func testWorldDirectionReturnPresentationRunsOncePerNativeResult() {
        var tracker = DesktopWorldDirectionPresentationTracker()
        let initialPersistedResult = DesktopWorldDirection(
            contractVersion: DesktopWorldDirection.currentContractVersion,
            revision: "initial-result",
            stage: .returnedResult,
            runID: "run-1",
            missionID: "mission-1",
            offerID: DesktopWorldDirection.betaLabOfferID,
            disclosureRevision: "disclosure-1",
            actionRevision: "action-1",
            connectionReceiptID: "connection-1",
            venueID: DesktopWorldDirection.betaLabVenueID,
            resultReceiptID: "result-1",
            resultCount: 1,
            resultTarget: 2,
            demoSandbox: true
        )

        XCTAssertEqual(tracker.presentation(for: initialPersistedResult), .settled)
        tracker.markPresented(initialPersistedResult)

        let activeMission = DesktopWorldDirection(
            contractVersion: DesktopWorldDirection.currentContractVersion,
            revision: "active-mission",
            stage: .authorizedHold,
            runID: "run-2",
            missionID: "mission-1",
            offerID: DesktopWorldDirection.betaLabOfferID,
            disclosureRevision: "disclosure-1",
            actionRevision: "action-1",
            connectionReceiptID: "connection-1",
            venueID: DesktopWorldDirection.betaLabVenueID,
            resultReceiptID: nil,
            resultCount: 1,
            resultTarget: 2,
            demoSandbox: true
        )
        XCTAssertEqual(tracker.presentation(for: activeMission), .settled)

        let liveResult = DesktopWorldDirection(
            contractVersion: DesktopWorldDirection.currentContractVersion,
            revision: "live-result",
            stage: .returnedResult,
            runID: "run-2",
            missionID: "mission-1",
            offerID: DesktopWorldDirection.betaLabOfferID,
            disclosureRevision: "disclosure-1",
            actionRevision: "action-1",
            connectionReceiptID: "connection-1",
            venueID: DesktopWorldDirection.betaLabVenueID,
            resultReceiptID: "result-2",
            resultCount: 2,
            resultTarget: 2,
            demoSandbox: true
        )
        XCTAssertEqual(tracker.presentation(for: liveResult), .transition)
        tracker.markPresented(liveResult)
        XCTAssertEqual(tracker.presentation(for: liveResult), .settled)
    }

    func testDirectionProofRepositoryOverrideIsScopedToPrivateTmp() {
        let allowedPath = "/private/tmp/hubble-desktop-direction-proof-test/mission-loop.json"
        let allowed = FileDesktopMissionLoopRepository.launch(
            arguments: ["HubbleDesktop", "--mission-loop-path", allowedPath]
        )
        XCTAssertEqual(
            allowed.fileURL.path,
            URL(fileURLWithPath: allowedPath).standardizedFileURL.path
        )

        let rejected = FileDesktopMissionLoopRepository.launch(
            arguments: ["HubbleDesktop", "--mission-loop-path", "/not-allowed/mission-loop.json"]
        )
        XCTAssertNotEqual(rejected.fileURL.path, "/not-allowed/mission-loop.json")

        let escaped = FileDesktopMissionLoopRepository.launch(
            arguments: [
                "HubbleDesktop",
                "--mission-loop-path",
                "/private/tmp/hubble-desktop-direction-proof-test/../mission-loop.json"
            ]
        )
        XCTAssertEqual(escaped.fileURL.path, FileDesktopMissionLoopRepository.live().fileURL.path)

        let submissionPath = "/private/tmp/hubble-desktop-submission-demo-test/mission-loop.json"
        let submission = FileDesktopMissionLoopRepository.launch(
            arguments: ["HubbleDesktop", "--mission-loop-path", submissionPath]
        )
        XCTAssertEqual(
            submission.fileURL.path,
            URL(fileURLWithPath: submissionPath).standardizedFileURL.path
        )

        let experimentPath = "/private/tmp/hubble-desktop-codex-experiment-test/mission-loop.json"
        let experiment = FileDesktopMissionLoopRepository.launch(
            arguments: ["HubbleDesktop", "--mission-loop-path", experimentPath]
        )
        XCTAssertEqual(
            experiment.fileURL.path,
            URL(fileURLWithPath: experimentPath).standardizedFileURL.path
        )

        let existingDirectory = URL(
            fileURLWithPath: "/private/tmp/hubble-desktop-codex-experiment-\(UUID().uuidString)",
            isDirectory: true
        )
        try? FileManager.default.createDirectory(
            at: existingDirectory,
            withIntermediateDirectories: false
        )
        defer { try? FileManager.default.removeItem(at: existingDirectory) }
        let existingPath = existingDirectory.appendingPathComponent("mission-loop.json").path
        let existing = FileDesktopMissionLoopRepository.launch(
            arguments: ["HubbleDesktop", "--mission-loop-path", existingPath]
        )
        XCTAssertEqual(existing.fileURL.path, URL(fileURLWithPath: existingPath).standardizedFileURL.path)
    }

    private func fixtureWithTargetResultCount(_ targetResultCount: Int) throws -> DesktopFixture {
        let fixture = try FixtureStore.loadBundled()
        let encoded = try JSONEncoder().encode(fixture)
        guard var object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any],
              var connection = object["connection"] as? [String: Any] else {
            throw TestFixtureError.couldNotRewriteConnection
        }
        connection["targetResultCount"] = targetResultCount
        object["connection"] = connection
        let rewritten = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(DesktopFixture.self, from: rewritten)
    }
}

private final class FailingMissionLoopRepository: DesktopMissionLoopPersisting {
    private(set) var saveAttempts = 0

    func load() throws -> DesktopMissionLoopSnapshot? { nil }

    func save(_ snapshot: DesktopMissionLoopSnapshot) throws {
        saveAttempts += 1
        throw TestPersistenceError.saveFailed
    }
}

private enum TestPersistenceError: Error {
    case saveFailed
}

private enum TestFixtureError: Error {
    case couldNotRewriteConnection
}
