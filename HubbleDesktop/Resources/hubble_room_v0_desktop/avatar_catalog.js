(function () {
  "use strict";

  if (!window.HubbleAvatarRegistry) throw new Error("avatar registry must load before the catalog");
  const petPresentation = window.HUBBLE_PET || {};
  window.HUBBLE_AVATAR_MANIFESTS = Object.freeze([
    window.HubbleAvatarRegistry.createCodexPetV2Manifest({
      avatar_asset_id: "owner.codex.pet.v2",
      atlas_path: petPresentation.atlasURL || "current-pet.webp",
      visual_scale: 0.94,
      collision_radius: 0.22
    })
  ]);
})();
