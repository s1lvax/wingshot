class_name Rank
extends RefCounted
## The player's rank as the screens show it. The game's progression keeps it (UIData.level); without one it is worked
## out from the career numbers. Sixty levels, ten to each of the six bird-of-prey names of the kill milestones.

const LEVELS := 60
const FIRST := 1200 # points from level 1 to 2
const MORE := 110   # and so many more for each level after that

static func points(p: Dictionary) -> int:
	var n := 0
	for k: Variant in (p.get("kills_by_weapon", {}) as Dictionary).values():
		n += int(k) * 100
	n += int(p.get("headshots", 0)) * 25 + (int(p.get("noscopes", 0)) + int(p.get("wallbangs", 0))) * 50
	for k: Variant in (p.get("matches", {}) as Dictionary).values():
		n += int(k) * 250
	for k: Variant in (p.get("wins", {}) as Dictionary).values():
		n += int(k) * 500
	return n

## {level, tier (0 to 5), name, into, need}: `into` of `need` points towards the next level.
static func of(p: Dictionary = UI.profile()) -> Dictionary:
	var l := UIData.level(p)
	return {"level": l["level"], "tier": l["tier"], "name": str(l["title"]).to_upper(), "into": l["into"], "need": l["need"]}

static func at(left: int) -> Dictionary:
	var level := 1
	var need := FIRST
	while level < LEVELS and left >= need:
		left -= need
		level += 1
		need += MORE
	var tier := mini((level - 1) / 10, Badges.TIERS.size() - 1)
	return {"level": level, "tier": tier, "name": str(Badges.TIERS[tier][1]).to_upper(), "into": need if level == LEVELS else left, "need": need}
