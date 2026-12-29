class_name AvatarState
extends RefCounted
## What a controller tells its body every frame. Everything has a safe default.

const STAND := 0
const CROUCH := 1

var velocity: Vector3 = Vector3.ZERO
var aim_yaw: float = 0.0          ## radians, 0 looks down -Z (same as PlayerController.yaw)
var aim_pitch: float = 0.0        ## radians, positive looks up
var stance: int = STAND
var on_floor: bool = true
var sprinting: bool = false
var sliding: bool = false
var wall_run: int = 0             ## 0 none, -1 wall on the left, +1 wall on the right
var thrusting: bool = false
var mantling: bool = false
var weapon_id: String = "shrike"
var weapon_finish: String = ""
var finishes: Dictionary = {}     ## weapon id -> finish, of the others it owns
var rounds: int = 99              ## in the weapon in its hands
var primary_id: String = ""       ## the rifle this player owns, on the back while something else is in the hands
var secondary_id: String = ""     ## the sidearm, at the hip meanwhile
var nade: String = ""             ## the throwable in the hand: flash, smoke, molly
var ads: float = 0.0
var reloading: bool = false
var reload_stage: String = ""     ## "" a magazine; a tube is fed round by round: start, port, shell, end
var charge: float = 0.0           ## 0..1, a trigger held on a rail pistol
var planting: bool = false
var defusing: bool = false
var carrying_bomb: bool = false
var alive: bool = true
