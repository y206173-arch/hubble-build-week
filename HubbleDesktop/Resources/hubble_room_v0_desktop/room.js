(function () {
  "use strict";

  const Physics = window.HubbleRoomPhysics;
  const Avatar = window.HubbleAvatarRegistry;
  const RemoteAvatar = window.HubbleRemoteAvatarLoader;
  if (!Physics || !Avatar) throw new Error("Hubble Room V1 engines are missing");

  const ACTIONS = new Set([
    "idle", "walk", "sit", "sleep", "eat",
    "talk", "approach", "avoid", "poke", "react"
  ]);
  const IDENTIFIER = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
  const PROP_STATES = new Set(["available", "tidy", "made", "closed", "night", "pinned"]);
  const ACCENTS = Object.freeze({ amber: "#ffc978", mint: "#75e0cd", lilac: "#c6a8ff" });
  const ACTOR_TINTS = Object.freeze({ amber: 0xffefd2, mint: 0xddfff7, lilac: 0xf3e8ff });
  const PROP_ANCHORS = Object.freeze({
    sofa: [2.00, 0.55],
    desk: [5.82, -1.54],
    bed: [-6.55, -1.46],
    fridge: [-0.66, -4.20],
    window: [4.48, -4.56],
    note_board: [7.02, 0.20]
  });
  const PIT_CENTER = Object.freeze([2.00, 0.55]);
  const PIT_INNER_RADIUS = 1.56;
  const PIT_OUTER_RADIUS = 3.06;
  const ROOM_MESH_ENABLED = true;
  const ROOM_MESH_URL = "assets/friend_room_shell_v0.glb";
  const STAGE_ART_ENABLED = false;
  const STAGE_CAMERA_VERTICAL = 6.45;
  const ROOM_MESH_CAMERA_VERTICAL = 7.30;
  const STAGE_ACTOR_SCALE = 0.70;
  const STAGE_PAN_LIMIT = 3.4;
  const VISUAL_CROWD_DISTANCE = 1.46;
  const VISUAL_CROWD_LANE = 0.16;
  const VISUAL_CROWD_MAX = 0.24;
  const FIXED_STEP_SECONDS = 1 / 60;
  const MAX_PHYSICS_STEPS_PER_FRAME = 8;
  const LEGACY_AVATAR_ID = "kebi.master.legacy";
  const avatarRegistry = Avatar.createRegistry([
    Avatar.createLegacyKebiManifest({ avatar_asset_id: LEGACY_AVATAR_ID })
  ].concat(window.HUBBLE_AVATAR_MANIFESTS || []));
  const TRACE_SLOTS = Object.freeze([
    { prop_id: "note_board", position: [6.99, 2.74, -0.34], rotation: -0.07 },
    { prop_id: "note_board", position: [6.99, 2.48, 0.28], rotation: 0.08 },
    { prop_id: "sofa", position: [2.72, 0.82, 2.36], rotation: -0.1, horizontal: true },
    { prop_id: "sofa", position: [4.18, 0.82, -0.62], rotation: 0.08, horizontal: true },
    { prop_id: "desk", position: [5.82, 1.18, -1.42], rotation: -0.04, horizontal: true },
    { prop_id: "fridge", position: [-0.66, 1.08, -3.82], rotation: 0.05 },
    { prop_id: "bed", position: [-6.44, 1.02, -1.46], rotation: -0.04, horizontal: true },
    { prop_id: "window", position: [4.48, 3.16, -4.55], rotation: 0.06 }
  ]);
  const dom = {
    canvas: document.getElementById("room-canvas"),
    shell: document.getElementById("room-shell"),
    loading: document.getElementById("loading-card"),
    clock: document.getElementById("room-clock"),
    dayNight: document.getElementById("day-night-button"),
    replay: document.getElementById("replay-button"),
    eventTitle: document.getElementById("event-title"),
    eventReason: document.getElementById("event-reason"),
    dialogue: document.getElementById("dialogue"),
    dialogueSpeaker: document.getElementById("dialogue-speaker"),
    dialogueLine: document.getElementById("dialogue-line"),
    traceCard: document.getElementById("trace-card"),
    traceTitle: document.getElementById("trace-title"),
    actorStrip: document.getElementById("actor-strip"),
    perfHUD: document.getElementById("perf-hud"),
    perfFPS: document.getElementById("perf-fps"),
    perfCalls: document.getElementById("perf-calls"),
    perfState: document.getElementById("perf-state")
  };

  const runtime = {
    snapshot: null,
    event: null,
    actors: new Map(),
    props: new Map(),
    traces: new Map(),
    eventPlaying: false,
    eventTimeMS: 0,
    beatIndex: 0,
    finishSent: false,
    dialogueActor: null,
    dialogueRemaining: 0,
    selectedActorID: null,
    externalPaused: false,
    visibilityPaused: document.hidden,
    paused: document.hidden,
    ready: false,
    readyPosted: false,
    raf: 0,
    lastFrame: 0,
    frameCount: 0,
    frameSeconds: 0,
    fps: 0,
    ambientRNG: seeded(1),
    ambientRemaining: 4,
    ambientStep: 0,
    physicsAccumulator: 0,
    physicsStep: 0,
    physicsPathHash: "",
    slotClaims: Physics.createClaimState(),
    lastResultHash: "",
    bridgeLog: []
  };

  let renderer;
  let scene;
  let camera;
  let actorRoot;
  let propRoot;
  let traceRoot;
  let atlasTexture;
  const avatarSourceTextures = new Map();
  let hemisphereLight;
  let moonLight;
  let practicalLight;
  let windowGlow;
  let bedGlow;
  let deskGlow;
  let windowSkyMaterial;
  let cameraLook = new THREE.Vector3(0.0, 2.00, -0.25);
  let cameraGoal = new THREE.Vector3(0.0, 2.00, -0.25);
  let cameraZoomGoal = 1;
  const cameraOffset = new THREE.Vector3(10.8, 12.4, 16.05);
  let stagePan = 0;
  let stagePanGoal = 0;
  let stagePanLimit = STAGE_PAN_LIMIT;
  let stageAssetsReady = !ROOM_MESH_ENABLED;
  let avatarAssetsReady = false;
  let bootFinished = false;
  let roomVisualRoot = null;
  let roomFallbackRoot = null;
  let fireLight = null;
  const roomFlames = [];
  const roomMeshAsset = {
    status: ROOM_MESH_ENABLED ? "idle" : "disabled",
    error: null,
    triangles: 0,
    materials: 0,
    meshes: 0
  };
  const raycaster = new THREE.Raycaster();
  const pointer = new THREE.Vector2();

  function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
  }

  function clone(value) {
    return JSON.parse(JSON.stringify(value));
  }

  function finiteNumber(value) {
    return typeof value === "number" && Number.isFinite(value);
  }

  function safeText(value, maximum) {
    return typeof value === "string" && value.length > 0 && value.length <= maximum &&
      value.trim() === value && !/[\u0000-\u001f\u007f]/.test(value) &&
      !/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/i.test(value);
  }

  function seeded(seed) {
    let state = (Number(seed) >>> 0) || 1;
    return function next() {
      state = (Math.imul(1664525, state) + 1013904223) >>> 0;
      return state / 4294967296;
    };
  }

  function validateSnapshot(value) {
    if (!isObject(value) || value.schema_version !== 1 || !IDENTIFIER.test(value.room_id || "") ||
        !Number.isSafeInteger(value.seed) || value.seed < 0 ||
        !["day", "night"].includes(value.time_of_day) ||
        !Array.isArray(value.actors) || value.actors.length < 2 || value.actors.length > 5 ||
        !Array.isArray(value.props) || !Array.isArray(value.traces)) return false;

    const actorIDs = new Set();
    for (const actor of value.actors) {
      if (!isObject(actor) || !IDENTIFIER.test(actor.id || "") || actorIDs.has(actor.id) ||
          !safeText(actor.name, 24) || !Object.prototype.hasOwnProperty.call(ACCENTS, actor.accent) ||
          !ACTIONS.has(actor.state) || !finiteNumber(actor.x) || !finiteNumber(actor.z) ||
          Math.abs(actor.x) > 20 || Math.abs(actor.z) > 20 ||
          (actor.avatar_asset_id !== undefined &&
           (!IDENTIFIER.test(actor.avatar_asset_id) || !avatarRegistry.has(actor.avatar_asset_id)))) return false;
      actorIDs.add(actor.id);
    }

    const propIDs = new Set();
    for (const prop of value.props) {
      if (!isObject(prop) || !IDENTIFIER.test(prop.id || "") || propIDs.has(prop.id) ||
          !PROP_STATES.has(prop.state)) return false;
      propIDs.add(prop.id);
    }
    const traceIDs = new Set();
    for (const trace of value.traces) {
      if (!isObject(trace) || !IDENTIFIER.test(trace.id || "") || traceIDs.has(trace.id) ||
          !propIDs.has(trace.prop_id) || !safeText(trace.label, 80)) return false;
      traceIDs.add(trace.id);
    }
    return true;
  }

  function registerLegacyAvatarAlias(avatarAssetID) {
    if (!IDENTIFIER.test(avatarAssetID || "") || avatarRegistry.has(avatarAssetID)) return false;
    avatarRegistry.register(Avatar.createLegacyKebiManifest({ avatar_asset_id: avatarAssetID }));
    return true;
  }

  function installMissingSnapshotAvatarFallbacks(value) {
    if (!isObject(value) || !Array.isArray(value.actors)) return;
    value.actors.forEach(function (actor) {
      if (isObject(actor) && IDENTIFIER.test(actor.avatar_asset_id || "") &&
          !avatarRegistry.has(actor.avatar_asset_id)) {
        registerLegacyAvatarAlias(actor.avatar_asset_id);
      }
    });
  }

  function validateEvent(value, snapshot) {
    if (!isObject(value) || value.schema_version !== 1 || !IDENTIFIER.test(value.event_id || "") ||
        value.room_id !== snapshot.room_id || !Number.isSafeInteger(value.seed) || value.seed < 0 ||
        !safeText(value.title, 48) || !isObject(value.cause) || !safeText(value.cause.summary, 160) ||
        !Array.isArray(value.beats) || value.beats.length < 1 || value.beats.length > 64 ||
        !isObject(value.result) || !IDENTIFIER.test(value.result.trace_id || "") ||
        !IDENTIFIER.test(value.result.prop_id || "") || !safeText(value.result.label, 80) ||
        !PROP_STATES.has(value.result.state)) return false;

    const actorIDs = new Set(snapshot.actors.map((actor) => actor.id));
    const propIDs = new Set(snapshot.props.map((prop) => prop.id));
    if (!propIDs.has(value.result.prop_id)) return false;
    const existingResultTrace = snapshot.traces.find(function (trace) {
      return trace.id === value.result.trace_id;
    });
    if (existingResultTrace &&
        (existingResultTrace.prop_id !== value.result.prop_id || existingResultTrace.label !== value.result.label)) {
      return false;
    }
    let previous = -1;
    for (const beat of value.beats) {
      if (!isObject(beat) || !Number.isInteger(beat.at_ms) || beat.at_ms < previous || beat.at_ms > 60000 ||
          !actorIDs.has(beat.actor_id) || !ACTIONS.has(beat.action) ||
          (beat.target_id !== undefined && !actorIDs.has(beat.target_id) && !propIDs.has(beat.target_id)) ||
          (beat.dialogue !== undefined && !safeText(beat.dialogue, 80))) return false;
      previous = beat.at_ms;
    }
    return true;
  }

  function postBridge(type, payload) {
    const envelope = { type: type, payload: payload };
    runtime.bridgeLog.push(clone(envelope));
    if (runtime.bridgeLog.length > 40) runtime.bridgeLog.shift();
    const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hubbleRoom;
    if (handler && typeof handler.postMessage === "function") handler.postMessage(envelope);
    window.dispatchEvent(new CustomEvent("hubble-room-message", { detail: envelope }));
  }

  function material(color, roughness, metalness, emissive, emissiveIntensity) {
    return new THREE.MeshStandardMaterial({
      color: color,
      roughness: roughness === undefined ? 0.72 : roughness,
      metalness: metalness === undefined ? 0.06 : metalness,
      emissive: emissive || 0x000000,
      emissiveIntensity: emissiveIntensity || 0
    });
  }

  function box(parent, size, position, meshMaterial, propID, rotation) {
    const mesh = new THREE.Mesh(new THREE.BoxGeometry(size[0], size[1], size[2]), meshMaterial);
    mesh.position.set(position[0], position[1], position[2]);
    if (rotation) mesh.rotation.set(rotation[0], rotation[1], rotation[2]);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    if (propID) mesh.userData.propId = propID;
    parent.add(mesh);
    return mesh;
  }

  function instancedBoxes(parent, entries, meshMaterial) {
    if (!entries.length) return null;
    const mesh = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 1, 1), meshMaterial, entries.length);
    const dummy = new THREE.Object3D();
    entries.forEach(function (entry, index) {
      dummy.position.set(entry.position[0], entry.position[1], entry.position[2]);
      dummy.rotation.set(
        entry.rotation ? entry.rotation[0] : 0,
        entry.rotation ? entry.rotation[1] : 0,
        entry.rotation ? entry.rotation[2] : 0
      );
      dummy.scale.set(entry.size[0], entry.size[1], entry.size[2]);
      dummy.updateMatrix();
      mesh.setMatrixAt(index, dummy.matrix);
    });
    mesh.instanceMatrix.needsUpdate = true;
    mesh.castShadow = false;
    mesh.receiveShadow = true;
    parent.add(mesh);
    return mesh;
  }

  function cylinder(parent, radiusTop, radiusBottom, height, segments, position, meshMaterial, propID, rotation) {
    const mesh = new THREE.Mesh(
      new THREE.CylinderGeometry(radiusTop, radiusBottom, height, segments),
      meshMaterial
    );
    mesh.position.set(position[0], position[1], position[2]);
    if (rotation) mesh.rotation.set(rotation[0], rotation[1], rotation[2]);
    mesh.castShadow = false;
    mesh.receiveShadow = true;
    if (propID) mesh.userData.propId = propID;
    parent.add(mesh);
    return mesh;
  }

  function ellipse(parent, radius, position, meshMaterial, scale) {
    const mesh = new THREE.Mesh(new THREE.CircleGeometry(radius, 48), meshMaterial);
    mesh.rotation.x = -Math.PI / 2;
    mesh.position.set(position[0], position[1], position[2]);
    if (scale) mesh.scale.set(scale[0], scale[1], 1);
    mesh.receiveShadow = true;
    parent.add(mesh);
    return mesh;
  }

  function annularSectorGeometry(innerRadius, outerRadius, worldStart, worldEnd, depth) {
    const shape = new THREE.Shape();
    const outerSteps = 24;
    for (let index = 0; index <= outerSteps; index += 1) {
      const progress = index / outerSteps;
      const angle = worldStart + (worldEnd - worldStart) * progress;
      const x = Math.cos(angle) * outerRadius;
      const y = -Math.sin(angle) * outerRadius;
      if (index === 0) shape.moveTo(x, y);
      else shape.lineTo(x, y);
    }
    for (let index = outerSteps; index >= 0; index -= 1) {
      const progress = index / outerSteps;
      const angle = worldStart + (worldEnd - worldStart) * progress;
      shape.lineTo(Math.cos(angle) * innerRadius, -Math.sin(angle) * innerRadius);
    }
    shape.closePath();
    return new THREE.ExtrudeGeometry(shape, {
      depth: depth,
      steps: 1,
      bevelEnabled: false,
      curveSegments: 2
    });
  }

  function annularSector(parent, innerRadius, outerRadius, start, end, height, y, meshMaterial) {
    const mesh = new THREE.Mesh(
      annularSectorGeometry(innerRadius, outerRadius, start, end, height),
      meshMaterial
    );
    mesh.rotation.x = -Math.PI / 2;
    mesh.position.set(PIT_CENTER[0], y, PIT_CENTER[1]);
    mesh.castShadow = false;
    mesh.receiveShadow = true;
    parent.add(mesh);
    return mesh;
  }

  function createWindowMaterial() {
    return new THREE.ShaderMaterial({
      uniforms: { uNight: { value: 1 } },
      vertexShader: [
        "varying vec2 vUv;",
        "void main() {",
        "  vUv = uv;",
        "  gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);",
        "}"
      ].join("\n"),
      fragmentShader: [
        "precision highp float;",
        "varying vec2 vUv;",
        "uniform float uNight;",
        "float hash(vec2 p) {",
        "  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);",
        "}",
        "void main() {",
        "  vec2 uv = vUv;",
        "  vec3 nightTop = vec3(0.018, 0.035, 0.105);",
        "  vec3 nightBottom = vec3(0.035, 0.12, 0.22);",
        "  vec3 dayTop = vec3(0.42, 0.66, 0.82);",
        "  vec3 dayBottom = vec3(0.72, 0.78, 0.78);",
        "  vec3 color = mix(mix(dayBottom, dayTop, uv.y), mix(nightBottom, nightTop, uv.y), uNight);",
        "  float column = floor(uv.x * 18.0);",
        "  float height = 0.17 + hash(vec2(column, 3.0)) * 0.32;",
        "  float building = step(uv.y, height) * step(0.04, uv.y);",
        "  vec3 buildingColor = mix(vec3(0.17, 0.20, 0.24), vec3(0.025, 0.065, 0.12), uNight);",
        "  color = mix(color, buildingColor, building * 0.94);",
        "  vec2 grid = vec2(fract(uv.x * 36.0), fract(uv.y * 36.0));",
        "  vec2 cell = floor(vec2(uv.x * 36.0, uv.y * 36.0));",
        "  float lit = step(0.82, hash(cell)) * step(uv.y, height - 0.015);",
        "  float windowPixel = step(0.28, grid.x) * step(grid.x, 0.58) * step(0.25, grid.y) * step(grid.y, 0.56);",
        "  vec3 warmWindow = mix(vec3(0.82, 0.72, 0.54), vec3(1.0, 0.62, 0.26), uNight);",
        "  color = mix(color, warmWindow, lit * windowPixel * (0.28 + 0.72 * uNight));",
        "  float tower = (1.0 - smoothstep(0.0, 0.012, abs(uv.x - 0.62))) * step(uv.y, 0.61) * step(0.37, uv.y);",
        "  color = mix(color, vec3(0.92, 0.24, 0.20), tower * uNight * 0.8);",
        "  float rainColumn = hash(vec2(floor(uv.x * 42.0), 9.0));",
        "  float rain = step(0.86, rainColumn) * (1.0 - smoothstep(0.35, 0.9, fract(uv.y * 4.2 + rainColumn)));",
        "  color += vec3(0.18, 0.34, 0.55) * rain * uNight * 0.14;",
        "  float vignette = 1.0 - smoothstep(0.18, 0.78, distance(uv, vec2(0.5)));",
        "  color *= 0.7 + 0.3 * vignette;",
        "  gl_FragColor = vec4(color, 1.0);",
        "}"
      ].join("\n"),
      side: THREE.DoubleSide
    });
  }

  function createPlants(parent, definitions, potMaterial, leafMaterial) {
    const pots = new THREE.InstancedMesh(
      new THREE.CylinderGeometry(0.34, 0.42, 0.58, 24),
      potMaterial,
      definitions.length
    );
    const leafGeometry = new THREE.SphereGeometry(0.3, 12, 8);
    const leaves = new THREE.InstancedMesh(leafGeometry, leafMaterial, definitions.length * 8);
    const dummy = new THREE.Object3D();
    definitions.forEach(function (definition, plantIndex) {
      const scale = definition.scale;
      dummy.position.set(definition.position[0], definition.position[1] + 0.29 * scale, definition.position[2]);
      dummy.rotation.set(0, 0, 0);
      dummy.scale.setScalar(scale);
      dummy.updateMatrix();
      pots.setMatrixAt(plantIndex, dummy.matrix);

      const rng = seeded(definition.seed);
      for (let index = 0; index < 8; index += 1) {
        const angle = index * 2.399;
        const spread = 0.18 + rng() * 0.34;
        dummy.position.set(
          definition.position[0] + Math.cos(angle) * spread * scale,
          definition.position[1] + (0.68 + (index % 3) * 0.22) * scale,
          definition.position[2] + Math.sin(angle) * spread * scale
        );
        dummy.rotation.set(0, angle, (rng() - 0.5) * 0.9);
        dummy.scale.set(
          (0.42 + rng() * 0.24) * scale,
          (1.05 + rng() * 0.7) * scale,
          (0.48 + rng() * 0.22) * scale
        );
        dummy.updateMatrix();
        leaves.setMatrixAt(plantIndex * 8 + index, dummy.matrix);
      }
    });
    pots.instanceMatrix.needsUpdate = true;
    leaves.instanceMatrix.needsUpdate = true;
    pots.castShadow = false;
    pots.receiveShadow = true;
    leaves.castShadow = false;
    leaves.receiveShadow = false;
    parent.add(pots, leaves);
  }

  function createRoomLamps(parent, definitions, shadeMaterial, metalMaterial) {
    const bases = new THREE.InstancedMesh(
      new THREE.CylinderGeometry(0.34, 0.4, 0.08, 24), metalMaterial, definitions.length
    );
    const stems = new THREE.InstancedMesh(
      new THREE.CylinderGeometry(0.045, 0.045, 0.56, 12), metalMaterial, definitions.length
    );
    const shades = new THREE.InstancedMesh(
      new THREE.SphereGeometry(0.28, 20, 12), shadeMaterial, definitions.length
    );
    const dummy = new THREE.Object3D();
    definitions.forEach(function (definition, index) {
      const position = definition.position;
      const scale = definition.scale;
      dummy.rotation.set(0, 0, 0);
      dummy.position.set(position[0], position[1], position[2]);
      dummy.scale.setScalar(scale);
      dummy.updateMatrix();
      bases.setMatrixAt(index, dummy.matrix);
      dummy.position.set(position[0], position[1] + 0.3 * scale, position[2]);
      dummy.updateMatrix();
      stems.setMatrixAt(index, dummy.matrix);
      dummy.position.set(position[0], position[1] + 0.67 * scale, position[2]);
      dummy.scale.set(scale, scale * 0.78, scale);
      dummy.updateMatrix();
      shades.setMatrixAt(index, dummy.matrix);
    });
    bases.instanceMatrix.needsUpdate = true;
    stems.instanceMatrix.needsUpdate = true;
    shades.instanceMatrix.needsUpdate = true;
    parent.add(bases, stems, shades);
  }

  function createTableLamp(parent, position, shadeMaterial, metalMaterial, size) {
    const scale = size || 1;
    cylinder(parent, 0.34 * scale, 0.4 * scale, 0.08 * scale, 24,
      [position[0], position[1], position[2]], metalMaterial);
    cylinder(parent, 0.045 * scale, 0.045 * scale, 0.56 * scale, 12,
      [position[0], position[1] + 0.3 * scale, position[2]], metalMaterial);
    const shade = new THREE.Mesh(
      new THREE.SphereGeometry(0.28 * scale, 20, 12),
      shadeMaterial
    );
    shade.scale.set(1.0, 0.78, 1.0);
    shade.position.set(position[0], position[1] + 0.67 * scale, position[2]);
    parent.add(shade);
  }

  function markProp(object, propID) {
    object.traverse(function (child) { child.userData.propId = propID; });
    runtime.props.set(propID, object);
  }

  function makeInvisibleHitProxy(root) {
    if (!ROOM_MESH_ENABLED) return;
    root.traverse(function (child) {
      if (!child.material) return;
      const materials = Array.isArray(child.material) ? child.material : [child.material];
      materials.forEach(function (entry) {
        entry.visible = false;
        entry.colorWrite = false;
        entry.depthWrite = false;
        entry.needsUpdate = true;
      });
      child.castShadow = false;
      child.receiveShadow = false;
    });
  }

  function buildSemanticHitProxies() {
    const geometry = new THREE.BoxGeometry(1, 1, 1);
    const proxyMaterial = new THREE.MeshBasicMaterial({ visible: false });
    [
      { id: "sofa", position: [2.0, 0.82, 0.55], scale: [5.7, 1.65, 5.4] },
      { id: "desk", position: [5.82, 1.05, -1.54], scale: [2.25, 2.1, 1.2] },
      { id: "bed", position: [-6.55, 1.0, -1.46], scale: [1.05, 2.0, 2.25] },
      { id: "fridge", position: [-0.66, 1.12, -4.20], scale: [1.0, 2.3, 0.9] },
      { id: "window", position: [4.48, 3.0, -4.55], scale: [4.6, 4.4, 0.35] },
      { id: "note_board", position: [7.02, 2.62, 0.20], scale: [0.35, 2.25, 2.8] }
    ].forEach(function (definition) {
      const proxy = new THREE.Mesh(geometry, proxyMaterial);
      proxy.name = "SemanticHitProxy_" + definition.id;
      proxy.position.set(definition.position[0], definition.position[1], definition.position[2]);
      proxy.scale.set(definition.scale[0], definition.scale[1], definition.scale[2]);
      propRoot.add(proxy);
      markProp(proxy, definition.id);
    });
    makeInvisibleHitProxy(propRoot);
  }

  function disposeObjectResources(root) {
    if (!root) return;
    const textures = new Set();
    root.traverse(function (node) {
      if (node.geometry) node.geometry.dispose();
      if (!node.material) return;
      const materials = Array.isArray(node.material) ? node.material : [node.material];
      materials.forEach(function (entry) {
        ["map", "normalMap", "roughnessMap", "metalnessMap", "aoMap", "emissiveMap"].forEach(function (key) {
          if (entry[key]) textures.add(entry[key]);
        });
        entry.dispose();
      });
    });
    textures.forEach(function (texture) { texture.dispose(); });
  }

  function installRoomMesh(model) {
    const identity = model.name === "FriendRoomShellV0"
      ? model
      : model.getObjectByName("FriendRoomShellV0");
    if (!identity) throw new Error("Friend Room GLB is missing FriendRoomShellV0");
    // Blender glTF maps its +Y depth to Three.js -Z. The Y rotation restores
    // room depth and intentionally maps authoring +X to runtime -X so the
    // reference reads entry/fireplace-left and panoramic-window-right.
    model.rotation.y = Math.PI;
    model.updateMatrixWorld(true);
    const bounds = new THREE.Box3().setFromObject(model);
    const size = bounds.getSize(new THREE.Vector3());
    if (!Number.isFinite(size.x + size.y + size.z) ||
        size.x < 8 || size.x > 16 || size.y < 3 || size.y > 9 || size.z < 8 || size.z > 16) {
      throw new Error("Friend Room GLB bounds are outside the room contract");
    }

    const materials = new Set();
    roomFlames.length = 0;
    let triangles = 0;
    let meshes = 0;
    model.traverse(function (object) {
      if (!object.isMesh) return;
      meshes += 1;
      if (object.geometry && object.geometry.index) triangles += object.geometry.index.count / 3;
      else if (object.geometry && object.geometry.attributes.position) {
        triangles += object.geometry.attributes.position.count / 3;
      }
      object.castShadow = !/Floor|NightSky|WindowLake/.test(object.name);
      object.receiveShadow = true;
      const entries = Array.isArray(object.material) ? object.material : [object.material];
      entries.filter(Boolean).forEach(function (entry) {
        materials.add(entry.uuid);
        if (entry.map) {
          entry.map.encoding = THREE.sRGBEncoding;
          entry.map.needsUpdate = true;
          entry.needsUpdate = true;
        }
        // 레퍼런스 정합: GLB가 스스로 발광이라 선언한 재질(화염·달·야경)만 증폭한다.
        // 재질은 여러 메시가 공유하므로 이름 추측으로 발광을 주입하면 바닥까지 빛난다.
        const materialName = entry.name || "";
        const declaredEmissive = entry.emissive && (entry.emissive.r + entry.emissive.g + entry.emissive.b) > 0.02;
        if (declaredEmissive && /ember|flame/i.test(materialName)) {
          entry.emissiveIntensity = Math.max(entry.emissiveIntensity || 0, 3.4);
        } else if (declaredEmissive && /moon glow/i.test(materialName)) {
          entry.emissiveIntensity = Math.max(entry.emissiveIntensity || 0, 1.4);
        } else if (declaredEmissive) {
          entry.emissiveIntensity = Math.max(entry.emissiveIntensity || 0, 1.1);
        }
      });
      const role = object.userData && object.userData.hubble_role;
      if (role === "flame" || object.name.indexOf("HearthFlame") === 0) roomFlames.push(object);
      const propID = object.userData && object.userData.hubble_prop_id;
      if (typeof propID === "string" && propID.length) object.userData.propId = propID;
    });

    roomVisualRoot = model;
    scene.add(model);
    if (roomFallbackRoot) {
      scene.remove(roomFallbackRoot);
      disposeObjectResources(roomFallbackRoot);
      roomFallbackRoot = null;
    }
    makeInvisibleHitProxy(propRoot);
    roomMeshAsset.status = "ready";
    roomMeshAsset.error = null;
    roomMeshAsset.triangles = Math.round(triangles);
    roomMeshAsset.materials = materials.size;
    roomMeshAsset.meshes = meshes;
    propRoot.scale.x = -1;
    actorRoot.scale.x = -1;
    traceRoot.scale.x = -1;
    stageAssetsReady = true;
    dom.canvas.style.transform = "scaleX(-1)";
    dom.canvas.style.transformOrigin = "50% 50%";
    document.body.classList.add("room-mesh-ready");
    renderer.compile(scene, camera);
    maybeFinishBoot();
  }

  function loadRoomMesh() {
    if (!ROOM_MESH_ENABLED) {
      stageAssetsReady = true;
      maybeFinishBoot();
      return;
    }
    roomMeshAsset.status = "loading";
    if (typeof THREE.GLTFLoader !== "function") {
      roomMeshAsset.status = "failed";
      roomMeshAsset.error = "Pinned GLTFLoader is unavailable";
      dom.loading.querySelector("strong").textContent = "The Friend Room mesh loader is unavailable";
      dom.loading.querySelector("span").textContent = roomMeshAsset.error;
      return;
    }
    const loader = new THREE.GLTFLoader();
    loader.load(
      ROOM_MESH_URL,
      function (gltf) {
        if (!gltf || !gltf.scene) {
          roomMeshAsset.status = "failed";
          roomMeshAsset.error = "Friend Room GLB has no scene";
          return;
        }
        try {
          installRoomMesh(gltf.scene);
        } catch (error) {
          disposeObjectResources(gltf.scene);
          roomMeshAsset.status = "failed";
          roomMeshAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
          dom.loading.querySelector("strong").textContent = "The Friend Room GLB could not be opened";
          dom.loading.querySelector("span").textContent = roomMeshAsset.error;
        }
      },
      undefined,
      function (error) {
        roomMeshAsset.status = "failed";
        roomMeshAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
        dom.loading.querySelector("strong").textContent = "The Friend Room GLB could not be loaded";
        dom.loading.querySelector("span").textContent = ROOM_MESH_URL;
      }
    );
  }

  function buildRoom() {
    renderer = new THREE.WebGLRenderer({
      canvas: dom.canvas,
      // The native window already composites this canvas at Retina scale.
      // A 1.25x backing buffer keeps the room crisp without spending the
      // one-renderer RAM budget on pixels that are not visible at this size.
      antialias: false,
      alpha: false,
      preserveDrawingBuffer: true,
      powerPreference: "high-performance"
    });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.25));
    renderer.shadowMap.enabled = true;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    renderer.outputEncoding = THREE.sRGBEncoding;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.82;

    scene = new THREE.Scene();
    scene.background = new THREE.Color(0x070a12);
    scene.fog = new THREE.Fog(0x070a12, 17, 31);

    camera = new THREE.OrthographicCamera(-6, 6, 6, -6, 0.1, 60);
    camera.position.copy(cameraOffset);
    camera.lookAt(cameraLook);
    camera.zoom = 1.02;
    camera.updateProjectionMatrix();

    hemisphereLight = new THREE.HemisphereLight(0x6f8fd8, 0x52321c, 0.84);
    scene.add(hemisphereLight);
    moonLight = new THREE.DirectionalLight(0x91b5ff, 0.62);
    moonLight.position.set(4.8, 8.5, 5.5);
    moonLight.castShadow = true;
    moonLight.shadow.mapSize.set(512, 512);
    moonLight.shadow.camera.left = -9;
    moonLight.shadow.camera.right = 9;
    moonLight.shadow.camera.top = 7;
    moonLight.shadow.camera.bottom = -7;
    scene.add(moonLight);
    practicalLight = new THREE.PointLight(0xffb06c, 2.9, 11.5, 2);
    practicalLight.position.set(-0.72, 2.3, 0.48);
    practicalLight.castShadow = false;
    scene.add(practicalLight);
    windowGlow = new THREE.PointLight(0x6f96ff, 1.35, 10, 2);
    windowGlow.position.set(-4.48, 3.7, -4.12);
    scene.add(windowGlow);
    bedGlow = new THREE.PointLight(0xffa35f, 1.30, 5.6, 2);
    bedGlow.position.set(6.45, 2.2, -1.42);
    scene.add(bedGlow);
    deskGlow = new THREE.PointLight(0xffc17a, 1.34, 5.2, 2);
    deskGlow.position.set(-5.82, 2.25, -1.22);
    scene.add(deskGlow);
    fireLight = new THREE.PointLight(0xff762d, 3.5, 9.0, 2);
    fireLight.position.set(3.46, 1.28, -3.72);
    scene.add(fireLight);
    // 레퍼런스의 나머지 웜 프랙티컬: 주방 조리대·서가·현관 랜턴
    const kitchenGlow = new THREE.PointLight(0xffc07a, 1.7, 6.0, 2);
    kitchenGlow.position.set(-0.16, 2.7, -4.3);
    scene.add(kitchenGlow);
    const libraryGlow = new THREE.PointLight(0xffb570, 1.45, 5.6, 2);
    libraryGlow.position.set(6.18, 2.9, -4.48);
    scene.add(libraryGlow);
    const entryGlow = new THREE.PointLight(0xffa860, 1.35, 5.4, 2);
    entryGlow.position.set(5.18, 2.5, 3.35);
    scene.add(entryGlow);

    propRoot = new THREE.Group();
    actorRoot = new THREE.Group();
    traceRoot = new THREE.Group();
    scene.add(propRoot, actorRoot, traceRoot);
    if (STAGE_ART_ENABLED) {
      propRoot.scale.x = -1;
      actorRoot.scale.x = -1;
      traceRoot.scale.x = -1;
    }

    // The bundled GLB is the only visible Room set in the desktop beta. Keep
    // just six semantic raycast boxes while it loads; constructing the legacy
    // code-built room here would retain a second invisible scene in WebKit.
    if (ROOM_MESH_ENABLED) {
      roomFallbackRoot = null;
      buildSemanticHitProxies();
      resize();
      return;
    }

    const room = new THREE.Group();
    roomFallbackRoot = room;
    scene.add(room);

    const materials = {
      floor: material(0x332d31, 0.78, 0.03),
      floorInset: material(0x6a403a, 0.9, 0.02),
      wall: material(0x261c28, 0.94, 0.01),
      wallPanel: material(0x332433, 0.9, 0.02),
      upholstery: material(0x512a42, 0.96, 0.01),
      cushion: material(0x754158, 0.98, 0),
      pillow: material(0x9a5c69, 0.98, 0),
      blanket: material(0x8f655f, 0.99, 0),
      wood: material(0x6b3e2b, 0.72, 0.04),
      darkWood: material(0x3b2928, 0.82, 0.03),
      darkMetal: material(0x211b25, 0.34, 0.68),
      brass: material(0xb4773f, 0.3, 0.72),
      cream: material(0xd8c2ad, 0.98, 0),
      bedding: material(0x6d4b5d, 0.98, 0),
      leaf: material(0x244533, 0.96, 0),
      pot: material(0x70493c, 0.88, 0.04),
      warmGlow: material(0xf2bd83, 0.75, 0, 0xffa35f, 1.65),
      coolGlow: material(0x769eff, 0.62, 0, 0x456ed8, 0.72),
      glass: material(0x16233b, 0.2, 0.18, 0x16335d, 0.45)
    };

    box(room, [11.4, 0.28, 10.5], [0, -0.18, 0], materials.floor);
    const floorLineGeometry = new THREE.BoxGeometry(0.018, 0.012, 10.15);
    const floorLines = new THREE.InstancedMesh(floorLineGeometry, materials.floorInset, 11);
    const floorLineMatrix = new THREE.Matrix4();
    for (let index = -5; index <= 5; index += 1) {
      floorLineMatrix.makeTranslation(index + 0.5, -0.025, 0);
      floorLines.setMatrixAt(index + 5, floorLineMatrix);
    }
    floorLines.instanceMatrix.needsUpdate = true;
    room.add(floorLines);
    box(room, [11.4, 5.4, 0.24], [0, 2.48, -5.18], materials.wall);
    box(room, [0.24, 5.4, 10.5], [-5.62, 2.48, 0], materials.wall);
    box(room, [0.16, 4.2, 4.1], [5.56, 2.05, 1.9], materials.wallPanel);
    box(room, [3.65, 0.12, 0.18], [0, 0.04, 4.72], materials.brass);
    ellipse(room, 0.72, [0, 0.015, 4.18], materials.floorInset, [1.45, 0.72]);

    const pitInlay = new THREE.Mesh(new THREE.RingGeometry(2.88, 3.03, 72), materials.brass);
    pitInlay.rotation.x = -Math.PI / 2;
    pitInlay.position.set(PIT_CENTER[0], 0.012, PIT_CENTER[1]);
    room.add(pitInlay);
    ellipse(room, 2.18, [PIT_CENTER[0], 0.018, PIT_CENTER[1]],
      material(0x3f293a, 0.98, 0), [1, 1]);
    ellipse(room, 1.72, [PIT_CENTER[0], 0.023, PIT_CENTER[1]],
      material(0x553347, 0.98, 0), [1, 1]);

    const cityWindow = new THREE.Group();
    windowSkyMaterial = createWindowMaterial();
    const sky = new THREE.Mesh(new THREE.CircleGeometry(2.13, 64), windowSkyMaterial);
    sky.position.set(0, 0, 0);
    cityWindow.add(sky);
    const outerFrame = new THREE.Mesh(new THREE.TorusGeometry(2.22, 0.14, 16, 72), materials.darkMetal);
    outerFrame.position.z = 0.06;
    cityWindow.add(outerFrame);
    const brassFrame = new THREE.Mesh(new THREE.TorusGeometry(2.05, 0.045, 10, 72), materials.brass);
    brassFrame.position.z = 0.09;
    cityWindow.add(brassFrame);
    box(cityWindow, [0.065, 4.02, 0.08], [0, 0, 0.1], materials.darkMetal);
    box(cityWindow, [3.96, 0.055, 0.08], [0, -0.25, 0.1], materials.darkMetal);
    cityWindow.position.set(2.05, 2.75, -4.96);
    propRoot.add(cityWindow);
    markProp(cityWindow, "window");

    const bedPanel = box(room, [3.7, 3.95, 0.16], [-2.82, 2.02, -4.94], materials.wallPanel);
    bedPanel.castShadow = false;
    box(room, [0.22, 2.35, 0.32], [-4.47, 1.18, -4.78], materials.brass);
    box(room, [0.22, 2.35, 0.32], [-1.17, 1.18, -4.78], materials.brass);
    const bedArch = new THREE.Mesh(new THREE.TorusGeometry(1.65, 0.14, 12, 48, Math.PI), materials.brass);
    bedArch.position.set(-2.82, 2.34, -4.78);
    room.add(bedArch);
    const bed = new THREE.Group();
    box(bed, [2.92, 0.4, 2.08], [0, 0.35, 0], materials.darkWood);
    box(bed, [2.78, 0.32, 1.94], [0, 0.66, 0], materials.bedding);
    box(bed, [2.72, 0.13, 1.28], [0, 0.86, 0.34], materials.blanket);
    const pillowLeft = new THREE.Mesh(new THREE.SphereGeometry(0.48, 20, 12), materials.cream);
    pillowLeft.scale.set(1.15, 0.35, 0.68);
    pillowLeft.position.set(-0.7, 0.9, -0.54);
    bed.add(pillowLeft);
    const pillowRight = pillowLeft.clone();
    pillowRight.position.x = 0.7;
    bed.add(pillowRight);
    bed.position.set(-2.82, 0, -3.52);
    propRoot.add(bed);
    markProp(bed, "bed");

    const desk = new THREE.Group();
    box(desk, [2.7, 0.2, 1.08], [0, 1.02, 0], materials.wood);
    box(desk, [0.18, 1.02, 0.18], [-1.05, 0.5, -0.36], materials.darkMetal);
    box(desk, [0.18, 1.02, 0.18], [1.05, 0.5, -0.36], materials.darkMetal);
    box(desk, [0.86, 0.055, 0.58], [0.18, 1.15, 0.02], materials.darkWood, null, [-0.02, 0, 0]);
    cylinder(desk, 0.46, 0.46, 0.16, 32, [-0.45, 0.53, 0.72], materials.upholstery);
    box(desk, [0.86, 0.82, 0.16], [-0.45, 1.02, 0.92], materials.upholstery, null, [-0.16, 0, 0]);
    createTableLamp(desk, [0.86, 1.12, -0.05], materials.warmGlow, materials.brass, 0.62);
    desk.position.set(2.72, 0, -2.58);
    propRoot.add(desk);
    markProp(desk, "desk");

    const snackBar = new THREE.Group();
    box(snackBar, [1.25, 1.0, 3.25], [0, 0.5, 0], materials.darkWood);
    box(snackBar, [1.45, 0.16, 3.42], [0, 1.08, 0], materials.wood);
    for (let shelf = 0; shelf < 3; shelf += 1) {
      box(snackBar, [0.22, 0.16, 2.75], [-0.74, 1.4 + shelf * 0.5, 0], materials.brass);
    }
    for (let jar = 0; jar < 5; jar += 1) {
      cylinder(snackBar, 0.13, 0.15, 0.36, 16,
        [-0.74, 1.68 + (jar % 2) * 0.5, -0.95 + jar * 0.47],
        jar % 2 ? materials.cream : materials.blanket);
    }
    snackBar.position.set(-3.78, 0, -0.05);
    room.add(snackBar);

    const fridge = new THREE.Group();
    box(fridge, [1.1, 2.35, 1.0], [0, 1.18, 0], material(0x47434c, 0.42, 0.38));
    box(fridge, [0.035, 1.0, 0.08], [0.43, 1.35, 0.54], materials.brass);
    box(fridge, [0.98, 0.035, 0.06], [0, 0.78, 0.53], materials.darkMetal);
    fridge.position.set(-3.38, 0, -1.28);
    propRoot.add(fridge);
    markProp(fridge, "fridge");

    const board = new THREE.Group();
    box(board, [2.15, 1.18, 0.1], [0, 0, 0], material(0x6c4637, 0.98, 0));
    box(board, [2.34, 0.1, 0.16], [0, 0.65, 0], materials.brass);
    box(board, [2.34, 0.1, 0.16], [0, -0.65, 0], materials.brass);
    board.position.set(-0.58, 2.62, -4.86);
    propRoot.add(board);
    markProp(board, "note_board");

    const sofa = new THREE.Group();
    const sectorStart = Math.PI * (2 / 3);
    const sectorStride = Math.PI / 3;
    const sectorWidth = sectorStride - 0.065;
    for (let index = 0; index < 5; index += 1) {
      const start = sectorStart + index * sectorStride;
      const end = start + sectorWidth;
      annularSector(sofa, 1.38, 2.54, start, end, 0.38, 0.08, materials.upholstery);
      annularSector(sofa, 1.48, 2.35, start + 0.025, end - 0.025, 0.18, 0.44, materials.cushion);
      annularSector(sofa, 2.38, 2.78, start, end, 0.82, 0.42, materials.upholstery);
    }
    const sofaPillowGeometry = new THREE.SphereGeometry(0.38, 18, 12);
    [-2.36, -0.8, 0.82].forEach(function (angle, index) {
      const pillow = new THREE.Mesh(sofaPillowGeometry, index === 1 ? materials.blanket : materials.pillow);
      pillow.scale.set(1.05, 0.38, 0.72);
      pillow.position.set(
        PIT_CENTER[0] + Math.cos(angle) * 2.02,
        0.75,
        PIT_CENTER[1] + Math.sin(angle) * 2.02
      );
      pillow.rotation.y = -angle;
      sofa.add(pillow);
    });
    propRoot.add(sofa);
    markProp(sofa, "sofa");

    const table = new THREE.Group();
    cylinder(table, 0.78, 0.74, 0.16, 48, [0, 0.62, 0], materials.wood);
    cylinder(table, 0.2, 0.32, 0.58, 24, [0, 0.29, 0], materials.brass);
    const puzzleRNG = seeded(20260712);
    const lightPuzzlePieces = [];
    const rosePuzzlePieces = [];
    for (let piece = 0; piece < 7; piece += 1) {
      const entry = {
        size: [0.16, 0.035, 0.11],
        position: [(puzzleRNG() - 0.5) * 0.72, 0.72, (puzzleRNG() - 0.5) * 0.55],
        rotation: [0, puzzleRNG() * Math.PI, 0]
      };
      (piece % 2 ? lightPuzzlePieces : rosePuzzlePieces).push(entry);
    }
    instancedBoxes(table, lightPuzzlePieces, materials.cream);
    instancedBoxes(table, rosePuzzlePieces, materials.pillow);
    table.position.set(PIT_CENTER[0], 0, PIT_CENTER[1]);
    propRoot.add(table);

    createRoomLamps(room, [
      { position: [-4.18, 0.78, -2.66], scale: 0.72 },
      { position: [-4.15, 1.14, 1.58], scale: 0.88 },
      { position: [4.62, 0.78, 2.1], scale: 0.72 }
    ], materials.warmGlow, materials.brass);
    createPlants(room, [
      { position: [-4.26, 0, 3.55], scale: 1.18, seed: 913 },
      { position: [4.62, 0, 3.52], scale: 1.12, seed: 1771 },
      { position: [4.58, 0, -0.55], scale: 0.86, seed: 2819 }
    ], materials.pot, materials.leaf);

    box(room, [2.6, 0.14, 0.34], [-0.58, 1.72, -4.89], materials.darkWood);
    const blanketBooks = [];
    const creamBooks = [];
    for (let book = 0; book < 5; book += 1) {
      const entry = {
        size: [0.18 + (book % 2) * 0.05, 0.52 - (book % 3) * 0.05, 0.22],
        position: [-1.4 + book * 0.36, 2.02, -4.72],
        rotation: [0, 0, (book - 2) * 0.018]
      };
      (book % 2 ? blanketBooks : creamBooks).push(entry);
    }
    instancedBoxes(room, blanketBooks, materials.blanket);
    instancedBoxes(room, creamBooks, materials.cream);

    room.visible = false;
    makeInvisibleHitProxy(propRoot);

    resize();
  }

  function disposeChildren(root) {
    while (root.children.length) {
      const child = root.children.pop();
      child.traverse(function (node) {
        if (node.geometry) node.geometry.dispose();
        if (node.material) {
          const materials = Array.isArray(node.material) ? node.material : [node.material];
          materials.forEach(function (entry) {
            if (entry.map && entry.map !== atlasTexture) entry.map.dispose();
            entry.dispose();
          });
        }
      });
    }
  }

  function setAtlasFrame(actor, action) {
    const actionName = Avatar.resolveAction(action, {
      x: actor.directionX || 0,
      z: actor.directionZ || 1
    });
    const row = actor.avatarRows[actionName];
    const elapsedFrame = Math.floor(actor.frameClock * actor.avatarManifest.fps[actionName]);
    const logicalFrame = row.loop ? elapsedFrame % row.frames.length :
      Math.min(elapsedFrame, row.frames.length - 1);
    const column = row.frames[logicalFrame];
    if (actor.atlasRow === row.row_index && actor.atlasColumn === column) return;
    actor.atlasRow = row.row_index;
    actor.atlasColumn = column;
    actor.texture.offset.set(
      column / actor.avatarManifest.grid.cols,
      1 - ((row.row_index + 1) / actor.avatarManifest.grid.rows)
    );
  }

  function createActor(definition, index) {
    const group = new THREE.Group();
    const avatarAssetID = definition.avatar_asset_id || LEGACY_AVATAR_ID;
    const avatarManifest = avatarRegistry.get(avatarAssetID);
    const correctedSpawn = Physics.nearestWalkable(
      [definition.x, definition.z],
      avatarManifest.collision_radius
    );
    if (!correctedSpawn) throw new Error("actor has no walkable spawn: " + definition.id);
    group.position.set(correctedSpawn.point[0], 0, correctedSpawn.point[1]);
    group.userData.actorId = definition.id;

    const shadow = new THREE.Mesh(
      new THREE.CircleGeometry(0.57, 32),
      new THREE.MeshBasicMaterial({ color: 0x080815, transparent: true, opacity: 0.34, depthWrite: false })
    );
    shadow.rotation.x = -Math.PI / 2;
    shadow.scale.set(1.28, 0.54, 1);
    if (STAGE_ART_ENABLED) shadow.scale.multiplyScalar(STAGE_ACTOR_SCALE);
    shadow.position.y = 0.025;
    shadow.userData.actorId = definition.id;
    group.add(shadow);

    const sourceTexture = avatarSourceTextures.get(avatarAssetID) || atlasTexture;
    const texture = sourceTexture.clone();
    texture.needsUpdate = true;
    texture.wrapS = THREE.ClampToEdgeWrapping;
    texture.wrapT = THREE.ClampToEdgeWrapping;
    texture.repeat.set(1 / avatarManifest.grid.cols, 1 / avatarManifest.grid.rows);
    texture.magFilter = THREE.NearestFilter;
    texture.minFilter = THREE.NearestFilter;
    texture.generateMipmaps = false;
    const sprite = new THREE.Sprite(new THREE.SpriteMaterial({
      map: texture,
      transparent: true,
      alphaTest: 0.04,
      color: ACTOR_TINTS[definition.accent],
      depthWrite: false
    }));
    sprite.scale.set(1.54, 1.56, 1);
    sprite.position.y = 0.82;
    sprite.userData.actorId = definition.id;
    group.add(sprite);

    const halo = new THREE.Mesh(
      new THREE.RingGeometry(0.49, 0.57, 32),
      new THREE.MeshBasicMaterial({ color: ACCENTS[definition.accent], transparent: true, opacity: 0.42, depthWrite: false })
    );
    halo.rotation.x = -Math.PI / 2;
    if (STAGE_ART_ENABLED) halo.scale.setScalar(STAGE_ACTOR_SCALE);
    halo.position.y = 0.035;
    halo.userData.actorId = definition.id;
    group.add(halo);
    actorRoot.add(group);

    const actor = {
      id: definition.id,
      name: definition.name,
      accent: definition.accent,
      avatarAssetID: avatarAssetID,
      avatarManifest: avatarManifest,
      avatarRows: Object.fromEntries(avatarManifest.rows.map(function (row) { return [row.name, row]; })),
      collisionRadius: avatarManifest.collision_radius,
      personalSpaceRadius: Math.max(0.46, avatarManifest.collision_radius),
      group: group,
      sprite: sprite,
      texture: texture,
      shadow: shadow,
      halo: halo,
      visualCrowdOffsetX: 0,
      visualCrowdTargetX: 0,
      state: definition.state,
      destination: null,
      waypoints: [],
      claimedSlotID: null,
      claimedSlot: null,
      finalAnchor: null,
      pendingPokeTargetID: null,
      pokeRetries: 0,
      pathStatus: "spawn_corrected",
      pathHash: "",
      blockedTicks: 0,
      finalState: definition.state,
      targetID: null,
      directionX: 0,
      directionZ: 1,
      frameClock: index * 0.17,
      stateClock: 0,
      pokeRemaining: 0,
      stateAfterPoke: definition.state,
      atlasRow: -1,
      atlasColumn: -1
    };
    runtime.actors.set(actor.id, actor);
    applyActorPose(actor);
  }

  function updateActorStrip() {
    dom.actorStrip.textContent = "";
    for (const actor of runtime.actors.values()) {
      const pill = document.createElement("div");
      pill.className = "actor-pill";
      pill.style.setProperty("--actor-color", ACCENTS[actor.accent]);
      const dot = document.createElement("i");
      const copy = document.createElement("div");
      const name = document.createElement("strong");
      const state = document.createElement("span");
      name.textContent = actor.name;
      state.textContent = actorStateLabel(actor.state);
      state.dataset.actorState = actor.id;
      copy.append(name, state);
      pill.append(dot, copy);
      dom.actorStrip.appendChild(pill);
    }
  }

  function actorStateLabel(state) {
    const labels = {
      idle: "Resting", walk: "Walking", sit: "Seated", sleep: "Dozing",
      eat: "Sharing", talk: "Talking", approach: "Approaching",
      avoid: "Stepping away", poke: "Playing", react: "Reacting"
    };
    return labels[state] || state;
  }

  function refreshActorStateText(actor) {
    const node = dom.actorStrip.querySelector('[data-actor-state="' + actor.id + '"]');
    if (node) node.textContent = actorStateLabel(actor.state);
  }

  function actorHash(actor) {
    return actor.id.split("").reduce(function (sum, character) {
      return sum + character.charCodeAt(0);
    }, 0);
  }

  function targetPosition(targetID, actor) {
    const targetActor = runtime.actors.get(targetID);
    if (targetActor) return targetActor.group.position.clone();
    if (actor && actor.claimedSlot && actor.claimedSlot.targetId === targetID) {
      return new THREE.Vector3(actor.claimedSlot.anchor[0], 0, actor.claimedSlot.anchor[1]);
    }
    const slots = Physics.getInteractionSlots(targetID);
    if (slots.length) {
      const slot = slots[actor ? actorHash(actor) % slots.length : 0];
      return new THREE.Vector3(slot.anchor[0], 0, slot.anchor[1]);
    }
    const anchor = PROP_ANCHORS[targetID];
    return anchor ? new THREE.Vector3(anchor[0], 0, anchor[1]) : null;
  }

  function releaseActorSlot(actor, detach) {
    if (!actor || !actor.claimedSlotID) return;
    if (detach && actor.claimedSlot && actor.claimedSlot.approach) {
      const origin = actor.claimedSlot.approach;
      let detached = null;
      for (let ring = 0; ring <= 8 && !detached; ring += 1) {
        const radius = ring * 0.12;
        for (let step = 0; step < 16; step += 1) {
          const angle = (step + actorHash(actor) % 16) * Math.PI / 8;
          const candidate = new THREE.Vector3(
            origin[0] + Math.cos(angle) * radius,
            0,
            origin[1] + Math.sin(angle) * radius
          );
          if (Physics.isWalkablePoint([candidate.x, candidate.z], actor.collisionRadius) &&
              actorCanOccupy(actor, candidate)) {
            detached = candidate;
            break;
          }
        }
      }
      if (detached) actor.group.position.copy(detached);
    }
    Physics.releaseInteractionSlot(runtime.slotClaims, actor.id);
    actor.claimedSlotID = null;
    actor.claimedSlot = null;
    actor.finalAnchor = null;
  }

  function preferredInteractionVerb(action, targetID) {
    const slots = Physics.getInteractionSlots(targetID);
    if (!slots.length) return null;
    if (slots.some(function (slot) { return slot.verbs.includes(action); })) return action;
    if (action !== "walk" && action !== "approach") return null;
    const preferred = {
      sofa: "sit", desk: "sit", bed: "sleep", fridge: "eat",
      window: "look", note_board: "talk", snack_bar: "eat", central_table: "talk"
    }[targetID];
    return preferred && slots.some(function (slot) { return slot.verbs.includes(preferred); }) ? preferred : null;
  }

  function actorTargetGoal(actor, action, targetActor) {
    const target = targetActor.group.position.clone();
    let direction = actor.group.position.clone().sub(target).setY(0);
    if (direction.lengthSq() < 0.001) {
      const angle = (actorHash(actor) % 12) * Math.PI / 6;
      direction.set(Math.cos(angle), 0, Math.sin(angle));
    }
    if (action === "avoid") return actor.group.position.clone().add(direction.normalize().multiplyScalar(1.6));
    const distance = action === "poke" ?
      actor.collisionRadius + targetActor.collisionRadius + 0.14 :
      actor.personalSpaceRadius + targetActor.personalSpaceRadius + 0.18;
    return target.add(direction.normalize().multiplyScalar(distance));
  }

  function planActorMovement(actor, action, targetID) {
    const targetActor = runtime.actors.get(targetID);
    let goal = null;
    let slot = null;

    if (targetActor) {
      if (!["approach", "avoid", "poke", "walk"].includes(action)) {
        return { ok: false, error: "invalid_actor_target" };
      }
      releaseActorSlot(actor, true);
      goal = actorTargetGoal(actor, action, targetActor);
    } else {
      const verb = preferredInteractionVerb(action, targetID);
      if (!verb) return { ok: false, error: "invalid_action_target" };
      const existingTarget = actor.claimedSlot && actor.claimedSlot.targetId;
      if (existingTarget && existingTarget !== targetID) releaseActorSlot(actor, true);
      const claim = Physics.claimInteractionSlot(runtime.slotClaims, {
        actorId: actor.id,
        targetId: targetID,
        verb: verb
      });
      if (!claim.ok) return claim;
      slot = claim.slot;
      actor.claimedSlotID = slot.id;
      actor.claimedSlot = slot;
      goal = new THREE.Vector3(slot.approach[0], 0, slot.approach[1]);
    }

    const path = Physics.findPath(
      [actor.group.position.x, actor.group.position.z],
      [goal.x, goal.z],
      { actorRadius: actor.collisionRadius }
    );
    if (!path.ok) {
      if (slot) releaseActorSlot(actor, false);
      return path;
    }
    const points = path.points.slice();
    if (points.length && Math.hypot(
      points[0][0] - actor.group.position.x,
      points[0][1] - actor.group.position.z
    ) < 0.08) points.shift();
    actor.pathHash = path.hash;
    runtime.physicsPathHash = path.hash;
    return {
      ok: true,
      waypoints: points.map(function (point) { return new THREE.Vector3(point[0], 0, point[1]); }),
      slot: slot,
      finalAnchor: slot ? new THREE.Vector3(slot.anchor[0], 0, slot.anchor[1]) : null
    };
  }

  function setActorState(actor, action, targetID) {
    if (!actor || !ACTIONS.has(action)) return;
    const targetActor = runtime.actors.get(targetID);
    if (targetActor && ["talk", "react"].includes(action)) {
      const facing = targetActor.group.position.clone().sub(actor.group.position);
      actor.directionX = facing.x;
      actor.directionZ = facing.z;
      actor.state = action;
      actor.finalState = action;
      actor.targetID = targetID;
      actor.stateClock = 0;
      actor.pathStatus = "stationary_interaction";
      refreshActorStateText(actor);
      return;
    }
    const continuesTowardSameTarget = Boolean(
      targetID && actor.targetID === targetID && actor.claimedSlot &&
      ["sit", "sleep", "eat", "talk"].includes(action)
    );
    if (continuesTowardSameTarget) {
      actor.finalState = action;
      if (!actor.destination) {
        actor.state = action;
        actor.stateClock = 0;
        refreshActorStateText(actor);
      }
      return;
    }
    if (action === "idle" || action === "react" || (!targetID && !["poke"].includes(action))) {
      releaseActorSlot(actor, true);
    }
    actor.stateClock = 0;
    actor.destination = null;
    actor.waypoints = [];
    actor.targetID = null;
    actor.pendingPokeTargetID = null;
    actor.pokeRetries = 0;
    actor.blockedTicks = 0;
    actor.finalState = action;
    if (targetID && ["walk", "approach", "avoid", "sit", "sleep", "eat", "talk", "poke"].includes(action)) {
      const plan = planActorMovement(actor, action, targetID);
      if (!plan.ok) {
        actor.state = "idle";
        actor.finalState = "idle";
        actor.pathStatus = plan.error || "path_rejected";
        refreshActorStateText(actor);
        return;
      }
      actor.waypoints = plan.waypoints;
      actor.destination = actor.waypoints.shift() || null;
      actor.finalAnchor = plan.finalAnchor;
      actor.targetID = targetID;
      actor.finalState = action === "walk" ? "idle" : action;
      actor.pendingPokeTargetID = action === "poke" ? targetID : null;
      actor.pathStatus = actor.destination ? "moving" : "arrived";
      actor.state = action === "avoid" ? "avoid" : action === "approach" ? "approach" : "walk";
      if (!actor.destination) completeActorMovement(actor);
    } else {
      actor.state = action;
      actor.pathStatus = "stationary";
    }
    refreshActorStateText(actor);
  }

  function applyActorPose(actor) {
    const time = actor.frameClock;
    let width = 1.54;
    let height = 1.56;
    let y = 0.82;
    let rotation = 0;

    if (["walk", "approach", "avoid"].includes(actor.state)) {
      y += Math.sin(time * 18) * 0.025;
    } else if (actor.state === "talk") {
      y += Math.sin(time * 7) * 0.018;
    } else if (actor.state === "poke") {
    } else if (actor.state === "react") {
      width = 1.59;
      height = 1.61;
      y += Math.abs(Math.sin(time * 10)) * 0.08;
    } else if (actor.state === "eat") {
      width = 1.48;
      height = 1.42;
      y = 0.72 + Math.sin(time * 9) * 0.018;
    } else if (actor.state === "sit") {
      width = 1.48;
      height = 1.25;
      y = 0.62;
    } else if (actor.state === "sleep") {
      width = 1.43;
      height = 1.36;
      y = 0.66;
      rotation = -0.13;
    } else {
      y += Math.sin(time * 2.4) * 0.016;
    }

    const stageScale = STAGE_ART_ENABLED ? STAGE_ACTOR_SCALE : 1;
    width *= actor.avatarManifest.visual_scale * stageScale;
    height *= actor.avatarManifest.visual_scale * stageScale;
    y *= 1.12 * stageScale;
    setAtlasFrame(actor, actor.state);
    actor.sprite.scale.set(width, height, 1);
    actor.sprite.position.x = actor.visualCrowdOffsetX;
    actor.sprite.position.y = y;
    actor.shadow.position.x = actor.visualCrowdOffsetX;
    actor.halo.position.x = actor.visualCrowdOffsetX;
    actor.sprite.material.rotation = rotation;
    actor.shadow.material.opacity = actor.state === "sleep" ? 0.22 : 0.34;
    actor.halo.material.opacity = runtime.selectedActorID === actor.id ? 0.88 : 0.38;
  }

  function triggerArrivedPoke(actor) {
    const target = runtime.actors.get(actor.pendingPokeTargetID);
    if (!target) {
      actor.pendingPokeTargetID = null;
      return false;
    }
    const distance = actor.group.position.distanceTo(target.group.position);
    if (distance > 0.75) return false;
    actor.pendingPokeTargetID = null;
    actor.pokeRetries = 0;
    target.stateAfterPoke = target.state;
    target.state = "react";
    target.pokeRemaining = 1.25;
    target.stateClock = 0;
    refreshActorStateText(target);
    actor.stateAfterPoke = "idle";
    actor.pokeRemaining = 1.1;
    return true;
  }

  function replanPoke(actor) {
    const targetID = actor.pendingPokeTargetID;
    if (!targetID || actor.pokeRetries >= 3) {
      actor.pendingPokeTargetID = null;
      actor.state = "idle";
      actor.pathStatus = "poke_out_of_range";
      return false;
    }
    actor.pokeRetries += 1;
    const plan = planActorMovement(actor, "poke", targetID);
    if (!plan.ok) return replanPoke(actor);
    actor.waypoints = plan.waypoints;
    actor.destination = actor.waypoints.shift() || null;
    actor.finalAnchor = null;
    actor.state = "walk";
    actor.finalState = "poke";
    actor.pathStatus = actor.destination ? "moving" : "poke_replan";
    return Boolean(actor.destination);
  }

  function completeActorMovement(actor) {
    if (actor.finalAnchor) actor.group.position.copy(actor.finalAnchor);
    if (actor.claimedSlot && actor.claimedSlot.facing) {
      actor.directionX = actor.claimedSlot.facing[0];
      actor.directionZ = actor.claimedSlot.facing[1];
    }
    actor.destination = null;
    actor.waypoints = [];
    actor.state = actor.finalState;
    actor.stateClock = 0;
    actor.pathStatus = "arrived";
    actor.blockedTicks = 0;
    if (actor.pendingPokeTargetID && !triggerArrivedPoke(actor)) replanPoke(actor);
    refreshActorStateText(actor);
  }

  function actorCanOccupy(actor, candidate) {
    for (const other of runtime.actors.values()) {
      if (other.id === actor.id) continue;
      const isPokeTarget = actor.pendingPokeTargetID === other.id;
      const minimum = isPokeTarget ?
        actor.collisionRadius + other.collisionRadius + 0.08 :
        actor.personalSpaceRadius + other.personalSpaceRadius;
      const dx = candidate.x - other.group.position.x;
      const dz = candidate.z - other.group.position.z;
      if (dx * dx + dz * dz < minimum * minimum - 0.0001) return false;
    }
    return true;
  }

  function computeVisualCrowdTargets() {
    const actors = Array.from(runtime.actors.values());
    const targets = new Map(actors.map(function (actor) { return [actor.id, 0]; }));
    const remaining = new Set(actors.map(function (actor) { return actor.id; }));
    while (remaining.size) {
      const firstID = Array.from(remaining).sort()[0];
      const component = [];
      const queue = [runtime.actors.get(firstID)];
      remaining.delete(firstID);
      while (queue.length) {
        const actor = queue.shift();
        component.push(actor);
        for (const otherID of Array.from(remaining).sort()) {
          const other = runtime.actors.get(otherID);
          const dx = actor.group.position.x - other.group.position.x;
          const dz = actor.group.position.z - other.group.position.z;
          if (dx * dx + dz * dz <= VISUAL_CROWD_DISTANCE * VISUAL_CROWD_DISTANCE) {
            remaining.delete(otherID);
            queue.push(other);
          }
        }
      }
      const stationary = component.every(function (actor) {
        return !actor.destination && !["walk", "approach", "avoid", "poke"].includes(actor.state);
      });
      if (component.length < 3 || !stationary) continue;
      component.sort(function (left, right) {
        const deltaX = left.group.position.x - right.group.position.x;
        return Math.abs(deltaX) > 0.0001 ? deltaX : left.id.localeCompare(right.id);
      });
      component.forEach(function (actor, index) {
        const centered = (index - (component.length - 1) * 0.5) * VISUAL_CROWD_LANE;
        targets.set(actor.id, Math.max(-VISUAL_CROWD_MAX, Math.min(VISUAL_CROWD_MAX, centered)));
      });
    }
    return targets;
  }

  function updateVisualCrowdSpacing(delta) {
    const targets = computeVisualCrowdTargets();
    const blend = 1 - Math.pow(0.0004, delta);
    for (const actor of runtime.actors.values()) {
      actor.visualCrowdTargetX = targets.get(actor.id) || 0;
      actor.visualCrowdOffsetX += (actor.visualCrowdTargetX - actor.visualCrowdOffsetX) * blend;
      if (Math.abs(actor.visualCrowdOffsetX) < 0.0001) actor.visualCrowdOffsetX = 0;
    }
  }

  function updateStageOccluders() {
    if (!STAGE_ART_ENABLED) return;
    let deskActive = false;
    let bedActive = false;
    for (const actor of runtime.actors.values()) {
      const slotTarget = actor.claimedSlot ? actor.claimedSlot.targetId : null;
      deskActive = deskActive || actor.targetID === "desk" || slotTarget === "desk";
      bedActive = bedActive || actor.targetID === "bed" || slotTarget === "bed" || actor.state === "sleep";
    }
    if (dom.stageDeskFront) dom.stageDeskFront.classList.toggle("is-active", deskActive);
    if (dom.stageBedBlanket) dom.stageBedBlanket.classList.toggle("is-active", bedActive);
    if (dom.stageTableRim) dom.stageTableRim.classList.add("is-active");
  }

  function updateActors(delta) {
    for (const actor of runtime.actors.values()) {
      actor.frameClock += delta;
      actor.stateClock += delta;
      if (actor.pendingPokeTargetID) {
        const pokeTarget = runtime.actors.get(actor.pendingPokeTargetID);
        if (pokeTarget && actor.group.position.distanceTo(pokeTarget.group.position) <= 0.75) {
          completeActorMovement(actor);
        }
      }
      if (actor.destination) {
        const difference = actor.destination.clone().sub(actor.group.position);
        const remaining = difference.length();
        if (remaining < 0.055) {
          if (actorCanOccupy(actor, actor.destination)) {
            actor.group.position.copy(actor.destination);
            actor.destination = actor.waypoints.shift() || null;
            if (!actor.destination) completeActorMovement(actor);
          } else {
            actor.pathStatus = "waiting_for_actor";
          }
        } else {
          actor.directionX = difference.x;
          actor.directionZ = difference.z;
          const speed = actor.state === "avoid" ? 1.7 : actor.state === "approach" ? 1.52 : 1.82;
          const candidate = actor.group.position.clone().add(
            difference.normalize().multiplyScalar(Math.min(remaining, speed * delta))
          );
          if (actorCanOccupy(actor, candidate)) {
            actor.group.position.copy(candidate);
            actor.pathStatus = "moving";
            actor.blockedTicks = 0;
          } else {
            actor.pathStatus = "waiting_for_actor";
            actor.blockedTicks += 1;
            if (actor.blockedTicks > 18) {
              const direction = difference.normalize();
              const side = actorHash(actor) % 2 === 0 ? 1 : -1;
              const sidestep = actor.group.position.clone().add(
                new THREE.Vector3(-direction.z * side, 0, direction.x * side)
                  .multiplyScalar(speed * delta)
              );
              if (Physics.isWalkablePoint(
                [sidestep.x, sidestep.z], actor.collisionRadius
              ) && actorCanOccupy(actor, sidestep)) {
                actor.group.position.copy(sidestep);
                actor.pathStatus = "yielding";
              }
            }
          }
        }
      }
      if (actor.pokeRemaining > 0) {
        actor.pokeRemaining -= delta;
        if (actor.pokeRemaining <= 0) {
          actor.state = actor.stateAfterPoke;
          actor.stateClock = 0;
          refreshActorStateText(actor);
        }
      }
    }
    updateVisualCrowdSpacing(delta);
    for (const actor of runtime.actors.values()) applyActorPose(actor);
    updateStageOccluders();
  }

  function addTrace(trace, emphasize) {
    if (runtime.traces.has(trace.id)) {
      const existing = runtime.traces.get(trace.id).definition;
      return existing.prop_id === trace.prop_id && existing.label === trace.label;
    }
    const note = new THREE.Mesh(
      new THREE.BoxGeometry(0.58, 0.42, 0.035),
      material(emphasize ? 0xffd982 : 0xf0c9a3, 0.82, 0, emphasize ? 0xffa84d : 0x8c5a35, emphasize ? 1.2 : 0.25)
    );
    const matchingSlots = TRACE_SLOTS.filter(function (entry) { return entry.prop_id === trace.prop_id; });
    const samePropCount = Array.from(runtime.traces.values()).filter(function (entry) {
      return entry.definition.prop_id === trace.prop_id;
    }).length;
    const fallbackSlot = TRACE_SLOTS[runtime.traces.size % TRACE_SLOTS.length];
    const slot = matchingSlots[samePropCount % Math.max(1, matchingSlots.length)] || fallbackSlot;
    note.position.set(slot.position[0], slot.position[1], slot.position[2]);
    note.rotation.z = slot.rotation || 0;
    if (slot.horizontal) note.rotation.x = -Math.PI / 2;
    note.userData.propId = trace.prop_id;
    note.userData.traceId = trace.id;
    note.castShadow = true;
    traceRoot.add(note);
    runtime.traces.set(trace.id, { definition: clone(trace), mesh: note });
    return true;
  }

  function setTimeOfDay(value) {
    const night = ROOM_MESH_ENABLED || value !== "day";
    // 레퍼런스(랜턴 로지) 정합 리그 — 밤은 어두운 게 아니라 웜 라이트 목욕이다.
    if (scene.background) scene.background.set(night ? 0x090b18 : 0xb5c8d0);
    if (scene.fog) scene.fog.color.set(night ? 0x090b18 : 0xb5c8d0);
    hemisphereLight.color.set(night ? 0x6f8fd8 : 0xf2f0e5);
    hemisphereLight.groundColor.set(night ? 0x52321c : 0x8f7565);
    hemisphereLight.intensity = night ? 0.94 : 1.22;
    moonLight.color.set(night ? 0x86aaff : 0xffe4bd);
    moonLight.intensity = night ? 0.62 : 1.28;
    practicalLight.intensity = night ? 3.0 : 0.34;
    windowGlow.intensity = night ? 1.55 : 0.18;
    bedGlow.intensity = night ? 1.48 : 0.16;
    deskGlow.intensity = night ? 1.58 : 0.18;
    if (fireLight) fireLight.intensity = night ? 4.0 : 0.42;
    if (windowSkyMaterial) windowSkyMaterial.uniforms.uNight.value = night ? 1 : 0;
    renderer.toneMappingExposure = night ? 1.82 : 1.0;
    dom.dayNight.textContent = night ? "☾ NIGHT" : "☀ DAY";
    dom.clock.textContent = night ? "TONIGHT · ALL THREE TOGETHER" : "SLOW AFTERNOON · ALL THREE TOGETHER";
    if (runtime.snapshot) runtime.snapshot.time_of_day = night ? "night" : "day";
  }

  function loadSnapshot(snapshot) {
    // A personal asset is visual data, never canonical room truth. Unknown or
    // failed remote IDs retain their requested identifier but use the exact
    // legacy collision contract and atlas so replay/physics/result hashes stay stable.
    installMissingSnapshotAvatarFallbacks(snapshot);
    if (!validateSnapshot(snapshot) || !atlasTexture) throw new Error("invalid RoomSnapshot");
    const next = clone(snapshot);
    disposeChildren(actorRoot);
    disposeChildren(traceRoot);
    runtime.actors.clear();
    runtime.traces.clear();
    runtime.snapshot = next;
    runtime.eventPlaying = false;
    runtime.eventTimeMS = 0;
    runtime.beatIndex = 0;
    runtime.finishSent = false;
    runtime.physicsAccumulator = 0;
    runtime.physicsStep = 0;
    runtime.physicsPathHash = "";
    runtime.slotClaims = Physics.createClaimState();
    runtime.lastResultHash = "";
    runtime.dialogueActor = null;
    runtime.dialogueRemaining = 0;
    dom.dialogue.classList.add("is-hidden");
    dom.traceCard.classList.add("is-hidden");
    next.actors.forEach(createActor);
    next.actors.forEach(function (definition) {
      const actor = runtime.actors.get(definition.id);
      if (definition.state === "sit") setActorState(actor, "sit", "sofa");
      else if (definition.state === "sleep") setActorState(actor, "sleep", "bed");
      else if (definition.state === "eat") setActorState(actor, "eat", "fridge");
    });
    next.traces.forEach(function (trace) { addTrace(trace, false); });
    next.props.forEach(function (definition) {
      const visual = runtime.props.get(definition.id);
      if (visual) visual.userData.roomState = definition.state;
    });
    runtime.selectedActorID = next.actors[0].id;
    runtime.ambientRNG = seeded(next.seed);
    runtime.ambientRemaining = 3.2 + runtime.ambientRNG() * 2.4;
    runtime.ambientStep = 0;
    setTimeOfDay(next.time_of_day);
    updateActorStrip();
    focusOverview();
    publishDebugState();
    return debugState();
  }

  function focusOverview() {
    if (STAGE_ART_ENABLED) {
      stagePanGoal = 0;
      cameraGoal.set(0.0, 1.25, -0.10);
      cameraZoomGoal = 1;
      return;
    }
    cameraGoal.set(0.20, 0.68, 0.08);
    cameraZoomGoal = 1.02;
  }

  function setStagePanGoal(value) {
    stagePanGoal = Math.max(-stagePanLimit, Math.min(stagePanLimit, value));
  }

  function focusActor(actor) {
    if (STAGE_ART_ENABLED) {
      setStagePanGoal(actor.group.position.x);
      return;
    }
    cameraGoal.set(actor.group.position.x, 0.76, actor.group.position.z);
    cameraZoomGoal = 1.26;
  }

  function focusTarget(targetID, actor) {
    const target = targetPosition(targetID, actor);
    if (STAGE_ART_ENABLED) {
      setStagePanGoal(target ? target.x : actor.group.position.x);
      return;
    }
    if (!target) return focusActor(actor);
    cameraGoal.set(target.x, 0.82, target.z);
    cameraZoomGoal = 1.16;
  }

  function focusTrace(position) {
    if (STAGE_ART_ENABLED) {
      setStagePanGoal(position.x);
      return;
    }
    cameraGoal.set(position.x, Math.max(0.82, position.y * 0.45), position.z + 0.16);
    cameraZoomGoal = 1.18;
  }

  function showDialogue(actor, text) {
    if (!text) return;
    runtime.dialogueActor = actor;
    runtime.dialogueRemaining = 2.65;
    dom.dialogueSpeaker.textContent = actor.name;
    dom.dialogueSpeaker.style.color = ACCENTS[actor.accent];
    dom.dialogueLine.textContent = text;
    dom.dialogue.classList.remove("is-hidden");
  }

  function executeBeat(beat) {
    const actor = runtime.actors.get(beat.actor_id);
    if (!actor) return;
    setActorState(actor, beat.action, beat.target_id);
    if (beat.dialogue) showDialogue(actor, beat.dialogue);
    if (["eat", "sit", "sleep"].includes(beat.action) && Physics.getInteractionSlots(beat.target_id).length) {
      focusTarget(beat.target_id, actor);
    } else if (["talk", "react", "poke"].includes(beat.action)) {
      focusActor(actor);
    }
  }

  function applyEventResult() {
    if (!runtime.event || !runtime.snapshot) return false;
    const result = runtime.event.result;
    const trace = { id: result.trace_id, prop_id: result.prop_id, label: result.label };
    if (!addTrace(trace, true)) return false;
    const existingSnapshotTrace = runtime.snapshot.traces.find(function (entry) {
      return entry.id === result.trace_id;
    });
    if (existingSnapshotTrace &&
        (existingSnapshotTrace.prop_id !== result.prop_id || existingSnapshotTrace.label !== result.label)) {
      return false;
    }
    if (!existingSnapshotTrace) runtime.snapshot.traces.push(clone(trace));
    const propDefinition = runtime.snapshot.props.find(function (entry) {
      return entry.id === result.prop_id;
    });
    if (!propDefinition) return false;
    propDefinition.state = result.state;
    const propVisual = runtime.props.get(result.prop_id);
    if (propVisual) propVisual.userData.roomState = result.state;
    dom.traceTitle.textContent = result.label;
    dom.traceCard.classList.remove("is-hidden");
    focusTrace(runtime.traces.get(result.trace_id).mesh.position);
    return true;
  }

  function finishEvent() {
    if (!runtime.event || runtime.finishSent) return;
    runtime.eventPlaying = false;
    runtime.finishSent = true;
    if (!applyEventResult()) {
      runtime.lastResultHash = "";
      dom.perfState.textContent = "result rejected";
      publishDebugState();
      return;
    }
    runtime.lastResultHash = stableHash({
      room_id: runtime.snapshot.room_id,
      event_id: runtime.event.event_id,
      seed: runtime.event.seed,
      beats: runtime.event.beats.map(function (beat) {
        return {
          at_ms: beat.at_ms,
          actor_id: beat.actor_id,
          action: beat.action,
          target_id: beat.target_id || null,
          dialogue: beat.dialogue || null,
          emotion: beat.emotion || null
        };
      }),
      result: {
        trace_id: runtime.event.result.trace_id,
        prop_id: runtime.event.result.prop_id,
        label: runtime.event.result.label,
        state: runtime.event.result.state
      },
      trace_ids: Array.from(runtime.traces.keys()).sort()
    });
    postBridge("replay_finished", {
      room_id: runtime.snapshot.room_id,
      event_id: runtime.event.event_id,
      seed: runtime.event.seed,
      result_hash: runtime.lastResultHash,
      trace_ids: Array.from(runtime.traces.keys()).sort()
    });
    publishDebugState();
  }

  function queueStageEvent(stageEvent) {
    if (!runtime.snapshot || !validateEvent(stageEvent, runtime.snapshot)) return false;
    runtime.event = clone(stageEvent);
    dom.eventTitle.textContent = runtime.event.title;
    dom.eventReason.textContent = runtime.event.cause.summary;
    return true;
  }

  function playStageEvent(stageEvent) {
    if (!queueStageEvent(stageEvent)) throw new Error("invalid StageEvent");
    runtime.eventPlaying = true;
    runtime.eventTimeMS = 0;
    runtime.beatIndex = 0;
    runtime.finishSent = false;
    runtime.lastResultHash = "";
    runtime.dialogueActor = null;
    runtime.dialogueRemaining = 0;
    dom.dialogue.classList.add("is-hidden");
    dom.traceCard.classList.add("is-hidden");
    focusOverview();
    postBridge("replay_started", {
      room_id: runtime.snapshot.room_id,
      event_id: runtime.event.event_id,
      seed: runtime.event.seed
    });
    publishDebugState();
    return debugState();
  }

  function replay() {
    if (!runtime.snapshot || !runtime.event || runtime.eventPlaying || runtime.paused) return false;
    const snapshot = clone(runtime.snapshot);
    const event = clone(runtime.event);
    loadSnapshot(snapshot);
    playStageEvent(event);
    return true;
  }

  function poke(actorID) {
    if (!IDENTIFIER.test(actorID || "") || !runtime.actors.has(actorID) ||
        runtime.paused || runtime.eventPlaying) return false;
    const actor = runtime.actors.get(actorID);
    actor.stateAfterPoke = actor.state === "poke" ? "idle" : actor.state;
    actor.state = "poke";
    actor.pokeRemaining = 1.1;
    actor.stateClock = 0;
    runtime.selectedActorID = actorID;
    refreshActorStateText(actor);
    focusActor(actor);
    postBridge("poke", { actor_id: actorID });
    publishDebugState();
    return true;
  }

  function performAmbient() {
    if (runtime.eventPlaying || runtime.actors.size === 0) return;
    const actors = Array.from(runtime.actors.values());
    const actor = actors[Math.floor(runtime.ambientRNG() * actors.length) % actors.length];
    const targetActor = actors[(actors.indexOf(actor) + 1 + runtime.ambientStep) % actors.length];
    const choices = [
      { action: "sit", targetID: "sofa" },
      { action: "sit", targetID: "desk" },
      { action: "sleep", targetID: "bed" },
      { action: "eat", targetID: "fridge" },
      { action: "walk", targetID: "window" },
      { action: "approach", targetID: targetActor.id },
      { action: "avoid", targetID: targetActor.id },
      { action: "idle", targetID: undefined }
    ];
    const choice = choices[Math.floor(runtime.ambientRNG() * choices.length) % choices.length];
    setActorState(actor, choice.action, choice.targetID);
    runtime.ambientStep += 1;
    runtime.ambientRemaining = 4.2 + runtime.ambientRNG() * 3.8;
  }

  function updateSemantic(delta) {
    if (runtime.eventPlaying && runtime.event) {
      runtime.eventTimeMS += delta * 1000;
      while (runtime.beatIndex < runtime.event.beats.length &&
             runtime.event.beats[runtime.beatIndex].at_ms <= runtime.eventTimeMS) {
        executeBeat(runtime.event.beats[runtime.beatIndex]);
        runtime.beatIndex += 1;
      }
      const lastBeat = runtime.event.beats[runtime.event.beats.length - 1].at_ms;
      if (runtime.beatIndex === runtime.event.beats.length && runtime.eventTimeMS >= lastBeat + 2400) finishEvent();
    } else {
      runtime.ambientRemaining -= delta;
      if (runtime.ambientRemaining <= 0) performAmbient();
    }
    if (runtime.dialogueRemaining > 0) {
      runtime.dialogueRemaining -= delta;
      if (runtime.dialogueRemaining <= 0) {
        dom.dialogue.classList.add("is-hidden");
        runtime.dialogueActor = null;
      }
    }
  }

  function updateDialoguePosition() {
    if (!runtime.dialogueActor || dom.dialogue.classList.contains("is-hidden")) return;
    const projected = runtime.dialogueActor.sprite.getWorldPosition(new THREE.Vector3());
    projected.y = 1.75;
    projected.project(camera);
    const dialogueX = roomMeshAsset.status === "ready" ? -projected.x : projected.x;
    dom.dialogue.style.left = ((dialogueX * 0.5 + 0.5) * dom.canvas.clientWidth) + "px";
    dom.dialogue.style.top = ((-projected.y * 0.5 + 0.5) * dom.canvas.clientHeight) + "px";
  }

  function updateCamera(delta) {
    const blend = 1 - Math.pow(0.001, delta);
    if (STAGE_ART_ENABLED) {
      stagePan += (stagePanGoal - stagePan) * blend;
      propRoot.position.x = stagePan;
      actorRoot.position.x = stagePan;
      traceRoot.position.x = stagePan;
      const pixelsPerWorld = dom.canvas.clientHeight / (STAGE_CAMERA_VERTICAL * 2);
      dom.shell.style.setProperty("--stage-pan-x", (stagePan * pixelsPerWorld).toFixed(2) + "px");
    }
    cameraLook.lerp(cameraGoal, blend);
    camera.zoom += (cameraZoomGoal - camera.zoom) * blend;
    camera.position.copy(cameraLook).add(cameraOffset);
    camera.lookAt(cameraLook);
    camera.updateProjectionMatrix();
  }

  function renderFrame(timestamp) {
    runtime.raf = 0;
    if (runtime.paused) return;
    const delta = runtime.lastFrame === 0 ? 0 : Math.min((timestamp - runtime.lastFrame) / 1000, 0.05);
    runtime.lastFrame = timestamp;
    if (delta > 0) {
      runtime.physicsAccumulator = Math.min(
        runtime.physicsAccumulator + delta,
        FIXED_STEP_SECONDS * MAX_PHYSICS_STEPS_PER_FRAME
      );
      let physicsSteps = 0;
      while (runtime.physicsAccumulator + 0.0000001 >= FIXED_STEP_SECONDS &&
             physicsSteps < MAX_PHYSICS_STEPS_PER_FRAME) {
        updateSemantic(FIXED_STEP_SECONDS);
        updateActors(FIXED_STEP_SECONDS);
        runtime.physicsAccumulator -= FIXED_STEP_SECONDS;
        runtime.physicsStep += 1;
        physicsSteps += 1;
      }
      updateCamera(delta);
      updateDialoguePosition();
      if (roomFlames.length) {
        const seconds = timestamp / 1000;
        roomFlames.forEach(function (flame, index) {
          const flicker = 0.92 + Math.sin(seconds * (6.4 + index * 0.37) + index) * 0.08;
          flame.scale.y = flicker;
          flame.scale.x = 1.0 + Math.sin(seconds * 4.7 + index * 1.9) * 0.035;
        });
        if (fireLight) fireLight.intensity = 3.9 + Math.sin(seconds * 7.2) * 0.32 + Math.sin(seconds * 3.1) * 0.16;
      }
      runtime.frameCount += 1;
      runtime.frameSeconds += delta;
      if (runtime.frameSeconds >= 1) {
        runtime.fps = Math.round(runtime.frameCount / runtime.frameSeconds);
        runtime.frameCount = 0;
        runtime.frameSeconds = 0;
        dom.perfFPS.textContent = runtime.fps + " fps";
        dom.perfCalls.textContent = renderer.info.render.calls + " calls";
        publishDebugState();
      }
    }
    renderer.render(scene, camera);
    runtime.raf = window.requestAnimationFrame(renderFrame);
  }

  function reconcilePause() {
    const shouldPause = runtime.externalPaused || runtime.visibilityPaused;
    if (runtime.paused === shouldPause && (shouldPause || runtime.raf)) return;
    runtime.paused = shouldPause;
    dom.perfState.textContent = shouldPause ? "paused" : "running";
    if (shouldPause) {
      if (runtime.raf) window.cancelAnimationFrame(runtime.raf);
      runtime.raf = 0;
      runtime.lastFrame = 0;
      runtime.physicsAccumulator = 0;
    } else {
      runtime.lastFrame = 0;
      tickOnce(0.03);
      if (!runtime.raf) runtime.raf = window.requestAnimationFrame(renderFrame);
    }
    publishDebugState();
  }

  function setPaused(paused) {
    runtime.externalPaused = Boolean(paused);
    reconcilePause();
    return runtime.paused;
  }

  function resize() {
    if (!renderer || !camera) return;
    const width = Math.max(1, dom.canvas.clientWidth);
    const height = Math.max(1, dom.canvas.clientHeight);
    renderer.setSize(width, height, false);
    const aspect = width / height;
    const vertical = STAGE_ART_ENABLED
      ? STAGE_CAMERA_VERTICAL
      : ROOM_MESH_ENABLED
        ? ROOM_MESH_CAMERA_VERTICAL
        : (aspect < 0.75 ? 7.45 : 5.9);
    if (STAGE_ART_ENABLED) {
      const pixelsPerWorld = height / (STAGE_CAMERA_VERTICAL * 2);
      const horizontalOverflow = Math.max(0, (height - width) * 0.5);
      stagePanLimit = Math.min(STAGE_PAN_LIMIT, horizontalOverflow / pixelsPerWorld);
      setStagePanGoal(stagePanGoal);
      stagePan = Math.max(-stagePanLimit, Math.min(stagePanLimit, stagePan));
    }
    camera.left = -vertical * aspect;
    camera.right = vertical * aspect;
    camera.top = vertical;
    camera.bottom = -vertical;
    camera.updateProjectionMatrix();
  }

  function findTagged(object, key) {
    let current = object;
    while (current) {
      if (current.userData && current.userData[key]) return current.userData[key];
      current = current.parent;
    }
    return null;
  }

  function pointerDown(event) {
    if (!runtime.ready || runtime.paused || runtime.eventPlaying) return;
    const rect = dom.canvas.getBoundingClientRect();
    pointer.x = ((event.clientX - rect.left) / rect.width) * 2 - 1;
    if (roomMeshAsset.status === "ready") pointer.x *= -1;
    pointer.y = -((event.clientY - rect.top) / rect.height) * 2 + 1;
    raycaster.setFromCamera(pointer, camera);
    const roots = [actorRoot, propRoot, traceRoot];
    if (roomVisualRoot) roots.push(roomVisualRoot);
    const hits = raycaster.intersectObjects(roots, true);
    for (const hit of hits) {
      const actorID = findTagged(hit.object, "actorId");
      if (actorID && runtime.actors.has(actorID)) {
        runtime.selectedActorID = actorID;
        const actor = runtime.actors.get(actorID);
        actor.stateAfterPoke = actor.state;
        actor.state = "react";
        actor.pokeRemaining = 0.7;
        refreshActorStateText(actor);
        focusActor(actor);
        postBridge("actor_tap", { actor_id: actorID });
        return;
      }
      const propID = findTagged(hit.object, "propId");
      if (propID && runtime.props.has(propID)) {
        postBridge("prop_tap", { prop_id: propID });
        return;
      }
    }
  }

  function stableHash(value) {
    const text = JSON.stringify(value);
    let hash = 2166136261;
    for (let index = 0; index < text.length; index += 1) {
      hash ^= text.charCodeAt(index);
      hash = Math.imul(hash, 16777619);
    }
    return (hash >>> 0).toString(16).padStart(8, "0");
  }

  function debugState() {
    const state = {
      room_id: runtime.snapshot ? runtime.snapshot.room_id : null,
      event_id: runtime.event ? runtime.event.event_id : null,
      seed: runtime.event ? runtime.event.seed : runtime.snapshot ? runtime.snapshot.seed : null,
      actor_states: Array.from(runtime.actors.values()).map(function (actor) {
        return {
          actor_id: actor.id,
          avatar_asset_id: actor.avatarAssetID,
          state: actor.state,
          x: Number(actor.group.position.x.toFixed(3)),
          z: Number(actor.group.position.z.toFixed(3)),
          slot_id: actor.claimedSlotID,
          path_status: actor.pathStatus
        };
      }).sort(function (left, right) { return left.actor_id.localeCompare(right.actor_id); }),
      visual_crowd_offsets: Array.from(runtime.actors.values()).map(function (actor) {
        return { actor_id: actor.id, x: Number(actor.visualCrowdOffsetX.toFixed(3)) };
      }).sort(function (left, right) { return left.actor_id.localeCompare(right.actor_id); }),
      trace_ids: Array.from(runtime.traces.keys()).sort(),
      event_result_hash: runtime.lastResultHash,
      room_mesh: {
        status: roomMeshAsset.status,
        triangles: roomMeshAsset.triangles,
        materials: roomMeshAsset.materials,
        meshes: roomMeshAsset.meshes
      },
      physics_step: runtime.physicsStep,
      physics_path_hash: runtime.physicsPathHash,
      paused: runtime.paused,
      playing: runtime.eventPlaying,
      beat_index: runtime.beatIndex
    };
    state.state_hash = stableHash({
      room_id: state.room_id,
      event_id: state.event_id,
      seed: state.seed,
      actor_states: state.actor_states,
      trace_ids: state.trace_ids
    });
    state.physics_hash = Physics.stableHash({
      physics_step: state.physics_step,
      actor_states: state.actor_states.map(function (actor) {
        return {
          actor_id: actor.actor_id,
          x: actor.x,
          z: actor.z,
          slot_id: actor.slot_id,
          path_status: actor.path_status
        };
      }),
      slot_claims: runtime.slotClaims
    });
    return state;
  }

  function publishDebugState() {
    const state = debugState();
    dom.shell.dataset.roomReady = runtime.ready ? "true" : "false";
    dom.shell.dataset.roomId = state.room_id || "";
    dom.shell.dataset.eventId = state.event_id || "";
    dom.shell.dataset.seed = state.seed === null ? "" : String(state.seed);
    dom.shell.dataset.paused = String(state.paused);
    dom.shell.dataset.playing = String(state.playing);
    dom.shell.dataset.beatIndex = String(state.beat_index);
    dom.shell.dataset.traceIds = state.trace_ids.join(",");
    dom.shell.dataset.stateHash = state.state_hash;
    dom.shell.dataset.physicsHash = state.physics_hash;
    dom.shell.dataset.actorStates = JSON.stringify(state.actor_states);
    dom.shell.dataset.eventResultHash = runtime.lastResultHash;
  }

  function configureAvatarTexture(texture) {
    texture.magFilter = THREE.NearestFilter;
    texture.minFilter = THREE.NearestFilter;
    texture.generateMipmaps = false;
    texture.encoding = THREE.sRGBEncoding;
    return texture;
  }

  function compactAvatarTexture(texture) {
    const image = texture.image;
    if (!image || !image.width || !image.height || image.width <= 1024) {
      return configureAvatarTexture(texture);
    }
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.round(image.width * 0.25));
    canvas.height = Math.max(1, Math.round(image.height * 0.25));
    const context = canvas.getContext("2d", { alpha: true });
    context.imageSmoothingEnabled = true;
    context.imageSmoothingQuality = "high";
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    texture.dispose();
    return configureAvatarTexture(new THREE.CanvasTexture(canvas));
  }

  function finishBoot() {
    const handlers = window.webkit && window.webkit.messageHandlers;
    const roomNativeHandler = handlers && handlers.hubbleRoom;
    const desktopNativeHandler = handlers && handlers.hubbleScene;
    const nativeHost = Boolean(roomNativeHandler || desktopNativeHandler);
    if (!roomNativeHandler && window.HUBBLE_ROOM_FIXTURES && validateSnapshot(window.HUBBLE_ROOM_FIXTURES.snapshot)) {
      loadSnapshot(window.HUBBLE_ROOM_FIXTURES.snapshot);
      if (!queueStageEvent(window.HUBBLE_ROOM_FIXTURES.stageEvent)) {
        throw new Error("invalid desktop StageEvent fixture");
      }
    }
    renderer.render(scene, camera);
    runtime.ready = true;
    publishDebugState();
    dom.loading.classList.add("is-hidden");
    if (roomNativeHandler && !runtime.readyPosted) {
      runtime.readyPosted = true;
      postBridge("renderer_ready", { schema_version: 1, renderer: "hubble_room_v0" });
    }
    if (!nativeHost && window.HUBBLE_ROOM_FIXTURES && runtime.snapshot && runtime.event) {
      playStageEvent(runtime.event);
    }
    reconcilePause();
  }

  function maybeFinishBoot() {
    if (bootFinished || !stageAssetsReady || !avatarAssetsReady) return;
    bootFinished = true;
    finishBoot();
    // 백그라운드(iframe·패널)에서 부팅해도 첫 프레임은 반드시 존재해야 한다.
    tickOnce(0.03);
  }

  function bootWithAtlas(texture) {
    atlasTexture = configureAvatarTexture(texture);
    avatarSourceTextures.set(LEGACY_AVATAR_ID, atlasTexture);
    const customIDs = avatarRegistry.list().filter(function (avatarAssetID) {
      return avatarAssetID !== LEGACY_AVATAR_ID;
    });
    if (!customIDs.length) {
      finishAvatarAssetBoot();
      return;
    }
    let remaining = customIDs.length;
    let failed = false;
    const loader = new THREE.TextureLoader();
    customIDs.forEach(function (avatarAssetID) {
      const manifest = avatarRegistry.get(avatarAssetID);
      loader.load(
        manifest.atlas_path,
        function (customTexture) {
          if (failed) return;
          avatarSourceTextures.set(avatarAssetID, compactAvatarTexture(customTexture));
          remaining -= 1;
          if (remaining === 0) {
            finishAvatarAssetBoot();
          }
        },
        undefined,
        function () {
          failed = true;
          dom.loading.querySelector("strong").textContent = "The personal character sheet could not be loaded";
          dom.loading.querySelector("span").textContent = manifest.atlas_path;
        }
      );
    });
  }

  function finishAvatarAssetBoot() {
    const config = window.HUBBLE_REMOTE_AVATAR_PACKS;
    if (!config) {
      avatarAssetsReady = true;
      maybeFinishBoot();
      return;
    }
    if (!RemoteAvatar || typeof RemoteAvatar.loadPacks !== "function") {
      const packs = config && Array.isArray(config.packs) ? config.packs : [];
      packs.forEach(function (pack) {
        registerLegacyAvatarAlias(pack && pack.avatar_asset_id);
      });
      dom.shell.dataset.remoteAvatarFallbackCount = String(packs.length);
      avatarAssetsReady = true;
      maybeFinishBoot();
      return;
    }
    RemoteAvatar.loadPacks(config, { Avatar: Avatar }).then(function (results) {
      let fallbackCount = 0;
      results.forEach(function (result) {
        if (!result.ok) {
          fallbackCount += 1;
          registerLegacyAvatarAlias(result.avatar_asset_id);
          return;
        }
        if (avatarRegistry.has(result.avatar_asset_id)) {
          if (result.image && typeof result.image.close === "function") result.image.close();
          return;
        }
        try {
          const texture = configureAvatarTexture(new THREE.Texture(result.image));
          texture.needsUpdate = true;
          avatarRegistry.register(result.manifest);
          avatarSourceTextures.set(result.avatar_asset_id, texture);
        } catch (_) {
          fallbackCount += 1;
          registerLegacyAvatarAlias(result.avatar_asset_id);
          if (result.image && typeof result.image.close === "function") result.image.close();
        }
      });
      dom.shell.dataset.remoteAvatarFallbackCount = String(fallbackCount);
      avatarAssetsReady = true;
      maybeFinishBoot();
    }).catch(function () {
      const packs = config && Array.isArray(config.packs) ? config.packs : [];
      packs.forEach(function (pack) {
        registerLegacyAvatarAlias(pack && pack.avatar_asset_id);
      });
      dom.shell.dataset.remoteAvatarFallbackCount = String(packs.length);
      avatarAssetsReady = true;
      maybeFinishBoot();
    }).finally(function () {
      // Signed URLs are bootstrap capabilities; do not retain them after the
      // verified bytes have either installed or failed closed.
      try { delete window.HUBBLE_REMOTE_AVATAR_PACKS; } catch (_) {
        window.HUBBLE_REMOTE_AVATAR_PACKS = undefined;
      }
    });
  }

  function tickOnce(seconds) {
    if (!renderer || !camera) return false;
    const step = Math.max(0.03, Math.min(Number(seconds) || 0.3, 30));
    updateCamera(step);
    const now = performance.now() / 1000;
    roomFlames.forEach(function (flame, index) {
      flame.scale.y = 0.92 + Math.sin(now * (6.4 + index * 0.37) + index) * 0.08;
    });
    renderer.render(scene, camera);
    return true;
  }

  window.HubbleRoom = Object.freeze({
    tick: tickOnce,
    loadSnapshot: loadSnapshot,
    playStageEvent: playStageEvent,
    setPaused: setPaused,
    replay: replay,
    poke: poke,
    debugState: debugState
  });

  if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hubbleRoom) {
    document.body.classList.add("native-shell");
  }
  dom.replay.addEventListener("click", replay);
  dom.dayNight.addEventListener("click", function () {
    setTimeOfDay(runtime.snapshot && runtime.snapshot.time_of_day === "night" ? "day" : "night");
  });
  dom.canvas.addEventListener("pointerdown", pointerDown, { passive: true });
  document.addEventListener("visibilitychange", function () {
    runtime.visibilityPaused = document.hidden;
    reconcilePause();
  });
  window.addEventListener("resize", resize, { passive: true });
  window.addEventListener("keydown", function (event) {
    if (event.key.toLowerCase() === "d") dom.perfHUD.classList.toggle("is-hidden");
  });
  window.addEventListener("pagehide", function () {
    runtime.externalPaused = true;
    reconcilePause();
    if (roomVisualRoot) {
      scene.remove(roomVisualRoot);
      disposeObjectResources(roomVisualRoot);
      roomVisualRoot = null;
    }
    if (renderer) {
      renderer.dispose();
      if (typeof renderer.forceContextLoss === "function") renderer.forceContextLoss();
    }
  }, { once: true });

  buildRoom();
  loadRoomMesh();
  new THREE.TextureLoader().load(
    "kebi_master_sheet.png",
    bootWithAtlas,
    undefined,
    function () {
      dom.loading.querySelector("strong").textContent = "The Codex pet sprite could not be loaded";
      dom.loading.querySelector("span").textContent = "Check the offline bundle configuration";
    }
  );
})();
