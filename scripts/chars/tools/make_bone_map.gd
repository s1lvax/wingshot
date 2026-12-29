extends SceneTree
# godot --headless --path . -s scripts/chars/tools/make_bone_map.gd
# Writes the humanoid bone map every operator GLB is imported with.

const MAP := {
	"Hips": "Hips", "Spine": "Spine", "Chest": "Spine1", "UpperChest": "Spine2", "Neck": "Neck", "Head": "Head",
	"LeftShoulder": "LeftShoulder", "LeftUpperArm": "LeftArm", "LeftLowerArm": "LeftForeArm", "LeftHand": "LeftHand",
	"RightShoulder": "RightShoulder", "RightUpperArm": "RightArm", "RightLowerArm": "RightForeArm", "RightHand": "RightHand",
	"LeftUpperLeg": "LeftUpLeg", "LeftLowerLeg": "LeftLeg", "LeftFoot": "LeftFoot", "LeftToes": "LeftToeBase",
	"RightUpperLeg": "RightUpLeg", "RightLowerLeg": "RightLeg", "RightFoot": "RightFoot", "RightToes": "RightToeBase",
}
const FINGERS := {"Thumb": "Thumb", "Index": "Index", "Middle": "Middle", "Ring": "Ring", "Little": "Pinky"}
const SEGS := {"Metacarpal": "1", "Proximal": "2", "Distal": "3"}
const SEGS_FINGER := {"Proximal": "1", "Intermediate": "2", "Distal": "3"}

func _initialize() -> void:
	var scene: Node = (load("res://assets/models/characters/veto.glb") as PackedScene).instantiate()
	var sk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	print("skeleton path: ", scene.get_path_to(sk))
	var prefix := ""
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n.ends_with("Hips"):
			prefix = n.trim_suffix("Hips")
	print("prefix: '", prefix, "'  bones: ", sk.get_bone_count())
	var bm := BoneMap.new()
	bm.profile = SkeletonProfileHumanoid.new()
	for k: String in MAP:
		bm.set_skeleton_bone_name(k, prefix + str(MAP[k]))
	for side: String in ["Left", "Right"]:
		for f: String in FINGERS:
			var segs: Dictionary = SEGS if f == "Thumb" else SEGS_FINGER
			for s: String in segs:
				bm.set_skeleton_bone_name(side + f + s, "%s%sHand%s%s" % [prefix, side, FINGERS[f], segs[s]])
	for i in bm.profile.bone_size:
		var pn := bm.profile.get_bone_name(i)
		var tn := bm.get_skeleton_bone_name(pn)
		if tn != &"" and sk.find_bone(tn) < 0:
			push_error("missing bone %s -> %s" % [pn, tn])
	print(ResourceSaver.save(bm, "res://assets/models/characters/operator_bone_map.tres"))
	quit()
