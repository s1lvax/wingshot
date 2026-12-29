extends SceneTree
# godot --headless --path . -s scripts/chars/tools/make_motion_bone_map.gd
# Bone maps for the bare motion files (a skeleton and its clips, no mesh), one for each naming in use:
#   motion_bone_map.tres        Tripo text-to-motion (move_*.glb)
#   motion_bone_map_ual1.tres   Quaternius, Universal Animation Library
#   motion_bone_map_ual2.tres   Quaternius, Universal Animation Library 2

const TRIPO := {
	"Hips": "Hips", "Spine": "Spine1", "Chest": "Spine2", "UpperChest": "Chest", "Neck": "Neck1", "Head": "Head",
	"Shoulder": "%Shoulder", "UpperArm": "%Arm", "LowerArm": "%ForeArm", "Hand": "%Hand",
	"UpperLeg": "%Leg", "LowerLeg": "%Shin", "Foot": "%Foot", "Toes": "%ToeBase",
}
const UAL1 := {
	"Hips": "DEF-hips", "Spine": "DEF-spine.001", "Chest": "DEF-spine.002", "UpperChest": "DEF-spine.003", "Neck": "DEF-neck", "Head": "DEF-head",
	"Shoulder": "DEF-shoulder.%", "UpperArm": "DEF-upper_arm.%", "LowerArm": "DEF-forearm.%", "Hand": "DEF-hand.%",
	"UpperLeg": "DEF-thigh.%", "LowerLeg": "DEF-shin.%", "Foot": "DEF-foot.%", "Toes": "DEF-toe.%",
}
const UAL2 := {
	"Hips": "pelvis", "Spine": "spine_01", "Chest": "spine_02", "UpperChest": "spine_03", "Neck": "neck_01", "Head": "Head",
	"Shoulder": "clavicle_%", "UpperArm": "upperarm_%", "LowerArm": "lowerarm_%", "Hand": "hand_%",
	"UpperLeg": "thigh_%", "LowerLeg": "calf_%", "Foot": "foot_%", "Toes": "ball_%",
}
const FINGERS := {"Thumb": "thumb", "Index": "index", "Middle": "middle", "Ring": "ring", "Little": "pinky"}

func _initialize() -> void:
	_save("motion_bone_map", TRIPO, ["Left", "Right"], "")
	_save("motion_bone_map_ual1", UAL1, ["L", "R"], "DEF-%s%s.0%d.%s")
	_save("motion_bone_map_ual2", UAL2, ["l", "r"], "%s%s_0%d_%s")
	quit()

func _save(file: String, map: Dictionary, sides: Array, finger: String) -> void:
	var bm := BoneMap.new()
	bm.profile = SkeletonProfileHumanoid.new()
	for k: String in map:
		if String(map[k]).contains("%"):
			for s in 2:
				bm.set_skeleton_bone_name(["Left", "Right"][s] + k, String(map[k]).replace("%", sides[s]))
		else:
			bm.set_skeleton_bone_name(k, map[k])
	if finger != "":
		for f: String in FINGERS:
			var segs := ["Metacarpal", "Proximal", "Distal"] if f == "Thumb" else ["Proximal", "Intermediate", "Distal"]
			for s in 2:
				for i in 3:
					var stem := "f_" if finger.begins_with("DEF") and f != "Thumb" else ""
					bm.set_skeleton_bone_name(["Left", "Right"][s] + f + segs[i], finger % [stem, FINGERS[f], i + 1, sides[s]])
	print(file, " ", ResourceSaver.save(bm, "res://assets/models/characters/%s.tres" % file))
