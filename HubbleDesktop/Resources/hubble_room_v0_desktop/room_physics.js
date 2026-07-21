(function (root, factory) {
  "use strict";

  const api = factory();
  if (typeof module === "object" && module.exports) module.exports = api;
  if (root) root.HubbleRoomPhysics = api;
})(typeof window !== "undefined" ? window : globalThis, function () {
  "use strict";

  const VERSION = 1;
  const EPSILON = 1e-7;
  const TAU = Math.PI * 2;
  const DEFAULT_ACTOR_RADIUS = 0.22;
  const ROOM_BOUNDS = deepFreeze({ minX: -7.15, maxX: 7.15, minZ: -4.55, maxZ: 4.15 });
  const GRID = deepFreeze({
    minX: ROOM_BOUNDS.minX,
    maxX: ROOM_BOUNDS.maxX,
    minZ: ROOM_BOUNDS.minZ,
    maxZ: ROOM_BOUNDS.maxZ,
    cellSize: 0.1,
    columns: 144,
    rows: 88
  });

  const sofaStart = Math.PI * (-108 / 180);
  const sofaStride = Math.PI * (54 / 180);
  const sofaWidth = Math.PI * (49 / 180);

  const OBSTACLES = deepFreeze([
    { id: "front_right_cutaway", kind: "aabb", center: [4.70, 3.84], half: [2.48, 0.34] },
    { id: "entry_door", kind: "aabb", center: [-5.18, 2.58], half: [1.08, 0.25] },
    { id: "library", kind: "aabb", center: [-6.18, -4.28], half: [0.84, 0.42] },
    { id: "fireplace", kind: "aabb", center: [-3.46, -4.30], half: [1.88, 0.52] },
    { id: "bed", kind: "aabb", center: [-6.55, -1.46], half: [0.46, 1.07] },
    { id: "desk", kind: "aabb", center: [5.82, -1.54], half: [1.08, 0.46] },
    { id: "chair", kind: "circle", center: [5.10, -0.84], radius: 0.42 },
    { id: "snack_bar", kind: "aabb", center: [0.16, -4.30], half: [1.39, 0.48] },
    { id: "fridge", kind: "aabb", center: [-0.66, -4.20], half: [0.40, 0.36] },
    { id: "central_table", kind: "circle", center: [0.72, 0.48], radius: 0.92 },
    ...Array.from({ length: 4 }, function (_, index) {
      const start = sofaStart + index * sofaStride;
      return {
        id: "sofa_" + index,
        parentId: "sofa",
        kind: "annular_sector",
        center: [2.00, 0.55],
        innerRadius: 1.56,
        outerRadius: 3.08,
        start: start,
        end: start + sofaWidth
      };
    })
  ]);

  const INTERACTION_SLOTS = deepFreeze([
    {
      id: "sofa_left", targetId: "sofa", approach: [1.78, 1.81], anchor: [1.59, 2.86],
      facing: [0.18, -0.98], pose: "sit", verbs: ["sit", "talk", "relax"], capacity: 1
    },
    {
      id: "sofa_center", targetId: "sofa", approach: [3.13, 1.15], anchor: [4.07, 1.65],
      facing: [-0.88, -0.47], pose: "sit", verbs: ["sit", "talk", "relax"], capacity: 1
    },
    {
      id: "sofa_right", targetId: "sofa", approach: [2.48, -0.64], anchor: [2.88, -1.63],
      facing: [-0.38, 0.93], pose: "sit", verbs: ["sit", "talk", "relax"], capacity: 1
    },
    {
      id: "desk_chair", targetId: "desk", approach: [5.40, 0.00], anchor: [5.10, -0.84],
      facing: [0.72, -0.70], pose: "sit", verbs: ["sit", "talk", "study"], capacity: 1
    },
    {
      id: "chair_seat", targetId: "chair", approach: [5.40, 0.00], anchor: [5.10, -0.84],
      facing: [0.72, -0.70], pose: "sit", verbs: ["sit"], capacity: 1, claimGroup: "desk_chair"
    },
    {
      id: "bed_side", targetId: "bed", approach: [-5.20, -1.46], anchor: [-6.02, -1.46],
      facing: [-1, 0], pose: "sleep", verbs: ["sleep", "sit", "talk"], capacity: 1
    },
    {
      id: "fridge_door", targetId: "fridge", approach: [-0.66, -3.10], anchor: [-0.66, -3.74],
      facing: [0, -1], pose: "stand", verbs: ["eat", "open", "talk"], capacity: 1
    },
    {
      id: "snack_bar_end", targetId: "snack_bar", approach: [0.56, -3.04], anchor: [0.56, -3.72],
      facing: [0, -1], pose: "stand", verbs: ["eat", "talk"], capacity: 1
    },
    {
      id: "table_north", targetId: "central_table", approach: [0.72, 1.68], anchor: [0.72, 1.46],
      facing: [0, -1], pose: "stand", verbs: ["eat", "talk", "play"], capacity: 1
    },
    {
      id: "table_west", targetId: "central_table", approach: [-0.48, 0.48], anchor: [-0.28, 0.48],
      facing: [1, 0], pose: "stand", verbs: ["eat", "talk", "play"], capacity: 1
    },
    {
      id: "table_east", targetId: "central_table", approach: [1.92, 0.48], anchor: [1.72, 0.48],
      facing: [-1, 0], pose: "stand", verbs: ["eat", "talk", "play"], capacity: 1
    },
    {
      id: "window_view", targetId: "window", approach: [4.48, -3.58], anchor: [4.48, -4.34],
      facing: [0, -1], pose: "stand", verbs: ["look", "talk"], capacity: 2
    },
    {
      id: "note_board_front", targetId: "note_board", approach: [6.02, 0.20], anchor: [6.74, 0.20],
      facing: [1, 0], pose: "stand", verbs: ["talk", "write", "pin"], capacity: 1
    }
  ]);

  const NEIGHBORS = Object.freeze([
    Object.freeze({ dx: -1, dz: 0, cost: 1000 }),
    Object.freeze({ dx: 0, dz: -1, cost: 1000 }),
    Object.freeze({ dx: 1, dz: 0, cost: 1000 }),
    Object.freeze({ dx: 0, dz: 1, cost: 1000 }),
    Object.freeze({ dx: -1, dz: -1, cost: 1414 }),
    Object.freeze({ dx: 1, dz: -1, cost: 1414 }),
    Object.freeze({ dx: 1, dz: 1, cost: 1414 }),
    Object.freeze({ dx: -1, dz: 1, cost: 1414 })
  ]);

  function deepFreeze(value) {
    if (!value || typeof value !== "object" || Object.isFrozen(value)) return value;
    Object.freeze(value);
    Object.keys(value).forEach(function (key) { deepFreeze(value[key]); });
    return value;
  }

  function clone(value) {
    return JSON.parse(JSON.stringify(value));
  }

  function finitePoint(value) {
    return Array.isArray(value) && value.length === 2 &&
      Number.isFinite(value[0]) && Number.isFinite(value[1]);
  }

  function validIdentifier(value) {
    return typeof value === "string" && /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/.test(value);
  }

  function roundCoordinate(value) {
    return Math.round(value * 1000000) / 1000000;
  }

  function normalizeAngle(angle) {
    let result = angle % TAU;
    if (result < 0) result += TAU;
    return result;
  }

  function angleInRange(angle, start, end) {
    const normalized = normalizeAngle(angle);
    for (let offset = -TAU; offset <= TAU * 2; offset += TAU) {
      const candidate = normalized + offset;
      if (candidate >= start - EPSILON && candidate <= end + EPSILON) return true;
    }
    return false;
  }

  function pointSegmentDistance(point, start, end) {
    const vx = end[0] - start[0];
    const vz = end[1] - start[1];
    const lengthSquared = vx * vx + vz * vz;
    if (lengthSquared <= EPSILON) return Math.hypot(point[0] - start[0], point[1] - start[1]);
    const projection = Math.max(0, Math.min(1,
      ((point[0] - start[0]) * vx + (point[1] - start[1]) * vz) / lengthSquared));
    const closestX = start[0] + vx * projection;
    const closestZ = start[1] + vz * projection;
    return Math.hypot(point[0] - closestX, point[1] - closestZ);
  }

  function distanceToObstacle(point, obstacle) {
    const x = point[0];
    const z = point[1];
    if (obstacle.kind === "aabb") {
      const dx = Math.max(Math.abs(x - obstacle.center[0]) - obstacle.half[0], 0);
      const dz = Math.max(Math.abs(z - obstacle.center[1]) - obstacle.half[1], 0);
      return Math.hypot(dx, dz);
    }
    if (obstacle.kind === "circle") {
      return Math.max(0, Math.hypot(x - obstacle.center[0], z - obstacle.center[1]) - obstacle.radius);
    }
    if (obstacle.kind === "annular_sector") {
      const local = [x - obstacle.center[0], z - obstacle.center[1]];
      const radius = Math.hypot(local[0], local[1]);
      const angle = Math.atan2(local[1], local[0]);
      if (angleInRange(angle, obstacle.start, obstacle.end)) {
        if (radius < obstacle.innerRadius) return obstacle.innerRadius - radius;
        if (radius > obstacle.outerRadius) return radius - obstacle.outerRadius;
        return 0;
      }
      const starts = [obstacle.start, obstacle.end];
      let minimum = Infinity;
      starts.forEach(function (edge) {
        const direction = [Math.cos(edge), Math.sin(edge)];
        const inner = [direction[0] * obstacle.innerRadius, direction[1] * obstacle.innerRadius];
        const outer = [direction[0] * obstacle.outerRadius, direction[1] * obstacle.outerRadius];
        minimum = Math.min(minimum, pointSegmentDistance(local, inner, outer));
      });
      return minimum;
    }
    return 0;
  }

  function obstaclesAtPoint(point, actorRadius) {
    const radius = actorRadius === undefined ? DEFAULT_ACTOR_RADIUS : actorRadius;
    if (!finitePoint(point) || !Number.isFinite(radius) || radius < 0) return ["invalid_input"];
    return OBSTACLES.filter(function (obstacle) {
      return distanceToObstacle(point, obstacle) <= radius + EPSILON;
    }).map(function (obstacle) { return obstacle.id; });
  }

  function insideBounds(point, actorRadius) {
    const radius = actorRadius === undefined ? DEFAULT_ACTOR_RADIUS : actorRadius;
    return finitePoint(point) &&
      point[0] >= ROOM_BOUNDS.minX + radius - EPSILON &&
      point[0] <= ROOM_BOUNDS.maxX - radius + EPSILON &&
      point[1] >= ROOM_BOUNDS.minZ + radius - EPSILON &&
      point[1] <= ROOM_BOUNDS.maxZ - radius + EPSILON;
  }

  function isWalkablePoint(point, actorRadius) {
    return insideBounds(point, actorRadius) && obstaclesAtPoint(point, actorRadius).length === 0;
  }

  function validCell(cell) {
    return cell && Number.isInteger(cell.x) && Number.isInteger(cell.z) &&
      cell.x >= 0 && cell.x < GRID.columns && cell.z >= 0 && cell.z < GRID.rows;
  }

  function worldToCell(point) {
    if (!finitePoint(point)) return null;
    return {
      x: Math.max(0, Math.min(GRID.columns - 1, Math.round((point[0] - GRID.minX) / GRID.cellSize))),
      z: Math.max(0, Math.min(GRID.rows - 1, Math.round((point[1] - GRID.minZ) / GRID.cellSize)))
    };
  }

  function cellToWorld(cell) {
    if (!validCell(cell)) return null;
    return [
      roundCoordinate(GRID.minX + cell.x * GRID.cellSize),
      roundCoordinate(GRID.minZ + cell.z * GRID.cellSize)
    ];
  }

  function cellKey(cell) {
    return cell.z * GRID.columns + cell.x;
  }

  function cellFromKey(key) {
    return { x: key % GRID.columns, z: Math.floor(key / GRID.columns) };
  }

  function createWalkabilityContext(actorRadius) {
    const cache = new Map();
    return {
      radius: actorRadius,
      isWalkable: function (cell) {
        if (!validCell(cell)) return false;
        const key = cellKey(cell);
        if (!cache.has(key)) cache.set(key, isWalkablePoint(cellToWorld(cell), actorRadius));
        return cache.get(key);
      }
    };
  }

  function nearestWalkable(point, actorRadius, context) {
    if (!finitePoint(point)) return null;
    const ctx = context || createWalkabilityContext(actorRadius);
    let best = null;
    let bestDistance = Infinity;
    for (let z = 0; z < GRID.rows; z += 1) {
      for (let x = 0; x < GRID.columns; x += 1) {
        const cell = { x: x, z: z };
        if (!ctx.isWalkable(cell)) continue;
        const world = cellToWorld(cell);
        const dx = world[0] - point[0];
        const dz = world[1] - point[1];
        const distance = dx * dx + dz * dz;
        if (distance < bestDistance - EPSILON ||
            (Math.abs(distance - bestDistance) <= EPSILON &&
             (!best || z < best.z || (z === best.z && x < best.x)))) {
          best = cell;
          bestDistance = distance;
        }
      }
    }
    return best ? { cell: best, point: cellToWorld(best), distance: Math.sqrt(bestDistance) } : null;
  }

  function octile(from, to) {
    const dx = Math.abs(from.x - to.x);
    const dz = Math.abs(from.z - to.z);
    const diagonal = Math.min(dx, dz);
    return diagonal * 1414 + (Math.max(dx, dz) - diagonal) * 1000;
  }

  function compareOpen(left, right) {
    return left.f - right.f || left.h - right.h || left.g - right.g ||
      left.cell.z - right.cell.z || left.cell.x - right.cell.x;
  }

  function heapPush(heap, value) {
    heap.push(value);
    let index = heap.length - 1;
    while (index > 0) {
      const parent = Math.floor((index - 1) / 2);
      if (compareOpen(heap[parent], value) <= 0) break;
      heap[index] = heap[parent];
      index = parent;
    }
    heap[index] = value;
  }

  function heapPop(heap) {
    if (!heap.length) return null;
    const first = heap[0];
    const last = heap.pop();
    if (!heap.length) return first;
    let index = 0;
    while (true) {
      const left = index * 2 + 1;
      const right = left + 1;
      if (left >= heap.length) break;
      let child = left;
      if (right < heap.length && compareOpen(heap[right], heap[left]) < 0) child = right;
      if (compareOpen(last, heap[child]) <= 0) break;
      heap[index] = heap[child];
      index = child;
    }
    heap[index] = last;
    return first;
  }

  function reconstructPath(parentByKey, endKey) {
    const result = [];
    let key = endKey;
    while (key !== undefined) {
      result.push(cellFromKey(key));
      key = parentByKey.get(key);
    }
    result.reverse();
    return result;
  }

  function rawAStar(start, goal, context) {
    const startKey = cellKey(start);
    const goalKey = cellKey(goal);
    const open = [];
    const bestG = new Map([[startKey, 0]]);
    const parentByKey = new Map();
    const closed = new Set();
    const startH = octile(start, goal);
    heapPush(open, { cell: start, key: startKey, g: 0, h: startH, f: startH });

    while (open.length) {
      const current = heapPop(open);
      if (closed.has(current.key)) continue;
      if (current.g !== bestG.get(current.key)) continue;
      if (current.key === goalKey) return reconstructPath(parentByKey, goalKey);
      closed.add(current.key);

      NEIGHBORS.forEach(function (neighbor) {
        const next = { x: current.cell.x + neighbor.dx, z: current.cell.z + neighbor.dz };
        if (!context.isWalkable(next)) return;
        if (neighbor.dx !== 0 && neighbor.dz !== 0) {
          if (!context.isWalkable({ x: current.cell.x + neighbor.dx, z: current.cell.z }) ||
              !context.isWalkable({ x: current.cell.x, z: current.cell.z + neighbor.dz })) return;
        }
        const nextKey = cellKey(next);
        if (closed.has(nextKey)) return;
        const tentative = current.g + neighbor.cost;
        const old = bestG.get(nextKey);
        if (old !== undefined && tentative >= old) return;
        const h = octile(next, goal);
        bestG.set(nextKey, tentative);
        parentByKey.set(nextKey, current.key);
        heapPush(open, { cell: next, key: nextKey, g: tentative, h: h, f: tentative + h });
      });
    }
    return null;
  }

  function isSegmentWalkable(start, end, actorRadius) {
    if (!finitePoint(start) || !finitePoint(end)) return false;
    const distance = Math.hypot(end[0] - start[0], end[1] - start[1]);
    const steps = Math.max(1, Math.ceil(distance / (GRID.cellSize * 0.25)));
    let previousCell = null;
    for (let index = 0; index <= steps; index += 1) {
      const progress = index / steps;
      const point = [
        start[0] + (end[0] - start[0]) * progress,
        start[1] + (end[1] - start[1]) * progress
      ];
      if (!isWalkablePoint(point, actorRadius)) return false;
      const cell = worldToCell(point);
      if (previousCell && cell.x !== previousCell.x && cell.z !== previousCell.z) {
        if (!isWalkablePoint(cellToWorld({ x: cell.x, z: previousCell.z }), actorRadius) ||
            !isWalkablePoint(cellToWorld({ x: previousCell.x, z: cell.z }), actorRadius)) return false;
      }
      previousCell = cell;
    }
    return true;
  }

  function smoothPath(rawPoints, actorRadius) {
    if (!Array.isArray(rawPoints) || rawPoints.length < 3) return rawPoints ? rawPoints.slice() : [];
    const result = [rawPoints[0]];
    let anchor = 0;
    while (anchor < rawPoints.length - 1) {
      let candidate = rawPoints.length - 1;
      while (candidate > anchor + 1 &&
             !isSegmentWalkable(rawPoints[anchor], rawPoints[candidate], actorRadius)) candidate -= 1;
      result.push(rawPoints[candidate]);
      anchor = candidate;
    }
    return result;
  }

  function findPath(start, goal, options) {
    const settings = options || {};
    const actorRadius = settings.actorRadius === undefined ? DEFAULT_ACTOR_RADIUS : settings.actorRadius;
    if (!finitePoint(start) || !finitePoint(goal) || !Number.isFinite(actorRadius) ||
        actorRadius < 0.05 || actorRadius > 0.6) {
      return { ok: false, error: "invalid_path_request" };
    }
    const context = createWalkabilityContext(actorRadius);
    const correctedStart = nearestWalkable(start, actorRadius, context);
    const correctedGoal = nearestWalkable(goal, actorRadius, context);
    if (!correctedStart || !correctedGoal) return { ok: false, error: "no_walkable_endpoint" };
    const rawCells = rawAStar(correctedStart.cell, correctedGoal.cell, context);
    if (!rawCells) return { ok: false, error: "path_not_found" };
    const rawPoints = rawCells.map(cellToWorld);
    const points = smoothPath(rawPoints, actorRadius);
    const result = {
      ok: true,
      actorRadius: actorRadius,
      requestedStart: start.slice(),
      requestedGoal: goal.slice(),
      correctedStart: correctedStart.point,
      correctedGoal: correctedGoal.point,
      correctionDistance: {
        start: roundCoordinate(correctedStart.distance),
        goal: roundCoordinate(correctedGoal.distance)
      },
      rawCells: rawCells.map(function (cell) { return [cell.x, cell.z]; }),
      rawPoints: rawPoints,
      points: points
    };
    result.hash = stableHash(result);
    return result;
  }

  function getInteractionSlots(targetId, verb) {
    if (typeof targetId !== "string") return [];
    return INTERACTION_SLOTS.filter(function (slot) {
      return slot.targetId === targetId && (verb === undefined || slot.verbs.includes(verb));
    }).map(clone);
  }

  function createClaimState() {
    return { schemaVersion: 1, ownersBySlot: {}, slotByActor: {} };
  }

  function validClaimState(state) {
    return state && state.schemaVersion === 1 && state.ownersBySlot && state.slotByActor &&
      typeof state.ownersBySlot === "object" && typeof state.slotByActor === "object";
  }

  function selectionHash(value) {
    let hash = 2166136261;
    for (let index = 0; index < value.length; index += 1) {
      hash ^= value.charCodeAt(index);
      hash = Math.imul(hash, 16777619) >>> 0;
    }
    return hash >>> 0;
  }

  function claimInteractionSlot(state, request) {
    if (!validClaimState(state) || !request || !validIdentifier(request.actorId) ||
        !validIdentifier(request.targetId) || !validIdentifier(request.verb)) {
      return { ok: false, error: "invalid_claim_request" };
    }
    const targetSlots = getInteractionSlots(request.targetId);
    if (!targetSlots.length) return { ok: false, error: "unknown_target" };
    const eligible = targetSlots.filter(function (slot) { return slot.verbs.includes(request.verb); });
    if (!eligible.length) return { ok: false, error: "invalid_action_target" };

    const previousSlotId = state.slotByActor[request.actorId];
    if (previousSlotId) {
      const previous = INTERACTION_SLOTS.find(function (slot) { return slot.id === previousSlotId; });
      if (previous && previous.targetId === request.targetId && previous.verbs.includes(request.verb)) {
        return { ok: true, idempotent: true, slot: clone(previous) };
      }
      return { ok: false, error: "actor_already_claimed" };
    }

    eligible.sort(function (left, right) { return left.id.localeCompare(right.id); });
    const offset = selectionHash(request.actorId + "|" + request.targetId + "|" + request.verb) % eligible.length;
    for (let index = 0; index < eligible.length; index += 1) {
      const slot = eligible[(offset + index) % eligible.length];
      const claimKey = slot.claimGroup || slot.id;
      const owners = state.ownersBySlot[claimKey] || [];
      if (owners.length >= slot.capacity) continue;
      owners.push(request.actorId);
      owners.sort();
      state.ownersBySlot[claimKey] = owners;
      state.slotByActor[request.actorId] = slot.id;
      return { ok: true, idempotent: false, slot: clone(slot) };
    }
    return { ok: false, error: "slot_capacity_exhausted" };
  }

  function releaseInteractionSlot(state, actorId) {
    if (!validClaimState(state) || !validIdentifier(actorId)) return { ok: false, error: "invalid_release_request" };
    const slotId = state.slotByActor[actorId];
    if (!slotId) return { ok: true, released: false };
    const slot = INTERACTION_SLOTS.find(function (entry) { return entry.id === slotId; });
    const claimKey = slot ? (slot.claimGroup || slot.id) : slotId;
    const owners = state.ownersBySlot[claimKey] || [];
    const remaining = owners.filter(function (owner) { return owner !== actorId; });
    if (remaining.length) state.ownersBySlot[claimKey] = remaining;
    else delete state.ownersBySlot[claimKey];
    delete state.slotByActor[actorId];
    return { ok: true, released: true, slotId: slotId };
  }

  function stableStringify(value) {
    if (value === null || typeof value !== "object") return JSON.stringify(value);
    if (Array.isArray(value)) return "[" + value.map(stableStringify).join(",") + "]";
    return "{" + Object.keys(value).sort().map(function (key) {
      return JSON.stringify(key) + ":" + stableStringify(value[key]);
    }).join(",") + "}";
  }

  function stableHash(value) {
    const text = stableStringify(value);
    let hash = 2166136261;
    for (let index = 0; index < text.length; index += 1) {
      hash ^= text.charCodeAt(index);
      hash = Math.imul(hash, 16777619) >>> 0;
    }
    return (hash >>> 0).toString(16).padStart(8, "0");
  }

  function debugSerialize(value) {
    return stableStringify({
      physicsVersion: VERSION,
      roomBounds: ROOM_BOUNDS,
      actorRadius: DEFAULT_ACTOR_RADIUS,
      obstacles: OBSTACLES,
      interactionSlots: INTERACTION_SLOTS,
      value: value
    });
  }

  return Object.freeze({
    VERSION: VERSION,
    ROOM_BOUNDS: ROOM_BOUNDS,
    GRID: GRID,
    DEFAULT_ACTOR_RADIUS: DEFAULT_ACTOR_RADIUS,
    OBSTACLES: OBSTACLES,
    INTERACTION_SLOTS: INTERACTION_SLOTS,
    distanceToObstacle: distanceToObstacle,
    obstaclesAtPoint: obstaclesAtPoint,
    insideBounds: insideBounds,
    isWalkablePoint: isWalkablePoint,
    worldToCell: worldToCell,
    cellToWorld: cellToWorld,
    nearestWalkable: function (point, actorRadius) {
      const radius = actorRadius === undefined ? DEFAULT_ACTOR_RADIUS : actorRadius;
      return nearestWalkable(point, radius, createWalkabilityContext(radius));
    },
    isSegmentWalkable: isSegmentWalkable,
    smoothPath: smoothPath,
    findPath: findPath,
    getInteractionSlots: getInteractionSlots,
    createClaimState: createClaimState,
    claimInteractionSlot: claimInteractionSlot,
    releaseInteractionSlot: releaseInteractionSlot,
    stableStringify: stableStringify,
    stableHash: stableHash,
    debugSerialize: debugSerialize
  });
});
