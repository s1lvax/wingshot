extends "res://tests/match_kit.gd"
## The site and bomb markers never sit on a HUD panel, and stay on the line from the middle of the screen to their place.

func test_markers_slide_clear_of_the_panels() -> void:
	var screen := Control.new()
	tree.root.add_child(screen)
	for shape: Vector2 in [Vector2(1600, 900), Vector2(2100, 900)]:
		screen.size = shape
		var hud: Control = load("res://scripts/ui/Hud.gd").new()
		screen.add_child(hud)
		var marks: Control = hud.markers
		eq(marks.solid.size(), 5, "minimap, health, compass, streak list, weapon")
		var on_panel := 0
		var off_line := 0
		var moved := 0
		for x in range(60, int(shape.x) - 59, 10):
			for y in range(120, 781, 10):
				var from := Vector2(x, y)
				var to: Vector2 = marks.clear_of_panels(from)
				moved += int(to != from)
				for r: Rect2 in marks.solid:
					on_panel += int(r.grow(-0.01).has_point(to))
				off_line += int(absf((from - shape * 0.5).cross(to - shape * 0.5)) > 1.0 or (to - shape * 0.5).length() > (from - shape * 0.5).length() + 0.01)
		eq(on_panel, 0, "markers on a panel at %s" % shape)
		eq(off_line, 0, "markers off their line at %s" % shape)
		ok(moved > 100, "%d places had to slide at %s" % [moved, shape])
		for part: Control in [hud.radar, hud.weapon]:
			ok(marks.clear_of_panels(part.get_rect().get_center()).distance_to(part.get_rect().get_center()) > 40.0, "%s pushes a marker away" % part.get_rect())
		hud.free()
	screen.free()
