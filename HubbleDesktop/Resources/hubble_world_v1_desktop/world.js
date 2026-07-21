(function () {
  "use strict";

  if (!window.THREE) throw new Error("Pinned Three.js must load before Night Bazaar");

  const canvas = document.getElementById("world-canvas");
  const statusCard = document.getElementById("world-status");
  const overviewButton = document.getElementById("overview-button");
  const storyTitle = document.getElementById("story-title");
  const storyDetail = document.getElementById("story-detail");
  const fpsLabel = document.getElementById("perf-fps");
  const callsLabel = document.getElementById("perf-calls");
  const stateLabel = document.getElementById("perf-state");
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const petPresentation = window.HUBBLE_PET || {};
  const petName = String(petPresentation.name || "Your Codex");

  // Fidelity Spike V0 deliberately proves one readable promise: native Mission
  // truth can direct one owner-selected Codex pet through one legible place. The renderer performs
  // that direction but never approves, executes, or creates a Receipt.
  const FIDELITY_SPIKE_V0 = Object.freeze({
    enabled: true,
    visibleVenueIDs: Object.freeze(["beta-truck"]),
    closedSilhouetteVenueID: "beta-shop",
    includeAmbientNPCs: false
  });

  const renderer = new THREE.WebGLRenderer({
    canvas: canvas,
    antialias: true,
    alpha: false,
    powerPreference: "high-performance"
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.35));
  renderer.outputEncoding = THREE.sRGBEncoding;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.16;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x040b17);
  scene.fog = new THREE.FogExp2(0x07101c, 0.022);

  const camera = new THREE.OrthographicCamera(-10, 10, 10, -10, 0.1, 120);
  const overviewTarget = FIDELITY_SPIKE_V0.enabled
    ? new THREE.Vector3(-3.45, 1.25, 0.1)
    : new THREE.Vector3(0, 1.25, -0.3);
  const cameraTarget = overviewTarget.clone();
  const desiredTarget = overviewTarget.clone();
  const cameraOffset = new THREE.Vector3(18.5, 17.2, 23.5);
  const desiredPosition = overviewTarget.clone().add(cameraOffset);
  camera.position.copy(desiredPosition);
  camera.lookAt(cameraTarget);

  const root = new THREE.Group();
  root.name = "NightBazaar";
  scene.add(root);

  const clock = new THREE.Clock();
  const raycaster = new THREE.Raycaster();
  const pointer = new THREE.Vector2();
  const pickables = [];
  const animated = [];
  const labelAnchors = new Map();
  const venues = new Map();
  let desiredZoom = 1;
  let paused = false;
  let frameHandle = 0;
  let focusedVenue = null;
  let frameCount = 0;
  let fpsWindowStarted = performance.now();
  let disposed = false;
  let simTime = 0;
  let boardGroup = null;
  let blueRouteGroup = null;
  let missionRouteCurve = null;
  let betaTruckFallbackGroup = null;
  let betaTruckHeroGroup = null;
  let worldDirectionToken = 0;
  const worldDirectionState = {
    revision: null,
    stage: "booting",
    runID: null,
    venueID: null,
    status: "waiting_native",
    completed: false
  };

  const FOOD_TRUCK_HERO_URL = "assets/beta_lab_food_truck_v0.glb";
  const foodTruckAsset = {
    id: "beta_lab_food_truck_v0",
    status: "pending",
    error: null,
    triangles: 0,
    materials: 0,
    drawCalls: 0,
    meshes: 0
  };

  const palette = Object.freeze({
    night: 0x07101c,
    midnight: 0x0d1b2b,
    deepBlue: 0x162c4b,
    navyPaint: 0x1b3152,
    sandstone: 0x9c7857,
    sandstoneLight: 0xc4a176,
    brick: 0x604131,
    copper: 0xa7653e,
    wood: 0x5c3b27,
    darkWood: 0x302217,
    stone: 0x4a5056,
    cobble: 0x30363d,
    warm: 0xffbd68,
    cream: 0xf0dfba,
    cobalt: 0x3a7fff,
    violet: 0x8c5ca0,
    green: 0x4f7751,
    leaf: 0x3d6846,
    water: 0x09243d
  });

  function seededNoise(seed) {
    let value = seed >>> 0;
    return function () {
      value += 0x6d2b79f5;
      let t = value;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function makePatternTexture(kind, base, accent, seed) {
    const surface = document.createElement("canvas");
    surface.width = 256;
    surface.height = 256;
    const context = surface.getContext("2d");
    const random = seededNoise(seed || 17);
    context.fillStyle = base;
    context.fillRect(0, 0, 256, 256);

    if (kind === "cobble") {
      for (let y = -12; y < 268; y += 25) {
        const offset = ((y / 25) & 1) ? 19 : 0;
        for (let x = -36; x < 280; x += 38) {
          const shade = 34 + Math.floor(random() * 18);
          context.fillStyle = "rgb(" + shade + "," + (shade + 4) + "," + (shade + 8) + ")";
          context.strokeStyle = "rgba(8,12,16,.75)";
          context.lineWidth = 3;
          context.beginPath();
          context.roundRect(x + offset + 2, y + 2, 34, 20, 4);
          context.fill();
          context.stroke();
          context.fillStyle = "rgba(255,255,255,.025)";
          context.fillRect(x + offset + 6, y + 5, 22, 2);
        }
      }
    } else if (kind === "brick") {
      for (let y = 0; y < 256; y += 28) {
        const offset = ((y / 28) & 1) ? 28 : 0;
        for (let x = -56; x < 280; x += 56) {
          const light = Math.floor(random() * 14);
          context.fillStyle = accent;
          context.globalAlpha = 0.15 + light / 100;
          context.fillRect(x + offset + 2, y + 2, 52, 24);
          context.globalAlpha = 1;
          context.strokeStyle = "rgba(18,13,10,.38)";
          context.lineWidth = 2;
          context.strokeRect(x + offset + 1, y + 1, 54, 26);
        }
      }
    } else if (kind === "wood") {
      for (let x = 0; x < 256; x += 32) {
        context.fillStyle = x % 64 === 0 ? "rgba(255,255,255,.035)" : "rgba(0,0,0,.06)";
        context.fillRect(x, 0, 30, 256);
        context.strokeStyle = "rgba(12,8,4,.32)";
        context.strokeRect(x, -1, 31, 258);
        for (let y = 12; y < 256; y += 46) {
          context.fillStyle = "rgba(0,0,0,.10)";
          context.beginPath();
          context.ellipse(x + 12 + random() * 7, y + random() * 9, 7, 2.5, 0, 0, Math.PI * 2);
          context.fill();
        }
      }
    } else if (kind === "roof") {
      for (let y = 0; y < 256; y += 24) {
        context.fillStyle = y % 48 === 0 ? "rgba(255,255,255,.045)" : "rgba(0,0,0,.08)";
        context.fillRect(0, y, 256, 21);
        context.fillStyle = "rgba(0,0,0,.22)";
        context.fillRect(0, y + 21, 256, 3);
      }
    }

    for (let i = 0; i < 900; i += 1) {
      const alpha = 0.02 + random() * 0.045;
      context.fillStyle = random() > 0.48 ? "rgba(255,255,255," + alpha + ")" : "rgba(0,0,0," + alpha + ")";
      const size = random() > 0.9 ? 2 : 1;
      context.fillRect(random() * 256, random() * 256, size, size);
    }

    const texture = new THREE.CanvasTexture(surface);
    texture.wrapS = texture.wrapT = THREE.RepeatWrapping;
    texture.encoding = THREE.sRGBEncoding;
    texture.anisotropy = Math.min(4, renderer.capabilities.getMaxAnisotropy());
    return texture;
  }

  function canvasMaterial(kind, base, accent, seed, repeatX, repeatY, extra) {
    const texture = makePatternTexture(kind, base, accent, seed);
    texture.repeat.set(repeatX || 1, repeatY || 1);
    return new THREE.MeshStandardMaterial(Object.assign({
      map: texture,
      color: 0xffffff,
      roughness: 0.88,
      metalness: 0.02
    }, extra || {}));
  }

  const materials = {
    cobble: canvasMaterial("cobble", "#30363c", "#4c5359", 11, 8, 7),
    paleCobble: canvasMaterial("cobble", "#53575b", "#777b78", 31, 5, 4),
    sandstone: canvasMaterial("brick", "#957153", "#d2a777", 7, 3, 3),
    sandstoneLight: canvasMaterial("brick", "#b99369", "#ead1a1", 13, 3, 3),
    brick: canvasMaterial("brick", "#5b3e32", "#a76a4b", 19, 3, 3),
    darkBrick: canvasMaterial("brick", "#282a2e", "#565a61", 23, 3, 3),
    wood: canvasMaterial("wood", "#593923", "#9d6a42", 17, 2, 2),
    darkWood: canvasMaterial("wood", "#2e2017", "#60402a", 29, 2, 2),
    navyWood: canvasMaterial("wood", "#172b48", "#3b5e8a", 37, 2, 2),
    roof: canvasMaterial("roof", "#172437", "#30445f", 41, 3, 3),
    cream: new THREE.MeshStandardMaterial({ color: palette.cream, roughness: 0.83 }),
    stone: new THREE.MeshStandardMaterial({ color: palette.stone, roughness: 0.9 }),
    darkStone: new THREE.MeshStandardMaterial({ color: 0x20262c, roughness: 0.92 }),
    navy: new THREE.MeshStandardMaterial({ color: palette.navyPaint, roughness: 0.78 }),
    bluePaint: new THREE.MeshStandardMaterial({ color: 0x2a4772, roughness: 0.76 }),
    copper: new THREE.MeshStandardMaterial({ color: palette.copper, roughness: 0.48, metalness: 0.23 }),
    warmWindow: new THREE.MeshBasicMaterial({ color: 0xf0a14c, toneMapped: false }),
    coolWindow: new THREE.MeshBasicMaterial({ color: 0x3d70b9, toneMapped: false }),
    blackGlass: new THREE.MeshStandardMaterial({ color: 0x07101b, roughness: 0.22, metalness: 0.12 }),
    leaf: new THREE.MeshStandardMaterial({ color: palette.leaf, roughness: 0.92 }),
    leafLight: new THREE.MeshStandardMaterial({ color: 0x5d8758, roughness: 0.92 }),
    soil: new THREE.MeshStandardMaterial({ color: 0x2b1b12, roughness: 1 }),
    water: new THREE.MeshStandardMaterial({ color: palette.water, emissive: 0x041729, emissiveIntensity: 0.7, roughness: 0.18, metalness: 0.18 })
  };

  function box(parent, size, position, material, options) {
    const geometry = new THREE.BoxGeometry(size[0], size[1], size[2]);
    const mesh = new THREE.Mesh(geometry, material);
    mesh.position.set(position[0], position[1], position[2]);
    const config = options || {};
    if (config.rotation) mesh.rotation.set(config.rotation[0], config.rotation[1], config.rotation[2]);
    mesh.castShadow = config.castShadow !== false;
    mesh.receiveShadow = config.receiveShadow !== false;
    if (config.name) mesh.name = config.name;
    parent.add(mesh);
    return mesh;
  }

  function cylinder(parent, radius, height, position, material, options) {
    const config = options || {};
    const geometry = new THREE.CylinderGeometry(radius, config.radiusBottom || radius, height, config.segments || 12);
    const mesh = new THREE.Mesh(geometry, material);
    mesh.position.set(position[0], position[1], position[2]);
    if (config.rotation) mesh.rotation.set(config.rotation[0], config.rotation[1], config.rotation[2]);
    mesh.castShadow = config.castShadow !== false;
    mesh.receiveShadow = config.receiveShadow !== false;
    parent.add(mesh);
    return mesh;
  }

  function addOutline(mesh, color, opacity) {
    const edges = new THREE.LineSegments(
      new THREE.EdgesGeometry(mesh.geometry, 30),
      new THREE.LineBasicMaterial({ color: color || 0x10161d, transparent: true, opacity: opacity === undefined ? 0.42 : opacity })
    );
    edges.renderOrder = 2;
    mesh.add(edges);
    return edges;
  }

  function makeTextTexture(text, foreground, background, subtitle) {
    const surface = document.createElement("canvas");
    surface.width = 512;
    surface.height = 192;
    const context = surface.getContext("2d");
    context.fillStyle = background || "#0b1725";
    context.fillRect(0, 0, surface.width, surface.height);
    context.strokeStyle = "rgba(236,205,150,.68)";
    context.lineWidth = 12;
    context.strokeRect(8, 8, surface.width - 16, surface.height - 16);
    context.fillStyle = foreground || "#f6e3b8";
    context.font = "800 58px -apple-system, BlinkMacSystemFont, sans-serif";
    context.textAlign = "center";
    context.textBaseline = "middle";
    context.fillText(text, surface.width / 2, subtitle ? 78 : 96);
    if (subtitle) {
      context.fillStyle = "rgba(224,231,238,.66)";
      context.font = "700 25px -apple-system, BlinkMacSystemFont, sans-serif";
      context.fillText(subtitle, surface.width / 2, 139);
    }
    const texture = new THREE.CanvasTexture(surface);
    texture.encoding = THREE.sRGBEncoding;
    texture.anisotropy = Math.min(4, renderer.capabilities.getMaxAnisotropy());
    return texture;
  }

  function sign(parent, text, size, position, options) {
    const config = options || {};
    const texture = makeTextTexture(text, config.foreground, config.background, config.subtitle);
    // emissiveMap = 같은 텍스처: 글자·테두리만 빛나고 배경 판은 어둡게 남는다(면 전체 발광 금지).
    const material = new THREE.MeshStandardMaterial({
      map: texture,
      color: 0xffffff,
      emissive: new THREE.Color(0xfff1d6),
      emissiveMap: texture,
      emissiveIntensity: Math.min(1.6, (config.emissiveIntensity === undefined ? 0.6 : config.emissiveIntensity) * 1.5),
      roughness: 0.56
    });
    const mesh = box(parent, [size[0], size[1], 0.16], position, material, { castShadow: true });
    if (config.rotationY) mesh.rotation.y = config.rotationY;
    addOutline(mesh, config.edge || 0xd8b36d, 0.72);
    // 큰 간판만 헤일로: 발광면 + 주변 산란까지 있어야 "켜진 간판"으로 읽힌다.
    if (config.halo !== false && size[0] >= 2) {
      glowSprite(parent, [position[0], position[1], position[2] + 0.42], size[0] * 1.1, config.haloTexture || warmGlowTexture, 0.12);
    }
    return mesh;
  }

  function makeGlowTexture(color) {
    const surface = document.createElement("canvas");
    surface.width = surface.height = 128;
    const context = surface.getContext("2d");
    const gradient = context.createRadialGradient(64, 64, 1, 64, 64, 62);
    gradient.addColorStop(0, "rgba(" + color + ",.9)");
    gradient.addColorStop(0.17, "rgba(" + color + ",.42)");
    gradient.addColorStop(1, "rgba(" + color + ",0)");
    context.fillStyle = gradient;
    context.fillRect(0, 0, 128, 128);
    return new THREE.CanvasTexture(surface);
  }

  const warmGlowTexture = makeGlowTexture("255,180,83");
  const blueGlowTexture = makeGlowTexture("47,118,255");
  const violetGlowTexture = makeGlowTexture("182,128,255");
  const steamTexture = makeGlowTexture("226,220,212");

  function glowSprite(parent, position, scale, texture, opacity) {
    const material = new THREE.SpriteMaterial({
      map: texture,
      color: 0xffffff,
      transparent: true,
      opacity: opacity === undefined ? 0.72 : opacity,
      blending: THREE.AdditiveBlending,
      depthWrite: false
    });
    const sprite = new THREE.Sprite(material);
    sprite.position.set(position[0], position[1], position[2]);
    sprite.scale.set(scale, scale, 1);
    parent.add(sprite);
    return sprite;
  }

  // 바닥 빛 웅덩이: 광원 아래 지면에 깔리는 additive 데칼. 젖은 밤거리의 절반은 이게 만든다.
  function groundPool(parent, x, z, scale, opacity, texture) {
    const material = new THREE.MeshBasicMaterial({
      map: texture || warmGlowTexture,
      transparent: true,
      opacity: opacity === undefined ? 0.32 : opacity,
      blending: THREE.AdditiveBlending,
      depthWrite: false
    });
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), material);
    mesh.rotation.x = -Math.PI / 2;
    mesh.position.set(x, 0.075, z);
    mesh.scale.set(scale, scale * 0.82, 1);
    mesh.renderOrder = 3;
    parent.add(mesh);
    return mesh;
  }

  function lantern(parent, x, y, z, height, pointLight) {
    const group = new THREE.Group();
    group.position.set(x, y, z);
    parent.add(group);
    cylinder(group, 0.075, height, [0, height / 2, 0], materials.darkStone, { segments: 8 });
    box(group, [0.48, 0.12, 0.48], [0, height + 0.05, 0], materials.darkStone);
    box(group, [0.34, 0.47, 0.34], [0, height + 0.33, 0], materials.warmWindow);
    box(group, [0.46, 0.10, 0.46], [0, height + 0.61, 0], materials.darkStone);
    const glow = glowSprite(group, [0, height + 0.35, 0], 2.1, warmGlowTexture, 0.66);
    const pool = groundPool(group, 0, 0, height * 1.6, 0.30);
    let light = null;
    if (pointLight) {
      light = new THREE.PointLight(0xffa94f, 1.7, 8.5, 2.1);
      light.position.set(0, height + 0.38, 0);
      group.add(light);
    }
    animated.push(function (time) {
      const flicker = Math.sin(time * 2.3 + x) * 0.06 + Math.sin(time * 6.1 + z) * 0.025;
      glow.material.opacity = 0.58 + flicker;
      pool.material.opacity = 0.30 + flicker * 0.55;
      if (light) light.intensity = 1.7 + flicker * 2.2;
    });
    return group;
  }

  function planter(parent, x, z, scale, material) {
    const group = new THREE.Group();
    group.position.set(x, 0, z);
    parent.add(group);
    box(group, [1.25 * scale, 0.48 * scale, 0.66 * scale], [0, 0.24 * scale, 0], material || materials.wood);
    box(group, [1.08 * scale, 0.10 * scale, 0.52 * scale], [0, 0.48 * scale, 0], materials.soil, { castShadow: false });
    const positions = [-0.34, 0, 0.34];
    positions.forEach(function (offset, index) {
      const leaf = new THREE.Mesh(
        new THREE.IcosahedronGeometry((0.27 + index * 0.025) * scale, 1),
        index === 1 ? materials.leafLight : materials.leaf
      );
      leaf.position.set(offset * scale, (0.72 + index * 0.05) * scale, (index - 1) * 0.08 * scale);
      leaf.scale.y = 1.2;
      leaf.castShadow = true;
      group.add(leaf);
    });
    return group;
  }

  function crate(parent, x, y, z, scale) {
    const mesh = box(parent, [0.72 * scale, 0.72 * scale, 0.72 * scale], [x, y + 0.36 * scale, z], materials.wood);
    addOutline(mesh, 0x23170f, 0.48);
    box(mesh, [0.09, 0.78, 0.76], [0, 0, 0], materials.darkWood, { castShadow: false });
    return mesh;
  }

  function table(parent, x, z, scale) {
    const group = new THREE.Group();
    group.position.set(x, 0, z);
    parent.add(group);
    cylinder(group, 0.5 * scale, 0.12 * scale, [0, 0.78 * scale, 0], materials.darkWood, { segments: 24 });
    cylinder(group, 0.09 * scale, 0.7 * scale, [0, 0.38 * scale, 0], materials.copper, { segments: 10 });
    [-0.9, 0.9].forEach(function (side) {
      box(group, [0.55 * scale, 0.12 * scale, 0.48 * scale], [side * 0.55 * scale, 0.42 * scale, 0], materials.wood);
      box(group, [0.10 * scale, 0.42 * scale, 0.10 * scale], [side * 0.55 * scale, 0.20 * scale, 0], materials.darkWood);
    });
    return group;
  }

  function markVenue(group, id, anchorPosition, copy) {
    group.userData.venue = id;
    group.traverse(function (object) {
      if (object.isMesh) {
        object.userData.venue = id;
        pickables.push(object);
      }
    });
    const anchor = new THREE.Object3D();
    anchor.position.copy(anchorPosition);
    group.add(anchor);
    labelAnchors.set(id, anchor);
    venues.set(id, { group: group, anchor: anchor, copy: copy });
  }

  function removePickablesFor(group) {
    if (!group) return;
    const owned = new Set();
    group.traverse(function (object) { owned.add(object); });
    for (let index = pickables.length - 1; index >= 0; index -= 1) {
      if (owned.has(pickables[index])) pickables.splice(index, 1);
    }
  }

  function collectObjectResources(object) {
    const geometries = new Set();
    const objectMaterials = new Set();
    const objectTextures = new Set();
    object.traverse(function (child) {
      if (child.geometry) geometries.add(child.geometry);
      const childMaterials = Array.isArray(child.material)
        ? child.material
        : child.material ? [child.material] : [];
      childMaterials.forEach(function (material) {
        objectMaterials.add(material);
        Object.keys(material).forEach(function (key) {
          const value = material[key];
          if (value && value.isTexture) objectTextures.add(value);
        });
      });
    });
    return { geometries: geometries, materials: objectMaterials, textures: objectTextures };
  }

  function disposeObjectResources(object) {
    if (!object) return;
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
      const childMaterials = Array.isArray(child.material)
        ? child.material
        : child.material ? [child.material] : [];
      childMaterials.forEach(function (material) { objectMaterials.add(material); });
      drawCalls += geometry.groups && geometry.groups.length
        ? geometry.groups.length
        : Math.max(1, childMaterials.length);
    });
    return {
      triangles: triangles,
      materials: objectMaterials.size,
      drawCalls: drawCalls,
      meshes: meshes
    };
  }

  function recordFoodTruckFallback(error) {
    foodTruckAsset.status = "fallback";
    foodTruckAsset.error = String(error && error.message ? error.message : error || "GLB unavailable").slice(0, 180);
    if (betaTruckFallbackGroup) betaTruckFallbackGroup.visible = true;
  }

  function addFoodTruckHeroAmbience(group) {
    const warmLight = new THREE.PointLight(0xffa654, 2.55, 10, 2);
    warmLight.position.set(0.65, 2.2, 2.5);
    group.add(warmLight);
    glowSprite(group, [0.55, 2.05, 1.65], 4.9, warmGlowTexture, 0.42);
    groundPool(group, 0.55, 2.2, 5.15, 0.34);
  }

  function installFoodTruckHero(model, entry) {
    const identityRoot = model.name === "BetaLabFoodTruckV0"
      ? model
      : model.getObjectByName("BetaLabFoodTruckV0");
    if (!identityRoot) throw new Error("Food truck GLB is missing BetaLabFoodTruckV0");

    model.updateMatrixWorld(true);
    const bounds = new THREE.Box3().setFromObject(model);
    const size = bounds.getSize(new THREE.Vector3());
    if (!Number.isFinite(size.x + size.y + size.z) || size.x < 1 || size.y < 1 || size.z < 0.5 || size.x > 20 || size.y > 20 || size.z > 20) {
      throw new Error("Food truck GLB bounds are outside the fixed hero contract");
    }

    model.traverse(function (object) {
      if (!object.isMesh) return;
      object.castShadow = true;
      object.receiveShadow = true;
    });

    const hero = new THREE.Group();
    hero.name = "BetaLabFoodTruckHeroV0";
    hero.position.set(entry.pos[0], 0.05, entry.pos[1]);
    hero.rotation.y = entry.rot || 0;
    hero.scale.setScalar(1.08);
    hero.add(model);
    root.add(hero);

    removePickablesFor(betaTruckFallbackGroup);
    if (betaTruckFallbackGroup) betaTruckFallbackGroup.visible = false;
    labelAnchors.delete(entry.id);
    venues.delete(entry.id);
    markVenue(hero, entry.id, new THREE.Vector3(entry.venue.anchor[0], entry.venue.anchor[1], entry.venue.anchor[2]), {
      title: entry.venue.title,
      detail: entry.venue.detail
    });
    addFoodTruckHeroAmbience(hero);
    betaTruckHeroGroup = hero;

    const metrics = measureObject(model);
    foodTruckAsset.status = "ready";
    foodTruckAsset.error = null;
    foodTruckAsset.triangles = metrics.triangles;
    foodTruckAsset.materials = metrics.materials;
    foodTruckAsset.drawCalls = metrics.drawCalls;
    foodTruckAsset.meshes = metrics.meshes;
  }

  function loadFoodTruckHero() {
    foodTruckAsset.status = "loading";
    if (typeof THREE.GLTFLoader !== "function") {
      recordFoodTruckFallback("Pinned GLTFLoader is unavailable");
      return;
    }
    const entry = VENUE_REGISTRY.find(function (candidate) { return candidate.id === "beta-truck"; });
    if (!entry || !entry.venue) {
      recordFoodTruckFallback("Beta truck registry entry is unavailable");
      return;
    }

    const loader = new THREE.GLTFLoader();
    loader.load(
      FOOD_TRUCK_HERO_URL,
      function (gltf) {
        const model = gltf && gltf.scene;
        if (!model) {
          recordFoodTruckFallback("Food truck GLB has no scene");
          return;
        }
        if (disposed) {
          disposeObjectResources(model);
          return;
        }
        try {
          installFoodTruckHero(model, entry);
        } catch (error) {
          disposeObjectResources(model);
          recordFoodTruckFallback(error);
        }
      },
      undefined,
      function (error) { recordFoodTruckFallback(error); }
    );
  }

  function addLighting() {
    // 밤 공식: 앰비언트는 실루엣만 잡을 만큼 낮추고, 대비는 웜 프랙티컬이 만든다.
    const hemisphere = new THREE.HemisphereLight(0x5876a5, 0x24150e, 0.36);
    scene.add(hemisphere);
    const moon = new THREE.DirectionalLight(0x86a5d9, 0.68);
    moon.position.set(-8, 18, 11);
    moon.castShadow = true;
    moon.shadow.mapSize.set(2048, 2048);
    moon.shadow.camera.left = -19;
    moon.shadow.camera.right = 19;
    moon.shadow.camera.top = 19;
    moon.shadow.camera.bottom = -19;
    moon.shadow.camera.near = 1;
    moon.shadow.camera.far = 55;
    moon.shadow.bias = -0.00035;
    scene.add(moon);
    const fill = new THREE.DirectionalLight(0x244e8f, 0.28);
    fill.position.set(12, 9, -11);
    scene.add(fill);
    // 모든 웜 창문이 함께 미세하게 숨쉰다 — 불 켜진 실내의 생명 신호.
    if (!reduceMotion) {
      animated.push(function (time) {
        const breathe = 1 + Math.sin(time * 1.6) * 0.04 + Math.sin(time * 4.7) * 0.018;
        materials.warmWindow.color.setRGB(0.941 * breathe, 0.631 * breathe, 0.298 * breathe);
      });
    }
  }

  function addStars() {
    const geometry = new THREE.BufferGeometry();
    const positions = [];
    const random = seededNoise(903);
    for (let i = 0; i < 180; i += 1) {
      positions.push((random() - 0.5) * 70, 10 + random() * 26, -19 - random() * 28);
    }
    geometry.setAttribute("position", new THREE.Float32BufferAttribute(positions, 3));
    const points = new THREE.Points(
      geometry,
      new THREE.PointsMaterial({ color: 0xbad1f4, size: 0.085, transparent: true, opacity: 0.78, depthWrite: false })
    );
    scene.add(points);
  }

  function addGround() {
    const water = new THREE.Mesh(new THREE.PlaneGeometry(31, 27), materials.water);
    water.rotation.x = -Math.PI / 2;
    water.position.set(0, -0.30, 0.5);
    water.receiveShadow = true;
    root.add(water);

    const islandShape = new THREE.Shape();
    islandShape.moveTo(-11.5, -8.5);
    islandShape.lineTo(10.8, -8.5);
    islandShape.lineTo(11.6, 4.8);
    islandShape.lineTo(8.6, 8.0);
    islandShape.lineTo(-7.8, 8.2);
    islandShape.lineTo(-11.4, 5.0);
    islandShape.closePath();
    const island = new THREE.Mesh(new THREE.ShapeGeometry(islandShape), materials.cobble);
    island.rotation.x = -Math.PI / 2;
    island.position.y = 0.02;
    island.receiveShadow = true;
    root.add(island);

    box(root, [22.2, 0.72, 0.55], [0, 0.03, 8.0], materials.darkStone);
    box(root, [0.55, 0.72, 13.3], [-11.35, 0.03, -1.65], materials.darkStone);
    box(root, [0.55, 0.72, 9.4], [11.15, 0.03, -3.8], materials.darkStone);
    for (let x = -10.7; x < 11; x += 1.18) {
      box(root, [0.98, 0.45, 0.58], [x, 0.55, 7.96], x % 2 > 0.5 ? materials.stone : materials.darkStone, { castShadow: true });
    }

    const plaza = new THREE.Mesh(new THREE.CircleGeometry(4.35, 64), materials.paleCobble);
    plaza.rotation.x = -Math.PI / 2;
    plaza.position.set(0.3, 0.045, 1.4);
    plaza.receiveShadow = true;
    root.add(plaza);
    const ringMaterial = new THREE.MeshStandardMaterial({ color: 0x151c25, roughness: 0.9 });
    const ring = new THREE.Mesh(new THREE.RingGeometry(4.15, 4.36, 64), ringMaterial);
    ring.rotation.x = -Math.PI / 2;
    ring.position.set(0.3, 0.068, 1.4);
    root.add(ring);
    // 광장 전체에 아주 옅은 웜 톤 — 상점 불빛이 모이는 마당이라는 느낌만.
    groundPool(root, 0.3, 1.4, 7.6, 0.09);

    const bridge = new THREE.Group();
    bridge.position.set(-7.9, 0.1, 7.1);
    root.add(bridge);
    for (let z = -1.1; z <= 1.1; z += 0.33) {
      box(bridge, [2.8, 0.13, 0.26], [0, 0.14, z], materials.darkWood);
    }
    box(bridge, [0.16, 0.55, 2.8], [-1.34, 0.45, 0], materials.copper);
    box(bridge, [0.16, 0.55, 2.8], [1.34, 0.45, 0], materials.copper);
  }

  function addBackgroundCity() {
    const city = new THREE.Group();
    city.name = "DistantCity";
    root.add(city);
    const random = seededNoise(712);
    const cityMaterials = [
      new THREE.MeshStandardMaterial({ color: 0x101c2c, roughness: 0.92 }),
      new THREE.MeshStandardMaterial({ color: 0x17243a, roughness: 0.92 }),
      new THREE.MeshStandardMaterial({ color: 0x1d2735, roughness: 0.92 })
    ];
    for (let row = 0; row < 3; row += 1) {
      for (let column = 0; column < 17; column += 1) {
        const width = 1.0 + random() * 1.4;
        const depth = 1.0 + random() * 1.3;
        const height = 2.4 + random() * 5.4 + row * 0.4;
        const x = -18 + column * 2.2 + (row % 2) * 0.6;
        const z = -10.4 - row * 2.1 - random();
        const building = box(city, [width, height, depth], [x, height / 2 - 0.2, z], cityMaterials[(column + row) % cityMaterials.length], { castShadow: false });
        if (random() > 0.28) {
          const windows = 2 + Math.floor(random() * 3);
          for (let w = 0; w < windows; w += 1) {
            const twinkles = random() > 0.8;
            const paneMaterial = twinkles ? materials.warmWindow.clone() : materials.warmWindow;
            box(
              building,
              [0.18, 0.30, 0.025],
              [((w % 2) - 0.5) * 0.3, height * 0.22 - Math.floor(w / 2) * 0.52, depth / 2 + 0.015],
              paneMaterial,
              { castShadow: false }
            );
            if (twinkles) {
              const phase = random() * 60;
              const period = 7 + random() * 10;
              animated.push(function (time) {
                const lit = Math.sin(((time + phase) / period) * Math.PI * 2) > -0.55;
                paneMaterial.color.setHex(lit ? 0xf0a14c : 0x1a2637);
              });
            }
          }
        }
        if (random() > 0.72) {
          box(building, [width * 0.72, 0.3, depth * 0.72], [0, height / 2 + 0.15, 0], cityMaterials[(column + 1) % cityMaterials.length], { castShadow: false });
        }
      }
    }
    // 지평선 글로우: 도시 너머의 빛 번짐이 실루엣 층을 만든다.
    const horizon = new THREE.Mesh(
      new THREE.PlaneGeometry(60, 12),
      new THREE.MeshBasicMaterial({ map: warmGlowTexture, color: 0xffb168, transparent: true, opacity: 0.26, blending: THREE.AdditiveBlending, depthWrite: false, fog: false })
    );
    horizon.position.set(-2, 2.6, -18.2);
    city.add(horizon);
  }

  // ══════════════════════════════════════════════════════════════════
  // 도시 레지스트리 — 세트장은 손배치가 아니라 데이터의 투영이다.
  // 성장 = 이 배열에 항목이 늘어나는 것(원장의 사건이 항목을 만든다).
  // state: open(영업) · closed(불 꺼짐 — 시간감) · vacant(빈자리 문법)
  // 한 거리의 슬롯이 차면 다음 거리가 열린다 — 화면은 늘 한 거리만 그린다.
  // ══════════════════════════════════════════════════════════════════
  const VENUE_REGISTRY = [
    {
      id: "beta-truck", kind: "cart", state: "open", pos: [-7.1, -1.55], rot: 0.08,
      venue: { anchor: [0, 4.75, 0.4], title: "Beta Lab food truck", detail: "The smallest honest beginning: one counter, one Codex companion, one first customer." }
    },
    {
      id: "beta-shop", kind: "shop", state: "open", pos: [-1.7, -4.25], rot: 0,
      w: 5.6, d: 3.1, floors: 2, bodyMat: "sandstone", upperMat: "brick", parapet: true, roofProp: "tank",
      awning: { count: 8, a: "cream", b: "copper" },
      sign: { text: "BETA LAB", subtitle: "YOUR FIRST SHOP", background: "#102441", foreground: "#f3dbad", intensity: 0.84 },
      dressing: ["counter", "planters", "crates", "lanterns"], lightI: 3.7, poolS: 5.8, streak: true,
      venue: { anchor: [-0.55, 7.55, 0.2], title: "Your first Beta Lab", detail: "A warm shop preview growing from the truck—still local, already worth wanting." }
    },
    {
      id: "lantern-tea", kind: "shop", state: "open", pos: [2.38, -4.65], rot: -0.025,
      w: 2.65, d: 2.72, h: 3.45, bodyMat: "sandstoneLight", roofProp: "chimney",
      awning: { count: 6, a: "cream", b: "copper" },
      sign: { text: "LANTERN TEA", background: "#3a2718", foreground: "#f5d79a", intensity: 0.86 },
      dressing: ["planters"], lightI: 1.9, poolS: 3.6
    },
    {
      id: "pixel-shop", kind: "shop", state: "open", pos: [6.25, -2.85], rot: -0.05,
      w: 4.8, d: 3.0, h: 3.55, bodyMat: "navyWood", roofProp: "ac",
      sign: { text: "PIXEL & PATTERN", background: "#14233b", foreground: "#ead8b1", intensity: 0.88, halo: "violet" },
      dressing: ["rolls", "posters", "crates", "planters"], lightI: 2.6, poolS: 4.8,
      venue: { anchor: [0, 5.45, 0.3], title: "Pixel & Pattern", detail: "A neighboring Codex studio with paper rolls, posters, and its own midnight glow." }
    },
    {
      id: "cafe", kind: "shop", state: "open", pos: [5.8, 4.75], rot: -0.08,
      w: 4.65, d: 2.62, h: 2.3, bodyMat: "darkBrick", roofProp: "vent",
      sign: { text: "MEERKAT CAFE", background: "#332418", foreground: "#f3d69b", intensity: 0.95 },
      dressing: ["tables", "stringLights", "planters"], lightI: 2.9, poolS: 5.4, streak: true,
      venue: { anchor: [-0.2, 4.05, 0.3], title: "Meerkat Cafe", detail: "Warm tables at the water edge make the Bazaar feel inhabited after dark." }
    },
    // ── 성장의 증거: 아직 불 꺼진 이웃, 그리고 빈자리 ──
    {
      id: "ink-press", kind: "shop", state: "closed", pos: [-6.6, -5.1], rot: 0.05,
      w: 3.4, d: 2.8, floors: 2, bodyMat: "brick", upperMat: "darkBrick", roofProp: "chimney",
      sign: { text: "INK & PRESS", background: "#191c23", foreground: "#8d97a5", intensity: 0.2 },
      dressing: ["crates"]
    },
    {
      id: "tin-kettle", kind: "shop", state: "closed", pos: [-9.9, -4.7], rot: 0.12,
      w: 2.7, d: 2.5, h: 3.0, bodyMat: "bluePaint", roofProp: "vent",
      sign: { text: "TIN KETTLE", background: "#151b23", foreground: "#84909e", intensity: 0.2 },
      dressing: []
    },
    { id: "noodle-stall", kind: "stall", state: "open", pos: [9.3, -1.9], rot: -1.25, label: "NOODLE" },
    { id: "west-stall", kind: "stall", state: "vacant", pos: [-9.35, 2.8], rot: 1.35 },
    { id: "snack-cart", kind: "stall", state: "open", pos: [-6.5, 5.35], rot: 2.35, label: "SNACK" }
  ];

  // ── 조립 킷: 레지스트리 항목 하나를 무대 위 건물로 바꾼다 ──

  function attachRoofProp(group, kind, roofY, w, d) {
    if (!kind) return;
    const px = w * 0.24;
    const pz = -d * 0.18;
    if (kind === "tank") {
      cylinder(group, 0.42, 0.72, [px, roofY + 0.52, pz], materials.copper, { segments: 12 });
      cylinder(group, 0.46, 0.09, [px, roofY + 0.92, pz], materials.darkStone, { segments: 12 });
    } else if (kind === "chimney") {
      box(group, [0.34, 0.85, 0.34], [px, roofY + 0.48, pz], materials.brick);
      box(group, [0.44, 0.12, 0.44], [px, roofY + 0.92, pz], materials.darkStone);
    } else if (kind === "vent") {
      box(group, [0.52, 0.34, 0.48], [px, roofY + 0.32, pz], materials.stone);
      cylinder(group, 0.09, 0.5, [px - 0.28, roofY + 0.48, pz], materials.darkStone, { segments: 8 });
    } else if (kind === "ac") {
      const unit = box(group, [0.56, 0.42, 0.5], [px, roofY + 0.36, pz], materials.stone);
      cylinder(unit, 0.16, 0.06, [0, 0, 0.26], materials.blackGlass, { segments: 12, rotation: [Math.PI / 2, 0, 0] });
    }
  }

  function attachDressing(group, entry, w, d, zF, open) {
    const dressing = entry.dressing || [];
    if (dressing.indexOf("counter") >= 0) {
      const counter = new THREE.Group();
      counter.position.set(-0.98, 0.1, zF + 0.27);
      group.add(counter);
      box(counter, [2.82, 0.72, 0.65], [0, 0.36, 0], materials.darkWood);
      for (let i = -2; i <= 2; i += 1) {
        cylinder(counter, 0.1, 0.34 + (i % 2) * 0.1, [i * 0.45, 0.9, 0], i % 2 ? materials.copper : materials.cream, { segments: 10 });
      }
    }
    if (dressing.indexOf("rolls") >= 0) {
      const rollColors = [0xd29169, 0x718db9, 0xaa6f8e, 0xe3bb72, 0x6d9b86];
      for (let i = 0; i < rollColors.length; i += 1) {
        const rollMaterial = new THREE.MeshStandardMaterial({ color: rollColors[i], roughness: 0.65 });
        cylinder(group, 0.13, 1.08 + (i % 2) * 0.28, [-1.44 + i * 0.56, 1.45, zF + 0.22], rollMaterial, { segments: 12 });
      }
    }
    if (dressing.indexOf("posters") >= 0) {
      for (let p = 0; p < 3; p += 1) {
        const posterMaterial = new THREE.MeshStandardMaterial({ color: [0xd9b86f, 0x8bb3bf, 0xbe7f91][p], roughness: 0.72 });
        box(group, [0.48, 0.67, 0.06], [1.58, 1.35 + p * 0.76, zF + 0.08], posterMaterial, { castShadow: false });
      }
    }
    if (dressing.indexOf("tables") >= 0) {
      table(group, -2.35, zF + 1.38, 0.82);
      table(group, -0.58, zF + 1.52, 0.78);
    }
    if (dressing.indexOf("stringLights") >= 0) {
      const stringLight = new THREE.Group();
      stringLight.position.set(0, 0, zF + 0.41);
      group.add(stringLight);
      const chainY = (entry.h || 3.3) + 0.32;
      box(stringLight, [w + 0.45, 0.04, 0.04], [0, chainY, 0], materials.darkStone, { castShadow: false });
      for (let i = 0; i < 9; i += 1) {
        const x = -(w + 0.4) / 2 + 0.25 + i * ((w - 0.1) / 8);
        const y = chainY - 0.14 - Math.sin(i / 8 * Math.PI) * 0.25;
        cylinder(stringLight, 0.06, 0.13, [x, y, 0], materials.warmWindow, { segments: 8, castShadow: false });
        const bulb = glowSprite(stringLight, [x, y, 0], 0.68, warmGlowTexture, 0.45);
        if (!reduceMotion) {
          animated.push(function (time) {
            bulb.material.opacity = 0.42 + Math.sin(time * 2.1 + i * 1.7) * 0.14;
          });
        }
      }
    }
    if (dressing.indexOf("planters") >= 0) {
      planter(group, -w * 0.42, zF + 0.28, 0.72, materials.darkWood);
      planter(group, w * 0.43, zF + 0.29, 0.72, materials.darkWood);
    }
    if (dressing.indexOf("crates") >= 0) {
      crate(group, w * 0.49, 0, -0.75, 0.85);
      if (open) crate(group, w * 0.5, 0.62, -0.67, 0.68);
    }
    if (dressing.indexOf("lanterns") >= 0) {
      lantern(group, -w * 0.44, 0, zF + 0.15, 2.85, false);
      lantern(group, w * 0.44, 0, zF + 0.15, 2.85, false);
    }
  }

  function buildShop(entry) {
    const group = new THREE.Group();
    group.position.set(entry.pos[0], 0, entry.pos[1]);
    group.rotation.y = entry.rot || 0;
    root.add(group);

    const open = entry.state === "open";
    const w = entry.w;
    const d = entry.d;
    const h1 = entry.h || 3.3;
    const zF = d / 2 + 0.04;

    const body = box(group, [w, h1, d], [0, h1 / 2, 0], materials[entry.bodyMat] || materials.sandstone);
    addOutline(body, 0x131a24, 0.5);

    let roofY = h1;
    let signZ = zF - 1.1;
    if (entry.floors === 2) {
      const w2 = w * 0.82;
      const d2 = d * 0.9;
      const h2 = entry.h2 || 2.65;
      const shift = -0.32;
      const upper = box(group, [w2, h2, d2], [shift, h1 + h2 / 2, -0.12], materials[entry.upperMat] || materials.brick);
      addOutline(upper, 0x131a24, 0.5);
      box(group, [w + 0.35, 0.34, d + 0.35], [0, h1 - 0.05, 0], materials.roof);
      box(group, [w2 + 0.32, 0.3, d2 + 0.32], [shift, h1 + h2 + 0.11, -0.12], materials.darkWood);
      if (entry.parapet) {
        for (let i = -2; i <= 2; i += 1) {
          const top = 0.24 + (i === 0 ? 0.76 : Math.abs(i) === 1 ? 0.42 : 0.1);
          box(group, [0.92, top, 0.88], [i * (w2 / 4.9) - 0.32, h1 + h2 + 0.26 + top / 2 - 0.12, -0.12], i % 2 ? materials.sandstoneLight : materials.brick);
        }
      }
      const zF2 = -0.12 + d2 / 2 + 0.04;
      const upperWarm = open || entry.state === "closed";
      box(group, [1.05, 1.05, 0.1], [shift - w2 * 0.21, h1 + h2 * 0.6, zF2], upperWarm ? materials.warmWindow : materials.blackGlass, { castShadow: false });
      box(group, [1.05, 1.05, 0.1], [shift + w2 * 0.24, h1 + h2 * 0.6, zF2], open ? materials.warmWindow : materials.blackGlass, { castShadow: false });
      roofY = h1 + h2;
      signZ = zF2 - 0.85;
    } else {
      box(group, [w + 0.33, 0.32, d + 0.33], [0, h1 - 0.02, 0], entry.bodyMat === "darkBrick" ? materials.roof : materials.darkWood);
    }

    const windowH = Math.min(1.62, h1 * 0.52);
    const storefront = box(
      group,
      [w * 0.52, windowH, 0.1],
      [-w * 0.13, windowH / 2 + h1 * 0.17, zF],
      open ? materials.warmWindow : materials.blackGlass,
      { castShadow: false }
    );
    void storefront;
    box(group, [w * 0.2, Math.min(2.1, h1 * 0.82), 0.11], [w * 0.31, Math.min(2.1, h1 * 0.82) / 2 + 0.04, zF], materials.blackGlass, { castShadow: false });
    if (open) box(group, [w * 0.6, 0.18, 0.4], [-w * 0.13, 0.7, zF + 0.14], materials.wood);

    if (entry.awning) {
      const count = entry.awning.count;
      const stripeW = (w * 0.88) / count;
      for (let stripe = 0; stripe < count; stripe += 1) {
        box(
          group,
          [stripeW, 0.13, 0.78],
          [-w * 0.44 + stripeW * (stripe + 0.5), h1 * 0.82, zF + 0.27],
          stripe % 2 ? materials[entry.awning.a || "cream"] : materials[entry.awning.b || "copper"]
        );
      }
    }

    const signWidth = Math.min(w * 0.76, 4.1);
    const signY = roofY + (entry.floors === 2 ? 1.2 : 1.06);
    sign(group, entry.sign.text, [signWidth, entry.sign.subtitle ? 1.12 : 1.0], [entry.floors === 2 ? -0.6 : 0, signY, signZ], {
      background: entry.sign.background,
      foreground: entry.sign.foreground,
      subtitle: entry.sign.subtitle,
      emissiveIntensity: open ? entry.sign.intensity : 0.18,
      halo: open ? undefined : false,
      haloTexture: entry.sign.halo === "violet" ? violetGlowTexture : undefined
    });
    box(group, [0.18, 1.05, 0.18], [(entry.floors === 2 ? -0.6 : 0) - signWidth * 0.42, signY - 0.55, signZ], materials.darkStone);
    box(group, [0.18, 1.05, 0.18], [(entry.floors === 2 ? -0.6 : 0) + signWidth * 0.42, signY - 0.55, signZ], materials.darkStone);

    attachRoofProp(group, entry.roofProp, roofY + (entry.floors === 2 ? 0.12 : 0.1), w, d);
    attachDressing(group, entry, w, d, zF, open);

    if (open) {
      const light = new THREE.PointLight(0xffa54f, entry.lightI || 2.4, entry.lightI >= 3.4 ? 13 : 10, 2);
      light.position.set(-w * 0.13, h1 * 0.92, zF + 1.4);
      group.add(light);
      glowSprite(group, [-w * 0.15, h1 * 0.62, zF + 0.5], Math.min(w * 1.2, 6.2), warmGlowTexture, 0.44);
      groundPool(group, -w * 0.15, zF + 1.0, entry.poolS || w, 0.34);
      if (entry.streak) {
        const streak = groundPool(group, -w * 0.18, zF + 2.3, 2.5, 0.16);
        streak.scale.set(1.6, 4.8, 1);
      }
    }

    if (entry.venue) {
      markVenue(group, entry.id, new THREE.Vector3(entry.venue.anchor[0], entry.venue.anchor[1], entry.venue.anchor[2]), {
        title: entry.venue.title,
        detail: entry.venue.detail
      });
    }
    return group;
  }

  function buildStall(entry) {
    const group = new THREE.Group();
    group.position.set(entry.pos[0], 0, entry.pos[1]);
    group.rotation.y = entry.rot || 0;
    root.add(group);

    const open = entry.state === "open";
    const vacant = entry.state === "vacant";

    [[-0.82, -0.55], [0.82, -0.55], [-0.82, 0.62], [0.82, 0.62]].forEach(function (corner) {
      cylinder(group, 0.06, 2.05, [corner[0], 1.02, corner[1]], materials.darkWood, { segments: 8 });
    });
    box(group, [1.9, 0.07, 0.07], [0, 2.08, -0.55], materials.darkWood, { castShadow: false });
    box(group, [1.9, 0.07, 0.07], [0, 2.08, 0.62], materials.darkWood, { castShadow: false });

    if (!vacant) {
      for (let stripe = 0; stripe < 6; stripe += 1) {
        box(group, [0.33, 0.09, 1.5], [-0.83 + stripe * 0.33, 2.22, 0.05], stripe % 2 ? materials.cream : materials.copper, { rotation: [0.1, 0, 0], castShadow: false });
      }
      box(group, [1.68, 0.78, 0.78], [0, 0.4, 0.05], materials.wood);
      addOutline(group.children[group.children.length - 1], 0x1c130c, 0.45);
      crate(group, -0.52, 0.79, 0.02, 0.5);
      cylinder(group, 0.14, 0.3, [0.35, 0.94, 0.1], materials.copper, { segments: 10 });
    } else {
      // 빈자리 문법: 뼈대와 임대 쪽지만 — 채워질 자리를 세계가 보여준다.
      box(group, [1.68, 0.14, 0.78], [0, 0.08, 0.05], materials.soil, { castShadow: false });
      sign(group, "FOR RENT", [0.92, 0.4], [0, 1.45, 0.66], { background: "#161a20", foreground: "#7f8b99", emissiveIntensity: 0.14 });
    }

    if (open) {
      box(group, [0.2, 0.26, 0.2], [0.62, 1.92, 0.5], materials.warmWindow, { castShadow: false });
      const glow = glowSprite(group, [0.62, 1.9, 0.52], 1.6, warmGlowTexture, 0.55);
      animated.push(function (time) {
        glow.material.opacity = 0.48 + Math.sin(time * 2.6 + entry.pos[0]) * 0.07;
      });
      const light = new THREE.PointLight(0xffa94f, 1.15, 6, 2.1);
      light.position.set(0.5, 1.9, 0.4);
      group.add(light);
      groundPool(group, 0.1, 0.55, 2.9, 0.3);
      if (entry.label) {
        sign(group, entry.label, [1.0, 0.4], [0, 2.52, 0.68], { background: "#241a10", foreground: "#f0d6a0", emissiveIntensity: 0.8 });
      }
    }
    return group;
  }

  function buildCart(entry) {
    const group = new THREE.Group();
    group.position.set(entry.pos[0], 0.05, entry.pos[1]);
    group.rotation.y = entry.rot || 0;
    root.add(group);

    const body = box(group, [4.7, 2.55, 2.55], [0, 1.72, 0], materials.cream);
    addOutline(body, 0x1a2430, 0.62);
    box(group, [4.95, 0.3, 2.76], [0, 3.05, 0], materials.roof);
    box(group, [4.35, 0.38, 2.36], [0, 0.53, 0], materials.navy);
    box(group, [0.86, 1.58, 0.08], [-1.74, 1.82, 1.31], materials.blackGlass);
    box(group, [2.25, 1.42, 0.08], [0.56, 1.79, 1.31], materials.warmWindow);
    box(group, [2.48, 0.16, 0.34], [0.48, 1.02, 1.46], materials.wood);
    box(group, [2.52, 0.18, 0.64], [0.48, 2.58, 1.5], materials.navy);
    for (let stripe = 0; stripe < 7; stripe += 1) {
      box(group, [0.36, 0.12, 0.7], [-0.62 + stripe * 0.36, 2.47, 1.72], stripe % 2 ? materials.cream : materials.navy, { castShadow: true });
    }
    [-1.55, 1.48].forEach(function (x) {
      cylinder(group, 0.58, 0.4, [x, 0.56, 1.05], materials.darkStone, { segments: 20, rotation: [Math.PI / 2, 0, 0] });
      cylinder(group, 0.25, 0.43, [x, 0.56, 1.06], materials.stone, { segments: 20, rotation: [Math.PI / 2, 0, 0] });
    });
    sign(group, "BETA LAB", [3.05, 1.02], [0.1, 3.84, 0.02], { background: "#102849", foreground: "#f5ddb0", emissiveIntensity: 0.82 });
    box(group, [0.18, 0.88, 0.18], [-1.22, 3.38, 0], materials.darkStone);
    box(group, [0.18, 0.88, 0.18], [1.42, 3.38, 0], materials.darkStone);
    crate(group, 2.76, 0, 0.42, 0.82);
    planter(group, -2.8, 0.8, 0.72, materials.navyWood);
    const warmLight = new THREE.PointLight(0xffa654, 2.45, 9, 2);
    warmLight.position.set(0.6, 2.1, 2.4);
    group.add(warmLight);
    glowSprite(group, [0.5, 2.0, 1.6], 4.6, warmGlowTexture, 0.43);
    groundPool(group, 0.55, 2.15, 4.9, 0.34);
    const truckStreak = groundPool(group, 0.4, 3.4, 2.4, 0.16);
    truckStreak.scale.set(1.5, 4.6, 1);
    cylinder(group, 0.14, 0.5, [1.5, 3.3, -0.4], materials.darkStone, { segments: 8 });
    if (!reduceMotion) {
      for (let s = 0; s < 3; s += 1) {
        const puff = glowSprite(group, [1.5, 3.6, -0.4], 0.3, steamTexture, 0);
        puff.material.blending = THREE.NormalBlending;
        animated.push(function (time) {
          const t = (time * 0.24 + s / 3) % 1;
          puff.position.set(1.5 + Math.sin(time * 0.9 + s * 2.1) * 0.14, 3.5 + t * 1.6, -0.4);
          puff.scale.setScalar(0.3 + t * 0.85);
          puff.material.opacity = Math.sin(Math.PI * t) * 0.2;
        });
      }
    }
    if (entry.venue) {
      markVenue(group, entry.id, new THREE.Vector3(entry.venue.anchor[0], entry.venue.anchor[1], entry.venue.anchor[2]), {
        title: entry.venue.title,
        detail: entry.venue.detail
      });
    }
    return group;
  }

  // ── 거리 생활 신호: 전구줄·깃발·물웅덩이 ──

  function festoon(from, to, y, sag) {
    const start = new THREE.Vector3(from[0], y, from[1]);
    const end = new THREE.Vector3(to[0], y, to[1]);
    const mid = start.clone().lerp(end, 0.5);
    mid.y -= sag;
    const curve = new THREE.CatmullRomCurve3([start, mid, end], false, "catmullrom", 0.5);
    const wire = new THREE.Mesh(
      new THREE.TubeGeometry(curve, 20, 0.02, 5, false),
      new THREE.MeshBasicMaterial({ color: 0x10161f })
    );
    root.add(wire);
    const count = Math.max(5, Math.floor(start.distanceTo(end) / 0.75));
    for (let i = 1; i < count; i += 1) {
      const t = i / count;
      const point = curve.getPointAt(t);
      const bulbMesh = new THREE.Mesh(new THREE.SphereGeometry(0.07, 8, 6), materials.warmWindow);
      bulbMesh.position.set(point.x, point.y - 0.08, point.z);
      root.add(bulbMesh);
      const halo = glowSprite(root, [point.x, point.y - 0.08, point.z], 0.9, warmGlowTexture, 0.5);
      if (!reduceMotion) {
        animated.push(function (time) {
          halo.material.opacity = 0.44 + Math.sin(time * 2.4 + i * 1.3 + from[0]) * 0.12;
        });
      }
    }
  }

  function banner(x, z, rot, color) {
    const group = new THREE.Group();
    group.position.set(x, 0, z);
    group.rotation.y = rot;
    root.add(group);
    cylinder(group, 0.055, 2.75, [0, 1.38, 0], materials.darkStone, { segments: 8 });
    box(group, [0.62, 0.06, 0.06], [0.26, 2.68, 0], materials.copper, { castShadow: false });
    const cloth = box(group, [0.5, 0.95, 0.045], [0.33, 2.14, 0], new THREE.MeshStandardMaterial({ color: color, roughness: 0.82 }), { castShadow: false });
    addOutline(cloth, 0x10151d, 0.4);
  }

  const puddleTexture = makeGlowTexture("112,162,238");

  function puddle(x, z, scale) {
    const mesh = groundPool(root, x, z, scale, 0.085, puddleTexture);
    mesh.scale.set(scale, scale * 0.5, 1);
    return mesh;
  }

  function buildCity() {
    VENUE_REGISTRY.forEach(function (entry) {
      if (FIDELITY_SPIKE_V0.enabled && FIDELITY_SPIKE_V0.visibleVenueIDs.indexOf(entry.id) < 0) return;
      if (entry.kind === "cart") {
        const cart = buildCart(entry);
        if (entry.id === "beta-truck") betaTruckFallbackGroup = cart;
      }
      else if (entry.kind === "stall") buildStall(entry);
      else buildShop(entry);
    });
    if (FIDELITY_SPIKE_V0.enabled) {
      const silhouette = VENUE_REGISTRY.find(function (entry) {
        return entry.id === FIDELITY_SPIKE_V0.closedSilhouetteVenueID;
      });
      if (silhouette) buildClosedShopSilhouette(silhouette);
      return;
    }
    festoon([-4.9, 4.9], [1.0, 6.1], 2.82, 0.5);
    festoon([3.6, -1.0], [9.5, 5.2], 2.88, 0.85);
    festoon([-6.6, -1.2], [-4.35, -2.6], 3.2, 0.32);
    banner(-4.0, -0.2, 0.6, 0x8c5ca0);
    banner(4.6, -1.85, -0.5, 0x3a7fff);
    banner(-2.6, 4.95, 2.6, 0xc98d4c);
    puddle(4.6, 3.2, 2.6);
    puddle(-6.0, 2.4, 2.2);
    puddle(8.3, 6.3, 3.0);
  }

  function buildClosedShopSilhouette(entry) {
    const group = new THREE.Group();
    group.name = "FirstShopLockedSilhouette";
    group.position.set(entry.pos[0], 0, entry.pos[1]);
    group.rotation.y = entry.rot || 0;
    root.add(group);

    const width = Math.min(entry.w || 5.2, 5.2);
    const depth = Math.min(entry.d || 2.8, 2.8);
    box(group, [width, 2.65, depth], [0, 1.325, 0], materials.darkStone);
    box(group, [width * 0.78, 1.75, depth * 0.86], [-0.25, 3.525, -0.08], materials.navy);
    box(group, [width + 0.24, 0.24, depth + 0.24], [0, 2.68, 0], materials.roof);
    box(group, [width * 0.82, 0.22, depth * 0.9], [-0.25, 4.42, -0.08], materials.darkWood);
    box(group, [1.3, 1.02, 0.08], [-1.18, 1.46, depth / 2 + 0.045], materials.blackGlass, { castShadow: false });
    box(group, [1.3, 1.02, 0.08], [0.55, 1.46, depth / 2 + 0.045], materials.blackGlass, { castShadow: false });
    sign(group, "FIRST SHOP", [2.28, 0.56], [0, 2.25, depth / 2 + 0.075], {
      background: "#101722",
      foreground: "#738093",
      emissiveIntensity: 0.08,
      subtitle: "LOCKED · EARN 3 RECEIPTS"
    });
  }

  function tree(parent, x, z, scale) {
    const group = new THREE.Group();
    group.position.set(x, 0, z);
    parent.add(group);
    cylinder(group, 0.15 * scale, 1.55 * scale, [0, 0.78 * scale, 0], materials.darkWood, { segments: 10 });
    const crownPositions = [
      [-0.34, 1.68, 0], [0.28, 1.74, 0.02], [0, 2.04, -0.08], [-0.08, 1.72, 0.32]
    ];
    crownPositions.forEach(function (position, index) {
      const crown = new THREE.Mesh(new THREE.IcosahedronGeometry((0.52 + index * 0.035) * scale, 1), index % 2 ? materials.leaf : materials.leafLight);
      crown.position.set(position[0] * scale, position[1] * scale, position[2] * scale);
      crown.scale.y = 1.12;
      crown.castShadow = true;
      group.add(crown);
    });
    return group;
  }

  function addStreetLife() {
    if (FIDELITY_SPIKE_V0.enabled) {
      lantern(root, -8.95, 0, 0.55, 2.45, true);
      lantern(root, -4.35, 0, 2.05, 2.50, true);
      lantern(root, -1.15, 0, 0.45, 2.42, false);
      planter(root, -9.25, 1.65, 0.78, materials.darkWood);
      planter(root, -5.05, 3.55, 0.72, materials.darkWood);
      planter(root, -1.05, 2.75, 0.68, materials.darkWood);
      return;
    }
    lantern(root, -9.7, 0, 4.9, 2.45, false);
    lantern(root, -4.9, 0, 4.9, 2.55, true);
    lantern(root, 1.0, 0, 6.1, 2.48, false);
    lantern(root, 9.5, 0, 5.2, 2.55, true);
    lantern(root, 3.6, 0, -1.0, 2.55, false);
    planter(root, -8.8, 5.8, 0.82, materials.darkWood);
    planter(root, -3.2, 6.7, 0.76, materials.darkWood);
    planter(root, 1.9, 6.7, 0.72, materials.darkWood);
    planter(root, 9.4, 1.35, 0.74, materials.darkWood);
    planter(root, -1.4, 5.9, 0.68, materials.darkWood);
    planter(root, 3.5, 5.8, 0.72, materials.darkWood);
    crate(root, -4.4, 0, -0.1, 0.72);
    crate(root, 3.2, 0, 5.2, 0.66);
    crate(root, 8.8, 0, -0.1, 0.70);
    table(root, -2.1, 5.25, 0.70);
    table(root, 2.1, 5.35, 0.68);
    tree(root, -10.9, -7.4, 0.82);
    tree(root, 9.8, -6.5, 0.78);
    tree(root, -9.8, 1.4, 0.72);
    tree(root, 9.7, 6.4, 0.68);

    const board = new THREE.Group();
    board.position.set(-3.9, 0, 3.7);
    board.rotation.y = 0.18;
    root.add(board);
    boardGroup = board;
    box(board, [1.08, 1.28, 0.12], [0, 0.86, 0], materials.darkWood);
    box(board, [0.12, 0.58, 0.12], [-0.36, 0.28, -0.08], materials.copper, { rotation: [0, 0, -0.18] });
    box(board, [0.12, 0.58, 0.12], [0.36, 0.28, -0.08], materials.copper, { rotation: [0, 0, 0.18] });
    sign(board, "START", [0.90, 0.72], [0, 0.98, 0.075], { background: "#362419", foreground: "#f2d9a7", emissiveIntensity: 0.25, subtitle: "YOUR SHOP" });

    for (let i = 0; i < 7; i += 1) {
      const bollard = new THREE.Group();
      bollard.position.set(-10.2 + i * 1.8, 0, 7.25 + Math.sin(i) * 0.10);
      root.add(bollard);
      cylinder(bollard, 0.10, 0.72, [0, 0.36, 0], materials.darkStone, { segments: 8 });
      cylinder(bollard, 0.16, 0.10, [0, 0.75, 0], materials.copper, { segments: 8 });
    }
  }

  function addBlueRoute() {
    const points = [
      new THREE.Vector3(-6.2, 0.13, 1.25),
      new THREE.Vector3(-4.8, 0.13, 2.5),
      new THREE.Vector3(-2.9, 0.13, 3.0),
      new THREE.Vector3(-0.7, 0.13, 2.1),
      new THREE.Vector3(1.1, 0.13, 0.75),
      new THREE.Vector3(0.2, 0.13, -0.75),
      new THREE.Vector3(-1.35, 0.13, -1.45)
    ];
    const curve = new THREE.CatmullRomCurve3(points, false, "centripetal", 0.34);
    const glowMaterial = new THREE.MeshBasicMaterial({ color: 0x1762ff, transparent: true, opacity: 0.62, blending: THREE.AdditiveBlending, depthWrite: false, depthTest: false });
    const coreMaterial = new THREE.MeshBasicMaterial({ color: 0x8ec5ff, transparent: true, opacity: 1, depthWrite: false, depthTest: false });
    const routeGroup = new THREE.Group();
    routeGroup.name = "BlueRoute";
    routeGroup.visible = false;
    root.add(routeGroup);
    blueRouteGroup = routeGroup;
    const glow = new THREE.Mesh(new THREE.TubeGeometry(curve, 96, 0.21, 7, false), glowMaterial);
    const core = new THREE.Mesh(new THREE.TubeGeometry(curve, 96, 0.070, 6, false), coreMaterial);
    glow.renderOrder = 12;
    core.renderOrder = 13;
    routeGroup.add(glow, core);
    const routeGlow = glowSprite(routeGroup, [-0.4, 0.22, 1.25], 9.0, blueGlowTexture, 0.23);
    routeGlow.material.depthTest = false;
    routeGlow.rotation.z = 0.35;

    const pulseMaterial = new THREE.MeshBasicMaterial({ color: 0xb8d8ff, transparent: true, opacity: 0.95 });
    for (let i = 0; i < 3; i += 1) {
      const pulse = new THREE.Mesh(new THREE.SphereGeometry(0.105, 12, 8), pulseMaterial.clone());
      pulse.position.copy(curve.getPointAt(i / 3));
      routeGroup.add(pulse);
      animated.push(function (time) {
        const t = (time * 0.085 + i / 3) % 1;
        pulse.position.copy(curve.getPointAt(t));
        pulse.position.y = 0.19;
        pulse.material.opacity = 0.55 + Math.sin(time * 5 + i) * 0.25;
      });
    }
    return curve;
  }

  function createAtlasActor(config) {
    const texture = new THREE.TextureLoader().load(config.url, function () {
      texture.needsUpdate = true;
    });
    texture.magFilter = THREE.NearestFilter;
    texture.minFilter = THREE.LinearFilter;
    texture.generateMipmaps = true;
    texture.wrapS = texture.wrapT = THREE.ClampToEdgeWrapping;
    texture.repeat.set(1 / config.columns, 1 / config.rows);
    texture.encoding = THREE.sRGBEncoding;

    const material = new THREE.SpriteMaterial({
      map: texture,
      color: config.tint || 0xffffff,
      transparent: true,
      alphaTest: 0.035,
      depthWrite: false
    });
    const sprite = new THREE.Sprite(material);
    sprite.scale.set(config.width, config.height, 1);
    sprite.center.set(0.5, 0.04);
    sprite.renderOrder = 6;

    const rootActor = new THREE.Group();
    rootActor.add(sprite);
    const shadow = new THREE.Mesh(
      new THREE.CircleGeometry(config.width * 0.28, 24),
      new THREE.MeshBasicMaterial({ color: 0x02070d, transparent: true, opacity: 0.48, depthWrite: false })
    );
    shadow.rotation.x = -Math.PI / 2;
    shadow.position.y = 0.045;
    shadow.scale.y = 0.52;
    rootActor.add(shadow);
    root.add(rootActor);

    const actor = {
      root: rootActor,
      sprite: sprite,
      texture: texture,
      columns: config.columns,
      rows: config.rows,
      rowMap: config.rowMap,
      frameCounts: config.frameCounts,
      fps: config.fps || 8,
      phase: config.phase || 0,
      height: config.height,
      baseY: 0.1,
      controlled: false,
      walk: null,
      action: "idle"
    };
    return actor;
  }

  function updateActorFrame(actor, action, time) {
    const row = actor.rowMap[action] === undefined ? actor.rowMap.idle : actor.rowMap[action];
    const count = actor.frameCounts[action] || actor.frameCounts.idle || 1;
    const frame = reduceMotion ? 0 : Math.floor(time * actor.fps + actor.phase) % count;
    actor.texture.offset.x = frame / actor.columns;
    actor.texture.offset.y = 1 - (row + 1) / actor.rows;
  }

  // ── 미션 연출 엔진 ──────────────────────────────────────────────
  // 원장(비트 스크립트)이 진실이고 무대는 그것을 재생만 한다.
  // 비트: walk/bubble/wait/handshake/gate/seed/follow/route/zoom/emit
  // 게이트 비트는 스크립트를 끝내고 주인의 결정을 기다린다 — 승인 없이는 아무것도 확정되지 않는다.
  const cast = {};
  let missionBeats = null;
  let missionIndex = -1;
  let missionPending = null;
  let missionWaitUntil = 0;
  let missionFollow = null;
  let missionHandshake = null;
  let missionCompletion = null;

  function emitMission(kind, detail) {
    window.dispatchEvent(new CustomEvent("hubble-mission", {
      detail: Object.assign({ kind: kind, time: Math.round(simTime * 10) / 10 }, detail || {})
    }));
  }

  function spawnSeedNotice() {
    if (!boardGroup) return;
    const notice = box(boardGroup, [0.62, 0.46, 0.05], [0, 1.02, 0.12], new THREE.MeshStandardMaterial({
      map: makeTextTexture("BETA", "#2c2417", "#efe0ba", "2 TESTERS"),
      emissive: new THREE.Color(0xf5e4bd),
      emissiveIntensity: 0.24,
      roughness: 0.7
    }), { castShadow: false });
    notice.rotation.z = -0.03;
    const pulse = glowSprite(boardGroup, [0, 1.05, 0.34], 1.9, warmGlowTexture, 0.5);
    const born = simTime;
    animated.push(function (time) {
      pulse.material.opacity = Math.max(0.14, 0.5 - (time - born) * 0.24);
    });
  }

  function startMissionBeat() {
    missionIndex += 1;
    missionPending = null;
    if (!missionBeats || missionIndex >= missionBeats.length) {
      missionBeats = null;
      emitMission("segment-complete", {});
      const completion = missionCompletion;
      missionCompletion = null;
      if (completion) completion();
      return;
    }
    const beat = missionBeats[missionIndex];
    if (beat.type !== "gate") emitMission("beat", { index: missionIndex, beat: beat });
    if (beat.type === "walk") {
      const actor = cast[beat.actor];
      if (!actor) { startMissionBeat(); return; }
      actor.controlled = true;
      actor.walk = { x: beat.to[0], z: beat.to[1], speed: beat.speed || 2.1 };
      missionPending = { kind: "walk", actor: beat.actor };
    } else if (beat.type === "bubble" || beat.type === "wait") {
      missionWaitUntil = simTime + (beat.s || 2.2);
      missionPending = { kind: "wait" };
    } else if (beat.type === "handshake") {
      const a = cast[beat.a];
      const b = cast[beat.b];
      if (a && b) {
        missionHandshake = {
          a: a, b: b, until: simTime + 1.5,
          ring: glowSprite(root, [(a.root.position.x + b.root.position.x) / 2, 1.0, (a.root.position.z + b.root.position.z) / 2], 2.4, warmGlowTexture, 0.55)
        };
      }
      missionWaitUntil = simTime + 1.6;
      missionPending = { kind: "wait" };
    } else if (beat.type === "gate") {
      missionBeats = null;
      missionCompletion = null;
      emitMission("gate", { beat: beat });
      return;
    } else {
      if (beat.type === "seed") spawnSeedNotice();
      if (beat.type === "follow") {
        missionFollow = beat.actor || null;
        if (missionFollow) {
          desiredZoom = beat.zoom || 1.26;
        } else {
          desiredTarget.copy(overviewTarget);
          desiredZoom = 1;
        }
      }
      if (beat.type === "route" && blueRouteGroup) blueRouteGroup.visible = beat.visible !== false;
      if (beat.type === "zoom") desiredZoom = beat.value || 1;
      startMissionBeat();
      return;
    }
  }

  function playMissionSegment(beats, completion) {
    if (disposed || !Array.isArray(beats) || !beats.length) return false;
    Object.keys(cast).forEach(function (id) {
      cast[id].controlled = true;
      cast[id].walk = null;
    });
    missionBeats = beats.slice();
    missionCompletion = typeof completion === "function" ? completion : null;
    missionIndex = -1;
    startMissionBeat();
    return true;
  }

  animated.push(function (time, delta) {
    Object.keys(cast).forEach(function (id) {
      const actor = cast[id];
      if (!actor.controlled) return;
      if (actor.walk) {
        const dx = actor.walk.x - actor.root.position.x;
        const dz = actor.walk.z - actor.root.position.z;
        const dist = Math.sqrt(dx * dx + dz * dz);
        const step = actor.walk.speed * delta;
        if (dist <= Math.max(step, 0.04)) {
          actor.root.position.x = actor.walk.x;
          actor.root.position.z = actor.walk.z;
          actor.walk = null;
          updateActorFrame(actor, "idle", time);
        } else {
          actor.root.position.x += dx / dist * step;
          actor.root.position.z += dz / dist * step;
          updateActorFrame(actor, Math.abs(dx) >= Math.abs(dz) ? (dx >= 0 ? "right" : "left") : (dz >= 0 ? "down" : "up"), time);
        }
      } else {
        updateActorFrame(actor, "idle", time);
      }
    });
    if (missionHandshake) {
      const hs = missionHandshake;
      const left = hs.until - time;
      if (left <= 0) {
        hs.a.root.position.y = hs.a.baseY;
        hs.b.root.position.y = hs.b.baseY;
        hs.ring.visible = false;
        missionHandshake = null;
      } else {
        const hop = Math.abs(Math.sin((1.5 - left) * 9)) * 0.09;
        hs.a.root.position.y = hs.a.baseY + hop;
        hs.b.root.position.y = hs.b.baseY + hop;
        hs.ring.material.opacity = 0.55 * Math.min(1, left / 1.5 + 0.2);
        hs.ring.scale.setScalar(2.4 + (1.5 - left) * 1.4);
      }
    }
    if (missionFollow && cast[missionFollow]) {
      const followed = cast[missionFollow].root.position;
      desiredTarget.set(followed.x, 1.35, followed.z);
    }
    if (missionPending) {
      if (missionPending.kind === "walk") {
        const actor = cast[missionPending.actor];
        if (!actor || !actor.walk) startMissionBeat();
      } else if (missionPending.kind === "wait" && time >= missionWaitUntil) {
        startMissionBeat();
      }
    }
  });

  // 결정론 재생: 패널/테스트에서 rAF 없이도 미션을 임의 초만큼 전진시킨다.
  function tickWorld(seconds) {
    if (disposed) return false;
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

  // ── Native Mission -> World Direction contract ──────────────────
  // Only a typed native snapshot projection may select a semantic sequence.
  // Coordinates and arbitrary beats never cross the bridge.
  const WORLD_DIRECTION_STAGES = Object.freeze([
    "home",
    "plaza_only",
    "approaching_beta_lab",
    "waiting_counterpart",
    "owner_checkpoint",
    "authorized_hold",
    "returned_result",
    "blocked"
  ]);

  function isSafeIdentifier(value) {
    return typeof value === "string"
      && /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/.test(value);
  }

  function isSafeRevision(value) {
    return typeof value === "string"
      && value.length > 0
      && value.length <= 512
      && !/[\u0000-\u001f\u007f]/.test(value);
  }

  function isWholeNumber(value) {
    return typeof value === "number" && Number.isInteger(value) && value >= 0;
  }

  function validateWorldDirection(command) {
    if (!command || typeof command !== "object" || Array.isArray(command)) return false;
    if (command.contract_version !== 1) return false;
    if (!isSafeRevision(command.revision)) return false;
    if (WORLD_DIRECTION_STAGES.indexOf(command.stage) < 0) return false;
    if (["transition", "settled"].indexOf(command.presentation_mode) < 0) return false;
    if (command.stage !== "returned_result" && command.presentation_mode !== "settled") return false;
    if (!isSafeIdentifier(command.mission_id)) return false;
    if (!isSafeIdentifier(command.disclosure_revision)) return false;
    if (!isSafeIdentifier(command.action_revision)) return false;
    if (!isWholeNumber(command.result_count) || !isWholeNumber(command.result_target)) return false;
    if (command.result_target < 1 || command.result_count > command.result_target) return false;
    if (command.demo_sandbox !== true) return false;

    const optionalIDs = [
      command.run_id,
      command.offer_id,
      command.connection_receipt_id,
      command.result_receipt_id,
      command.venue_id
    ];
    if (optionalIDs.some(function (value) { return value != null && !isSafeIdentifier(value); })) return false;

    const betaLabStages = [
      "approaching_beta_lab",
      "waiting_counterpart",
      "owner_checkpoint",
      "authorized_hold",
      "returned_result"
    ];
    const usesBetaLab = betaLabStages.indexOf(command.stage) >= 0;
    if (usesBetaLab) {
      if (command.run_id == null) return false;
      if (command.offer_id !== "beta-lab-offer") return false;
      if (command.venue_id !== "beta-truck") return false;
    } else if (command.venue_id != null) {
      return false;
    }

    if (command.stage === "home" && command.offer_id != null) return false;
    if (command.stage === "plaza_only"
        && (command.offer_id == null || command.offer_id === "beta-lab-offer")) return false;
    if (command.stage === "authorized_hold" && command.connection_receipt_id == null) return false;
    if (command.stage === "returned_result") {
      if (command.connection_receipt_id == null || command.result_receipt_id == null) return false;
      if (command.result_count < 1) return false;
    } else if (command.result_receipt_id != null) {
      return false;
    }
    return true;
  }

  function resetDirectionPerformer() {
    missionBeats = null;
    missionIndex = -1;
    missionPending = null;
    missionWaitUntil = 0;
    missionFollow = null;
    missionCompletion = null;
    if (missionHandshake) {
      missionHandshake.a.root.position.y = missionHandshake.a.baseY;
      missionHandshake.b.root.position.y = missionHandshake.b.baseY;
      missionHandshake.ring.visible = false;
      missionHandshake = null;
    }
    const kebi = cast.kebi;
    if (kebi) {
      kebi.controlled = true;
      kebi.walk = null;
      kebi.root.position.y = kebi.baseY;
      updateActorFrame(kebi, "idle", simTime);
    }
  }

  function setKebiAtRoute(t, visible) {
    const kebi = cast.kebi;
    if (!kebi || !missionRouteCurve) return false;
    const point = missionRouteCurve.getPointAt(Math.max(0, Math.min(1, t)));
    kebi.root.position.set(point.x, kebi.baseY, point.z);
    kebi.root.visible = visible !== false;
    kebi.walk = null;
    updateActorFrame(kebi, "idle", simTime);
    return true;
  }

  function routeWalkBeat(t, speed) {
    const point = missionRouteCurve.getPointAt(Math.max(0, Math.min(1, t)));
    return { type: "walk", actor: "kebi", to: [point.x, point.z], speed: speed || 2.15 };
  }

  function completeDirection(token, status, hideKebi) {
    if (token !== worldDirectionToken) return;
    worldDirectionState.status = status;
    worldDirectionState.completed = true;
    if (hideKebi && cast.kebi) cast.kebi.root.visible = false;
  }

  function applyWorldDirection(command) {
    if (disposed || !validateWorldDirection(command) || !cast.kebi || !missionRouteCurve) return false;
    if (worldDirectionState.revision === command.revision) return true;

    const token = ++worldDirectionToken;
    resetDirectionPerformer();
    worldDirectionState.revision = command.revision;
    worldDirectionState.stage = command.stage;
    worldDirectionState.runID = command.run_id || null;
    worldDirectionState.venueID = command.venue_id || null;
    worldDirectionState.status = "presenting";
    worldDirectionState.completed = false;

    if (command.stage === "home") {
      blueRouteGroup.visible = false;
      setKebiAtRoute(1, false);
      showOverview();
      storyTitle.textContent = petName + " is home and Night Bazaar is quiet.";
      storyDetail.textContent = "Start or select an allowlisted venue mission in Plaza.";
      completeDirection(token, "standby", true);
      return true;
    }

    if (command.stage === "plaza_only") {
      blueRouteGroup.visible = false;
      setKebiAtRoute(1, false);
      showOverview();
      storyTitle.textContent = "This lead stays in Plaza.";
      storyDetail.textContent = "No Night Bazaar venue is registered for this offer.";
      completeDirection(token, "plaza_only", true);
      return true;
    }

    if (command.stage === "blocked") {
      blueRouteGroup.visible = false;
      setKebiAtRoute(1, false);
      showOverview();
      storyTitle.textContent = petName + " stopped safely.";
      storyDetail.textContent = "The native Mission snapshot must be repaired before movement resumes.";
      completeDirection(token, "blocked", true);
      return true;
    }

    blueRouteGroup.visible = true;
    setKebiAtRoute(0.05, true);
    focusVenue("beta-truck");

    if (command.stage === "approaching_beta_lab") {
      setKebiAtRoute(1, true);
      storyTitle.textContent = petName + " is approaching Beta Lab.";
      storyDetail.textContent = "The approved venue mapping ends at the disclosure checkpoint.";
      if (reduceMotion) {
        setKebiAtRoute(0.05, true);
        completeDirection(token, "checkpoint_hold", false);
      } else {
        missionFollow = "kebi";
        desiredZoom = 1.22;
        playMissionSegment([
          routeWalkBeat(0.76, 2.25),
          routeWalkBeat(0.50, 2.20),
          routeWalkBeat(0.25, 2.10),
          routeWalkBeat(0.05, 1.90)
        ], function () {
          if (token !== worldDirectionToken) return;
          missionFollow = null;
          focusVenue("beta-truck");
          completeDirection(token, "checkpoint_hold", false);
        });
      }
      return true;
    }

    if (command.stage === "waiting_counterpart") {
      storyTitle.textContent = petName + " is waiting at Beta Lab.";
      storyDetail.textContent = "The counterpart owner replay has not arrived. " + petName + " does not advance.";
      completeDirection(token, "counterpart_hold", false);
      return true;
    }

    if (command.stage === "owner_checkpoint") {
      storyTitle.textContent = "Owner checkpoint.";
      storyDetail.textContent = "Bridge evidence is not execution. Approve the exact action in native UI.";
      completeDirection(token, "owner_hold", false);
      return true;
    }

    if (command.stage === "authorized_hold") {
      storyTitle.textContent = "One local turn is authorized.";
      storyDetail.textContent = petName + " remains here until native truth stores a Result Receipt.";
      completeDirection(token, "authorized_hold", false);
      return true;
    }

    if (command.stage === "returned_result") {
      storyTitle.textContent = petName + " is returning with a verified local result.";
      storyDetail.textContent = "The Result Receipt already exists in native RECORDS.";
      if (reduceMotion || command.presentation_mode === "settled") {
        setKebiAtRoute(1, false);
        blueRouteGroup.visible = false;
        showOverview();
        storyTitle.textContent = petName + " returned. The result is in RECORDS.";
        storyDetail.textContent = "Night Bazaar did not create or modify the Receipt.";
        completeDirection(token, "returned", true);
      } else {
        playMissionSegment([
          routeWalkBeat(0.25, 2.15),
          routeWalkBeat(0.52, 2.20),
          routeWalkBeat(0.78, 2.25),
          routeWalkBeat(1, 2.15)
        ], function () {
          if (token !== worldDirectionToken) return;
          blueRouteGroup.visible = false;
          showOverview();
          storyTitle.textContent = petName + " returned. The result is in RECORDS.";
          storyDetail.textContent = "Night Bazaar did not create or modify the Receipt.";
          completeDirection(token, "returned", true);
        });
      }
      return true;
    }

    return false;
  }

  function postWorldRuntimeReady() {
    try {
      const handler = window.webkit
        && window.webkit.messageHandlers
        && window.webkit.messageHandlers.hubbleScene;
      if (handler) {
        handler.postMessage({
          type: "world_runtime_ready",
          payload: { contract_version: 1 }
        });
      }
    } catch (_) {
      // Browser-only inspection has no native bridge.
    }
  }

  function addCharacters(route) {
    const main = createAtlasActor({
      url: petPresentation.atlasURL || "current-pet.webp",
      columns: 8,
      rows: 11,
      width: 1.78,
      height: 1.94,
      rowMap: { idle: 0, right: 1, left: 2, down: 7, up: 7 },
      frameCounts: { idle: 6, right: 8, left: 8, down: 6, up: 6 },
      fps: 9
    });
    main.root.position.copy(route.getPointAt(0));
    main.root.position.y = 0.12;
    main.baseY = 0.12;
    main.controlled = true;
    main.root.visible = false;
    cast.kebi = main;
    const nameTag = sign(main.root, String(petPresentation.name || "YOUR CODEX").toUpperCase(), [0.94, 0.24], [0, 1.67, 0], { background: "#07121f", foreground: "#eaf1f8", emissive: 0x0c2a55, emissiveIntensity: 0.5 });
    nameTag.material.depthTest = false;
    nameTag.renderOrder = 8;
    animated.push(function (time) {
      if (main.controlled) return;
      const travel = reduceMotion ? 0.42 : (1 - Math.cos(time * 0.22)) * 0.5;
      const point = route.getPointAt(travel);
      main.root.position.set(point.x, 0.12 + Math.sin(time * 8) * 0.012, point.z);
      const travelVelocity = Math.sin(time * 0.22);
      let direction = "idle";
      if (!reduceMotion && Math.abs(travelVelocity) > 0.02) {
        const tangent = route.getTangentAt(travel)
          .multiplyScalar(travelVelocity > 0 ? 1 : -1);
        direction = Math.abs(tangent.x) >= Math.abs(tangent.z)
          ? (tangent.x >= 0 ? "right" : "left")
          : (tangent.z >= 0 ? "down" : "up");
      }
      updateActorFrame(main, direction, time);
    });

    if (!FIDELITY_SPIKE_V0.includeAmbientNPCs) return;

    const npcConfigs = [
      { x: -0.2, z: 0.8, tint: 0xf5ead4, phase: 2, radius: 0.40 },
      { x: 4.0, z: 1.8, tint: 0xf1d7b7, phase: 5, radius: 0.52 },
      { x: 5.1, z: 5.7, tint: 0xffe6c1, phase: 8, radius: 0.34 },
      { x: -6.9, z: -0.05, tint: 0xe6d0ad, phase: 11, radius: 0.28 }
    ];
    npcConfigs.forEach(function (config, index) {
      const npc = createAtlasActor({
        url: "kebi_master_sheet.png",
        columns: 8,
        rows: 7,
      width: 1.34,
      height: 1.58,
        tint: config.tint,
        phase: config.phase,
        rowMap: { idle: 0, down: 0, up: 1, left: 2, right: 3 },
        frameCounts: { idle: 2, down: 3, up: 3, left: 8, right: 8 },
        fps: 5.5 + index * 0.35
      });
      npc.baseY = 0.10;
      npc.root.position.set(config.x, 0.10, config.z);
      cast["npc" + index] = npc;
      animated.push(function (time) {
        if (npc.controlled) return;
        const drift = reduceMotion ? 0 : Math.sin(time * (0.25 + index * 0.025) + index) * config.radius;
        npc.root.position.set(config.x + drift, 0.10, config.z + Math.cos(time * 0.18 + index) * config.radius * 0.32);
        const action = reduceMotion ? "idle" : Math.cos(time * (0.25 + index * 0.025) + index) >= 0 ? "right" : "left";
        updateActorFrame(npc, action, time);
      });
    });
  }

  function addScene() {
    addLighting();
    addStars();
    addGround();
    if (!FIDELITY_SPIKE_V0.enabled) addBackgroundCity();
    buildCity();
    addStreetLife();
    missionRouteCurve = addBlueRoute();
    addCharacters(missionRouteCurve);
  }

  function updateSize() {
    const width = Math.max(1, canvas.clientWidth);
    const height = Math.max(1, canvas.clientHeight);
    const aspect = width / height;
    const viewHeight = FIDELITY_SPIKE_V0.enabled ? 14.6 : 17.25;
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
    labelAnchors.forEach(function (anchor, id) {
      const label = document.querySelector('[data-focus="' + id + '"]');
      if (!label) return;
      const position = new THREE.Vector3();
      anchor.getWorldPosition(position);
      position.project(camera);
      const visible = position.z > -1 && position.z < 1;
      label.style.left = ((position.x * 0.5 + 0.5) * width) + "px";
      label.style.top = ((-position.y * 0.5 + 0.5) * height) + "px";
      label.classList.toggle("is-behind", !visible);
      label.classList.toggle("is-far", focusedVenue && focusedVenue !== id);
    });
    document.querySelectorAll("[data-actor-anchor]").forEach(function (element) {
      const actor = cast[element.dataset.actorAnchor];
      if (!actor) return;
      const position = new THREE.Vector3(
        actor.root.position.x,
        actor.root.position.y + (actor.height || 1.6) + 0.22,
        actor.root.position.z
      );
      position.project(camera);
      element.style.left = ((position.x * 0.5 + 0.5) * width) + "px";
      element.style.top = ((-position.y * 0.5 + 0.5) * height) + "px";
    });
  }

  function focusVenue(id) {
    const venue = venues.get(id);
    if (!venue) return false;
    const worldPosition = new THREE.Vector3();
    venue.group.getWorldPosition(worldPosition);
    desiredTarget.set(worldPosition.x, Math.max(1.4, worldPosition.y + 1.8), worldPosition.z + 0.15);
    desiredZoom = id === "beta-shop" ? 1.52 : id === "beta-truck" ? 1.62 : 1.42;
    focusedVenue = id;
    overviewButton.classList.remove("is-hidden");
    storyTitle.textContent = venue.copy.title;
    storyDetail.textContent = venue.copy.detail;
    return true;
  }

  function showOverview() {
    desiredTarget.copy(overviewTarget);
    desiredZoom = 1;
    focusedVenue = null;
    overviewButton.classList.add("is-hidden");
    storyTitle.textContent = FIDELITY_SPIKE_V0.enabled
      ? petName + " is opening Beta Lab for one honest first customer."
      : petName + " is taking the long way through the lights.";
    storyDetail.textContent = FIDELITY_SPIKE_V0.enabled
      ? "Follow the blue route from the food truck toward the first locked shop."
      : "Click a shop or follow the blue route.";
  }

  function updateCamera(delta) {
    const smoothing = 1 - Math.pow(0.0006, Math.min(delta, 0.05));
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
    stateLabel.textContent = paused ? "PAUSED" : "RUNNING";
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
    stateLabel.textContent = paused ? "PAUSED" : "RUNNING";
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

  function disposeWorld() {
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
    stateLabel.textContent = "DISPOSED";
    return true;
  }

  function debugState() {
    return {
      scene: "night_bazaar_v1",
      paused: paused,
      focusedVenue: focusedVenue,
      meshes: renderer.info.memory.geometries,
      textures: renderer.info.memory.textures,
      drawCalls: renderer.info.render.calls,
      assetReady: foodTruckAsset.status === "ready",
      assetError: foodTruckAsset.error,
      assetStatus: foodTruckAsset.status,
      triangles: foodTruckAsset.triangles,
      materials: foodTruckAsset.materials,
      assetDrawCalls: foodTruckAsset.drawCalls,
      assetMeshes: foodTruckAsset.meshes,
      heroInstalled: Boolean(betaTruckHeroGroup),
      fidelitySpike: FIDELITY_SPIKE_V0.enabled,
      visibleVenueCount: venues.size,
      ambientActorCount: Object.keys(cast).filter(function (id) { return id !== "kebi"; }).length,
      worldDirection: {
        revision: worldDirectionState.revision,
        stage: worldDirectionState.stage,
        runID: worldDirectionState.runID,
        venueID: worldDirectionState.venueID,
        status: worldDirectionState.status,
        completed: worldDirectionState.completed
      },
      kebiVisible: Boolean(cast.kebi && cast.kebi.root.visible),
      kebiPosition: cast.kebi ? {
        x: Math.round(cast.kebi.root.position.x * 1000) / 1000,
        z: Math.round(cast.kebi.root.position.z * 1000) / 1000
      } : null,
      pixelRatio: renderer.getPixelRatio(),
      remoteRequests: 0,
      codeRendered: true
    };
  }

  document.querySelectorAll("[data-focus]").forEach(function (button) {
    if (FIDELITY_SPIKE_V0.enabled && FIDELITY_SPIKE_V0.visibleVenueIDs.indexOf(button.dataset.focus) < 0) {
      button.hidden = true;
      return;
    }
    button.addEventListener("click", function () { focusVenue(button.dataset.focus); });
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
    if (hit && hit.object.userData.venue) focusVenue(hit.object.userData.venue);
  });

  window.addEventListener("resize", updateSize);
  window.addEventListener("hubble-suspend", function () { setPaused(true); });
  window.addEventListener("pagehide", disposeWorld, { once: true });
  document.addEventListener("visibilitychange", function () { setPaused(document.hidden); });

  window.HubbleWorld = Object.freeze({
    setPaused: setPaused,
    focus: focusVenue,
    overview: showOverview,
    debugState: debugState,
    dispose: disposeWorld,
    applyDirection: applyWorldDirection,
    tick: tickWorld
  });

  try {
    addScene();
    showOverview();
    loadFoodTruckHero();
    updateSize();
    renderer.compile(scene, camera);
    renderer.render(scene, camera);
    updateLabels();
    statusCard.classList.add("is-ready");
    window.setTimeout(function () { statusCard.classList.add("is-hidden"); }, 420);
    frameHandle = window.requestAnimationFrame(renderFrame);
    postWorldRuntimeReady();
  } catch (error) {
    statusCard.querySelector("strong").textContent = "Night Bazaar could not open";
    statusCard.querySelector("small").textContent = String(error && error.message ? error.message : error);
    stateLabel.textContent = "FAILED";
    throw error;
  }
})();
