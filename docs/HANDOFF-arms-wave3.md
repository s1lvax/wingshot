# ARMS Wave 3 Handoff — Butterfly Knife, 3D Attachments & Supply Case

Built on branch `ws/arms` with **0 Tripo credits** (hard-surface Blender + ASTRA studio bakes, VRAM-compressed textures matching Shrike/Karambit).

## 1. Butterfly Knife (`butterfly`)
- **Models:** `res://assets/models/weapons/butterfly_{carbon,gilt,ember}.glb` (+ `_lod.glb` and `_far.glb`, JSON anchors alongside).
- **Articulated nodes:** `blade` (pivot `ButterflyMoves.SAFE`), `handle_safe` (pivot `SAFE`), `handle_bite` (pivot `BITE`). Verified pin lock across all finishes and LODs in `tests/test_arms_wave3.gd`.
- **Icons & Wireframe:** `res://assets/ui/weapons/butterfly_{carbon,gilt,ember}.png`, `butterfly.png`, and `res://assets/ui/wire/butterfly.res`.
- **Drop-in WeaponDB entry:** `res://scripts/weapons/view/sets/Butterfly.gd` (`SPEC` and `VIEW`).
- **Animation controller:** `res://scripts/weapons/view/ButterflyMoves.gd` (extends `KnifeMoves`). Includes `draw`, chained `light_a`/`light_b`/`light_c`, `heavy`, `inspect_a` (scissor fan), `inspect_b` (chaplin spin), `idle_a`, `idle_b`. Inspects play cleanly while sprinting.
- **Audio SFX:** `res://assets/audio/sfx/butterfly_{draw,flip_01,flip_02,flip_03,hit}.ogg`.

### Minimal hooks for `ViewmodelRig.gd` & `WeaponDB.gd`
1. Register `Butterfly.SPEC` under `WeaponDB.WEAPONS["butterfly"]` and `Butterfly.VIEW` under `WeaponDB.VIEW["butterfly"]`.
2. In `ViewmodelRig.equip_weapon()`: when `weapon_id == "butterfly"`, instantiate `ButterflyMoves.new()` as `_knife` (else `KnifeMoves.new()`).
3. In `WeaponDB.MODEL_STEM`, `"butterfly"` uses `"butterfly"` directly (already matches filenames).

## 2. 3D Attachment Modules & Live Laser Sight
- **Models:** `res://assets/models/weapons/attach_{laser,ext_mag,fast_mag}.glb`.
- **Icons:** `res://assets/ui/weapons/attach_{laser,ext_mag,fast_mag}.png`.
- **Runtime mounter:** `res://scripts/weapons/view/AttachVisuals.gd` -> call `AttachVisuals.mount(rig, equipped_array)` (e.g. `["laser", "ext_mag"]` or `["fast_mag"]` or `[]`) after binding a weapon model or when loadout changes.
  - Magazine shoes attach to `anchor_floorplate` or `part_mag` (so they move with reloads), falling back to the grip heel.
  - `laser` attaches to `anchor_laser` (fallback near muzzle), raycasts once per physics tick against world layer `1` (100 m range), and renders a viewmodel-to-world-projection-matched additive red beam + contact dot.

## 3. Supply Pack 3D Case & Tier Icons
- **Model:** `res://assets/models/ui/supply_case.glb` (separate articulated `lid` node hinged cleanly at the back + `anchor_light` marker).
- **Icons:** `res://assets/ui/packs/pack_{field,tactical,apex}.png`.
- **Runtime helper:** `res://scripts/ui/SupplyCase.gd` (`class_name SupplyCase extends Node3D`). Add to a UI `SubViewport`, set `crate.rarity = Color(...)`, and tween `crate.progress` from `0.0` (closed) to `1.0` (`-108°` lid open + single additive light-cone shader, no shadow/light pass).
