(function () {
  "use strict";

  const petPresentation = window.HUBBLE_PET || {};

  const snapshot = Object.freeze({
    schema_version: 1,
    room_id: "friends_loft_v0",
    seed: 20260711,
    time_of_day: "night",
    actors: [
      { id: "kebi_youngjae", name: String(petPresentation.name || "Your Codex"), accent: "amber", avatar_asset_id: "owner.codex.pet.v2", state: "idle", x: -1.6, z: 0.55 },
      { id: "kebi_minsu", name: "Min-su's Codex", accent: "mint", avatar_asset_id: "kebi.master.legacy", state: "sit", x: 1.45, z: 1.55 },
      { id: "kebi_sora", name: "Sora's Codex", accent: "lilac", avatar_asset_id: "kebi.master.legacy", state: "idle", x: 2.05, z: -0.65 }
    ],
    props: [
      { id: "sofa", state: "available" },
      { id: "desk", state: "tidy" },
      { id: "bed", state: "made" },
      { id: "fridge", state: "closed" },
      { id: "window", state: "night" },
      { id: "note_board", state: "pinned" }
    ],
    traces: [
      { id: "yesterday_promise", prop_id: "note_board", label: "Yesterday's promise is still pinned here" }
    ]
  });

  const stageEvent = Object.freeze({
    schema_version: 1,
    event_id: "shared_snack_v0",
    room_id: "friends_loft_v0",
    seed: 20260711,
    title: "THE LAST SNACK IN THE FRIDGE",
    cause: {
      source: "owner_context_summary",
      summary: "My Codex remembered that I wished for a friend who would reach out first."
    },
    beats: [
      { at_ms: 0, actor_id: "kebi_youngjae", action: "approach", target_id: "kebi_minsu", emotion: "curious" },
      { at_ms: 2400, actor_id: "kebi_minsu", action: "talk", target_id: "kebi_youngjae", dialogue: "There is one left in the fridge. Want to share it?", emotion: "warm" },
      { at_ms: 5400, actor_id: "kebi_youngjae", action: "react", target_id: "kebi_minsu", dialogue: "I did not expect you to say it first.", emotion: "surprised" },
      { at_ms: 8000, actor_id: "kebi_sora", action: "walk", target_id: "fridge", emotion: "happy" },
      { at_ms: 10200, actor_id: "kebi_sora", action: "eat", target_id: "fridge", dialogue: "If the three of us share it, it is not the last one.", emotion: "happy" },
      { at_ms: 13500, actor_id: "kebi_minsu", action: "poke", target_id: "kebi_youngjae", emotion: "happy" },
      { at_ms: 16000, actor_id: "kebi_youngjae", action: "sit", target_id: "sofa", dialogue: "I will take it out first next time.", emotion: "relieved" },
      { at_ms: 20000, actor_id: "kebi_sora", action: "talk", target_id: "note_board", dialogue: "That deserves a note.", emotion: "warm" },
      { at_ms: 23000, actor_id: "kebi_youngjae", action: "idle", target_id: "note_board", emotion: "happy" }
    ],
    result: {
      trace_id: "shared_snack_note",
      prop_id: "note_board",
      label: "A note from sharing the last snack",
      state: "pinned"
    }
  });

  window.HUBBLE_ROOM_FIXTURES = Object.freeze({ snapshot: snapshot, stageEvent: stageEvent });
})();
