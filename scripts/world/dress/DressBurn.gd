class_name DressBurn
extends RefCounted
## The burnable zones of the map (<map>.dress.json, burnZones): a thick stand of dry grass and dead leaves in each,
## and under it, hidden until the zone has burnt, the black stubble and ash it leaves. Both are fixed, on every
## quality level, so the zones can be learned. Dressing.set_scorched switches a zone.

static func build(ctx: DressCtx) -> void:
	for z: Dictionary in ctx.dress.get("burnZones", []):
		var id := str(z["id"])
		var mn := DressCtx.v3(z["min"])
		var mx := DressCtx.v3(z["max"])
		var rng := ctx.rng_for("burn_" + id)
		var count := 0
		var x := mn.x + 0.2
		while x < mx.x:
			var zz := mn.z + 0.2
			while zz < mx.z:
				var p := Vector3(x + rng.randf_range(-0.18, 0.18), mn.y, zz + rng.randf_range(-0.18, 0.18))
				zz += 0.42
				var y := ctx.floor_below(p + Vector3(0, 0.3, 0))
				if absf(y - mn.y) > 0.3 or not ctx.is_open(p + Vector3(0, 0.08, 0)) or not ctx.is_open(p + Vector3(0, 0.4, 0)):
					continue
				p.y = y
				var roll := rng.randf()
				var h := rng.randf_range(0.26, 0.46)
				var w := rng.randf_range(0.4, 0.75)
				var straw := Color(0.82, 0.78, 0.6).lerp(Color(0.7, 0.62, 0.46), rng.randf())
				ctx.redirect = "burn_%s_dry" % id
				if roll < 0.65:
					DressGrowth.tuft(ctx, p, h, w, DressGrowth.DRY, rng, straw)
					count += 1
				if roll > 0.85:
					DressGrowth.flat(ctx, p, rng.randf_range(0.6, 1.1), DressGrowth.LITTER, rng, Color(0.8, 0.7, 0.52))
				ctx.redirect = "burn_%s_scorched" % id
				if roll < 0.45:
					DressGrowth.tuft(ctx, p, h * 0.4, w * 0.8, DressGrowth.TWIGS, rng, Color(0.12, 0.11, 0.10))
				DressGrowth.flat(ctx, p, rng.randf_range(0.9, 1.4), DressGrowth.MOSS, rng, Color(0.07, 0.065, 0.06))
				ctx.redirect = ""
			x += 0.42
		if OS.has_environment("DRESS_STATS"):
			print("DRESS_BURN %s tufts=%d" % [id, count])

static func apply(root: Node, zone_id: String, scorched: bool) -> void:
	## zone_id "" = every zone.
	var baked := root.get_node_or_null("Baked")
	if baked == null:
		return
	for n in baked.get_children():
		var nm := str(n.name)
		var at := nm.find("--burn_")
		var rest := nm.substr(at + 7)
		if at < 0 or (zone_id != "" and not (rest.begins_with(zone_id + "_dry_") or rest.begins_with(zone_id + "_scorched_"))):
			continue
		(n as Node3D).visible = nm.contains("_scorched_") == scorched
