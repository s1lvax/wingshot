extends RefCounted

## Drop-in entries for WeaponDB. Match timing and damage follow the Karambit.
const SPEC := {
	"id": "butterfly", "name": "Butterfly Knife", "subtitle": "Folding blade. Maximum movement speed",
	"slot": "melee", "category": "melee", "cost": 0, "kill_reward": 1500,
	"damage_head": 95, "damage_body": 55, "damage_leg": 45,
	"heavy": {"land": .355, "cycle_time": 1.1, "damage_head": 95, "damage_body": 85, "damage_leg": 65, "damage_behind": 150},
	"hip_crosshair": true, "muzzle_speed": 0.0, "sprint_out": .12, "draw_block": .25,
	"wall_penetration": 0.0, "hitbox_pad": .05, "cycle_time": .55, "ads_time": .20,
	"mag_size": 1, "reserve_max": 0, "reload_time": 0.0, "range_m": 2.6, "move_speed_mult": 1.09,
	"hip_spread": 0.0, "move_spread": 0.0, "exo_spread": 0.0, "recoil_pitch": .01, "recoil_yaw": .005,
	"ads_fov": 75.0, "scope": "", "tracer_color": Color("#e2e8f0"),
	"model": "res://assets/models/weapons/butterfly_carbon.glb",
	"icon": "res://assets/ui/weapons/butterfly.png",
	"sfx_fire": "knife_swing", "sfx_reload": "", "sfx_bolt": "",
}
const VIEW := {
	"fov": 54.0, "hip": Vector3(.085, -.100, -.390), "hip_rot": Vector3.ZERO, "weight": .35,
	"two_handed": true, "draw_sound": "butterfly_draw", "sprint_pos": Vector3.ZERO, "sprint_rot": Vector3.ZERO,
}
