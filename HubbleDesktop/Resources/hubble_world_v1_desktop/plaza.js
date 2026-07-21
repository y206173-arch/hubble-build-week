(function () {
  "use strict";

  if (!window.THREE) throw new Error("Pinned Three.js runtime is unavailable");

  const THREE = window.THREE;
  const canvas = document.getElementById("plaza-canvas");
  const runtimeStatus = document.getElementById("runtime-status");
  const runtimeState = document.getElementById("runtime-state");
  const fpsLabel = document.getElementById("fps-label");
  const callsLabel = document.getElementById("calls-label");
  const overviewButton = document.getElementById("overview-button");
  const placeTitle = document.getElementById("place-title");
  const placeDetail = document.getElementById("place-detail");
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const petPresentation = window.HUBBLE_PET || {};
  const petName = String(petPresentation.name || "Your Codex");
  const actorLabel = document.querySelector('[data-actor-anchor="kebi"]');
  if (actorLabel) actorLabel.textContent = petName.toUpperCase();

  // Must stay aligned with build_hubble_commons_mesh_v1.py. Authoring Blender
  // XY becomes runtime X/-Z; the values below intentionally lock the narrow
  // desktop crop instead of shrinking the complete park into a toy island.
  const referenceLayout = Object.freeze({
    version: "hubble_commons_reference_lock_v2",
    sourceAspect: 1586 / 992,
    landmassBoundsAuthoringXY: [-19.5, 19.5, -9.8, 14.2],
    canalBoundsAuthoringXY: [-21.0, 21.0, -16.5, -9.9],
    worldAnchorsRuntimeXZ: Object.freeze({
      arrivalBridge: [0.0, 12.1],
      socialTerrace: [-9.2, -5.0],
      commonsBoard: [-1.2, -8.2],
      venuePads: [10.4, -4.8],
      betaTruck: [7.8, 3.6]
    }),
    camera: Object.freeze({
      target: [-0.2, 0.5, 0.35],
      offset: [8.8, 25.2, 29.0],
      viewHeight: 27.6
    })
  });

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x4a4a38);
  scene.fog = new THREE.FogExp2(0x87683e, 0.0102);

  const camera = new THREE.OrthographicCamera(-18, 18, 12, -12, 0.1, 160);
  const overviewTarget = new THREE.Vector3().fromArray(referenceLayout.camera.target);
  const cameraTarget = overviewTarget.clone();
  const desiredTarget = overviewTarget.clone();
  const cameraOffset = new THREE.Vector3().fromArray(referenceLayout.camera.offset);
  const desiredPosition = cameraTarget.clone().add(cameraOffset);
  camera.position.copy(desiredPosition);
  camera.lookAt(cameraTarget);

  const renderer = new THREE.WebGLRenderer({
    canvas: canvas,
    // Retina 1.5x rendering already smooths the isometric silhouettes. Keeping
    // MSAA off avoids a second full-resolution multisample buffer for this
    // single-scene desktop renderer and preserves the 400 MiB warm-cycle gate.
    antialias: false,
    alpha: false,
    powerPreference: "high-performance"
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));
  renderer.outputEncoding = THREE.sRGBEncoding;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.4;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;

  const root = new THREE.Group();
  root.name = "HubbleCommonsV0";
  scene.add(root);

  const clock = new THREE.Clock();
  const animated = [];
  const pickables = [];
  const labelAnchors = new Map();
  const places = new Map();
  const pointer = new THREE.Vector2();
  const raycaster = new THREE.Raycaster();
  let frameHandle = 0;
  let paused = false;
  let disposed = false;
  let simTime = 0;
  let desiredZoom = 1;
  let focusedPlace = null;
  let frameCount = 0;
  let fpsWindowStarted = performance.now();
  let environmentGroup = null;
  let truckGroup = null;
  let kebiActor = null;
  let kebiRoute = null;
  const candidateActors = [];
  let plazaDirection = null;
  const missionStrip = document.getElementById("mission-strip");
  const missionStripTitle = document.getElementById("mission-strip-title");
  const missionStripProgress = document.getElementById("mission-strip-progress");
  const requestBoothLabel = document.getElementById("request-booth-label");
  const truckAsset = {
    status: "idle",
    error: null,
    triangles: 0,
    materials: 0,
    drawCalls: 0,
    meshes: 0
  };
  const environmentAsset = {
    status: "idle",
    error: null,
    triangles: 0,
    materials: 0,
    drawCalls: 0,
    meshes: 0,
    meshyDonors: false
  };
  const surfaceAsset = {
    status: "idle",
    error: null,
    textureCount: 0,
    waterLayers: 0
  };
  const surfaceTextures = {};

  function seededRandom(index) {
    const value = Math.sin(index * 91.173 + 17.419) * 43758.5453;
    return value - Math.floor(value);
  }

  function makeNoiseTexture(base, fleck, size, density) {
    const surface = document.createElement("canvas");
    surface.width = surface.height = size || 256;
    const context = surface.getContext("2d");
    context.fillStyle = base;
    context.fillRect(0, 0, surface.width, surface.height);
    const count = Math.floor(surface.width * surface.height * (density || 0.018));
    context.fillStyle = fleck;
    for (let i = 0; i < count; i += 1) {
      const x = seededRandom(i * 2 + 1) * surface.width;
      const y = seededRandom(i * 2 + 2) * surface.height;
      const radius = 0.35 + seededRandom(i * 3 + 9) * 1.15;
      context.globalAlpha = 0.08 + seededRandom(i * 5 + 4) * 0.17;
      context.beginPath();
      context.arc(x, y, radius, 0, Math.PI * 2);
      context.fill();
    }
    context.globalAlpha = 1;
    const texture = new THREE.CanvasTexture(surface);
    texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
    texture.repeat.set(7, 7);
    texture.encoding = THREE.sRGBEncoding;
    texture.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
    return texture;
  }

  const grassTexture = makeNoiseTexture("#526f3d", "#b6c987", 256, 0.027);
  const stoneTexture = makeNoiseTexture("#cabd9d", "#7d725c", 256, 0.012);
  const woodTexture = makeNoiseTexture("#6b492d", "#e0ad69", 256, 0.010);

  const materials = {
    grass: new THREE.MeshStandardMaterial({ map: grassTexture, color: 0x8a9448, roughness: 0.94 }),
    grassDark: new THREE.MeshStandardMaterial({ color: 0x44532c, roughness: 0.98 }),
    path: new THREE.MeshStandardMaterial({ map: stoneTexture, color: 0xdcc79c, roughness: 0.8 }),
    pathEdge: new THREE.MeshStandardMaterial({ color: 0x8f8063, roughness: 0.86 }),
    water: new THREE.MeshPhysicalMaterial({
      color: 0x3f7076,
      roughness: 0.12,
      emissive: 0x1a3438,
      emissiveIntensity: 0.9,
      metalness: 0.04,
      transparent: true,
      opacity: 0.93,
      clearcoat: 0.85,
      clearcoatRoughness: 0.2
    }),
    waterLight: new THREE.MeshBasicMaterial({ color: 0xd8e8d2, transparent: true, opacity: 0.22, depthWrite: false }),
    wood: new THREE.MeshStandardMaterial({ map: woodTexture, color: 0x875832, roughness: 0.7 }),
    darkWood: new THREE.MeshStandardMaterial({ color: 0x302219, roughness: 0.8 }),
    cream: new THREE.MeshStandardMaterial({ color: 0xd9cdb4, roughness: 0.68 }),
    sandstone: new THREE.MeshStandardMaterial({ color: 0xb6a47e, roughness: 0.84 }),
    metal: new THREE.MeshStandardMaterial({ color: 0x3b4844, roughness: 0.48, metalness: 0.52 }),
    solar: new THREE.MeshStandardMaterial({ color: 0x182d3b, roughness: 0.3, metalness: 0.62 }),
    glass: new THREE.MeshPhysicalMaterial({
      color: 0x4f7672,
      roughness: 0.2,
      metalness: 0.04,
      transparent: true,
      opacity: 0.47,
      clearcoat: 0.5,
      side: THREE.DoubleSide
    }),
    leaf: new THREE.MeshStandardMaterial({ color: 0x24482a, roughness: 0.92 }),
    leafWarm: new THREE.MeshStandardMaterial({ color: 0x49683b, roughness: 0.92 }),
    flowerGold: new THREE.MeshStandardMaterial({ color: 0xe0a139, roughness: 0.75 }),
    flowerLavender: new THREE.MeshStandardMaterial({ color: 0x82648f, roughness: 0.75 }),
    lamp: new THREE.MeshStandardMaterial({
      color: 0xffcf77,
      emissive: 0xff9f35,
      emissiveIntensity: 1.6,
      roughness: 0.42
    }),
    venue: new THREE.MeshStandardMaterial({ color: 0xc7b589, roughness: 0.78 }),
    venueInset: new THREE.MeshStandardMaterial({ color: 0x9e8960, roughness: 0.85 }),
    rock: new THREE.MeshStandardMaterial({ color: 0x746f5f, roughness: 0.96 })
  };

  function mesh(geometry, material, parent) {
    const object = new THREE.Mesh(geometry, material);
    object.castShadow = true;
    object.receiveShadow = true;
    (parent || root).add(object);
    return object;
  }

  function box(size, position, material, parent, options) {
    const object = mesh(new THREE.BoxGeometry(size[0], size[1], size[2]), material, parent);
    object.position.set(position[0], position[1], position[2]);
    if (options && options.rotation) object.rotation.set(options.rotation[0], options.rotation[1], options.rotation[2]);
    if (options && options.castShadow === false) object.castShadow = false;
    return object;
  }

  function cylinder(radius, height, position, material, parent, segments) {
    const object = mesh(new THREE.CylinderGeometry(radius, radius, height, segments || 20), material, parent);
    object.position.set(position[0], position[1], position[2]);
    return object;
  }

  function flatCircle(radius, position, scale, material, segments) {
    const object = mesh(new THREE.CircleGeometry(radius, segments || 96), material);
    object.rotation.x = -Math.PI / 2;
    object.position.set(position[0], position[1], position[2]);
    object.scale.set(scale[0], scale[1], 1);
    object.castShadow = false;
    return object;
  }

  function flatRing(inner, outer, position, scale, material, segments) {
    const object = mesh(new THREE.RingGeometry(inner, outer, segments || 128), material);
    object.rotation.x = -Math.PI / 2;
    object.position.set(position[0], position[1], position[2]);
    object.scale.set(scale[0], scale[1], 1);
    object.castShadow = false;
    return object;
  }

  function roundedRectGeometry(width, height, radius) {
    const x = -width / 2;
    const y = -height / 2;
    const shape = new THREE.Shape();
    shape.moveTo(x + radius, y);
    shape.lineTo(x + width - radius, y);
    shape.quadraticCurveTo(x + width, y, x + width, y + radius);
    shape.lineTo(x + width, y + height - radius);
    shape.quadraticCurveTo(x + width, y + height, x + width - radius, y + height);
    shape.lineTo(x + radius, y + height);
    shape.quadraticCurveTo(x, y + height, x, y + height - radius);
    shape.lineTo(x, y + radius);
    shape.quadraticCurveTo(x, y, x + radius, y);
    return new THREE.ShapeGeometry(shape, 8);
  }

  function flatRoundedRect(width, height, radius, position, material, rotationY, parent) {
    const object = mesh(roundedRectGeometry(width, height, radius), material, parent);
    object.rotation.set(-Math.PI / 2, 0, rotationY || 0);
    object.position.set(position[0], position[1], position[2]);
    object.castShadow = false;
    return object;
  }

  function addLighting() {
    scene.add(new THREE.HemisphereLight(0xffc890, 0x2e3a24, 0.46));

    const sun = new THREE.DirectionalLight(0xff8c33, 3.8);
    sun.position.set(-24, 14, 10);
    sun.castShadow = true;
    sun.shadow.mapSize.set(2048, 2048);
    sun.shadow.camera.left = -28;
    sun.shadow.camera.right = 28;
    sun.shadow.camera.top = 24;
    sun.shadow.camera.bottom = -24;
    sun.shadow.camera.near = 1;
    sun.shadow.camera.far = 90;
    sun.shadow.bias = -0.00035;
    scene.add(sun);

    const skyFill = new THREE.DirectionalLight(0x7f9fd8, 0.30);
    skyFill.position.set(14, 14, -18);
    scene.add(skyFill);
  }

  function addGround() {
    const base = mesh(new THREE.PlaneGeometry(80, 70), materials.water);
    base.rotation.x = -Math.PI / 2;
    base.position.y = -0.16;
    base.receiveShadow = true;

    flatCircle(13.4, [0, -0.06, -0.3], [1.42, 1.0], materials.grassDark, 128);
    flatRing(10.7, 12.5, [0, 0.015, -0.3], [1.42, 1.0], materials.path, 160);
    flatRing(8.05, 9.18, [0, 0.04, -0.1], [1.39, 0.96], materials.path, 160);
    flatCircle(8.05, [0, 0.02, -0.1], [1.39, 0.96], materials.grass, 160);

    flatRing(3.55, 4.05, [-1.3, 0.10, 0.25], [1.55, 0.72], materials.pathEdge, 128);
    flatCircle(3.55, [-1.3, 0.12, 0.25], [1.55, 0.72], materials.water, 128);
    flatCircle(2.95, [-1.7, 0.14, 0.05], [1.28, 0.53], materials.waterLight, 96);

    const rippleMaterial = materials.waterLight.clone();
    for (let i = 0; i < 3; i += 1) {
      const ripple = flatRing(0.6 + i * 0.52, 0.64 + i * 0.52, [-1.3, 0.16 + i * 0.003, 0.2], [1.7, 0.7], rippleMaterial.clone(), 64);
      ripple.material.opacity = 0.16;
      animated.push(function (time) {
        const phase = (time * 0.12 + i * 0.31) % 1;
        ripple.scale.set(1.1 + phase * 1.15, 0.52 + phase * 0.54, 1);
        ripple.material.opacity = 0.16 * (1 - phase);
      });
    }

    addBridge();
  }

  function addBridge() {
    const bridge = new THREE.Group();
    bridge.name = "ArrivalBridge";
    bridge.position.set(0.2, 0, 12.7);
    root.add(bridge);

    flatRoundedRect(5.2, 4.8, 0.75, [0.2, 0.02, 13.55], materials.path, 0);
    flatRoundedRect(3.55, 7.3, 0.68, [0.2, 0.08, 10.5], materials.path, 0);
    box([3.75, 0.34, 5.1], [0, 0.22, -1.25], materials.sandstone, bridge);
    box([3.38, 0.16, 5.3], [0, 0.47, -1.25], materials.path, bridge);

    [-1, 1].forEach(function (side) {
      for (let i = 0; i < 5; i += 1) {
        const z = -3.0 + i * 0.9;
        cylinder(0.08, 0.86, [side * 1.73, 0.88, z], materials.metal, bridge, 10);
      }
      box([0.10, 0.10, 4.55], [side * 1.73, 1.30, -1.2], materials.metal, bridge);
    });
  }

  function addParkBuildings() {
    const modules = [
      [-12.5, -10.3, 0.22], [-6.1, -12.2, 0.08], [1.4, -12.8, -0.05],
      [8.5, -11.7, -0.12], [13.5, -8.4, -0.26]
    ];
    modules.forEach(function (entry, index) {
      const group = new THREE.Group();
      group.position.set(entry[0], 0, entry[1]);
      group.rotation.y = entry[2];
      root.add(group);
      box([5.4, 0.26, 2.9], [0, 0.18, 0], materials.sandstone, group);
      box([5.15, 1.45, 2.55], [0, 0.98, 0], materials.glass, group, { castShadow: false });
      [-2.15, -0.75, 0.75, 2.15].forEach(function (x) {
        box([0.12, 1.5, 0.12], [x, 0.98, 1.18], materials.metal, group);
      });
      box([5.75, 0.24, 3.15], [0, 1.80, 0], materials.darkWood, group);
      for (let panel = 0; panel < 5; panel += 1) {
        box([0.92, 0.055, 2.4], [-2.0 + panel, 1.96, 0], materials.solar, group, { castShadow: false });
      }
      const warm = new THREE.PointLight(0xffbd68, 0.55, 7, 2);
      warm.position.set(0, 1.25, 0);
      group.add(warm);
      group.userData.decorative = true;
      if (index === 2) group.scale.setScalar(1.05);
    });
  }

  function addTreesAndGardens() {
    const treePositions = [];
    for (let i = 0; i < 42; i += 1) {
      const angle = (i / 42) * Math.PI * 2 + seededRandom(i + 20) * 0.13;
      const radius = 13.2 + seededRandom(i + 80) * 4.6;
      const x = Math.cos(angle) * radius * 1.38;
      const z = Math.sin(angle) * radius - 0.7;
      if (z > 9.8 && Math.abs(x) < 4.7) continue;
      treePositions.push([x, z, 0.78 + seededRandom(i + 150) * 0.48]);
    }

    const trunkGeometry = new THREE.CylinderGeometry(0.16, 0.22, 1.7, 9);
    const crownGeometry = new THREE.IcosahedronGeometry(0.72, 2);
    const trunks = new THREE.InstancedMesh(trunkGeometry, materials.darkWood, treePositions.length);
    const crowns = new THREE.InstancedMesh(crownGeometry, materials.leaf, treePositions.length);
    const crownWarm = new THREE.InstancedMesh(crownGeometry, materials.leafWarm, treePositions.length);
    const dummy = new THREE.Object3D();
    treePositions.forEach(function (entry, index) {
      const scale = entry[2];
      dummy.position.set(entry[0], 0.85 * scale, entry[1]);
      dummy.scale.set(scale, scale, scale);
      dummy.rotation.y = seededRandom(index + 300) * Math.PI;
      dummy.updateMatrix();
      trunks.setMatrixAt(index, dummy.matrix);

      dummy.position.set(entry[0] - 0.28 * scale, 2.05 * scale, entry[1] + 0.08 * scale);
      dummy.scale.set(1.0 * scale, 1.08 * scale, 1.0 * scale);
      dummy.updateMatrix();
      crowns.setMatrixAt(index, dummy.matrix);

      dummy.position.set(entry[0] + 0.35 * scale, 1.9 * scale, entry[1] - 0.16 * scale);
      dummy.scale.set(0.78 * scale, 0.9 * scale, 0.78 * scale);
      dummy.updateMatrix();
      crownWarm.setMatrixAt(index, dummy.matrix);
    });
    [trunks, crowns, crownWarm].forEach(function (object) {
      object.castShadow = true;
      object.receiveShadow = true;
      root.add(object);
    });

    const shrubPositions = [];
    for (let i = 0; i < 76; i += 1) {
      const ring = i % 2 === 0 ? 9.75 : 12.55;
      const angle = (i / 76) * Math.PI * 4 + seededRandom(i + 360) * 0.16;
      const x = Math.cos(angle) * ring * 1.39;
      const z = Math.sin(angle) * ring * 0.96 - 0.25;
      const nearBridge = z > 8.1 && Math.abs(x) < 4.4;
      const nearTruck = x > 4.6 && x < 10.4 && z > 0.2 && z < 5.6;
      if (!nearBridge && !nearTruck) shrubPositions.push([x, z, 0.42 + seededRandom(i + 460) * 0.24]);
    }
    const shrubGeometry = new THREE.IcosahedronGeometry(0.52, 2);
    const darkShrubs = new THREE.InstancedMesh(shrubGeometry, materials.leaf, shrubPositions.length);
    const warmShrubs = new THREE.InstancedMesh(shrubGeometry, materials.leafWarm, shrubPositions.length);
    shrubPositions.forEach(function (entry, index) {
      const scale = entry[2];
      dummy.position.set(entry[0] - 0.18, 0.34 * scale, entry[1] + 0.08);
      dummy.scale.set(1.12 * scale, 0.72 * scale, 0.92 * scale);
      dummy.rotation.y = seededRandom(index + 560) * Math.PI;
      dummy.updateMatrix();
      darkShrubs.setMatrixAt(index, dummy.matrix);
      dummy.position.set(entry[0] + 0.24, 0.30 * scale, entry[1] - 0.15);
      dummy.scale.set(0.84 * scale, 0.62 * scale, 0.78 * scale);
      dummy.updateMatrix();
      warmShrubs.setMatrixAt(index, dummy.matrix);
    });
    darkShrubs.castShadow = warmShrubs.castShadow = true;
    darkShrubs.receiveShadow = warmShrubs.receiveShadow = true;
    root.add(darkShrubs, warmShrubs);

    const rockPositions = [
      [-15.1, 5.4, 1.0], [-12.6, 7.5, 0.75], [-15.7, -3.4, 0.9],
      [14.9, 6.0, 0.86], [16.2, 2.0, 1.1], [13.8, -7.2, 0.72],
      [-6.4, 11.4, 0.62], [6.7, 10.9, 0.68], [-8.3, -10.4, 0.78]
    ];
    const rockGeometry = new THREE.DodecahedronGeometry(0.62, 0);
    const rocks = new THREE.InstancedMesh(rockGeometry, materials.rock, rockPositions.length);
    rockPositions.forEach(function (entry, index) {
      dummy.position.set(entry[0], 0.38 * entry[2], entry[1]);
      dummy.scale.set(entry[2], entry[2] * 0.62, entry[2] * 0.88);
      dummy.rotation.set(seededRandom(index + 610) * 0.4, seededRandom(index + 620) * Math.PI, seededRandom(index + 630) * 0.25);
      dummy.updateMatrix();
      rocks.setMatrixAt(index, dummy.matrix);
    });
    rocks.castShadow = rocks.receiveShadow = true;
    root.add(rocks);

    const beds = [
      [-11.5, 5.0, 2.8, 0.9], [-13.8, 0.2, 2.0, 1.2], [-9.2, -6.4, 2.5, 0.95],
      [10.5, 6.5, 2.4, 0.9], [14.0, 2.0, 2.2, 1.0], [11.2, -5.7, 2.8, 0.85],
      [-3.5, -9.3, 2.4, 0.7], [5.0, -9.2, 2.5, 0.7]
    ];
    beds.forEach(function (bed, index) {
      flatCircle(1, [bed[0], 0.07, bed[1]], [bed[2], bed[3]], index % 2 ? materials.leafWarm : materials.leaf, 48);
    });

    const flowerCount = 90;
    const flowerGeometry = new THREE.IcosahedronGeometry(0.07, 1);
    const goldFlowers = new THREE.InstancedMesh(flowerGeometry, materials.flowerGold, flowerCount);
    const lavenderFlowers = new THREE.InstancedMesh(flowerGeometry, materials.flowerLavender, flowerCount);
    for (let i = 0; i < flowerCount; i += 1) {
      const bed = beds[i % beds.length];
      const angle = seededRandom(i + 500) * Math.PI * 2;
      const radius = Math.sqrt(seededRandom(i + 700));
      const x = bed[0] + Math.cos(angle) * bed[2] * 0.8 * radius;
      const z = bed[1] + Math.sin(angle) * bed[3] * 0.72 * radius;
      dummy.position.set(x, 0.18 + seededRandom(i + 900) * 0.08, z);
      dummy.scale.setScalar(0.78 + seededRandom(i + 1000) * 0.5);
      dummy.updateMatrix();
      goldFlowers.setMatrixAt(i, dummy.matrix);
      dummy.position.x += 0.11;
      dummy.position.z -= 0.08;
      dummy.updateMatrix();
      lavenderFlowers.setMatrixAt(i, dummy.matrix);
    }
    goldFlowers.castShadow = lavenderFlowers.castShadow = false;
    root.add(goldFlowers, lavenderFlowers);
  }

  function addLamp(x, z, pointLight) {
    const group = new THREE.Group();
    group.position.set(x, 0, z);
    root.add(group);
    cylinder(0.075, 2.4, [0, 1.2, 0], materials.metal, group, 10);
    box([0.48, 0.10, 0.48], [0, 2.38, 0], materials.metal, group);
    box([0.30, 0.42, 0.30], [0, 2.62, 0], materials.lamp, group, { castShadow: false });
    box([0.42, 0.10, 0.42], [0, 2.86, 0], materials.metal, group);
    let light = null;
    if (pointLight) {
      light = new THREE.PointLight(0xffb95a, 0.9, 7, 2);
      light.position.set(0, 2.65, 0);
      group.add(light);
    }
    animated.push(function (time) {
      if (light) light.intensity = 0.88 + Math.sin(time * 1.7 + x) * 0.04;
    });
  }

  function addLamps() {
    [
      [-4.1, 10.0, true], [4.5, 9.8, true], [-10.9, 7.0, false], [10.8, 7.1, false],
      [-14.0, 0.1, true], [14.1, 0.3, true], [-10.4, -7.2, false], [10.5, -7.0, false],
      [-4.4, -9.3, false], [4.7, -9.3, true]
    ].forEach(function (entry) { addLamp(entry[0], entry[1], entry[2]); });
  }

  function addBench(x, z, rotation) {
    const group = new THREE.Group();
    group.position.set(x, 0, z);
    group.rotation.y = rotation;
    root.add(group);
    box([2.15, 0.16, 0.62], [0, 0.55, 0], materials.wood, group);
    box([2.15, 0.84, 0.14], [0, 0.98, -0.26], materials.wood, group);
    [-0.82, 0.82].forEach(function (side) {
      box([0.12, 0.58, 0.12], [side, 0.29, 0], materials.metal, group);
    });
  }

  function addSocialTerrace() {
    const group = new THREE.Group();
    group.name = "SocialTerrace";
    group.position.set(-10.2, 0, 1.4);
    root.add(group);
    flatCircle(3.1, [-10.2, 0.105, 1.4], [1.0, 0.72], materials.path, 72);

    [[-1.3, -0.4], [1.05, 0.7], [0.4, -1.15]].forEach(function (position) {
      cylinder(0.58, 0.12, [position[0], 0.76, position[1]], materials.wood, group, 28);
      cylinder(0.08, 0.7, [position[0], 0.38, position[1]], materials.metal, group, 10);
    });
    addBench(-12.3, 3.8, -0.45);
    addBench(-12.9, -0.7, 1.12);

    markPlace(group, "social-terrace", new THREE.Vector3(0, 2.15, 0), {
      title: "The social terrace is for people and their Codex companions, not transactions.",
      detail: "It stays quiet until a real introduction or shared event gives the gathering a reason."
    });
  }

  function addNoticePavilion() {
    const group = new THREE.Group();
    group.name = "CommonsBoard";
    group.position.set(-1.5, 0, -8.0);
    root.add(group);

    box([5.1, 0.24, 2.5], [0, 0.12, 0], materials.sandstone, group);
    [-2.15, 2.15].forEach(function (x) {
      box([0.20, 2.65, 0.20], [x, 1.42, -0.82], materials.darkWood, group);
      box([0.20, 2.65, 0.20], [x, 1.42, 0.82], materials.darkWood, group);
    });
    box([5.45, 0.30, 2.78], [0, 2.82, 0], materials.wood, group);
    box([3.9, 1.75, 0.18], [0, 1.42, 0.66], materials.darkWood, group);
    box([3.55, 1.42, 0.08], [0, 1.42, 0.77], materials.cream, group, { castShadow: false });

    const noteMaterial = new THREE.MeshStandardMaterial({ color: 0xd8b97b, roughness: 0.85 });
    for (let i = 0; i < 8; i += 1) {
      const note = box([0.47, 0.34, 0.025], [-1.3 + (i % 4) * 0.86, 1.78 - Math.floor(i / 4) * 0.66, 0.82], i % 3 === 0 ? materials.venue : noteMaterial, group, { castShadow: false });
      note.rotation.z = (seededRandom(i + 1300) - 0.5) * 0.1;
    }

    markPlace(group, "notice-board", new THREE.Vector3(0, 3.25, 0), {
      title: "The Commons Board turns a request into something others can discover.",
      detail: "Only the approved mission capsule appears here. Private HOME context stays private."
    });
  }

  function addVenuePads() {
    const group = new THREE.Group();
    group.name = "OpenVenuePads";
    root.add(group);
    const padPositions = [[8.6, -6.4, -0.06], [10.6, -3.5, -0.20], [10.9, -0.3, -0.32]];
    padPositions.forEach(function (entry, index) {
      flatRoundedRect(3.45, 2.35, 0.42, [entry[0], 0.12 + index * 0.002, entry[1]], materials.venue, entry[2], group);
      flatRoundedRect(2.88, 1.78, 0.32, [entry[0], 0.135 + index * 0.002, entry[1]], materials.venueInset, entry[2], group);
    });
    group.position.set(0, 0, 0);
    markPlace(group, "venue-pads", new THREE.Vector3(10.0, 2.2, -3.0), {
      title: "Three open pads keep the beta honest: a small world, not infinite procedural sprawl.",
      detail: "A future local registration can reserve one slot and instantiate an approved venue asset."
    });
  }

  function markPlace(group, id, anchorPosition, copy) {
    const anchor = new THREE.Object3D();
    anchor.position.copy(anchorPosition);
    group.add(anchor);
    labelAnchors.set(id, anchor);
    places.set(id, { group: group, anchor: anchor, copy: copy });
    group.traverse(function (object) {
      if (!object.isMesh || object.userData.decorative) return;
      object.userData.place = id;
      pickables.push(object);
    });
  }

  function collectObjectResources(object) {
    const geometries = new Set();
    const objectMaterials = new Set();
    const textures = new Set();
    object.traverse(function (child) {
      if (child.geometry) geometries.add(child.geometry);
      const list = Array.isArray(child.material) ? child.material : child.material ? [child.material] : [];
      list.forEach(function (material) {
        objectMaterials.add(material);
        Object.keys(material).forEach(function (key) {
          const value = material[key];
          if (value && value.isTexture) textures.add(value);
        });
      });
    });
    return { geometries: geometries, materials: objectMaterials, textures: textures };
  }

  function disposeObjectResources(object) {
    const resources = collectObjectResources(object);
    resources.geometries.forEach(function (geometry) { geometry.dispose(); });
    resources.materials.forEach(function (material) { material.dispose(); });
    resources.textures.forEach(function (texture) { texture.dispose(); });
  }

  function measureObject(object) {
    const objectMaterials = new Set();
    let triangles = 0;
    let drawCalls = 0;
    let meshes = 0;
    object.traverse(function (child) {
      if (!child.isMesh || !child.geometry) return;
      meshes += 1;
      const geometry = child.geometry;
      const primitiveCount = geometry.index
        ? geometry.index.count
        : geometry.attributes.position ? geometry.attributes.position.count : 0;
      triangles += Math.floor(primitiveCount / 3);
      const list = Array.isArray(child.material) ? child.material : child.material ? [child.material] : [];
      list.forEach(function (material) { objectMaterials.add(material); });
      drawCalls += geometry.groups && geometry.groups.length ? geometry.groups.length : Math.max(1, list.length);
    });
    return { triangles: triangles, materials: objectMaterials.size, drawCalls: drawCalls, meshes: meshes };
  }

  function configureSurfaceTexture(texture, repeatX, repeatY, isColor) {
    texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
    texture.repeat.set(repeatX, repeatY);
    texture.anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
    if (isColor) texture.encoding = THREE.sRGBEncoding;
    return texture;
  }

  function ensureAmbientOcclusionUV(geometry) {
    if (!geometry || !geometry.attributes || !geometry.attributes.uv || geometry.attributes.uv2) return;
    geometry.setAttribute("uv2", geometry.attributes.uv);
  }

  function loadSurfaceTexture(path, repeatX, repeatY, isColor) {
    return new Promise(function (resolve, reject) {
      new THREE.TextureLoader().load(
        path,
        function (texture) { resolve(configureSurfaceTexture(texture, repeatX, repeatY, isColor)); },
        undefined,
        reject
      );
    });
  }

  function makeSurfaceMaterial(kind) {
    const textures = surfaceTextures[kind];
    const isWater = kind === "water";
    const material = isWater
      ? new THREE.MeshPhysicalMaterial({
          color: 0x2f7770,
          map: textures.albedo,
          normalMap: textures.normalA,
          aoMap: textures.orm,
          roughnessMap: textures.orm,
          metalnessMap: textures.orm,
          roughness: 0.38,
          metalness: 0.08,
          clearcoat: 0.82,
          clearcoatRoughness: 0.18,
          transparent: true,
          opacity: 0.95
        })
      : new THREE.MeshStandardMaterial({
          // 골든아워 팔레트: 잔디는 웜 올리브, 석회암 길은 노을빛 골드.
          color: kind === "lawn" ? 0x83913f : kind === "foliage" ? 0x5f7034 : 0xeec287,
          map: textures.albedo,
          normalMap: textures.normal,
          aoMap: textures.orm,
          roughnessMap: textures.orm,
          metalnessMap: textures.orm,
          roughness: kind === "lawn" ? 0.96 : kind === "foliage" ? 0.90 : 0.82,
          metalness: 0.0
        });
    material.name = "CommonsPBR-" + kind;
    const normalStrength = isWater ? 0.48 : kind === "foliage" ? 0.58 : 0.72;
    material.normalScale = new THREE.Vector2(normalStrength, normalStrength);
    return material;
  }

  function installSurfaceMaterials(model) {
    const replacedMaterials = new Set();
    const waterMeshes = [];
    const stonePattern = /^(FrontPromenade|ArrivalForecourt|OuterPromenade|LawnStoneEdge|PondCurb|TerraceStonePad|VenuePad.*(?:Slab|Inset)|BetaTruckPad|LampPlinth)/;
    const belongsToCanopy = function (object) {
      let cursor = object;
      while (cursor && cursor !== model) {
        if (/^CanopyTree.*Canopy/.test(cursor.name)) return true;
        cursor = cursor.parent;
      }
      return false;
    };
    model.traverse(function (object) {
      if (!object.isMesh || !object.geometry) return;
      let kind = null;
      if (object.name === "ParkLandmass" || object.name === "CentralLawn") kind = "lawn";
      else if (object.name === "FrontCanal" || object.name === "PondWater") kind = "water";
      // Blender keeps the joined canopy's material slots. GLTFLoader therefore
      // expands that node into child primitives, so inherit the canopy role
      // from an ancestor instead of relying on the leaf mesh name alone.
      else if (belongsToCanopy(object)) kind = "foliage";
      else if (stonePattern.test(object.name)) kind = "limestone";
      if (!kind) return;
      ensureAmbientOcclusionUV(object.geometry);
      const prior = Array.isArray(object.material) ? object.material : [object.material];
      prior.filter(Boolean).forEach(function (material) { replacedMaterials.add(material); });
      object.material = makeSurfaceMaterial(kind);
      if (kind === "water") waterMeshes.push(object);
    });

    waterMeshes.forEach(function (waterMesh, index) {
      const overlay = new THREE.Mesh(waterMesh.geometry, new THREE.MeshPhysicalMaterial({
        name: "CommonsPBR-water-crosswave",
        color: 0x8fcfc8,
        normalMap: surfaceTextures.water.normalB,
        roughness: 0.22,
        metalness: 0.02,
        clearcoat: 0.72,
        clearcoatRoughness: 0.16,
        transparent: true,
        opacity: index === 0 ? 0.12 : 0.17,
        depthWrite: false,
        blending: THREE.AdditiveBlending
      }));
      overlay.name = waterMesh.name + "Crosswave";
      overlay.position.copy(waterMesh.position);
      overlay.rotation.copy(waterMesh.rotation);
      overlay.scale.copy(waterMesh.scale);
      overlay.position.y += 0.012;
      overlay.renderOrder = waterMesh.renderOrder + 1;
      waterMesh.parent.add(overlay);
    });

    replacedMaterials.forEach(function (material) { material.dispose(); });
    surfaceAsset.waterLayers = waterMeshes.length * 2;
    animated.push(function (time) {
      surfaceTextures.water.albedo.offset.set((time * 0.0025) % 1, (time * 0.0016) % 1);
      surfaceTextures.water.normalA.offset.set((time * 0.0060) % 1, (-time * 0.0038) % 1);
      surfaceTextures.water.normalB.offset.set((-time * 0.0042) % 1, (time * 0.0068) % 1);
    });
  }

  function loadSurfaceMaterials(model) {
    surfaceAsset.status = "loading";
    Promise.all([
      loadSurfaceTexture("textures/commons/lawn-albedo.jpg", 4.5, 3.2, true),
      loadSurfaceTexture("textures/commons/lawn-normal.png", 4.5, 3.2, false),
      loadSurfaceTexture("textures/commons/lawn-orm.png", 4.5, 3.2, false),
      loadSurfaceTexture("textures/commons/limestone-albedo.jpg", 6.0, 4.5, true),
      loadSurfaceTexture("textures/commons/limestone-normal.png", 6.0, 4.5, false),
      loadSurfaceTexture("textures/commons/limestone-orm.png", 6.0, 4.5, false),
      loadSurfaceTexture("textures/commons/water-albedo.jpg", 5.0, 4.0, true),
      loadSurfaceTexture("textures/commons/water-normal-a.png", 5.0, 4.0, false),
      loadSurfaceTexture("textures/commons/water-normal-b.png", 6.5, 5.5, false),
      loadSurfaceTexture("textures/commons/water-orm.png", 5.0, 4.0, false),
      loadSurfaceTexture("textures/commons/foliage-albedo.jpg", 2.4, 2.4, true),
      loadSurfaceTexture("textures/commons/foliage-normal.png", 2.4, 2.4, false),
      loadSurfaceTexture("textures/commons/foliage-orm.png", 2.4, 2.4, false)
    ]).then(function (textures) {
      if (disposed) {
        textures.forEach(function (texture) { texture.dispose(); });
        return;
      }
      surfaceTextures.lawn = { albedo: textures[0], normal: textures[1], orm: textures[2] };
      surfaceTextures.limestone = { albedo: textures[3], normal: textures[4], orm: textures[5] };
      surfaceTextures.water = { albedo: textures[6], normalA: textures[7], normalB: textures[8], orm: textures[9] };
      surfaceTextures.foliage = { albedo: textures[10], normal: textures[11], orm: textures[12] };
      installSurfaceMaterials(model);
      surfaceAsset.status = "ready";
      surfaceAsset.error = null;
      surfaceAsset.textureCount = textures.length;
      renderer.compile(scene, camera);
      runtimeStatus.classList.add("is-hidden");
    }).catch(function (error) {
      surfaceAsset.status = "failed";
      surfaceAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
      runtimeStatus.querySelector("strong").textContent = "COMMONS SURFACES COULD NOT OPEN";
      runtimeStatus.querySelector("small").textContent = surfaceAsset.error;
      runtimeState.textContent = "FAILED";
    });
  }

  function markAssetPlace(groups, id, anchor, copy) {
    const available = groups.filter(Boolean);
    if (!available.length || !anchor) throw new Error("Plaza mesh is missing interaction nodes for " + id);
    labelAnchors.set(id, anchor);
    places.set(id, { group: anchor, anchor: anchor, copy: copy });
    available.forEach(function (group) {
      group.traverse(function (object) {
        if (!object.isMesh) return;
        object.userData.place = id;
        pickables.push(object);
      });
    });
  }

  function installEnvironment(model) {
    const identityRoot = model.name === "HubbleCommonsMeshV1"
      ? model
      : model.getObjectByName("HubbleCommonsMeshV1");
    if (!identityRoot) throw new Error("Commons GLB is missing HubbleCommonsMeshV1");

    model.updateMatrixWorld(true);
    const bounds = new THREE.Box3().setFromObject(model);
    const size = bounds.getSize(new THREE.Vector3());
    if (!Number.isFinite(size.x + size.y + size.z) || size.x < 20 || size.z < 18 || size.y < 1 || size.x > 65 || size.z > 55 || size.y > 20) {
      throw new Error("Commons GLB bounds are outside the runtime contract");
    }

    model.traverse(function (object) {
      if (!object.isMesh) return;
      object.castShadow = true;
      object.receiveShadow = true;
      const entries = Array.isArray(object.material) ? object.material : [object.material];
      entries.filter(Boolean).forEach(function (entry) {
        // 골든아워 팔레트: 화면의 지형은 전부 GLB — 여기가 진짜 캔버스다.
        if (entry.name === "Commons Fine Lawn") {
          entry.color.setRGB(0.30, 0.37, 0.11);
        } else if (entry.name === "Commons Parkland") {
          entry.color.setRGB(0.20, 0.28, 0.10);
        } else if (entry.name === "Sunlit Limestone") {
          entry.color.setRGB(0.93, 0.73, 0.46);
        } else if (entry.name === "Warm Limestone") {
          entry.color.setRGB(0.80, 0.60, 0.36);
        } else if (entry.name === "Sunlit Garden Canopy") {
          entry.color.setRGB(0.30, 0.32, 0.07);
        } else if (entry.name === "Golden Olive Canopy") {
          entry.color.setRGB(0.21, 0.27, 0.06);
        } else if (entry.name && entry.name.indexOf("Material_0") === 0) {
          // 도너(파빌리온 등): 벽·목재를 노을빛으로. 어두운 지붕은 레퍼런스도 어둡다.
          entry.color = entry.color || new THREE.Color(1, 1, 1);
          entry.color.setRGB(1.0, 0.85, 0.66);
        } else if (entry.name === "Commons Deep Water") {
          entry.color.setHex(0x1e4f57);
          entry.emissive = entry.emissive || new THREE.Color(0x000000);
          entry.emissive.setHex(0x0a1e22);
          entry.emissiveIntensity = 1.0;
          entry.roughness = 0.18;
        } else if (entry.name === "Commons Water Glint") {
          entry.emissiveIntensity = Math.max(entry.emissiveIntensity || 1, 1.7);
        } else if (entry.name === "Warm Park Lamp") {
          entry.emissiveIntensity = Math.max(entry.emissiveIntensity || 1, 1.5);
        }
      });
      if (object.name.indexOf("PondRipple") === 0) {
        object.material = object.material.clone();
        object.material.transparent = true;
        object.material.opacity = 0.18;
        const phaseSeed = Number(object.name.replace(/\D/g, "")) || 0;
        animated.push(function (time) {
          const pulse = 0.94 + Math.sin(time * 0.6 + phaseSeed * 0.7) * 0.04;
          object.scale.set(pulse, pulse, pulse);
          object.material.opacity = 0.11 + Math.sin(time * 0.8 + phaseSeed) * 0.035;
        });
      }
    });

    root.add(model);
    environmentGroup = model;

    const anchorFor = function (id) {
      return model.getObjectByName("Anchor_" + id.replace(/-/g, "_"));
    };
    markAssetPlace(
      [model.getObjectByName("SocialTerrace")],
      "social-terrace",
      anchorFor("social-terrace"),
      {
        title: "The social terrace is for people and their Codex companions, not transactions.",
        detail: "It stays quiet until a real introduction or shared event gives the gathering a reason."
      }
    );
    markAssetPlace(
      [model.getObjectByName("CommonsBoard")],
      "notice-board",
      anchorFor("notice-board"),
      {
        title: "The Commons Board turns a request into something others can discover.",
        detail: "Only the approved mission capsule appears here. Private HOME context stays private."
      }
    );
    markAssetPlace(
      [
        model.getObjectByName("VenuePadNorthOne"),
        model.getObjectByName("VenuePadNorthTwo"),
        model.getObjectByName("VenuePadEastOne"),
        model.getObjectByName("VenuePadEastTwo")
      ],
      "venue-pads",
      anchorFor("venue-pads"),
      {
        title: "Four authored venue pads keep the beta finite and legible.",
        detail: "A future approved registration reserves one slot and instantiates a reusable venue asset."
      }
    );

    const metrics = measureObject(model);
    environmentAsset.status = "ready";
    environmentAsset.error = null;
    environmentAsset.triangles = metrics.triangles;
    environmentAsset.materials = metrics.materials;
    environmentAsset.drawCalls = metrics.drawCalls;
    environmentAsset.meshes = metrics.meshes;
    environmentAsset.meshyDonors = Boolean(identityRoot.userData && identityRoot.userData.external_donors);
    renderer.compile(scene, camera);
    loadSurfaceMaterials(model);
  }

  function loadEnvironment() {
    environmentAsset.status = "loading";
    if (typeof THREE.GLTFLoader !== "function") {
      environmentAsset.status = "failed";
      environmentAsset.error = "Pinned GLTFLoader is unavailable";
      throw new Error(environmentAsset.error);
    }
    const loader = new THREE.GLTFLoader();
    loader.load(
      "assets/hubble_commons_mesh_v1.glb",
      function (gltf) {
        if (!gltf || !gltf.scene) {
          environmentAsset.status = "failed";
          environmentAsset.error = "Commons GLB has no scene";
          return;
        }
        if (disposed) {
          disposeObjectResources(gltf.scene);
          return;
        }
        try {
          installEnvironment(gltf.scene);
        } catch (error) {
          disposeObjectResources(gltf.scene);
          environmentAsset.status = "failed";
          environmentAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
          runtimeStatus.querySelector("strong").textContent = "COMMONS MESH COULD NOT OPEN";
          runtimeStatus.querySelector("small").textContent = environmentAsset.error;
          runtimeState.textContent = "FAILED";
        }
      },
      undefined,
      function (error) {
        environmentAsset.status = "failed";
        environmentAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
        runtimeStatus.querySelector("strong").textContent = "COMMONS MESH COULD NOT OPEN";
        runtimeStatus.querySelector("small").textContent = environmentAsset.error;
        runtimeState.textContent = "FAILED";
      }
    );
  }

  function installTruck(model) {
    const identityRoot = model.name === "BetaLabFoodTruckV0"
      ? model
      : model.getObjectByName("BetaLabFoodTruckV0");
    if (!identityRoot) throw new Error("Food truck GLB is missing BetaLabFoodTruckV0");

    model.updateMatrixWorld(true);
    const bounds = new THREE.Box3().setFromObject(model);
    const size = bounds.getSize(new THREE.Vector3());
    if (!Number.isFinite(size.x + size.y + size.z) || size.x < 1 || size.y < 1 || size.z < 0.5 || size.x > 20 || size.y > 20 || size.z > 20) {
      throw new Error("Food truck GLB bounds are outside the plaza contract");
    }

    model.traverse(function (object) {
      if (!object.isMesh) return;
      object.castShadow = true;
      object.receiveShadow = true;
    });

    const group = new THREE.Group();
    group.name = "BetaLabFoodTruckPlazaInstance";
    group.position.set(
      referenceLayout.worldAnchorsRuntimeXZ.betaTruck[0],
      0.23,
      referenceLayout.worldAnchorsRuntimeXZ.betaTruck[1]
    );
    group.rotation.y = -0.48;
    group.scale.setScalar(1.10);
    group.add(model);
    root.add(group);
    truckGroup = group;
    group.visible = Boolean(plazaDirection && plazaDirection.booth_visible);

    const warm = new THREE.PointLight(0xffa94f, 1.75, 8, 2);
    warm.position.set(0.5, 2.2, 2.0);
    group.add(warm);

    markPlace(group, "beta-truck", new THREE.Vector3(0.2, 5.25, 0.25), {
      title: "Beta Lab is one reusable venue asset, instantiated from a local registry slot.",
      detail: "The truck can change sign, palette, counter props, and state without generating a new mesh per request."
    });

    const metrics = measureObject(model);
    truckAsset.status = "ready";
    truckAsset.error = null;
    truckAsset.triangles = metrics.triangles;
    truckAsset.materials = metrics.materials;
    truckAsset.drawCalls = metrics.drawCalls;
    truckAsset.meshes = metrics.meshes;
  }

  function loadTruck() {
    truckAsset.status = "loading";
    if (typeof THREE.GLTFLoader !== "function") {
      truckAsset.status = "failed";
      truckAsset.error = "Pinned GLTFLoader is unavailable";
      return;
    }
    const loader = new THREE.GLTFLoader();
    loader.load(
      "assets/beta_lab_food_truck_v0.glb",
      function (gltf) {
        if (!gltf || !gltf.scene) {
          truckAsset.status = "failed";
          truckAsset.error = "Food truck GLB has no scene";
          return;
        }
        if (disposed) {
          disposeObjectResources(gltf.scene);
          return;
        }
        try {
          installTruck(gltf.scene);
        } catch (error) {
          disposeObjectResources(gltf.scene);
          truckAsset.status = "failed";
          truckAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
        }
      },
      undefined,
      function (error) {
        truckAsset.status = "failed";
        truckAsset.error = String(error && error.message ? error.message : error).slice(0, 180);
      }
    );
  }

  function createAtlasActor(options) {
    options = options || {};
    const texture = new THREE.TextureLoader().load(petPresentation.atlasURL || "current-pet.webp", function () {
      texture.needsUpdate = true;
    });
    texture.magFilter = THREE.NearestFilter;
    texture.minFilter = THREE.LinearFilter;
    texture.generateMipmaps = true;
    texture.wrapS = texture.wrapT = THREE.ClampToEdgeWrapping;
    texture.repeat.set(1 / 8, 1 / 11);
    texture.encoding = THREE.sRGBEncoding;

    const sprite = new THREE.Sprite(new THREE.SpriteMaterial({
      map: texture,
      color: options.color || 0xffffff,
      transparent: true,
      alphaTest: 0.035,
      depthWrite: false
    }));
    sprite.scale.set(1.62, 1.82, 1);
    sprite.center.set(0.5, 0.04);
    sprite.renderOrder = 8;

    const actorRoot = new THREE.Group();
    actorRoot.name = options.name || "FounderKebi";
    actorRoot.add(sprite);
    const shadow = new THREE.Mesh(
      new THREE.CircleGeometry(0.47, 28),
      new THREE.MeshBasicMaterial({ color: 0x07100d, transparent: true, opacity: 0.34, depthWrite: false })
    );
    shadow.rotation.x = -Math.PI / 2;
    shadow.position.y = 0.04;
    shadow.scale.y = 0.48;
    actorRoot.add(shadow);

    const presenceRing = new THREE.Mesh(
      new THREE.RingGeometry(0.52, 0.61, 36),
      new THREE.MeshBasicMaterial({ color: 0x68aaff, transparent: true, opacity: 0.58, depthWrite: false })
    );
    presenceRing.rotation.x = -Math.PI / 2;
    presenceRing.position.y = 0.045;
    actorRoot.add(presenceRing);
    root.add(actorRoot);

    return {
      root: actorRoot,
      sprite: sprite,
      texture: texture,
      rowMap: { idle: 0, right: 1, left: 2, down: 7, up: 7 },
      frameCounts: { idle: 6, right: 8, left: 8, down: 6, up: 6 },
      presenceRing: presenceRing,
      height: 1.82
    };
  }

  function updateActorFrame(actor, action, time) {
    const row = actor.rowMap[action] === undefined ? actor.rowMap.idle : actor.rowMap[action];
    const count = actor.frameCounts[action] || actor.frameCounts.idle || 1;
    const frame = reduceMotion ? 0 : Math.floor(time * 9) % count;
    actor.texture.offset.x = frame / 8;
    actor.texture.offset.y = 1 - (row + 1) / 11;
  }

  function addKebi() {
    kebiRoute = new THREE.CatmullRomCurve3([
      new THREE.Vector3(0.2, 0.14, 8.6),
      new THREE.Vector3(-5.3, 0.14, 7.1),
      new THREE.Vector3(-10.2, 0.14, 2.0),
      new THREE.Vector3(-9.2, 0.14, -5.0),
      new THREE.Vector3(-2.6, 0.14, -7.2),
      new THREE.Vector3(5.0, 0.14, -6.8),
      new THREE.Vector3(10.3, 0.14, -3.0),
      new THREE.Vector3(9.0, 0.14, 3.2),
      new THREE.Vector3(4.1, 0.14, 7.2)
    ], true, "centripetal", 0.25);
    kebiActor = createAtlasActor();
    kebiActor.root.position.copy(kebiRoute.getPointAt(0));
    labelAnchors.set("kebi", kebiActor.root);

    animated.push(function (time) {
      const travel = reduceMotion ? 0.06 : (time * 0.021) % 1;
      const point = kebiRoute.getPointAt(travel);
      const tangent = kebiRoute.getTangentAt(travel);
      kebiActor.root.position.set(point.x, 0.14 + Math.sin(time * 8) * 0.014, point.z);
      const direction = reduceMotion
        ? "idle"
        : Math.abs(tangent.x) >= Math.abs(tangent.z)
          ? (tangent.x >= 0 ? "right" : "left")
          : (tangent.z >= 0 ? "down" : "up");
      updateActorFrame(kebiActor, direction, time);
      kebiActor.presenceRing.material.opacity = 0.42 + Math.sin(time * 2.2) * 0.14;
    });
  }

  function addCandidateActors() {
    const starts = [new THREE.Vector3(-15.5, 0.14, 5.8), new THREE.Vector3(15.0, 0.14, 3.8)];
    const arrivals = [new THREE.Vector3(4.2, 0.14, 5.5), new THREE.Vector3(7.0, 0.14, 4.6)];
    [0x9bc7ff, 0xffc6e2].forEach(function (color, index) {
      const actor = createAtlasActor({ name: "DemoCandidate" + index, color: color });
      actor.root.position.copy(starts[index]);
      actor.root.visible = false;
      actor.start = starts[index];
      actor.arrival = arrivals[index];
      actor.progress = 0;
      candidateActors.push(actor);
      labelAnchors.set("candidate-" + index, actor.root);
    });
    animated.push(function (time, delta) {
      candidateActors.forEach(function (actor, index) {
        const visible = Boolean(plazaDirection && plazaDirection.booth_visible);
        actor.root.visible = visible;
        if (!visible) { actor.progress = 0; return; }
        actor.progress = Math.min(1, actor.progress + delta * (0.32 + index * 0.06));
        const eased = 1 - Math.pow(1 - actor.progress, 3);
        actor.root.position.lerpVectors(actor.start, actor.arrival, eased);
        actor.root.position.y = 0.14 + Math.sin(time * 7 + index) * 0.014;
        updateActorFrame(actor, actor.progress < 1 ? (index === 0 ? "right" : "left") : "idle", time);
      });
    });
  }

  function addScene() {
    addLighting();
    addKebi();
    addCandidateActors();
  }

  function applyDirection(direction) {
    if (!direction || direction.contract_version !== 1 || typeof direction.revision !== "string") return false;
    plazaDirection = direction;
    if (truckGroup) truckGroup.visible = Boolean(direction.booth_visible);
    requestBoothLabel.classList.toggle("is-mission-hidden", !direction.booth_visible);
    missionStrip.classList.toggle("is-hidden", !direction.booth_visible);
    missionStripTitle.textContent = direction.mission_title || "Bounded public request";
    missionStripProgress.textContent = direction.result_count + " / " + direction.result_target + " owner-approved matches";
    direction.candidates.slice(0, 2).forEach(function (candidate, index) {
      const label = document.querySelector("[data-actor-anchor='candidate-" + index + "']");
      if (!label) return;
      label.textContent = candidate.name.toUpperCase() + " · " + candidate.status.toUpperCase();
      label.style.opacity = direction.booth_visible ? "1" : "0";
    });
    if (direction.booth_visible) {
      placeTitle.textContent = "Your Codex opened a reusable public request booth.";
      placeDetail.textContent = "Two local demo residents arrived. Every connection still waits for both owners.";
    }
    return true;
  }

  function focusPlace(id) {
    const place = places.get(id);
    if (!place) return false;
    const position = new THREE.Vector3();
    place.group.getWorldPosition(position);
    desiredTarget.set(position.x, Math.max(0.7, position.y + 1.0), position.z);
    desiredZoom = id === "beta-truck" ? 1.56 : id === "notice-board" ? 1.42 : 1.32;
    focusedPlace = id;
    overviewButton.classList.remove("is-hidden");
    placeTitle.textContent = place.copy.title;
    placeDetail.textContent = place.copy.detail;
    return true;
  }

  function showOverview() {
    desiredTarget.copy(overviewTarget);
    desiredZoom = 1;
    focusedPlace = null;
    overviewButton.classList.add("is-hidden");
    placeTitle.textContent = "A calm public place for requests and introductions.";
    placeDetail.textContent = petName + " walks the commons while the native shell keeps every approval and record.";
    return true;
  }

  function updateSize() {
    // 패널/헤드리스에서 뷰포트가 0일 때도 검증 렌더가 가능해야 한다.
    const width = canvas.clientWidth > 2 ? canvas.clientWidth : 1440;
    const height = canvas.clientHeight > 2 ? canvas.clientHeight : 900;
    const aspect = width / height;
    const viewHeight = referenceLayout.camera.viewHeight;
    camera.left = -viewHeight * aspect / 2;
    camera.right = viewHeight * aspect / 2;
    camera.top = viewHeight / 2;
    camera.bottom = -viewHeight / 2;
    camera.updateProjectionMatrix();
    renderer.setSize(width, height, false);
  }

  function updateLabels() {
    const width = canvas.clientWidth;
    const height = canvas.clientHeight;
    document.querySelectorAll("[data-focus]").forEach(function (element) {
      const anchor = labelAnchors.get(element.dataset.focus);
      if (!anchor) {
        element.classList.add("is-behind");
        return;
      }
      const position = new THREE.Vector3();
      anchor.getWorldPosition(position);
      position.project(camera);
      const visible = position.z > -1 && position.z < 1;
      element.style.left = ((position.x * 0.5 + 0.5) * width) + "px";
      element.style.top = ((-position.y * 0.5 + 0.5) * height) + "px";
      element.classList.toggle("is-behind", !visible);
      element.classList.toggle("is-far", Boolean(focusedPlace && focusedPlace !== element.dataset.focus));
    });

    document.querySelectorAll("[data-actor-anchor]").forEach(function (actorLabel) {
      const key = actorLabel.dataset.actorAnchor;
      const actor = key === "kebi" ? kebiActor : candidateActors[Number(key.split("-")[1])];
      if (!actor || !actor.root.visible) return;
      const position = actor.root.position.clone();
      position.y += actor.height + 0.35;
      position.project(camera);
      actorLabel.style.left = ((position.x * 0.5 + 0.5) * width) + "px";
      actorLabel.style.top = ((-position.y * 0.5 + 0.5) * height) + "px";
    });
  }

  function updateCamera(delta) {
    const smoothing = 1 - Math.pow(0.001, Math.min(delta, 0.05));
    cameraTarget.lerp(desiredTarget, smoothing);
    desiredPosition.copy(cameraTarget).add(cameraOffset);
    camera.position.lerp(desiredPosition, smoothing);
    camera.zoom += (desiredZoom - camera.zoom) * smoothing;
    camera.updateProjectionMatrix();
    camera.lookAt(cameraTarget);
  }

  function updatePerf(now) {
    frameCount += 1;
    if (now - fpsWindowStarted < 1000) return;
    fpsLabel.textContent = frameCount + " FPS";
    callsLabel.textContent = renderer.info.render.calls + " CALLS";
    runtimeState.textContent = paused ? "PAUSED" : "RUNNING";
    frameCount = 0;
    fpsWindowStarted = now;
  }

  function renderFrame(now) {
    if (paused || disposed) return;
    const delta = Math.min(clock.getDelta(), 0.05);
    simTime += delta;
    animated.forEach(function (update) { update(simTime, delta); });
    updateCamera(delta);
    updateLabels();
    renderer.render(scene, camera);
    updatePerf(now);
    frameHandle = window.requestAnimationFrame(renderFrame);
  }

  function setPaused(nextPaused) {
    if (disposed) return false;
    const shouldPause = Boolean(nextPaused);
    if (paused === shouldPause) return true;
    paused = shouldPause;
    document.documentElement.dataset.suspended = paused ? "true" : "false";
    runtimeState.textContent = paused ? "PAUSED" : "RUNNING";
    if (paused) {
      window.cancelAnimationFrame(frameHandle);
      frameHandle = 0;
      clock.stop();
    } else {
      clock.start();
      frameHandle = window.requestAnimationFrame(renderFrame);
    }
    return true;
  }

  function disposePlaza() {
    if (disposed) return true;
    disposed = true;
    paused = true;
    window.cancelAnimationFrame(frameHandle);
    frameHandle = 0;
    clock.stop();
    disposeObjectResources(scene);
    if (renderer.renderLists && renderer.renderLists.dispose) renderer.renderLists.dispose();
    renderer.dispose();
    if (renderer.forceContextLoss) renderer.forceContextLoss();
    runtimeState.textContent = "DISPOSED";
    return true;
  }

  function debugState() {
    return {
      scene: "hubble_commons_mesh_v1",
      referenceLayoutVersion: referenceLayout.version,
      referenceSourceAspect: referenceLayout.sourceAspect,
      referenceLandmassBounds: referenceLayout.landmassBoundsAuthoringXY.slice(),
      referenceCanalBounds: referenceLayout.canalBoundsAuthoringXY.slice(),
      referenceWorldAnchors: referenceLayout.worldAnchorsRuntimeXZ,
      overviewCameraTarget: referenceLayout.camera.target.slice(),
      overviewCameraOffset: referenceLayout.camera.offset.slice(),
      overviewViewHeight: referenceLayout.camera.viewHeight,
      paused: paused,
      focusedPlace: focusedPlace,
      meshes: renderer.info.memory.geometries,
      textures: renderer.info.memory.textures,
      drawCalls: renderer.info.render.calls,
      assetReady: truckAsset.status === "ready",
      assetStatus: truckAsset.status,
      assetError: truckAsset.error,
      triangles: truckAsset.triangles,
      materials: truckAsset.materials,
      assetDrawCalls: truckAsset.drawCalls,
      assetMeshes: truckAsset.meshes,
      truckInstalled: Boolean(truckGroup),
      environmentReady: environmentAsset.status === "ready",
      environmentStatus: environmentAsset.status,
      environmentError: environmentAsset.error,
      environmentTriangles: environmentAsset.triangles,
      environmentMaterials: environmentAsset.materials,
      environmentDrawCalls: environmentAsset.drawCalls,
      environmentMeshes: environmentAsset.meshes,
      environmentMeshyDonors: environmentAsset.meshyDonors,
      environmentInstalled: Boolean(environmentGroup),
      surfaceReady: surfaceAsset.status === "ready",
      surfaceStatus: surfaceAsset.status,
      surfaceError: surfaceAsset.error,
      surfaceTextureCount: surfaceAsset.textureCount,
      waterLayers: surfaceAsset.waterLayers,
      placeCount: places.size,
      kebiVisible: Boolean(kebiActor && kebiActor.root.visible),
      kebiPosition: kebiActor ? {
        x: Math.round(kebiActor.root.position.x * 1000) / 1000,
        z: Math.round(kebiActor.root.position.z * 1000) / 1000
      } : null,
      directionRevision: plazaDirection ? plazaDirection.revision : null,
      boothVisible: Boolean(plazaDirection && plazaDirection.booth_visible),
      candidateCount: candidateActors.filter(function (actor) { return actor.root.visible; }).length,
      remoteRequests: 0,
      codeRendered: true
    };
  }

  document.querySelectorAll("[data-focus]").forEach(function (button) {
    button.addEventListener("click", function () { focusPlace(button.dataset.focus); });
  });
  overviewButton.addEventListener("click", showOverview);

  canvas.addEventListener("pointermove", function (event) {
    const rect = canvas.getBoundingClientRect();
    pointer.x = ((event.clientX - rect.left) / rect.width) * 2 - 1;
    pointer.y = -((event.clientY - rect.top) / rect.height) * 2 + 1;
    raycaster.setFromCamera(pointer, camera);
    const hit = raycaster.intersectObjects(pickables, false)[0];
    canvas.style.cursor = hit ? "pointer" : "default";
  });

  canvas.addEventListener("pointerdown", function (event) {
    const rect = canvas.getBoundingClientRect();
    pointer.x = ((event.clientX - rect.left) / rect.width) * 2 - 1;
    pointer.y = -((event.clientY - rect.top) / rect.height) * 2 + 1;
    raycaster.setFromCamera(pointer, camera);
    const hit = raycaster.intersectObjects(pickables, false)[0];
    if (hit && hit.object.userData.place) focusPlace(hit.object.userData.place);
  });

  window.addEventListener("resize", updateSize);
  window.addEventListener("hubble-suspend", function () { setPaused(true); });
  window.addEventListener("pagehide", disposePlaza, { once: true });
  document.addEventListener("visibilitychange", function () { setPaused(document.hidden); });

  function tickPlaza(seconds) {
    if (disposed) return false;
    document.documentElement.dataset.suspended = "false";
    updateSize();
    const step = 1 / 30;
    const total = Math.max(0.033, Math.min(Number(seconds) || 1, 90));
    for (let t = 0; t < total; t += step) {
      simTime += step;
      animated.forEach(function (update) { update(simTime, step); });
      updateCamera(step);
    }
    updateLabels();
    renderer.render(scene, camera);
    return true;
  }

  window.__plazaDebug = {
    scene: scene,
    renderer: renderer,
    materials: materials,
    env: function () { return environmentGroup; }
  };

  window.HubblePlaza = Object.freeze({
    tick: tickPlaza,
    setPaused: setPaused,
    focus: focusPlace,
    overview: showOverview,
    applyDirection: applyDirection,
    debugState: debugState,
    dispose: disposePlaza
  });

  try {
    addScene();
    loadEnvironment();
    loadTruck();
    showOverview();
    updateSize();
    renderer.compile(scene, camera);
    renderer.render(scene, camera);
    updateLabels();
    runtimeState.textContent = "RUNNING";
    frameHandle = window.requestAnimationFrame(renderFrame);
    const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hubbleScene;
    if (handler && typeof handler.postMessage === "function") {
      handler.postMessage({ type: "plaza_runtime_ready", payload: { contract_version: 1 } });
    }
  } catch (error) {
    runtimeStatus.querySelector("strong").textContent = "COMMONS COULD NOT OPEN";
    runtimeStatus.querySelector("small").textContent = String(error && error.message ? error.message : error);
    runtimeState.textContent = "FAILED";
    throw error;
  }
})();
