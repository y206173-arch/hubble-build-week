(function (root, factory) {
  "use strict";
  const api = factory();
  if (typeof module === "object" && module.exports) module.exports = api;
  if (root && typeof root === "object") root.HubbleAvatarRegistry = api;
})(typeof globalThis !== "undefined" ? globalThis : this, function () {
  "use strict";

  const CONTRACT_VERSION = 1;
  const ROW_NAMES = Object.freeze([
    "idle",
    "walk_down",
    "walk_up",
    "walk_right",
    "walk_left",
    "sit",
    "sleep",
    "talk",
    "eat",
    "poke",
    "react",
    "wave"
  ]);
  const ROW_NAME_SET = new Set(ROW_NAMES);
  const IDENTIFIER = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
  const SEMVER = /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-[0-9A-Za-z.-]+)?$/;
  const SAFE_ATLAS_PATH = /^(?!\/)(?!.*(?:^|\/)\.\.(?:\/|$))[A-Za-z0-9._/-]+\.(?:png|webp)$/;
  const TOP_LEVEL_KEYS = Object.freeze([
    "avatar_asset_id", "version", "atlas_path", "grid", "cell", "rows", "fps",
    "baseline", "visual_scale", "collision_radius", "mirror_safe", "anchors"
  ]);
  const POINT_KEYS = Object.freeze(["x", "y"]);
  const LEGACY_ROW_INDEX = Object.freeze({
    idle: 0,
    walk_down: 0,
    walk_up: 1,
    walk_right: 3,
    walk_left: 2,
    sit: 0,
    sleep: 0,
    talk: 6,
    eat: 0,
    poke: 5,
    react: 6,
    wave: 6
  });
  const LEGACY_FRAMES = Object.freeze({
    idle: Object.freeze([0, 1]),
    walk_down: Object.freeze([0, 1, 2]),
    walk_up: Object.freeze([0, 1, 2]),
    walk_right: Object.freeze([0, 1, 2, 3, 4, 5, 6, 7]),
    walk_left: Object.freeze([0, 1, 2, 3, 4, 5, 6, 7]),
    sit: Object.freeze([1]),
    sleep: Object.freeze([1]),
    talk: Object.freeze([0, 1]),
    eat: Object.freeze([0, 1]),
    poke: Object.freeze([0, 1]),
    react: Object.freeze([0, 1]),
    wave: Object.freeze([0, 1])
  });
  const CODEX_V2_ROW_INDEX = Object.freeze({
    idle: 0,
    walk_down: 7,
    walk_up: 7,
    walk_right: 1,
    walk_left: 2,
    sit: 6,
    sleep: 5,
    talk: 8,
    eat: 8,
    poke: 3,
    react: 4,
    wave: 3
  });
  const CODEX_V2_FRAMES = Object.freeze({
    idle: Object.freeze([0, 1, 2, 3, 4, 5]),
    walk_down: Object.freeze([0, 1, 2, 3, 4, 5]),
    walk_up: Object.freeze([0, 1, 2, 3, 4, 5]),
    walk_right: Object.freeze([0, 1, 2, 3, 4, 5, 6, 7]),
    walk_left: Object.freeze([0, 1, 2, 3, 4, 5, 6, 7]),
    sit: Object.freeze([0, 1, 2, 3, 4, 5]),
    sleep: Object.freeze([0, 1, 2, 3, 4, 5, 6, 7]),
    talk: Object.freeze([0, 1, 2, 3, 4, 5]),
    eat: Object.freeze([0, 1, 2, 3, 4, 5]),
    poke: Object.freeze([0, 1, 2, 3]),
    react: Object.freeze([0, 1, 2, 3, 4]),
    wave: Object.freeze([0, 1, 2, 3])
  });
  const DEFAULT_FPS = Object.freeze({
    idle: 2,
    walk_down: 6,
    walk_up: 6,
    walk_right: 10,
    walk_left: 10,
    sit: 1,
    sleep: 2,
    talk: 8,
    eat: 5,
    poke: 8,
    react: 8,
    wave: 8
  });

  function isObject(value) {
    return value !== null && typeof value === "object" && !Array.isArray(value);
  }

  function isFiniteNumber(value) {
    return typeof value === "number" && Number.isFinite(value);
  }

  function ownKeysExactly(value, expected) {
    if (!isObject(value)) return false;
    const keys = Object.keys(value).sort();
    const target = Array.from(expected).sort();
    return keys.length === target.length && keys.every(function (key, index) {
      return key === target[index];
    });
  }

  function clone(value) {
    return JSON.parse(JSON.stringify(value));
  }

  function deepFreeze(value) {
    if (!value || typeof value !== "object" || Object.isFrozen(value)) return value;
    Object.freeze(value);
    Object.keys(value).forEach(function (key) { deepFreeze(value[key]); });
    return value;
  }

  function validateManifest(manifest) {
    const errors = [];
    function fail(path, reason) { errors.push(path + ": " + reason); }

    if (!isObject(manifest)) {
      return { ok: false, errors: ["manifest: expected object"] };
    }
    if (!ownKeysExactly(manifest, TOP_LEVEL_KEYS)) {
      fail("manifest", "required fields must be exact; unknown or missing field");
    }
    if (!IDENTIFIER.test(manifest.avatar_asset_id || "")) fail("avatar_asset_id", "invalid identifier");
    if (!SEMVER.test(manifest.version || "")) fail("version", "expected semantic version");
    if (typeof manifest.atlas_path !== "string" || !SAFE_ATLAS_PATH.test(manifest.atlas_path) ||
        manifest.atlas_path.includes("//") || manifest.atlas_path.includes("\\")) {
      fail("atlas_path", "expected safe relative PNG path");
    }

    if (!ownKeysExactly(manifest.grid, ["cols", "rows"])) fail("grid", "expected cols and rows only");
    if (!ownKeysExactly(manifest.cell, ["w", "h"])) fail("cell", "expected w and h only");
    const isV1 = Boolean(manifest.grid && manifest.grid.cols === 8 && manifest.grid.rows === 12 &&
      manifest.cell && manifest.cell.w === 192 && manifest.cell.h === 208);
    const isLegacy = Boolean(manifest.grid && manifest.grid.cols === 8 && manifest.grid.rows === 7 &&
      manifest.cell && manifest.cell.w === 210 && manifest.cell.h === 212);
    const isCodexV2 = Boolean(manifest.grid && manifest.grid.cols === 8 && manifest.grid.rows === 11 &&
      manifest.cell && manifest.cell.w === 96 && manifest.cell.h === 104);
    if (!isV1 && !isLegacy && !isCodexV2) {
      fail("layout", "expected V1 8x12, compact Codex Pet V2 8x11, or legacy Kebi 8x7");
    }

    if (!Number.isInteger(manifest.baseline) || !manifest.cell || manifest.baseline < 1 ||
        manifest.baseline > manifest.cell.h) fail("baseline", "must be an integer inside the cell");
    if (!isFiniteNumber(manifest.visual_scale) || manifest.visual_scale <= 0 || manifest.visual_scale > 3) {
      fail("visual_scale", "must be finite and in (0, 3]");
    }
    if (!isFiniteNumber(manifest.collision_radius) || manifest.collision_radius <= 0 ||
        manifest.collision_radius > 2) fail("collision_radius", "must be finite and in (0, 2]");
    if (typeof manifest.mirror_safe !== "boolean") fail("mirror_safe", "expected boolean");

    if (!ownKeysExactly(manifest.anchors, ["feet", "head", "hand", "seat"])) {
      fail("anchors", "expected feet, head, hand, and seat only");
    } else {
      ["feet", "head", "hand", "seat"].forEach(function (name) {
        const point = manifest.anchors[name];
        if (!ownKeysExactly(point, POINT_KEYS) || !isFiniteNumber(point.x) || !isFiniteNumber(point.y) ||
            !manifest.cell || point.x < 0 || point.x > manifest.cell.w || point.y < 0 || point.y > manifest.cell.h) {
          fail("anchors." + name, "must be a finite point inside the cell");
        }
      });
    }

    if (!ownKeysExactly(manifest.fps, ROW_NAMES)) {
      fail("fps", "expected one exact value for every action row");
    } else {
      ROW_NAMES.forEach(function (name) {
        const value = manifest.fps[name];
        if (!isFiniteNumber(value) || value <= 0 || value > 30) fail("fps." + name, "must be finite and in (0, 30]");
      });
    }

    if (!Array.isArray(manifest.rows) || manifest.rows.length !== ROW_NAMES.length) {
      fail("rows", "expected exactly 12 logical action rows");
    } else {
      const seenNames = new Set();
      manifest.rows.forEach(function (row, index) {
        const path = "rows[" + index + "]";
        if (!ownKeysExactly(row, ["name", "row_index", "frames", "loop"])) {
          fail(path, "expected name, row_index, frames, and loop only");
          return;
        }
        if (!ROW_NAME_SET.has(row.name) || seenNames.has(row.name)) {
          fail(path + ".name", "unknown or duplicate action row");
        } else {
          seenNames.add(row.name);
        }
        const expectedRowIndex = isLegacy ? LEGACY_ROW_INDEX[row.name] :
          isCodexV2 ? CODEX_V2_ROW_INDEX[row.name] : ROW_NAMES.indexOf(row.name);
        if (!Number.isInteger(row.row_index) || row.row_index !== expectedRowIndex ||
            !manifest.grid || row.row_index < 0 || row.row_index >= manifest.grid.rows) {
          fail(path + ".row_index", "does not match the selected atlas layout");
        }
        if (!Array.isArray(row.frames) || row.frames.length < 1 || row.frames.length > 8 ||
            !manifest.grid || row.frames.some(function (column) {
              return !Number.isInteger(column) || column < 0 || column >= manifest.grid.cols;
            }) || new Set(row.frames).size !== row.frames.length) {
          fail(path + ".frames", "expected 1-8 unique atlas columns");
        }
        if (typeof row.loop !== "boolean") fail(path + ".loop", "expected boolean");
      });
      ROW_NAMES.forEach(function (name) {
        if (!seenNames.has(name)) fail("rows", "missing action row " + name);
      });
    }
    return { ok: errors.length === 0, errors: errors };
  }

  function assertValidManifest(manifest) {
    const result = validateManifest(manifest);
    if (!result.ok) {
      const error = new TypeError("Invalid Hubble Avatar V1 manifest: " + result.errors.join("; "));
      error.validationErrors = result.errors.slice();
      throw error;
    }
    return manifest;
  }

  function normalizeDirection(direction) {
    if (direction === undefined || direction === null) return "down";
    if (["down", "up", "right", "left"].includes(direction)) return direction;
    if (!isObject(direction) || !isFiniteNumber(direction.x) || !isFiniteNumber(direction.z) ||
        (direction.x === 0 && direction.z === 0)) {
      throw new TypeError("direction must be down/up/right/left or a non-zero finite {x,z} vector");
    }
    if (Math.abs(direction.x) > Math.abs(direction.z)) return direction.x < 0 ? "left" : "right";
    return direction.z < 0 ? "up" : "down";
  }

  function resolveAction(action, direction) {
    if (action === "walk" || action === "approach" || action === "avoid") {
      return "walk_" + normalizeDirection(direction);
    }
    if (!ROW_NAME_SET.has(action)) throw new TypeError("unknown avatar action: " + String(action));
    return action;
  }

  function resolveFrame(manifest, request) {
    assertValidManifest(manifest);
    return resolveValidatedFrame(manifest, request);
  }

  function resolveValidatedFrame(manifest, request) {
    if (!isObject(request)) throw new TypeError("frame request must be an object");
    const allowedRequestKeys = ["action", "direction", "elapsed_ms"];
    const unknownRequestKey = Object.keys(request).find(function (key) { return !allowedRequestKeys.includes(key); });
    if (unknownRequestKey) throw new TypeError("unknown frame request field: " + unknownRequestKey);
    if (!isFiniteNumber(request.elapsed_ms) || request.elapsed_ms < 0) {
      throw new TypeError("elapsed_ms must be a finite non-negative number");
    }
    const actionName = resolveAction(request.action, request.direction);
    const row = manifest.rows.find(function (candidate) { return candidate.name === actionName; });
    if (!row) throw new Error("validated manifest is missing action row " + actionName);
    const elapsedFrame = Math.floor(request.elapsed_ms * manifest.fps[actionName] / 1000);
    const logicalFrame = row.loop ? elapsedFrame % row.frames.length : Math.min(elapsedFrame, row.frames.length - 1);
    const column = row.frames[logicalFrame];
    const rowIndex = row.row_index;
    return Object.freeze({
      avatar_asset_id: manifest.avatar_asset_id,
      version: manifest.version,
      atlas_path: manifest.atlas_path,
      action: actionName,
      direction: actionName.indexOf("walk_") === 0 ? actionName.slice(5) : normalizeDirection(request.direction),
      logical_frame: logicalFrame,
      column: column,
      row: rowIndex,
      pixel: Object.freeze({
        x: column * manifest.cell.w,
        y: rowIndex * manifest.cell.h,
        w: manifest.cell.w,
        h: manifest.cell.h
      }),
      uv: Object.freeze({
        offset_x: column / manifest.grid.cols,
        offset_y: 1 - ((rowIndex + 1) / manifest.grid.rows),
        repeat_x: 1 / manifest.grid.cols,
        repeat_y: 1 / manifest.grid.rows
      }),
      anchors: manifest.anchors,
      baseline: manifest.baseline,
      visual_scale: manifest.visual_scale,
      collision_radius: manifest.collision_radius
    });
  }

  function createLegacyKebiManifest(options) {
    const input = options || {};
    const allowed = ["avatar_asset_id", "version", "atlas_path", "visual_scale", "collision_radius"];
    const unknown = Object.keys(input).find(function (key) { return !allowed.includes(key); });
    if (unknown) throw new TypeError("unknown legacy manifest option: " + unknown);
    const rows = ROW_NAMES.map(function (name) {
      return {
        name: name,
        row_index: LEGACY_ROW_INDEX[name],
        frames: Array.from(LEGACY_FRAMES[name]),
        loop: !["sit", "sleep", "poke", "react"].includes(name)
      };
    });
    const manifest = {
      avatar_asset_id: input.avatar_asset_id || "kebi.master.legacy",
      version: input.version || "1.0.0-legacy",
      atlas_path: input.atlas_path || "kebi_master_sheet.png",
      grid: { cols: 8, rows: 7 },
      cell: { w: 210, h: 212 },
      rows: rows,
      fps: Object.assign({}, DEFAULT_FPS),
      baseline: 200,
      visual_scale: input.visual_scale === undefined ? 1.16 : input.visual_scale,
      collision_radius: input.collision_radius === undefined ? 0.22 : input.collision_radius,
      mirror_safe: true,
      anchors: {
        feet: { x: 105, y: 200 },
        head: { x: 105, y: 38 },
        hand: { x: 154, y: 116 },
        seat: { x: 105, y: 158 }
      }
    };
    assertValidManifest(manifest);
    return deepFreeze(manifest);
  }

  function createCodexPetV2Manifest(options) {
    const input = options || {};
    const allowed = ["avatar_asset_id", "version", "atlas_path", "visual_scale", "collision_radius"];
    const unknown = Object.keys(input).find(function (key) { return !allowed.includes(key); });
    if (unknown) throw new TypeError("unknown Codex Pet V2 manifest option: " + unknown);
    const manifest = {
      avatar_asset_id: input.avatar_asset_id || "founder.kebi.codex.v2",
      version: input.version || "2.0.0-hubble-adapter",
      atlas_path: input.atlas_path || "avatars/founder_kebi_v2_runtime.png",
      grid: { cols: 8, rows: 11 },
      cell: { w: 96, h: 104 },
      rows: ROW_NAMES.map(function (name) {
        return {
          name: name,
          row_index: CODEX_V2_ROW_INDEX[name],
          frames: Array.from(CODEX_V2_FRAMES[name]),
          loop: ["idle", "walk_down", "walk_up", "walk_right", "walk_left", "talk", "eat", "wave"].includes(name)
        };
      }),
      fps: Object.assign({}, DEFAULT_FPS),
      baseline: 98,
      visual_scale: input.visual_scale === undefined ? 0.94 : input.visual_scale,
      collision_radius: input.collision_radius === undefined ? 0.22 : input.collision_radius,
      mirror_safe: false,
      anchors: {
        feet: { x: 48, y: 98 },
        head: { x: 48, y: 16 },
        hand: { x: 71, y: 56 },
        seat: { x: 48, y: 78 }
      }
    };
    assertValidManifest(manifest);
    return deepFreeze(manifest);
  }

  function createRegistry(initialManifests) {
    const manifests = new Map();
    const registry = {
      register: function (manifest) {
        assertValidManifest(manifest);
        if (manifests.has(manifest.avatar_asset_id)) {
          throw new Error("avatar_asset_id already registered: " + manifest.avatar_asset_id);
        }
        const stored = deepFreeze(clone(manifest));
        manifests.set(stored.avatar_asset_id, stored);
        return stored;
      },
      has: function (avatarAssetID) { return manifests.has(avatarAssetID); },
      get: function (avatarAssetID) { return manifests.get(avatarAssetID) || null; },
      list: function () { return Object.freeze(Array.from(manifests.keys()).sort()); },
      resolve: function (avatarAssetID, request) {
        const manifest = manifests.get(avatarAssetID);
        if (!manifest) throw new Error("unregistered avatar_asset_id: " + avatarAssetID);
        return resolveValidatedFrame(manifest, request);
      }
    };
    Object.freeze(registry);
    if (initialManifests !== undefined) {
      if (!Array.isArray(initialManifests)) throw new TypeError("initialManifests must be an array");
      initialManifests.forEach(function (manifest) { registry.register(manifest); });
    }
    return registry;
  }

  return Object.freeze({
    CONTRACT_VERSION: CONTRACT_VERSION,
    ROW_NAMES: ROW_NAMES,
    DEFAULT_FPS: DEFAULT_FPS,
    validateManifest: validateManifest,
    assertValidManifest: assertValidManifest,
    normalizeDirection: normalizeDirection,
    resolveAction: resolveAction,
    resolveFrame: resolveFrame,
    createLegacyKebiManifest: createLegacyKebiManifest,
    createCodexPetV2Manifest: createCodexPetV2Manifest,
    createRegistry: createRegistry
  });
});
