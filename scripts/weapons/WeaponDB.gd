extends Node

const _BUTTERFLY := preload("res://scripts/weapons/view/sets/Butterfly.gd")

const SCOPE_IN := 0.85
const WALLBANG_DAMAGE_MULT := 0.80
## Client and host bolt timers drift by up to a tick: a shot fired this close to the bolt finishing still counts.
const FIRE_GRACE_SEC := 0.05
## Seconds after the scope is fully up during which a kill still counts as a quickscope.
const QUICKSCOPE_WINDOW_SEC := 0.35

# ---- Ideas round (docs/GAME-API.md, "The approved ideas")
## Extra reward for a kill made with skill, stacking up to the cap. Cash in Search and Destroy, score elsewhere.
const TRICK_BONUS := {"headshot": 50, "noscope": 100, "midair": 100, "wallbang": 75, "quickscope": 50, "longshot": 50}
const TRICK_BONUS_CAP := 250
const LONGSHOT_M := 60.0
const KILL_SCORE := 100
## Rifle bullets fall this fast (m/s2): 0.11 m (Velox) to 0.25 m (Tormenta) at 120 m, under 5 cm at 50 m.
const BULLET_GRAVITY := 12.5
## Kills that unlock a weapon's finishes. A bot counts as BOT_KILL_SHARE of a kill.
const MASTERY := {
	"merlin": [["gilt", 100], ["ember", 250]], "kestrel": [["gilt", 100], ["ember", 250]],
	"harrier": [["gilt", 100], ["ember", 250]], "peregrine": [["gilt", 100], ["ember", 250]],
	"shrike": [["gilt", 150], ["ember", 400]], "knife": [["gilt", 25], ["ember", 75]], "butterfly": [["gilt", 25], ["ember", 75]],
	"acor": [["gilt", 100], ["ember", 250]], "brecha": [["gilt", 100], ["ember", 250]], "virote": [["gilt", 100], ["ember", 250]],
	"estalo": [["gilt", 100], ["ember", 250]], "fagulha": [["gilt", 100], ["ember", 250]],
}
const BOT_KILL_SHARE := 1.0 / 3.0
## Scope: what holding it costs. Seconds are counted from full scope-in.
const SCOPE := {
	"glint_from": 0.6, "glint_full": 2.0, "glint_cone_deg": 25.0,
	"steady_sec": 0.5, "sway_from": 1.5, "sway_grow_sec": 2.5, "sway_deg": 0.4, "sway_hz": 0.45, "hard_move_mult": 0.88,
	"breath_sec": 3.0, "breath_recover_sec": 2.0, "breath_out_sway_deg": 1.5,
}
const THERMAL := {"charge_sec": 2.2, "drain_move_sec": 0.85, "drain_unscope_sec": 0.25, "still_speed_max": 0.65, "active_from": 0.25}
const STREAK_POINTS := {"kill": 100, "assist": 50, "plant": 100, "defuse": 100}
const OVERDRIVE_SPEED_MULT := 1.2
## Throwables are utility only: no explosive. (The browser game had a frag; the owner removed it.)
const GRENADE_CAPS := {"flash": 2, "smoke": 2, "molly": 2}
## The molly: fire on the ground that denies an area. It burns, it never bursts.
const MOLLY := {"burn_time": 7.0, "dps_start": 20.0, "dps_full": 40.0, "ramp_sec": 1.0, "cells": 13, "cell_radius": 0.95, "kill_reward": 300}
const SMOKE_TIME_SEC := 15.0
const STARTER_WEAPON := "shrike"
const FFA_WEAPON := "peregrine" # Kairos (most expensive sniper)
const FFA_PLAYERS := 15
const FFA_KILLS_TO_WIN := 40

const ECONOMY := {
	"starting_money": 800,
	"max_money": 16000,
	"win_elimination": 3250,
	"win_bomb_exploded": 3500,
	"win_bomb_defused": 3500,
	"win_time_expired": 3250,
	"loss_base": 1400,
	"loss_step": 500,
	"loss_max": 3400,
	"plant_bonus": 300,
	"plant_team_bonus": 800,
	"defuse_bonus": 300,
	"defuse_kit_cost": 400,
	"molly_cost": 300,
	"flash_cost": 150,
	"smoke_cost": 225,
}

const STREAKS := [
	{"id": "kite", "name": "Kite", "score": 300, "duration": 6.0, "desc": "Recon kite: reveals enemies on radar"},
	{"id": "stoop", "name": "Stoop", "score": 500, "duration": 10.0, "desc": "Overdrive: unlimited exo boost and +20% speed"},
	{"id": "emp", "name": "EMP", "score": 800, "duration": 30.0, "desc": "Electromagnetic pulse: disables enemy exo jetpacks for 30s"},
]

const WEAPONS := {
	"shrike": {
		"id": "shrike",
		"name": "R-357",
		"hip_crosshair": true, # sniper rifles never show one; the Shrike and the Karambit a small one
		"muzzle_speed": 0.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.215, # s after a sprint before it can fire (0.16 + 0.10 x the view's weight)
		"draw_block": 0.55,  # s after taking it out before it can fire: the length of its draw (ARMS)
		"subtitle": "Free revolver. Hand-cocked after every shot. 2 body / 1 head",
		"slot": "secondary",
		"category": "sidearm",
		"cost": 0,
		"kill_reward": 600,
		"damage_head": 110,
		"damage_body": 55,
		"damage_leg": 40,
		"wall_penetration": 0.0,
		"hitbox_pad": 0.0,
		"cycle_time": 0.85,
		"ads_time": 0.18,
		"mag_size": 6,
		"reserve_max": 24,
		"reload_time": 2.4,
		"range_m": 90.0,
		"move_speed_mult": 1.03,
		"hip_spread": 0.035,
		"move_spread": 0.030,
		"exo_spread": 0.045,
		"recoil_pitch": 0.11,
		"recoil_yaw": 0.02,
		"ads_fov": 62.0,
		"scope": "",
		"tracer_color": Color("#ffcf8a"),
		"model": "res://assets/models/weapons/shrike_carbon.glb",
		"icon": "res://assets/icons/weapon-merlin.png",
		"sfx_fire": "weapon_shrike_fire",
		"sfx_reload": "weapon_shrike_reload",
		"sfx_bolt": "weapon_shrike_cock",
	},
	"merlin": {
		"id": "merlin",
		"name": "R700 Scout",
		"hip_crosshair": false, # sniper rifles never show one; the Shrike and the Karambit a small one
		"muzzle_speed": 760.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.245, # s after a sprint before it can fire (0.16 + 0.10 x the view's weight)
		"draw_block": 0.50,  # s after taking it out before it can fire: the length of its draw (ARMS)
		"subtitle": "Light. Fastest scope and feet, least zoom. Body leaves 10",
		"slot": "primary",
		"category": "sniper",
		"cost": 1000,
		"kill_reward": 400,
		"damage_head": 400,
		"damage_body": 90,
		"damage_leg": 60,
		"wall_penetration": 0.00,
		"hitbox_pad": 0.03,
		"cycle_time": 0.60,
		"ads_time": 0.20,
		"mag_size": 8,
		"reserve_max": 24,
		"reload_time": 2.0,
		"range_m": 200.0,
		"move_speed_mult": 1.02,
		"hip_spread": 0.075,
		"move_spread": 0.030,
		"exo_spread": 0.040,
		"recoil_pitch": 0.060,
		"recoil_yaw": 0.012,
		"ads_fov": 38.0,
		"scope": "light",
		"tracer_color": Color("#e9e4d8"),
		"model": "res://assets/models/weapons/pilum.glb",
		"icon": "res://assets/icons/weapon-merlin.png",
		"sfx_fire": "weapon_merlin_fire",
		"sfx_reload": "weapon_sniper_reload",
		"sfx_bolt": "weapon_sniper_bolt",
	},
	"kestrel": {
		"id": "kestrel",
		"name": "WA-200",
		"hip_crosshair": false, # sniper rifles never show one; the Shrike and the Karambit a small one
		"muzzle_speed": 900.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.230, # s after a sprint before it can fire (0.16 + 0.10 x the view's weight)
		"draw_block": 0.45,  # s after taking it out before it can fire: the length of its draw (ARMS)
		"subtitle": "Semi-auto. Quick second shot. 2 body / 1 head",
		"slot": "primary",
		"category": "sniper",
		"cost": 1500,
		"kill_reward": 300,
		"damage_head": 200,
		"damage_body": 55,
		"damage_leg": 40,
		"wall_penetration": 0.20,
		"hitbox_pad": 0.0,
		"cycle_time": 0.40,
		"semi_auto": true, # no bolt: it stays in the scope between shots
		"ads_time": 0.30,
		"mag_size": 10,
		"reserve_max": 40,
		"reload_time": 2.4,
		"range_m": 200.0,
		"move_speed_mult": 0.98,
		"hip_spread": 0.055,
		"move_spread": 0.025,
		"exo_spread": 0.030,
		"recoil_pitch": 0.045,
		"recoil_yaw": 0.010,
		"ads_fov": 34.0,
		"scope": "light",
		"tracer_color": Color("#dff3f7"),
		"model": "res://assets/models/weapons/velox.glb",
		"icon": "res://assets/icons/weapon-kestrel.png",
		"sfx_fire": "weapon_kestrel_fire",
		"sfx_reload": "weapon_sniper_reload",
		"sfx_bolt": "weapon_sniper_bolt",
	},
	"harrier": {
		"id": "harrier",
		"name": "M95 .50",
		"hip_crosshair": false, # sniper rifles never show one; the Shrike and the Karambit a small one
		"muzzle_speed": 600.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.330, # s after a sprint before it can fire (0.16 + 0.10 x the view's weight)
		"draw_block": 0.70,  # s after taking it out before it can fire: the length of its draw (ARMS)
		"subtitle": "Heavy. Kills anywhere, through thick walls. Thermal optic",
		"thermal_scope": true,
		"slot": "primary",
		"category": "sniper",
		"cost": 3300,
		"kill_reward": 200,
		"damage_head": 500,
		"damage_body": 170,
		"damage_leg": 110,
		"wall_penetration": 1.60,
		"hitbox_pad": 0.09,
		"cycle_time": 1.70,
		"ads_time": 0.55,
		"mag_size": 5,
		"reserve_max": 15,
		"reload_time": 3.6,
		"range_m": 220.0,
		"move_speed_mult": 0.82,
		"hip_spread": 0.09,
		"move_spread": 0.035,
		"exo_spread": 0.050,
		"recoil_pitch": 0.090,
		"recoil_yaw": 0.016,
		"ads_fov": 18.0,
		"scope": "heavy",
		"tracer_color": Color("#ffd9a8"),
		"model": "res://assets/models/weapons/tormenta.glb",
		"icon": "res://assets/icons/weapon-harrier.png",
		"sfx_fire": "weapon_harrier_fire",
		"sfx_reload": "weapon_sniper_reload",
		"sfx_bolt": "weapon_sniper_bolt",
	},
	"peregrine": {
		"id": "peregrine",
		"name": "AWX-338",
		"hip_crosshair": false, # sniper rifles never show one; the Shrike and the Karambit a small one
		"muzzle_speed": 820.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.260, # s after a sprint before it can fire (0.16 + 0.10 x the view's weight)
		"draw_block": 0.60,  # s after taking it out before it can fire: the length of its draw (ARMS)
		"subtitle": "All-rounder. One shot chest and up",
		"slot": "primary",
		"category": "sniper",
		"cost": 4750,
		"kill_reward": 100,
		"damage_head": 400,
		"damage_body": 105,
		"damage_leg": 75,
		"wall_penetration": 0.50,
		"hitbox_pad": 0.03,
		"cycle_time": 1.00,
		"ads_time": 0.38,
		"mag_size": 8,
		"reserve_max": 24,
		"reload_time": 2.2,
		"range_m": 220.0,
		"move_speed_mult": 0.94,
		"hip_spread": 0.07,
		"move_spread": 0.030,
		"exo_spread": 0.040,
		"recoil_pitch": 0.065,
		"recoil_yaw": 0.012,
		"ads_fov": 28.0,
		"scope": "heavy",
		"tracer_color": Color("#ffe2bf"),
		"model": "res://assets/models/weapons/kairos.glb",
		"icon": "res://assets/icons/weapon-peregrine.png",
		"sfx_fire": "weapon_peregrine_fire",
		"sfx_reload": "weapon_sniper_reload",
		"sfx_bolt": "weapon_sniper_bolt",
	},
	"acor": {
		"id": "acor",
		"name": "1894 Ranger",
		"hip_crosshair": false,
		"muzzle_speed": 820.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.21,
		"draw_block": 0.48,
		"subtitle": "Lever action, open sight. One body shot up to 12 m, two beyond",
		"slot": "primary",
		"category": "precision",
		"cost": 1800,
		"kill_reward": 350,
		"damage_head": 220,
		"damage_body": 100,
		"damage_leg": 58,
		"wall_penetration": 0.15,
		"hitbox_pad": 0.0,
		"cycle_time": 0.62,
		"ads_time": 0.18,
		"mag_size": 6,
		"reserve_max": 24,
		"reload_time": 3.14,
		"falloff": {"body": [12.0, 28.0, 82.0]}, # zone: [full damage to (m), all of the fall by (m), what is left]
		"reload_start": 0.42, "reload_shell": 0.40, "reload_end": 0.32, # one round at a time; reload_time is empty to full
		"range_m": 160.0,
		"move_speed_mult": 1.01,
		"hip_spread": 0.055,
		"move_spread": 0.026,
		"exo_spread": 0.034,
		"recoil_pitch": 0.055,
		"recoil_yaw": 0.012,
		"ads_fov": 54.0,
		"scope": "reflex",
		"tracer_color": Color("#ffd9a0"),
		"model": "res://assets/models/weapons/pilum.glb",
		"icon": "res://assets/icons/weapon-acor.png",
		"sfx_fire": "shot_acor",
		"sfx_reload": "acor_shell", # each round pushed through the gate
		"sfx_bolt": "acor_lever", "bolt_at": 0.14, # s after the shot
	},
	"brecha": {
		"id": "brecha",
		"name": "870 Slug",
		"hip_crosshair": false,
		"muzzle_speed": 520.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.24,
		"draw_block": 0.52,
		"subtitle": "Close-quarters heavy slug. One body shot up to 7 m, two at range",
		"slot": "primary",
		"category": "precision",
		"cost": 2200,
		"kill_reward": 350,
		"damage_head": 180,
		"damage_body": 105,
		"damage_leg": 65,
		"wall_penetration": 0.22,
		"hitbox_pad": 0.0,
		"cycle_time": 0.96,
		"ads_time": 0.29,
		"mag_size": 4,
		"reserve_max": 16,
		"reload_time": 2.30,
		"falloff": {"head": [8.0, 14.0, 75.0], "body": [7.0, 14.0, 52.0], "leg": [7.0, 14.0, 35.0]},
		"reload_start": 0.45, "reload_shell": 0.46, "reload_end": 0.47,
		"port_load": true, # an empty chamber is fed first, straight through the port
		"range_m": 65.0,
		"move_speed_mult": 0.93,
		"hip_spread": 0.075,
		"move_spread": 0.038,
		"exo_spread": 0.052,
		"recoil_pitch": 0.120,
		"recoil_yaw": 0.020,
		"ads_fov": 58.0,
		"scope": "",
		"tracer_color": Color("#ffc27a"),
		"model": "res://assets/models/weapons/tormenta.glb",
		"icon": "res://assets/icons/weapon-brecha.png",
		"sfx_fire": "shot_brecha",
		"sfx_reload": "brecha_shell",
		"sfx_bolt": "brecha_pump", "bolt_at": 0.32,
	},
	"virote": {
		"id": "virote",
		"name": "TAC-15",
		"hip_crosshair": false,
		"muzzle_speed": 135.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.22,
		"draw_block": 0.55,
		"subtitle": "Silent crossbow. The bolt drops, and stays where it lands",
		"slot": "primary",
		"category": "precision",
		"cost": 2400,
		"kill_reward": 300,
		"damage_head": 350,
		"damage_body": 115,
		"damage_leg": 75,
		"wall_penetration": 0.0,
		"hitbox_pad": 0.03,
		"cycle_time": 0.20,
		"ads_time": 0.24,
		"mag_size": 1,
		"reserve_max": 12,
		"reload_time": 1.15,
		"silent": true,    # nobody hears it from afar, bots included; no flash
		"stick_sec": 12.0, # how long a bolt stays in what it hit
		"range_m": 150.0,
		"move_speed_mult": 0.99,
		"hip_spread": 0.050,
		"move_spread": 0.025,
		"exo_spread": 0.032,
		"recoil_pitch": 0.025,
		"recoil_yaw": 0.006,
		"ads_fov": 48.0,
		"scope": "reflex_range",
		"tracer_color": Color("#ffb75e"),
		"model": "res://assets/models/weapons/velox.glb",
		"icon": "res://assets/icons/weapon-virote.png",
		"sfx_fire": "shot_virote",
		"sfx_reload": "virote_crank",
		"sfx_loaded": "virote_bolt", # as the reload is done
	},
	"estalo": {
		"id": "estalo",
		"name": "DB-45",
		"hip_crosshair": true,
		"muzzle_speed": 0.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.15,
		"draw_block": 0.22,
		"subtitle": "Two barrels, two quick shots. 2 body / 1 head",
		"slot": "secondary",
		"category": "sidearm",
		"cost": 400,
		"kill_reward": 500,
		"damage_head": 115,
		"damage_body": 58,
		"damage_leg": 42,
		"wall_penetration": 0.0,
		"hitbox_pad": 0.0,
		"cycle_time": 0.32,
		"ads_time": 0.15,
		"mag_size": 2,
		"reserve_max": 16,
		"reload_time": 1.55,
		"range_m": 60.0,
		"move_speed_mult": 1.05,
		"hip_spread": 0.040,
		"move_spread": 0.026,
		"exo_spread": 0.040,
		"recoil_pitch": 0.100,
		"recoil_yaw": 0.020,
		"ads_fov": 66.0,
		"scope": "",
		"tracer_color": Color("#ffcf8a"),
		"model": "res://assets/models/weapons/estalo_carbon.glb",
		"icon": "res://assets/icons/weapon-estalo.png",
		"sfx_fire": "shot_estalo",
		"sfx_reload": "estalo_open",
		"sfx_loaded": "estalo_close",
	},
	"fagulha": {
		"id": "fagulha",
		"name": "XM-9 Rail",
		"hip_crosshair": true,
		"muzzle_speed": 0.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.17,
		"draw_block": 0.35,
		"subtitle": "Tap for a quick shot, hold for the rail. 3 taps or 2 rails / rail head",
		"slot": "secondary",
		"category": "sidearm",
		"cost": 600,
		"kill_reward": 450,
		"damage_head": 85,
		"damage_body": 40,
		"damage_leg": 30,
		"wall_penetration": 0.0,
		"hitbox_pad": 0.0,
		"cycle_time": 0.28,
		"ads_time": 0.17,
		"mag_size": 6,
		"reserve_max": 24,
		"reload_time": 2.1,
		# Held for `from` seconds and let go: the rail shot. `full` is a full charge, `cells` what it costs, `short` its share
		# of the damage with fewer cells left. The rest replaces the numbers of the plain shot.
		"charged": {"from": 0.75, "full": 0.85, "cells": 2, "short": 0.75, "damage_head": 140, "damage_body": 75, "damage_leg": 50,
			"wall_penetration": 0.35, "cycle_time": 0.65, "recoil_pitch": 0.160, "recoil_yaw": 0.030},
		"range_m": 110.0,
		"move_speed_mult": 1.03,
		"hip_spread": 0.030,
		"move_spread": 0.026,
		"exo_spread": 0.040,
		"recoil_pitch": 0.045,
		"recoil_yaw": 0.012,
		"ads_fov": 64.0,
		"scope": "",
		"tracer_color": Color("#ffab40"),
		"model": "res://assets/models/weapons/fagulha_carbon.glb",
		"icon": "res://assets/icons/weapon-fagulha.png",
		"sfx_fire": "shot_fagulha",
		"sfx_reload": "fagulha_cell_out",
		"sfx_loaded": "fagulha_cell_in",
	},
	"knife": {
		"id": "knife",
		"name": "Karambit",
		"hip_crosshair": true, # sniper rifles never show one; the Shrike and the Karambit a small one
		"muzzle_speed": 0.0, # m/s; 0 = the shot lands at once
		"sprint_out": 0.120, # s after a sprint before it can fire (0.16 + 0.10 x the view's weight)
		"draw_block": 0.25,  # s after taking it out before it can fire: the length of its draw (ARMS)
		"subtitle": "Melee blade. Maximum movement speed",
		"slot": "melee",
		"category": "melee",
		"cost": 0,
		"kill_reward": 1500,
		"damage_head": 95,
		"damage_body": 55,
		"damage_leg": 45,
		# Right click, the heavy cut: these in place of the knife's own. The blade lands `land` s after the click. From the
		# front it leaves a healthy enemy standing, from behind it kills
		"heavy": {"land": 0.355, "cycle_time": 1.1, "damage_head": 95, "damage_body": 85, "damage_leg": 65, "damage_behind": 150},
		"wall_penetration": 0.0,
		"hitbox_pad": 0.05,
		"cycle_time": 0.55,
		"ads_time": 0.20,
		"mag_size": 1,
		"reserve_max": 0,
		"reload_time": 0.0,
		"range_m": 2.6,
		"move_speed_mult": 1.09,
		"hip_spread": 0.0,
		"move_spread": 0.0,
		"exo_spread": 0.0,
		"recoil_pitch": 0.01,
		"recoil_yaw": 0.005,
		"ads_fov": 75.0,
		"scope": "",
		"tracer_color": Color("#e2e8f0"),
		"model": "res://assets/models/weapons/karambit.glb",
		"icon": "",
		"sfx_fire": "knife_swing",
		"sfx_reload": "",
		"sfx_bolt": "",
	},
	"butterfly": _BUTTERFLY.SPEC,
}

## How far below the line of aim a weapon's bullet is at a distance (m): for a scope's drop marks.
func bullet_drop(weapon_id: String, metres: float) -> float:
	var speed: float = get_spec(weapon_id).get("muzzle_speed", 0.0)
	return 0.5 * BULLET_GRAVITY * pow(metres / speed, 2.0) if speed > 0.0 else 0.0

func get_spec(weapon_id: String) -> Dictionary:
	return WEAPONS.get(weapon_id, WEAPONS["shrike"])

## The numbers of one shot: the weapon's own, or for a charged one (`charge` over 0) with the charged ones in their place.
func shot_spec(weapon_id: String, charge: float = 0.0) -> Dictionary:
	var spec := get_spec(weapon_id)
	return spec.merged(spec["charged"], true) if charge > 0.0 and spec.has("charged") else spec

## What a hit takes at a distance, before walls. `zone`: head, body or leg.
func damage_at(spec: Dictionary, zone: String, metres: float) -> float:
	var full: float = spec["damage_" + zone]
	var fall: Array = spec.get("falloff", {}).get(zone, [])
	return full if fall.is_empty() else lerpf(full, fall[2], clampf((metres - fall[0]) / maxf(0.001, fall[1] - fall[0]), 0.0, 1.0))

## A sniper rifle's glass: the scope picture, the breath, the sway, the glint, the bolt that takes the eye off it.
## Iron and open sights have none of that.
func is_scoped(weapon_id: String) -> bool:
	return get_spec(weapon_id)["category"] == "sniper"

# ---- how each weapon is held and moves in first person (looks only; no gameplay numbers) -------------------------
# hip: where the grip sits in the view (metres from the eye: right, up, back); weight: 1 = Kairos, heavier is slower
# and kicks harder; optic: what the scope picture looks like (see scripts/weapons/view/ScopeOverlay.gd)
const VIEW := {
	"shrike": {"fov": 54.0, "size": 1.18, "hip": Vector3(0.138, -0.148, -0.51), "hip_rot": Vector3(0.5, 2.4, -1.8), "weight": 0.55, "flash": 0.8},
	"merlin": {"fov": 54.0, "hip": Vector3(0.156, -0.212, -0.545), "hip_rot": Vector3(0.5, 2.2, -1.8), "weight": 0.6, "bolt_travel": 0.07, "flash": 0.7,
		"optic": {"style": 0, "posts": 0.009, "dots": 4, "tint": Color(0.80, 0.92, 0.86), "ring": 0.90}},
	"kestrel": {"fov": 54.0, "hip": Vector3(0.155, -0.200, -0.52), "hip_rot": Vector3(0.6, 2.2, -1.8), "weight": 0.8, "bolt_travel": 0.06, "flash": 0.9,
		"optic": {"style": 0, "posts": 0.009, "dots": 4, "tint": Color(0.84, 0.94, 0.98), "ring": 0.92}},
	"harrier": {"fov": 54.0, "hip": Vector3(0.180, -0.225, -0.56), "hip_rot": Vector3(0.6, 2.4, -2.0), "weight": 1.8, "bolt_travel": 0.115, "flash": 2.2,
		"optic": {"style": 0, "posts": 0.009, "dots": 4, "tint": Color(0.98, 0.90, 0.78), "ring": 0.84}},
	"peregrine": {"fov": 54.0, "hip": Vector3(0.158, -0.205, -0.55), "hip_rot": Vector3(0.5, 2.2, -1.8), "weight": 1.0, "flash": 1.25,
		"optic": {"style": 0, "posts": 0.009, "dots": 4, "tint": Color(0.88, 0.95, 1.0), "ring": 0.88}},
	# the three other primaries
	"acor": {"fov": 54.0, "hip": Vector3(0.156, -0.212, -0.545), "hip_rot": Vector3(0.5, 2.2, -1.8), "weight": 0.8, "flash": 0.8, "punch": 0.8, "ads_back": 0.06},
	"brecha": {"fov": 54.0, "hip": Vector3(0.180, -0.225, -0.56), "hip_rot": Vector3(0.8, 2.5, -2.0), "weight": 1.4, "flash": 1.8, "punch": 1.7},
	"virote": {"fov": 54.0, "hip": Vector3(0.155, -0.200, -0.52), "hip_rot": Vector3(0.6, 2.0, -1.5), "weight": 0.8, "flash": 0.0, "punch": 0.5, "ads_back": 0.06},
	# the two other sidearms (lit: how much of the flash falls on weapon and hands; so short a barrel holds it close)
	"estalo": {"fov": 54.0, "size": 1.0, "hip": Vector3(0.122, -0.134, -0.455), "hip_rot": Vector3(0.6, 2.4, -1.8), "weight": 0.5, "flash": 1.0, "lit": 0.45, "ads_back": -0.085, "bores": 0.017},
	"fagulha": {"fov": 54.0, "size": 0.93, "hip": Vector3(0.126, -0.152, -0.465), "hip_rot": Vector3(0.5, 2.2, -1.5), "weight": 0.62, "flash": 0.45, "lit": 0.65, "ahead": 0.20, "ads_back": -0.070},
	"knife": {"fov": 54.0, "hip": Vector3(0.085, -0.100, -0.390), "hip_rot": Vector3.ZERO, "weight": 0.35, "two_handed": true, "draw_sound": "swap_knife"},
	"butterfly": _BUTTERFLY.VIEW,
}

func get_view(weapon_id: String) -> Dictionary:
	return VIEW.get(weapon_id, VIEW["shrike"])

const FINISHES := ["carbon", "gilt", "ember"]
const MODEL_DIR := "res://assets/models/weapons/"
# File stem per weapon id (the knife's files are called karambit)
const MODEL_STEM := {"knife": "karambit"}
# Whose model a weapon borrows until its own files (<id>_carbon.glb and the rest) are in the folder
const STAND_IN := {"estalo": "shrike", "fagulha": "shrike"}

func model_of(weapon_id: String) -> String:
	return STAND_IN[weapon_id] if STAND_IN.has(weapon_id) and not ResourceLoader.exists(MODEL_DIR + weapon_id + "_carbon.glb") else weapon_id

func _stem(weapon_id: String) -> String:
	var id := model_of(weapon_id)
	return MODEL_STEM.get(id, id)

func local_finish(weapon_id: String = "shrike") -> String:
	var skin := SkinCatalog.worn(MatchManager.profile, weapon_id)
	if skin != "":
		return skin # (from a pack: painted over the Carbon model, see SkinCatalog)
	var fin: String = GameConfig.shrike_finish if weapon_id == "shrike" else str(GameConfig.finishes.get(weapon_id, "carbon"))
	if not fin in FINISHES:
		return "carbon"
	# A finish that mastery has not unlocked (picked before mastery existed, say) is not worn
	var mastery: Variant = MatchManager.profile.get("mastery")
	if mastery is Dictionary:
		for st: Array in MASTERY.get(weapon_id, []):
			if st[0] == fin and float(mastery.get(weapon_id, 0.0)) < float(st[1]):
				return "carbon"
	return fin

# First-person model file: <id>_<finish>.glb when it exists, else the older single file named in the spec.
func get_model_path(weapon_id: String, finish: String = "") -> String:
	if finish == "":
		finish = local_finish(weapon_id)
	for fin in [finish, "carbon"]:
		var p := "%s%s_%s.glb" % [MODEL_DIR, _stem(weapon_id), fin]
		if ResourceLoader.exists(p):
			return p
	return get_spec(weapon_id)["model"]

# The reduced model for other players' hands. Always returns a new node in weapon space (metres, origin at the
# trigger hand's grip, barrel along -Z, up +Y) with anchor_* and part_* children. See CONTRACT-arms.md.
var _world_cache: Dictionary = {}
## level 0: about 14,000 triangles, for a body near the eye. level 1: about 1,500 triangles and small pictures, for
## beyond 10 m. Same space, anchors and parts in both.
func get_world_model(weapon_id: String, finish: String = "carbon", level: int = 0) -> Node3D:
	if not WEAPONS.has(weapon_id):
		return Node3D.new()
	var path := ""
	for tail: String in (["far", "lod"] if level > 0 else ["lod"]):
		for fin in [finish, "carbon"]:
			var p := "%s%s_%s_%s.glb" % [MODEL_DIR, _stem(weapon_id), fin, tail]
			if path == "" and ResourceLoader.exists(p):
				path = p
	if path == "":
		path = get_model_path(weapon_id, finish)
	if not _world_cache.has(path):
		_world_cache[path] = load(path) if ResourceLoader.exists(path) else null
	var packed: PackedScene = _world_cache[path]
	var node: Node3D = packed.instantiate() if packed != null else Node3D.new()
	WeaponView.ensure_contract(node, weapon_id)
	if SkinCatalog.is_pack_skin(finish):
		SkinCatalog.apply_skin(node, finish)
	return node

func get_loss_bonus(loss_streak: int) -> int:
	return mini(ECONOMY["loss_max"], ECONOMY["loss_base"] + maxi(0, loss_streak - 1) * ECONOMY["loss_step"])

## Spread (radians) for a shot. Once the sights are up a shot is dead accurate, even mid-air or mid-slide.
## movement_state: "grounded", "airborne", "sliding", "wallrun_left", "wallrun_right".
func get_shot_spread(weapon_id: String, ads_progress: float, movement_state: String, speed_xz: float, crouching: bool) -> float:
	var spec := get_spec(weapon_id)
	if ads_progress >= SCOPE_IN:
		return 0.0
	var spread: float = spec["hip_spread"]
	if movement_state != "grounded":
		spread += spec["exo_spread"]
	elif speed_xz > 1.2:
		spread += spec["move_spread"] * minf(1.0, speed_xz / 7.6)
	if crouching and movement_state == "grounded":
		spread *= 0.72
	return spread * (1.0 - 0.5 * (ads_progress / SCOPE_IN))

## The spread roll of one shot: the same seed gives the same bullet on the host and on the shooter's screen.
func apply_spread(dir: Vector3, spread: float, shot_seed: int) -> Vector3:
	if spread <= 0.0:
		return dir
	var rng := RandomNumberGenerator.new()
	rng.seed = shot_seed
	return (dir + Vector3(rng.randf_range(-spread, spread), rng.randf_range(-spread, spread), rng.randf_range(-spread, spread))).normalized()

func get_streak(streak_id: String) -> Dictionary:
	for s: Dictionary in STREAKS:
		if s["id"] == streak_id:
			return s
	return {}
