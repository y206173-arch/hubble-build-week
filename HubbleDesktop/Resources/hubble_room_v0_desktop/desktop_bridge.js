(function () {
  "use strict";

  const mark = document.createElement("div");
  mark.id = "desktop-runtime-mark";
  mark.textContent = "FRIEND ROOM · REAL-TIME MESH";
  mark.setAttribute("aria-label", "Hubble Friend Room real-time mesh runtime active");
  document.body.appendChild(mark);

  let readyPosted = false;
  let readyPoll = 0;
  let introductionMode = false;
  const IDENTIFIER = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
  const RESULT_HASH = /^[0-9a-f]{8}$/;
  const OUTBOUND_ALLOWLIST = new Set([
    "scene_ready",
    "pause_changed",
    "replay_started",
    "replay_finished"
  ]);

  function post(type, payload) {
    if (!OUTBOUND_ALLOWLIST.has(type)) return false;
    const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.hubbleScene;
    if (handler && typeof handler.postMessage === "function") {
      handler.postMessage({ type: type, payload: payload });
      return true;
    }
    return false;
  }

  function isIdentifier(value) {
    return typeof value === "string" && IDENTIFIER.test(value);
  }

  function sanitizedRoomEnvelope(value) {
    if (!value || typeof value !== "object" || Array.isArray(value) ||
        !value.payload || typeof value.payload !== "object" || Array.isArray(value.payload)) return null;
    const payload = value.payload;
    if (value.type === "replay_started") {
      if (!isIdentifier(payload.room_id) || !isIdentifier(payload.event_id) ||
          !Number.isSafeInteger(payload.seed) || payload.seed < 0) return null;
      return {
        type: value.type,
        payload: {
          room_id: payload.room_id,
          event_id: payload.event_id,
          seed: payload.seed
        }
      };
    }
    if (value.type === "replay_finished") {
      if (!isIdentifier(payload.room_id) || !isIdentifier(payload.event_id) ||
          !Number.isSafeInteger(payload.seed) || payload.seed < 0 ||
          typeof payload.result_hash !== "string" ||
          !RESULT_HASH.test(payload.result_hash) ||
          !Array.isArray(payload.trace_ids) || payload.trace_ids.length < 1 || payload.trace_ids.length > 64) return null;
      const traceIDs = [];
      const seen = new Set();
      for (const traceID of payload.trace_ids) {
        if (!isIdentifier(traceID) || seen.has(traceID)) return null;
        seen.add(traceID);
        traceIDs.push(traceID);
      }
      return {
        type: value.type,
        payload: {
          room_id: payload.room_id,
          event_id: payload.event_id,
          seed: payload.seed,
          result_hash: payload.result_hash,
          trace_ids: traceIDs
        }
      };
    }
    return null;
  }

  function forwardRoomMessage(event) {
    const envelope = sanitizedRoomEnvelope(event && event.detail);
    if (envelope) post(envelope.type, envelope.payload);
  }

  function setPaused(paused) {
    document.body.dataset.desktopSuspended = String(Boolean(paused));
    if (window.HubbleRoom && typeof window.HubbleRoom.setPaused === "function") {
      window.HubbleRoom.setPaused(Boolean(paused));
    }
    post("pause_changed", { scene: "rooms", paused: Boolean(paused) });
  }

  function applyIntroductionMode(enabled) {
    introductionMode = Boolean(enabled);
    const brand = document.querySelector(".brand-block strong");
    const clock = document.getElementById("room-clock");
    const eventTitle = document.getElementById("event-title");
    const eventReason = document.getElementById("event-reason");
    const mark = document.getElementById("desktop-runtime-mark");
    if (brand) brand.textContent = introductionMode ? "BETA TEST INTRODUCTION" : "FRIEND HIDEOUT";
    if (clock) clock.textContent = introductionMode ? "OWNER-APPROVED · LOCAL DEMO" : "TONIGHT · ALL THREE TOGETHER";
    if (eventTitle) eventTitle.textContent = introductionMode ? "MEET HERMES AND CLAUDE" : "THE LAST SNACK IN THE FRIDGE";
    if (eventReason) {
      eventReason.textContent = introductionMode
        ? "This social room opened only after both local owners approved the introduction."
        : "My Codex remembered that I wished for a friend who would reach out first.";
    }
    if (mark) mark.textContent = introductionMode ? "APPROVED INTRODUCTION · REAL-TIME MESH" : "FRIEND ROOM · REAL-TIME MESH";
    document.body.dataset.introductionMode = String(introductionMode);
    return true;
  }

  function reportReadyWhenInstalled() {
    if (readyPosted || !window.HubbleRoom || typeof window.HubbleRoom.debugState !== "function") return;
    const state = window.HubbleRoom.debugState();
    if (!state || !state.room_id || !Array.isArray(state.actor_states) || state.actor_states.length < 2) return;
    readyPosted = true;
    window.clearInterval(readyPoll);
    post("scene_ready", {
      schema_version: 1,
      scene: "rooms",
      engine: "three_friend_room_mesh_v0",
      actor_count: state.actor_states.length
    });
  }

  window.HubbleDesktopRoom = Object.freeze({
    setPaused: setPaused,
    applyIntroductionMode: applyIntroductionMode,
    replay: function () {
      return window.HubbleRoom && typeof window.HubbleRoom.replay === "function"
        ? window.HubbleRoom.replay()
        : false;
    },
    debugState: function () {
      const state = window.HubbleRoom && typeof window.HubbleRoom.debugState === "function"
        ? window.HubbleRoom.debugState()
        : null;
      return state ? Object.assign({}, state, { introduction_mode: introductionMode }) : null;
    }
  });

  window.addEventListener("hubble-suspend", function () { setPaused(true); });
  window.addEventListener("hubble-room-message", forwardRoomMessage);
  document.addEventListener("visibilitychange", function () { setPaused(document.hidden); });
  readyPoll = window.setInterval(reportReadyWhenInstalled, 120);
  window.setTimeout(reportReadyWhenInstalled, 0);
  window.addEventListener("pagehide", function () {
    window.removeEventListener("hubble-room-message", forwardRoomMessage);
    window.clearInterval(readyPoll);
  }, { once: true });
})();
