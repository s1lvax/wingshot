class_name BulletCam
extends Node3D
## How the kill that wins a match, or a round of Search & Destroy, is shown. The final killcam starts in the killer's own
## eyes; when the trigger is pulled the camera leaves them, goes along with the round in slow motion, stops beside whom it
## is for as it flies on into them and stays to see the body fall. The round, the air it pushes aside and the way of the
## camera are all made here.
## There are six ways it goes (STYLES), by what kind of shot it was and never the same twice running. All of them are rows of
## one table (RIDES) through one plan: the seconds, the walls and the air there is for the lens are looked after once, for all.
## MatchManager keeps the recording and its clock (`playback.shot` is the shot), and the step of the outro is as long as it
## always was.

## The acts. EYES belongs to PlayerController: nothing is touched before the trigger.
enum { OFF, EYES, MUZZLE, FLIGHT, HIT }

const MIN_M := 4.0                     # nearer than this there is no flight to see
const MUZZLE_SEC := 0.65               # real seconds, as all of these
const FLIGHT_SEC := Vector2(2.6, 2.9)  # of a shot over MIN_M, and of one over FAR_M and more
const FAR_M := 60.0
const NEAR_M := 12.0                   # nearer than this it is about who fires, not about the way,
const QUICK_M := 25.0                  # and up to here with a quickscope, or with one of these
const QUICK: Array[String] = ["brecha", "fagulha", "virote"]
const STOP_SEC := 0.07                 # everything stands still as it strikes
const HANDS_SEC := 0.22                # and the weapon in the killer's hands is gone from the picture after this
const CUT_SEC := 0.12                  # what is seen of the shot from behind the gun before a cut to the other end
const FALL_SEC := 1.95                 # what the fall gets at the very least
const FALL_SPEED := Vector2(0.28, 0.62)  # as they are hit, and by the time they reach the ground
const STILL := 0.002                   # (not 0: what the weapon view divides by)
const CRAWL := 1.6                     # metres a second, as seen, out of the muzzle
const FX_FLIGHT := 0.10                # what sparks and dust run at meanwhile,
const FX_FLASH := 0.4                  # and the flash of the muzzle, which would be in the way
const FX_WALL := 1.0                   # (a wall bursts quickly, and then hangs in the air as the rest does)
const CLEAR := 0.09                    # metres the lens keeps from a wall
const HEAD_ROOM := 0.42                # the killer is drawn once the lens is this far from the middle of their head
const BODY_ROOM := 1.05                # and it keeps this far from the middle of whom the round is for
const STEPS := 240                     # places the way is looked at before it is taken
const EASE := 10                       # so many of them before a corner the lens draws in, eased over as many,
const FAR_EASE := 18                   # and so many before a place too narrow to be beside the round it goes in behind it
const FIT := 0.72                      # the share of the air it wants that a style must get, or another one is taken
const AT_WALL := 1.9                   # metres a second, as seen, up to a wall and out of it,
const BRAKE := 70.0                    # (it slows down to that by so much every second)
const IN_WALL := 0.22                  # and seconds it is out of sight in one,
const BREACH_SEC := 0.2                # or no more than that, when the lens goes for the wall as well

const STYLES: Array[String] = ["classic_chase", "spiral_orbit", "ground_skim", "incoming_pull", "wallbang_breach", "kinetic_arc"]
## The way of the camera about the round: [when (-1 the trigger, 0 clear of the muzzle, 1 there), degrees round from
## straight behind it, degrees up, metres off, lens, how far ahead of the round it looks, metres that stay sharp; and where it
## is more than that (1, 0, 0 if not said): how much it goes along with the round, degrees all of this is turned about the
## way, and the picture with it (not with "reduce motion": there the horizon stays level), degrees the picture leans]
## At 0 of going along it stands at its post by the way (_find_post) and the first three are counted from there. A style
## with a mark (_set_pace: it goes by, or it is let go) has 1 at the mark, and 2 is there.
const RIDES := {
	# past the shooter, out before the round, close along its side, and off to whom it is for
	"classic_chase": [
		[-1.0, 50.0, 14.0, 1.05, 56.0, 0.0, 12.0],
		[-0.45, 86.0, 9.0, 0.95, 58.0, -0.10, 8.0],
		[0.0, 140.0, 8.0, 0.82, 52.0, -0.42, 4.5],
		[0.25, 120.0, 0.0, 0.44, 44.0, -0.05, 2.0],
		[0.50, 82.0, -8.0, 0.28, 32.0, 0.012, 0.8, 1.0, 0.0, 4.0],
		[0.76, 40.0, 9.0, 0.46, 42.0, 0.40, 6.0, 1.0, 0.0, 3.0],
		[1.0, 30.0, 12.0, 0.80, 44.0, 1.0, 8.0],
	],
	# once round the way of the round and over with it, the way ahead always in the picture
	"spiral_orbit": [
		[-1.0, 50.0, 14.0, 1.05, 56.0, 0.0, 12.0],
		[-0.35, 74.0, 6.0, 0.92, 56.0, -0.05, 8.0, 1.0, 8.0],
		[0.08, 52.0, 2.0, 0.58, 54.0, 0.18, 6.0, 1.0, 62.0],
		[0.32, 42.0, 0.0, 0.38, 48.0, 0.25, 6.0, 1.0, 180.0],
		[0.56, 42.0, 0.0, 0.38, 48.0, 0.27, 6.0, 1.0, 300.0],
		[0.74, 44.0, 6.0, 0.54, 46.0, 0.38, 6.0, 1.0, 360.0],
		[1.0, 40.0, 10.0, 0.80, 44.0, 1.0, 8.0, 1.0, 360.0],
	],
	# down to the ground and ahead, the round comes over it (the mark), and is dragged along under it
	"ground_skim": [
		[-1.0, 50.0, 12.0, 1.05, 58.0, 0.0, 12.0],
		[-0.45, 88.0, 4.0, 1.05, 60.0, -0.05, 14.0],
		[0.0, 136.0, -6.0, 1.10, 64.0, 0.0, 40.0],
		[0.60, -34.0, 0.0, 0.0, 68.0, 0.0, 60.0, 0.0],
		[1.0, 0.0, 0.0, 0.0, 64.0, 0.25, 60.0, 0.0, 0.0, 7.0],
		[1.30, 36.0, -24.0, 0.48, 58.0, 0.45, 20.0, 1.0, 0.0, 3.0],
		[2.0, 32.0, -12.0, 0.54, 50.0, 0.8, 12.0],
	],
	# from beside whom it is for, up the way it comes from; it goes by the lens (the mark) and into them
	"incoming_pull": [
		[-1.0, 0.0, 0.0, 0.40, 26.0, 0.0, 99.0, 0.0, 0.0, -3.0],
		[0.45, 0.0, 0.0, 0.0, 28.0, 0.0, 99.0, 0.0, 0.0, -2.0],
		[1.0, -6.0, 0.0, 0.0, 34.0, 0.0, 1.5, 0.0],
		[2.0, -6.0, 0.0, 0.0, 46.0, 0.0, 1.5, 0.0],
	],
	# hard behind it, wide and low, into the wall (WALLS has the rest)
	"wallbang_breach": [
		[-1.0, 50.0, 14.0, 1.05, 56.0, 0.0, 12.0],
		[-0.40, 46.0, 9.0, 0.88, 62.0, 0.2, 12.0, 1.0, 0.0, 3.0],
		[0.0, 26.0, 8.0, 0.66, 66.0, 1.0, 12.0, 1.0, 0.0, 6.0],
		[0.45, 18.0, 7.0, 0.56, 68.0, 1.4, 12.0, 1.0, 0.0, 6.0],
		[1.0, 24.0, 10.0, 0.70, 50.0, 1.0, 8.0],
	],
	# round the shooter as the round hangs before the muzzle, onto the line of the barrel, it is let go (the mark), after it
	"kinetic_arc": [
		[-1.0, 84.0, 4.0, 0.95, 60.0, -0.4, 12.0, 0.0],
		[-0.38, 122.0, -5.0, 1.75, 56.0, -0.6, 12.0, 0.0, 0.0, -5.0],
		[0.15, 104.0, -7.0, 1.95, 52.0, -0.6, 12.0, 0.0, 0.0, -8.0],
		[0.62, 56.0, -2.0, 1.75, 52.0, -0.3, 12.0, 0.0, 0.0, -4.0],
		[1.0, 20.0, 8.0, 1.10, 58.0, 0.5, 12.0, 0.35],
		[1.22, 22.0, 10.0, 0.50, 62.0, 1.3, 12.0],
		[2.0, 16.0, 9.0, 0.56, 54.0, 1.2, 12.0],
	],
}
## With "reduce motion" on, for those that would turn the stomach: nothing goes over, nothing is swept round.
const CALM := {
	"spiral_orbit": [
		[-1.0, 50.0, 14.0, 1.05, 56.0, 0.0, 12.0],
		[-0.35, 70.0, 7.0, 0.95, 54.0, -0.05, 8.0],
		[0.10, 50.0, 2.0, 0.62, 52.0, 0.25, 6.0, 1.0, -16.0],
		[0.42, 40.0, 2.0, 0.50, 48.0, 0.42, 6.0, 1.0, 16.0],
		[0.72, 38.0, 4.0, 0.54, 48.0, 0.52, 6.0, 1.0, 52.0],
		[1.0, 34.0, 8.0, 0.80, 44.0, 1.0, 8.0, 1.0, 56.0],
	],
	"ground_skim": [
		[-1.0, 50.0, 10.0, 1.05, 56.0, 0.0, 12.0],
		[-0.30, 38.0, -14.0, 1.20, 56.0, 0.3, 14.0],
		[0.15, 32.0, -30.0, 1.35, 54.0, 0.9, 20.0],
		[0.70, 30.0, -30.0, 1.35, 52.0, 0.9, 20.0],
		[1.0, 28.0, -20.0, 1.20, 50.0, 1.0, 20.0],
	],
	"incoming_pull": [
		[-1.0, 0.0, 0.0, 0.40, 30.0, 0.0, 99.0, 0.0],
		[0.60, 0.0, 0.0, 0.0, 34.0, 0.0, 99.0, 0.0],
		[1.0, 0.0, 0.0, 0.0, 44.0, 0.0, 20.0, 0.0],
	],
	"kinetic_arc": [
		[-1.0, 88.0, 4.0, 0.95, 56.0, -0.5, 12.0, 0.0],
		[-0.40, 84.0, -4.0, 1.70, 54.0, -0.5, 12.0, 0.0],
		[0.15, 78.0, -5.0, 1.90, 52.0, -0.5, 12.0, 0.0],
		[1.0, 40.0, 5.0, 1.40, 52.0, 0.2, 12.0, 0.2],
		[1.35, 14.0, 9.0, 0.66, 54.0, 1.2, 12.0, 1.0],
		[2.0, 14.0, 9.0, 0.70, 50.0, 1.2, 12.0, 1.0],
	],
}
## The same, instead of the ride: as it goes into a wall, as it comes out of one, and where there is no air beside it. The
## breach throws the lens at the wall behind the round, and has it wait for it on the far side, looking at the hole.
const WALLS := {"wallbang_breach": [[17.0, 10.0, 0.46, 70.0, 0.5, 4.0, 1.0], [90.0, -8.0, 0.66, 46.0, 0.0, 12.0, 0.0]]}
const WALL_IN := [42.0, 10.0, 0.62, 46.0, 0.25, 4.0, 1.0]
const WALL_OUT := [128.0, 7.0, 0.80, 50.0, -0.30, 4.0, 1.0]
const BEHIND := [14.0, 15.0, 0.60, 46.0, 0.50, 4.0, 1.0]
const BREACH_M := 1.7                  # how far past the wall that is,
const SHORT_M := 0.42                  # and how far before it the lens stops: any nearer it is all one brick
const SHOOTER_M := 0.35                # and what the arc goes round: so far before the eye of who fires
## The last of the way, to whom the round is for: it swings out to them at LEAVE of the flight (where the round is then, with
## walls) but not before that is LEAVE_M away, and stands beside them with PAST_M to go; all the time, if a wall is so close
## to them that less than WAIT_M is left.
const LEAVE := 0.72
const LEAVE_M := 6.0
const PAST_M := 1.2
const WAIT_M := 3.5
const LAST_M := 2.4                    # the last metres of all take their time:
const AT_LAST := 3.6                   # metres a second, as seen
const HANG := 0.82                     # and so many before the muzzle, while the arc goes round who fired,
const HANG_M := 1.1                    # for so long,
const PAST_LENS := 4.6                 # by the lens on the ground, or behind a wall,
const LOOM := 2.2                      # and at the one that waits before whom it is for,
const LOOM_M := Vector2(3.8, 2.5)      # from so far off them to there:
const SNAP := 9.0                      # then it is on them at once
const GROUND := 0.42                   # how much less the lens on the ground looks up than it would have to, to see it as well
const LARGER := {"ground_skim": 2.0, "incoming_pull": 2.0, "wallbang_breach": 1.6} # where the lens waits for the round, or is far below it, it is drawn so much larger, to be seen at all
const CALM_LARGER := {"ground_skim": 3.0}
const KEEP := 30.0                     # degrees from the middle of the picture the round may be at the most (two fifths of them up, a third down: there are the bars, the one below the taller)
const TURN := Vector2(900.0, 420.0)    # degrees a second the picture turns by at the most, whatever stands in the way: and with "reduce motion"
## Where it waits for the round: [degrees round from the way it came, metres off, metres up (0.16 if not said)], best first
const SPOTS := {
	"classic_chase": [[52.0, 2.2], [70.0, 2.1], [92.0, 2.0], [38.0, 2.4], [115.0, 2.0], [60.0, 1.5]],
	"spiral_orbit": [[90.0, 2.1], [76.0, 2.1], [62.0, 2.2], [105.0, 2.0], [48.0, 2.3], [60.0, 1.5]],
	"ground_skim": [[36.0, 2.3, -0.55], [50.0, 2.2, -0.55], [66.0, 2.1, -0.5], [24.0, 2.5, -0.5], [84.0, 2.0, -0.5], [52.0, 2.2], [60.0, 1.5]],
	"incoming_pull": [[9.0, 2.6, 0.08], [15.0, 2.6, 0.10], [22.0, 2.5, 0.10], [30.0, 2.4], [42.0, 2.3], [56.0, 2.2], [75.0, 2.0], [60.0, 1.5]],
	"wallbang_breach": [[44.0, 2.3], [60.0, 2.2], [78.0, 2.0], [32.0, 2.4], [100.0, 2.0], [60.0, 1.5]],
	"kinetic_arc": [[20.0, 2.6, 0.24], [28.0, 2.5, 0.22], [38.0, 2.4], [50.0, 2.2], [68.0, 2.1], [90.0, 2.0], [60.0, 1.5]],
}
## (with "reduce motion" the round does not go by the lens: it stays behind their shoulder)
const CALM_SPOTS := {"incoming_pull": [[132.0, 2.3, 0.3], [120.0, 2.2, 0.3], [108.0, 2.1, 0.2], [145.0, 2.3, 0.3], [92.0, 2.0], [70.0, 2.1], [52.0, 2.2], [60.0, 1.5]]}
const SPOT_FOV := 46.0
## And where it looks up the way from before that: [degrees round, degrees up, metres off] from the hit, best first
const SHOULDERS := [[162.0, 8.0, 1.90], [156.0, 9.0, 1.16], [146.0, 9.0, 1.20], [134.0, 9.0, 1.25], [120.0, 8.0, 1.30], [106.0, 8.0, 1.35], [92.0, 8.0, 1.35], [76.0, 8.0, 1.4]]
## How low it goes, over the ground, how far beside the way, and where on the way it may be (shares of it)
const LOW_M := 0.32
const LOW_SIDE_M := 0.70
const LOW_FROM := 0.30
const LOW_TO := 0.68

## What flies: [its make, how much larger than life it is drawn, how much further off the lens keeps]
const ROUNDS := {"virote": ["bolt", 1.15, 2.2], "brecha": ["slug", 2.3, 1.15], "fagulha": ["dart", 2.1, 1.1], "harrier": ["bullet", 2.9, 1.2]}
const ROUND := ["bullet", 2.3, 1.0]

## Half its outline, nose first: [distance from the nose, radius] in metres
const BULLET := [[0.0, 0.0002], [0.002, 0.0008], [0.006, 0.0018], [0.011, 0.0028], [0.016, 0.0036], [0.021, 0.0041], [0.025, 0.0043], [0.042, 0.0043],
	[0.0425, 0.0041], [0.0465, 0.0036], [0.0475, 0.0033], [0.0476, 0.0]]
const SLUG := [[0.0, 0.0004], [0.0008, 0.0032], [0.0025, 0.0058], [0.005, 0.0076], [0.008, 0.0086], [0.0095, 0.0089], [0.025, 0.0089], [0.0254, 0.0080],
	[0.0275, 0.0080], [0.0278, 0.0098], [0.0312, 0.0098], [0.0316, 0.0090], [0.0318, 0.0]]
const DART := [[0.0, 0.0002], [0.008, 0.0012], [0.018, 0.0021], [0.024, 0.0024], [0.050, 0.0024], [0.054, 0.0030], [0.0600, 0.0026], [0.0602, 0.0]]
const SHAFT := [[0.044, 0.0], [0.0442, 0.0048], [0.050, 0.0048], [0.0502, 0.0044], [0.452, 0.0044], [0.4522, 0.0]]
const FERRULE := [[0.0, 0.0002], [0.010, 0.0018], [0.044, 0.0048], [0.0442, 0.0]]
const NOCK := [[0.4515, 0.0], [0.452, 0.0050], [0.460, 0.0046], [0.465, 0.0034], [0.4652, 0.0]]
const CONE := [[0.0, 0.0004], [0.01, 0.006], [0.04, 0.02], [0.1, 0.046], [0.22, 0.094], [0.4, 0.16]]
const WAKE := [[0.0, 0.0036], [0.05, 0.0054], [0.2, 0.0092], [0.6, 0.015], [1.4, 0.023], [2.6, 0.032]]
## The same round a Mythic trail's own light, and the thread down the middle of it
const AURA := [[0.0, 0.0044], [0.02, 0.0064], [0.06, 0.0092], [0.15, 0.0138], [0.35, 0.0205], [0.7, 0.0285], [1.2, 0.0370], [1.9, 0.0455], [2.6, 0.0520]]
const THREAD := [[0.0, 0.0026], [0.03, 0.0034], [0.2, 0.0040], [0.8, 0.0048], [1.8, 0.0040], [2.6, 0.0006]]
const WAKE_SHADER := preload("res://shaders/mythic_wake.gdshader")
const ARC_SHADER := preload("res://shaders/mythic_arc.gdshader")
const TRACER := [[0.0, 0.0018], [0.005, 0.0040], [0.012, 0.0052], [0.03, 0.0050], [0.08, 0.0032], [0.15, 0.0004]]
const PLASMA := [[0.0, 0.0002], [0.004, 0.0018], [0.010, 0.0032], [0.018, 0.0043], [0.030, 0.0052], [0.045, 0.0057], [0.06, 0.0056], [0.08, 0.0045], [0.10, 0.0027], [0.12, 0.0004]]

## The metal, with the marks of the barrel on it and the heat still in its foot
const METAL := "
shader_type spatial;
uniform vec3 skin : source_color;
uniform vec3 groove : source_color;
uniform vec2 band;           // from where to where along it the barrel has cut
uniform float lands = 6.0;
uniform float twist = 14.0;
uniform float crimp = 1.0;   // where a ring is pressed into it (1 = nowhere)
uniform float foot = 1.0;    // where it ends, glowing (1 = cold)
uniform float heat = 0.011;  // how far up from there
uniform vec3 hot : source_color;
uniform float lit = 0.0;     // light that comes out of the cuts
varying vec3 o;
varying vec3 across;
void vertex() {
	o = VERTEX;
	across = (MODELVIEW_MATRIX * vec4(-VERTEX.y, VERTEX.x, 0.0, 0.0)).xyz;
}
void fragment() {
	float g = fract(atan(o.y, o.x + 1e-7) / TAU * lands + o.z * twist);
	float in_band = smoothstep(band.x - 0.002, band.x, o.z) * (1.0 - smoothstep(band.y, band.y + 0.002, o.z));
	float cut = (smoothstep(0.30, 0.34, g) - smoothstep(0.60, 0.64, g)) * in_band;
	float side = (smoothstep(0.27, 0.32, g) - smoothstep(0.32, 0.37, g) - smoothstep(0.57, 0.62, g) + smoothstep(0.62, 0.67, g)) * in_band;
	float ring = smoothstep(0.0006, 0.0, abs(o.z - crimp));
	NORMAL = normalize(NORMAL + normalize(across + vec3(1e-6)) * side * 0.7);
	ALBEDO = mix(skin, groove, max(cut * 0.8, ring));
	METALLIC = 1.0;
	ROUGHNESS = mix(0.24, 0.42, cut);
	float ember = smoothstep(foot - heat, foot, o.z);
	EMISSION = hot * (ember * ember * 1.7 + lit * cut);
}
"
## The shell of pressed air on its nose: what is behind it is pushed aside, most where the shell is seen edge on
const AIR := "
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float bend = 0.04;
uniform float bright = 0.4;
// How far from the way of the round that is which is seen at a place of the screen, in the size the round is drawn in
float beside(vec2 at, mat4 back, mat4 here) {
	vec4 p = back * vec4(at * 2.0 - 1.0, texture(depth, at).r, 1.0);
	return length(cross(p.xyz / p.w - here[3].xyz, here[2].xyz)) / dot(here[2].xyz, here[2].xyz);
}
void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float a = edge * smoothstep(1.0, 0.45, UV.y) * smoothstep(0.0, 0.06, UV.y);
	vec2 at = SCREEN_UV + NORMAL.xy * bend * a;
	mat4 here = VIEW_MATRIX * MODEL_MATRIX;
	float clear = beside(SCREEN_UV, INV_PROJECTION_MATRIX, here);
	for (int i = 0; i < 4; i++) { // (and a pixel round it, or its smoothed edge stays as a line)
		clear = min(clear, beside(at + (vec2(ivec2(i & 1, i >> 1)) * 2.0 - 1.0) / VIEWPORT_SIZE, INV_PROJECTION_MATRIX, here));
	}
	vec3 c = texture(screen, at).rgb;
	ALBEDO = c * (1.0 + bright * a);
	ALPHA = clamp(a * 4.0, 0.0, 1.0) * smoothstep(0.035, 0.05, clear) // (the round itself is not bent, or there were two of it)
			* smoothstep(0.0, 0.004, max(c.r, max(c.g, c.b))); // (glass and posters are not in the screen yet: black)
}
"
## The air behind it: two strands wound about its way, torn as they go
const VAPOUR := "
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable;
uniform float run;
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.86);
uniform float thick = 0.6;
void fragment() {
	float core = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float strand = cos((UV.x * 2.0 + UV.y * 16.0 - run * 1.2) * TAU);
	float n = texture(noise, vec2(UV.x + UV.y * 1.5, UV.y * 5.0 - run)).r * 0.7 + texture(noise, vec2(UV.x * 2.0 - UV.y * 2.5, UV.y * 13.0 - run * 1.7)).r * 0.5;
	ALBEDO = tint;
	ALPHA = core * smoothstep(0.42, 0.95, n + strand * 0.22) * (1.0 - UV.y) * smoothstep(0.0, 0.03, UV.y) * thick;
}
"
const FLARE := "
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 hot : source_color;
uniform vec3 core = vec3(1.0, 0.85, 0.6);
uniform float power = 1.3;
uniform float shell = 0.0; // 1 = a skin of light, brightest just inside its rim, 0 = a flame, brightest in the middle
void fragment() {
	float d = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float left = max(1.0 - UV.y, 0.0); // (a power of less than nothing is a black spot, and the glow spreads it)
	float flame = pow(d, 6.0);
	ALBEDO = mix(hot, core, (1.0 - shell) * flame * pow(left, 4.0)) * power;
	ALPHA = mix(flame, pow(1.0 - d, 1.8) * smoothstep(0.0, 0.35, d), shell) * pow(left, 1.6);
}
"

## The glint of it on its way to the lens: a star that always faces that
const GLINT := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 hot : source_color;
uniform float power = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[0] *= length(MODEL_MATRIX[0]);
	MODELVIEW_MATRIX[1] *= length(MODEL_MATRIX[1]);
}
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float core = exp(-dot(p, p) * 90.0);
	float rays = exp(-p.x * 5.0 - p.y * 80.0) + 0.5 * exp(-p.y * 9.0 - p.x * 80.0);
	ALBEDO = mix(hot, vec3(1.0), core) * power;
	ALPHA = min(core + rays * 0.7 + 0.15 * exp(-dot(p, p) * 8.0), 1.0) * smoothstep(1.0, 0.6, length(p));
}
"

var player: PlayerController
var fx: FXManager
var bodies: Dictionary = {} # id -> the BotController that shows them in a playback (Main's `_ghosts`)

## One of STYLES: every kill is shown that way, twice running too (tests, pictures of them). "" = by what kind of kill it is.
var force_style: String = ""
var style: String = STYLES[0] # how this one is shown,
var last_style: String = ""   # and how the one before it was

var camera := Camera3D.new()
var act := OFF
var shot: Dictionary = {}
var progress := 0.0  # of the round's way, 0 the killer's eye, 1 there
var pierced := 0     # walls gone through so far
var struck := 0      # and gone into

var _u := 0.0        # real seconds since the trigger
var _fly := 2.6      # and what the flight takes of them
var _start := 0.0    # metres from the eye to the muzzle
var _slow := 0.0
var _fast := 0.0
var _times := PackedFloat32Array() # when it is at each of these
var _places := PackedFloat32Array()
var _shift := Vector3.ZERO # from the exact way to the barrel that is seen,
var _merge := 5.0    # and metres until it is gone
var _eye := Transform3D()
var _eye_fov := 90.0
var _ahead := Vector2.ZERO # when the camera leaves it for whom it is for, and when it is there
var _rows: Array = [] # the ride (RIDES, CALM), every row at its full length
var _spots: Array = SPOTS[STYLES[0]]
var _larger := 1.0
var _perch := Vector3.ZERO # where the lens stands from its post: degrees round, degrees up, metres off,
var _side := 0.0     # on which side of the way (0 = whichever has more air)
var _mark := 0.0     # when the round goes by there, or is let go
var _by := false     # it has
var _gaps: Array[Dictionary] = [] # the air between the walls, and the camera in each: see _split
var _spot := Vector3.ZERO
var _aim := Vector3.ZERO
var _free := PackedFloat32Array() # the share of the way out from the round the lens may go, at each step
var _looked := 0     # how many of those are of this very flight, not of the one that was expected
var _last := Vector3.ZERO
var _turned := Quaternion.IDENTITY # which way it looked,
var _in := 0         # and in which gap that was
var _back := 0.0     # how far it has drawn back from the hit (0 to 1),
var _halted := false # with nothing but a wall further back
var _burst_u := -INF # when it last went into a wall or came out of one
var _embers := 0.0
var _trail: Dictionary = {} # the killer's Mythic trail, {} for none (see MythicCatalog)
var _set: Node3D     # everything that is only there for this one shot
var _round: Node3D
var _spin: Node3D
var _glint: MeshInstance3D
var _key: OmniLight3D
var _glow: OmniLight3D
var _rings: Array[Dictionary] = []
var _shaders := {}
var _noise: NoiseTexture2D
var _lens: CameraAttributesPractical
var _ray := PhysicsRayQueryParameters3D.new()
var _dot := PhysicsPointQueryParameters3D.new()
var _ball := PhysicsShapeQueryParameters3D.new()
var _bead := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	process_priority = 5 # the player and the bodies have been drawn for this frame, the effects have not
	set_process(false)
	camera.near = 0.015 # (with the widest lens its corners are still inside what _bead keeps free)
	camera.far = 420.0
	camera.cull_mask = 1
	add_child(camera)
	_ray.collision_mask = 1
	_dot.collision_mask = 1
	_ball.collision_mask = 1
	_ball.shape = SphereShape3D.new()
	_ball.shape.radius = 0.055 # where the lens would like to have it,
	_bead.collision_mask = 1
	_bead.shape = SphereShape3D.new()
	_bead.shape.radius = 0.03  # and what it needs
	var dice := FastNoiseLite.new()
	dice.frequency = 0.02
	_noise = NoiseTexture2D.new()
	_noise.width = 256
	_noise.height = 256
	_noise.seamless = true
	_noise.noise = dice
	MatchManager.bullet_cam_takes = qualifies
	MatchManager.playback_started.connect(_on_playback_started)
	MatchManager.playback_ended.connect(func(_kind: String) -> void: stop())
	MatchManager.outro_step.connect(func(step: String, _sec: float, _info: Dictionary) -> void:
		if step != "replay": stop())
	MatchManager.match_started.connect(func(_mode: String, _map: String) -> void: stop())
	MatchManager.round_started.connect(func(_round: int) -> void: stop())

func _exit_tree() -> void:
	MatchManager.bullet_cam_takes = Callable()
	stop()

## Only the kill that wins the match, or any round of Search & Destroy, by something that flies, from far enough to see it fly.
static func qualifies(match_over: bool, p_shot: Dictionary, mode_id: String = "") -> bool:
	return (match_over or mode_id == "snd") and not p_shot.is_empty() and float(p_shot["distance"]) >= MIN_M

## How likely each style is for a kill: `tags` as the match gives them (kill_logged), `mythic` with a Mythic trail to see.
## Through a wall there is only one. Near, off the ground, or quick from not so far, two times in three it is the arc round
## the shooter; the rest share what is left, by how much way there is to show.
static func odds(p_shot: Dictionary, tags: Array = [], mythic: bool = false) -> Dictionary:
	if not p_shot.get("walls", []).is_empty():
		return {"wallbang_breach": 1.0}
	var far: float = p_shot["distance"]
	var out := {"classic_chase": 2.0, "spiral_orbit": 5.0 if mythic else 3.0, "ground_skim": 3.0, "incoming_pull": 3.0}
	if far < NEAR_M:
		out = {"classic_chase": 2.0, "spiral_orbit": 1.0, "ground_skim": 1.0, "incoming_pull": 2.0}
	var quick: bool = tags.has("QUICKSCOPE") or p_shot["weapon_id"] in QUICK
	if far < NEAR_M or tags.has("MIDAIR") or tags.has("WALLRUN") or (quick and far < QUICK_M):
		out["kinetic_arc"] = 2.0 * out.values().reduce(func(a: float, b: float) -> float: return a + b)
	return out

## The styles for this kill, in the order they are tried: drawn by their odds, never the one before again. The same kill
## draws the same ones on every machine.
func _choices() -> Array[String]:
	if force_style in STYLES:
		return [force_style]
	var kill: Dictionary = MatchManager.playback
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([kill.get("tick", 0), kill["watch_id"], kill.get("victim_id", "")])
	var left := odds(shot, kill.get("tags", []), not _trail.is_empty())
	var out: Array[String] = []
	left.erase(last_style)
	while not left.is_empty():
		var x: float = dice.randf() * float(left.values().reduce(func(a: float, b: float) -> float: return a + b))
		for id: String in left.keys():
			x -= float(left[id])
			if x < 0.0 or id == left.keys()[-1]:
				out.append(id)
				left.erase(id)
				break
	for id: String in STYLES.slice(0, 2): # (these two go with the round, and need no more air than that)
		if id != last_style and not id in out:
			out.append(id)
	return out

## Where the round is at a share of its way: the line from the eye to the hit, and the arc its fall makes of it.
static func at(p_shot: Dictionary, p: float) -> Vector3:
	var arc: float = WeaponDB.bullet_drop(p_shot["weapon_id"], p_shot["distance"]) * (p - p * p)
	return (p_shot["from"] as Vector3).lerp(p_shot["to"], p) + Vector3(0, arc, 0)

func _on_playback_started(_kind: String, _id: String) -> void:
	stop()
	if not MatchManager.playback.get("bullet_cam", false):
		return
	shot = MatchManager.playback["shot"]
	act = EYES
	progress = 0.0
	pierced = 0
	struck = 0
	_back = 0.0
	_halted = false
	_burst_u = -INF
	_set = Node3D.new()
	add_child(_set)
	_trail = MythicCatalog.of(MatchManager.playback["watch_id"], "trail")
	_round = build(shot["weapon_id"], _trail)
	_spin = _round.get_node("Spin")
	_set.add_child(_round)
	_glint = _part(QuadMesh.new(), _mat(GLINT, {"hot": _trail.get("hot", Color(1.0, 0.62, 0.28))}))
	_glint.material_override.render_priority = 102 # (over the fog, as a trail is)
	_set.add_child(_glint)
	_key = _omni(Color(1.0, 0.94, 0.86), 1.3)
	_glow = _omni(_trail.get("color", WeaponDB.get_spec(shot["weapon_id"])["tracer_color"]), 1.8)
	# The way is looked at now, while the bars of the outro are still closed, for a muzzle about where it will be
	_start = 0.9
	_shift = Vector3.ZERO
	_merge = 5.0
	_by = false
	var ways := _choices()
	for id in ways:
		_dress(id)
		if id == ways[-1] or _fits():
			break
	_plan()
	_fill_holes()
	set_process(true)

## A style as it is for this shot: its rows, its post by the way, its seconds.
func _dress(id: String) -> void:
	style = id
	var calm := GameConfig.reduce_motion
	var rows: Array = CALM[id] if calm and CALM.has(id) else RIDES[id]
	_rows = rows.map(func(r: Array) -> Array: return r + [1.0, 0.0, 0.0].slice(r.size() - 7))
	_spots = CALM_SPOTS[id] if calm and CALM_SPOTS.has(id) else SPOTS[id]
	_larger = CALM_LARGER[id] if calm and CALM_LARGER.has(id) else LARGER.get(id, 1.0)
	_split()
	_find_post()
	_set_pace(MatchManager.BULLET_CAM_LEAD_SEC)

## Whether there is air enough for it, with the round in sight: a quick look at one place in ten.
func _fits() -> bool:
	if style in ["classic_chase", "wallbang_breach"]:
		return true
	var best := 0.0
	for side: float in ([1.0, -1.0] if _side == 0.0 else [_side]):
		for g in _gaps:
			g["side"] = side
		_find_spot(_gaps[-1])
		var sum := 0.0
		for i in range(0, STEPS + 1, 10):
			var there := _look(i)
			sum += there.x * there.z
		best = maxf(best, sum / (STEPS / 10 + 1))
	return best > FIT

func _process(delta: float) -> void:
	if act == OFF:
		return
	if act == EYES:
		# Drawn once out of sight, so nothing has to be compiled when the trigger is pulled
		if is_instance_valid(player):
			_round.global_transform = player.camera.global_transform.translated_local(Vector3(0, 0, -0.5)).scaled_local(Vector3.ONE * 0.001)
		if float(MatchManager.playback["t"]) >= float(shot["shot_t"]):
			_leave()
		return
	_u += delta
	var there := MUZZLE_SEC + _fly
	if act == MUZZLE and _u >= MUZZLE_SEC:
		act = FLIGHT
	if act != HIT:
		_step_round(delta)
		if not _by and _mark < there and _u >= _mark:
			_go_by()
		_tempo(lerpf(FX_FLIGHT, FX_WALL, exp((-5.0 if WALLS.has(style) else -8.0) * (_u - _burst_u))), FX_FLASH)
		if _u >= there:
			_strike()
	if act == HIT:
		MatchManager.playback_speed_override = STILL if _u < there + STOP_SEC else lerpf(FALL_SPEED.x, FALL_SPEED.y, smoothstep(there + 0.6, there + FALL_SEC, _u))
		if _u >= there + STOP_SEC:
			MatchManager.playback_hold_t = INF
			_round.visible = false # (a crossbow's stays: the effects have it in the body from here on)
	_step_air(delta)
	_film(delta)

# ------------------------------------------------------------------ the clock

## Out of the killer's eyes: the camera is where theirs was, sees as much as it did, and goes from there.
func _leave() -> void:
	act = MUZZLE
	last_style = style
	_u = 0.0
	_eye = player.camera.global_transform
	_eye_fov = player.camera.fov
	_turned = _eye.basis.get_rotation_quaternion()
	_in = 0
	camera.global_transform = _eye # (this very picture is still theirs)
	camera.fov = _eye_fov
	_last = _eye.origin
	var way: float = shot["distance"]
	var dir := _dir()
	# From the muzzle of the body that is about to be seen, and over the first metres onto the way the shot really took
	var killer := _body(MatchManager.playback["watch_id"])
	var muzzle: Vector3 = killer.muzzle_position(_eye.origin + dir * 0.9) if killer != null else player.viewmodel.get_muzzle_offset_world(player.camera)
	_start = clampf((muzzle - (shot["from"] as Vector3)).dot(dir), 0.3, minf(1.4, way * 0.35))
	_shift = (muzzle - at(shot, _start / way)).limit_length(0.45)
	_shift *= maxf(_reach(at(shot, _start / way), _shift), 0.0) # (a barrel may well be in the sill its owner looks over)
	_merge = minf(5.0, way * 0.8 - _start)
	for i in 10:
		var m := _start + _merge * (i + 0.5) / 10.0
		if _reach(at(shot, m / way), _seen(m) - at(shot, m / way)) < 1.0: # (or the round go through its edge)
			_merge = maxf(m - _start - 0.15, 0.5)
			break
	_set_pace(0.0)
	var victim: Dictionary = MatchManager.shown(MatchManager.playback.get("victim_id", ""))
	var to: Vector3 = shot["to"]
	_aim = Vector3(to.x, lerpf(to.y, float(victim["pos"].y) + 1.15, 0.5) if not victim.is_empty() else to.y, to.z)
	_looked = 0
	_look_ahead(EASE * 3)
	if Atmosphere.current != null:
		_lens = Atmosphere.current.world_env.camera_attributes.duplicate()
		_lens.dof_blur_far_enabled = GameConfig.graphics_quality != "low"
		_lens.dof_blur_amount = 0.06
		camera.attributes = _lens
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	MatchManager.bullet_cam_active = true
	camera.current = true
	_drop_vapour()
	_blast(_seen(_start), _along(_start))

## The stretches of air between the walls, in metres of the way `from` `to`, the camera's round goes over from one to the
## next at `until`, in the middle of a wall. Which `side` of the round it is on and how it `lift`s is chosen for each.
func _split() -> void:
	var a: Vector3 = shot["from"]
	var way: float = shot["distance"]
	_gaps = [{"from": 0.0, "to": way, "until": INF, "side": 1.0, "lift": 0.0, "first": 0, "last": STEPS, "waits": false, "tight": PackedFloat32Array([0.0])}]
	for wall: Dictionary in shot["walls"]:
		var g: Dictionary = _gaps[-1]
		var enter := a.distance_to(wall["enter"])
		var exit := clampf(a.distance_to(wall["exit"]), enter, way - 0.05)
		if _gaps.size() > 1 and enter - float(g["from"]) < 0.5: # (no place for a lens between the two)
			g["from"] = maxf(exit, g["from"])
			continue
		g["to"] = enter
		g["until"] = (enter + exit) * 0.5
		_gaps.append({"from": exit, "to": way, "until": INF, "side": 1.0, "lift": 0.0, "first": 0, "last": STEPS, "waits": false, "tight": PackedFloat32Array([0.0])})
	for i in _gaps.size() - 1 if WALLS.has(style) else 0: # (there the cut is right before it bursts out)
		_gaps[i]["until"] = lerpf(_gaps[i]["to"], _gaps[i + 1]["from"], 0.8)

## The post of a style that has one, for each stretch of air (`post`, metres along the way), and where the lens stands from
## it: over the shoulder of whom it is for from which one sees furthest up the way, or low on the ground where the round
## comes over it and there is the most to see before and after.
func _find_post() -> void:
	var way: float = shot["distance"]
	var f := _dir()
	var g: Dictionary = _gaps[-1]
	var post := SHOOTER_M
	var best := -INF
	_perch = Vector3.ZERO
	_side = 0.0
	var tags: Array = MatchManager.playback.get("tags", [])
	if style == "kinetic_arc" and (tags.has("MIDAIR") or tags.has("WALLRUN")): # (up at who hangs in the air there)
		_perch.y = -14.0
	if style == "incoming_pull":
		post = way
		for side: float in [1.0, -1.0]:
			for i in SHOULDERS.size():
				var perch := Vector3(SHOULDERS[i][0], SHOULDERS[i][1], SHOULDERS[i][2])
				var good := _worth(way, _around(f, side, perch), g, 0.0) - i * 0.07
				if good > best:
					best = good
					_perch = perch
					_side = side
	elif style == "ground_skim" and _rows.any(func(r: Array) -> bool: return r[7] < 1.0):
		for h in _gaps:
			if float(h["to"]) - float(h["from"]) > float(g["to"]) - float(g["from"]):
				g = h
		for n in 9:
			var m := lerpf(g["from"], g["to"], lerpf(LOW_FROM, LOW_TO, n / 8.0))
			var here := at(shot, m / way)
			_ray.from = here
			_ray.to = here + Vector3(0, -3.0, 0)
			var ground := get_world_3d().direct_space_state.intersect_ray(_ray)
			var high: float = here.y - float(ground["position"].y) if not ground.is_empty() else 3.0
			var drop := clampf(high - LOW_M, 0.2, 1.2) # (over a street that is far below this is low as well)
			var perch := Vector3(95.0, -rad_to_deg(atan2(drop, LOW_SIDE_M)), Vector2(drop, LOW_SIDE_M).length())
			for side: float in [1.0, -1.0]:
				var good := _worth(m, _around(f, side, perch), g, 0.35) - absf(n / 8.0 - 0.5) * 0.4 - absf(high - 1.35) * 0.35
				good += maxf(_reach(at(shot, minf(1.4 / way, 0.3)), _around(f, side, Vector3(90.0, 4.0, 1.0))), 0.0) # (and air to get past the round there)
				if good > best:
					best = good
					post = m
					_perch = perch
					_side = side
	for h in _gaps:
		h["post"] = post
		if WALLS.has(style) and not is_same(h, _gaps[0]):
			h["post"] = minf(float(h["from"]) + BREACH_M, lerpf(h["from"], h["to"], 0.6))

## How good a place `out` from the way at `metres` is to wait for the round: there is air, and one sees it come through this
## stretch, and (as much as `after` says) go.
func _worth(metres: float, out: Vector3, g: Dictionary, after: float) -> float:
	var way: float = shot["distance"]
	var here := at(shot, metres / way)
	var room := maxf(_reach(here, out), 0.0)
	var good := 2.0 * room
	for i in 6:
		good += int(_sees(here + out * room, at(shot, lerpf(maxf(float(g["from"]) + 0.05, 0.6), metres, i / 6.0) / way))) / 3.0
		good += int(_sees(here + out * room, at(shot, lerpf(metres, float(g["to"]) - 0.05, (i + 1) / 6.0) / way))) / 3.0 * after
	return good

## `polar` (degrees round from straight behind, degrees up, metres off) as a way out from the round.
static func _around(f: Vector3, side: float, polar: Vector3) -> Vector3:
	var a := deg_to_rad(polar.x)
	var e := deg_to_rad(polar.y)
	var right := f.cross(_up(f)).normalized()
	return ((right * side * sin(a) - f * cos(a)) * cos(e) + right.cross(f) * sin(e)) * polar.z

func _gap(metres: float) -> Dictionary:
	for g in _gaps:
		if metres < float(g["until"]):
			return g
	return _gaps[-1]

## Whether the round is on the same side of a wall as the lens (which goes over while that is still in it).
func _out() -> bool:
	return _gone(_u) >= float(_gap(_gone(_u))["from"])

## How long the flight takes, with `wait` seconds to go to the trigger, and how fast the round is where: a crawl out of the
## muzzle, the long way, slow again for the last of it, and slow enough to be followed into a wall and out of it.
func _set_pace(wait: float) -> void:
	var way: float = shot["distance"]
	var o: Dictionary = MatchManager.outro
	var left: float = float(o["seconds"]) - float(o["t"]) - wait if o["step"] == "replay" else INF
	_fly = lerpf(FLIGHT_SEC.x, FLIGHT_SEC.y, clampf(inverse_lerp(MIN_M, FAR_M, way), 0.0, 1.0))
	_fly = clampf(left - MUZZLE_SEC - STOP_SEC - FALL_SEC, 1.0, _fly)
	var there := MUZZLE_SEC + _fly
	var rest := way - _start
	# Where a style wants it slower than that: [from, to, metres a second as seen]. Its mark is where that ends
	var slow: Array = []
	var mark := way
	var last_speed := AT_LAST
	if style == "kinetic_arc":
		mark = _start + minf(HANG_M, rest * 0.35)
		slow = [[_start, mark, HANG]]
	elif style == "ground_skim" and _side != 0.0:
		mark = _gaps[0]["post"]
		slow = [[mark - 0.8, mark, PAST_LENS]]
	elif style == "incoming_pull" and not GameConfig.reduce_motion:
		mark = way - minf(LOOM_M.y, way * 0.45)
		slow = [[way - minf(LOOM_M.x, way * 0.6), mark, LOOM]]
		last_speed = SNAP
	elif WALLS.has(style): # (and by the lens behind each wall)
		slow = _gaps.slice(1).map(func(g: Dictionary) -> Array: return [g["from"], float(g["post"]) + 0.6, PAST_LENS])
	_slow = minf(CRAWL, 0.8 * rest / there)
	_fast = _slow + ((rest - _slow * MUZZLE_SEC) / _fly - _slow) / _pace(1.0)
	var breach := WALLS.has(style)
	var walls: Array = shot["walls"].map(func(w: Dictionary) -> Vector2: return Vector2((shot["from"] as Vector3).distance_to(w["enter"]), (shot["from"] as Vector3).distance_to(w["exit"])))
	if breach: # (and what has no place for a lens in it is all one wall)
		walls = range(_gaps.size() - 1).map(func(i: int) -> Vector2: return Vector2(_gaps[i]["to"], _gaps[i + 1]["from"]))
	# The time every bit of the way takes at the least; what is left of the seconds goes to the bits that need less
	const BITS := 480
	_times.clear()
	var places := PackedFloat32Array([_start])
	var least := PackedFloat32Array()
	for i in BITS:
		var was := places[i]
		places.append(_gone(there * (i + 1) / BITS))
		var bit := places[i + 1] - was
		# Out of the muzzle it is as slow as ever, and gathers speed no faster than it loses it
		var off := places[i + 1] - _start - _slow * MUZZLE_SEC
		var need := there / BITS if off <= 0.0 else bit / sqrt(_slow * _slow + 2.0 * BRAKE * off)
		need = maxf(need, bit / sqrt(last_speed * last_speed + 2.0 * BRAKE * maxf(way - LAST_M - places[i + 1], 0.0)))
		var inside := 0.0
		for wall: Vector2 in walls:
			var exit := maxf(wall.y, wall.x + 0.01)
			var part := maxf(minf(places[i + 1], exit) - maxf(was, wall.x), 0.0) / (exit - wall.x)
			off = maxf(maxf(wall.x - 0.2 - places[i + 1], was - exit - 0.5), 0.0)
			need = maxf(need, bit / sqrt(AT_WALL * AT_WALL + 2.0 * BRAKE * off) if part == 0.0 or not breach else 0.0)
			inside += (BREACH_SEC if breach else IN_WALL) * part
		for zone: Array in slow:
			off = maxf(maxf(float(zone[0]) - places[i + 1], was - float(zone[1])), 0.0)
			need = maxf(need, bit / sqrt(float(zone[2]) ** 2 + 2.0 * BRAKE * off))
		least.append(need + inside)
	var lo := 0.0
	var hi := 1.0
	for n in 12:
		var share := (lo + hi) * 0.5
		var sum := 0.0
		for need in least:
			sum += maxf(need, share * there / BITS)
		if sum > there: hi = share
		else: lo = share
	var t := 0.0
	var times := PackedFloat32Array([0.0])
	for need in least:
		t += maxf(need, lo * there / BITS)
		times.append(t)
	for i in times.size():
		times[i] *= there / t
	_places = places
	_times = times
	# Which steps of the plan are in which gap
	var last: Dictionary = {}
	for i in STEPS + 1:
		var g := _gap(_gone(there * i / STEPS))
		if last != g:
			g["first"] = i
			last = g
		g["last"] = i
	for g in _gaps:
		g["in"] = _when(g["from"])
		g["out"] = _when(g["to"])
		g["met"] = _when(g["post"])
	_mark = _when(mark) if mark < way else there
	var end := _gaps[-1]
	_ahead.x = maxf(maxf(times[int((MUZZLE_SEC + LEAVE * _fly) / there * BITS)], _when(way - LEAVE_M)), float(end["in"]) + 0.2)
	if WALLS.has(style):
		_ahead.x = maxf(_ahead.x, end["met"])
	elif _mark < there: # (it has to catch up with it first)
		_ahead.x = maxf(maxf(_when(way - LEAVE_M), _mark + 0.25), float(end["in"]) + 0.2)
	_ahead.y = minf(maxf(_ahead.x + 0.6, _when(way - PAST_M)), there)
	if style == "incoming_pull": # and here it is there before the round is
		_ahead = Vector2(maxf(_mark - 1.45, CUT_SEC), _mark - 0.25) if _mark < there else Vector2(1.0, there - 0.5)
	end["waits"] = _gaps.size() > 1 and (way - float(end["from"]) < WAIT_M or _ahead.y - _ahead.x < 0.35)

## When the round is at a place.
func _when(metres: float) -> float:
	var i := clampi(_places.bsearch(metres), 1, _places.size() - 1)
	return lerpf(_times[i - 1], _times[i], clampf(inverse_lerp(_places[i - 1], _places[i], metres), 0.0, 1.0))

## Metres from the killer's eye at `u` seconds after the trigger.
func _gone(u: float) -> float:
	if not _times.is_empty():
		var i := clampi(_times.bsearch(u), 1, _times.size() - 1)
		return lerpf(_places[i - 1], _places[i], clampf(inverse_lerp(_times[i - 1], _times[i], u), 0.0, 1.0))
	var x := clampf((u - MUZZLE_SEC) / _fly, 0.0, 1.0)
	return _start + _slow * minf(u, MUZZLE_SEC) + _fly * (_slow * x + (_fast - _slow) * _pace(x))

## What is behind it at `x` of the time, for a round that is at its speed at A and down to half of it from B to the end.
static func _pace(x: float) -> float:
	const A := 0.22
	const B := 0.72
	var up := x ** 3 / A ** 2 - x ** 4 / (2.0 * A ** 3) if x < A else x - A * 0.5
	var s := maxf(x - B, 0.0)
	return up - 0.5 * (s ** 3 / (1.0 - B) ** 2 - s ** 4 / (2.0 * (1.0 - B) ** 3))

func _dir() -> Vector3:
	return (shot["from"] as Vector3).direction_to(shot["to"])

## The round where it is drawn, and which way it points there.
func _seen(metres: float) -> Vector3:
	return at(shot, metres / float(shot["distance"])) + _shift * (1.0 - smoothstep(_start, _start + _merge, metres))

func _along(metres: float) -> Vector3:
	return _seen(metres - 0.05).direction_to(_seen(metres + 0.05))

func _step_round(delta: float) -> void:
	var way: float = shot["distance"]
	var metres := _gone(_u)
	progress = clampf(metres / way, 0.0, 1.0)
	shot["left"] = maxf(0.0, way - metres)
	# The recording goes from the shot to just before the hit in the time the round takes on the screen
	var hold: float = MatchManager.playback_hold_t
	var want: float = lerpf(shot["shot_t"], hold, clampf((_gone(_u + delta) - _start) / (way - _start), 0.0, 1.0))
	MatchManager.playback_speed_override = clampf((want - float(MatchManager.playback["t"])) / maxf(delta, 0.0001), STILL, 1.0)
	var here := _seen(metres)
	var f := _along(metres)
	var size: float = _make()[1]
	_round.global_transform = Transform3D(Basis.looking_at(f, _up(f)).scaled(Vector3.ONE * size), here)
	_spin.rotation.z = _u * TAU * 2.2
	for vapour: ShaderMaterial in _round.get_meta("vapour"):
		vapour.set_shader_parameter(&"run", metres * 0.8)
		vapour.set_shader_parameter(&"now", _u * (0.2 if GameConfig.reduce_motion else 1.0))
	_glow.global_position = here - f * 0.06 * size
	# Splinters fly where it goes in and a jet of dust comes out with it
	var walls: Array = shot["walls"]
	while struck < walls.size() and metres >= (shot["from"] as Vector3).distance_to(walls[struck]["enter"]):
		_burst(walls[struck], false)
		struck += 1
	while pierced < struck and metres >= (shot["from"] as Vector3).distance_to(walls[pierced]["exit"]):
		_burst(walls[pierced], true)
		pierced += 1
	# Embers stay behind in the air it has just been in (as slow as they go out, more would leave none of the pool for the hit)
	_embers += delta * (90.0 if _u < _ahead.x else 30.0) * (1.0 if _trail.is_empty() else 1.8)
	var new_ones := int(_embers)
	_embers -= new_ones
	for i in new_ones if (_make()[0] != "bolt" or not _trail.is_empty()) and fx != null else 0:
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
		var glow := Color(0.42, 0.19, 0.06, 0.9)
		if not _trail.is_empty():
			glow = (_trail["color"] as Color).lerp(_trail["hot"], randf() * randf()) * 0.8
			off *= 2.0
		fx.pools.emit(FXPools.SPARK, here - f * (0.03 * size + randf() * (metres - _gone(_u - delta))) + off * 0.006, f * 0.8 + off, glow, randf_range(0.002, 0.005))

func _make() -> Array:
	return ROUNDS.get(shot["weapon_id"], ROUND)

# ------------------------------------------------------------------ the camera

static func _up(f: Vector3) -> Vector3:
	return Vector3.UP if absf(f.y) < 0.98 else Vector3.RIGHT

## The key of the ride at `u`, eased from one to the next in real time.
func _keys(u: float) -> Array:
	var end := _rows.size() - 1
	var sec := func(i: int) -> float:
		var k: float = _rows[clampi(i, 0, end)][0]
		return (k + 1.0) * MUZZLE_SEC if k < 0.0 else (lerpf(MUZZLE_SEC, _mark, k) if k <= 1.0 else lerpf(_mark, MUZZLE_SEC + _fly, k - 1.0))
	var i := 0
	while i < end - 1 and sec.call(i + 1) <= u:
		i += 1
	var b: float = sec.call(i)
	var c: float = sec.call(i + 1)
	var out := []
	for j in range(1, 10):
		out.append(cubic_interpolate_in_time(_rows[i][j], _rows[i + 1][j], _rows[maxi(i - 1, 0)][j], _rows[mini(i + 2, end)][j],
			clampf((u - b) / (c - b), 0.0, 1.0), c - b, sec.call(i - 1) - b, sec.call(i + 2) - b))
	out[6] = lerpf(_rows[i][7], _rows[i + 1][7], smoothstep(b, c, u)) # (it comes to its post, and to the round, without a jerk)
	return out

## The lesser of the two, rounded off where they meet: the lens comes to a halt, it does not run into something.
static func _under(a: float, b: float, soft: float) -> float:
	return minf(a, b) - maxf(soft - absf(a - b), 0.0) ** 2 / (4.0 * maxf(soft, 0.001))

## What the camera wants at `u`: `base` is a place on the way the shot took, where there is always air, `out` from there to
## where it would like to be; what it looks at, its lens, and how far it sees sharply.
func _view(u: float) -> Dictionary:
	var k := _keys(u)
	var way: float = shot["distance"]
	var metres := _gone(u)
	var g := _gap(metres)
	var first := is_same(g, _gaps[0])
	var last := is_same(g, _gaps[-1])
	var lo: float = float(g["from"]) + CLEAR * 1.5 if not first else 0.0
	var hi: float = float(g["to"]) - (SHORT_M if WALLS.has(style) else CLEAR * 1.5) if not last else way
	if lo > hi:
		lo = (lo + hi) * 0.5
		hi = lo
	var enters := smoothstep(float(g["out"]) - 0.55, float(g["out"]) - 0.1, u) if not last else 0.0
	var leaves := 1.0 - smoothstep(float(g["in"]) + 0.12, float(g["in"]) + 0.65, u) if not first else 0.0
	if WALLS.has(style): # (it goes for the wall as the round does, and stays until that has gone by on the far side)
		enters = smoothstep(float(g["out"]) - 0.34, float(g["out"]) + 0.10, u) if not last else 0.0
		leaves = 1.0 - smoothstep(float(g["met"]) - 0.03, float(g["met"]) + 0.34, u) if not first else 0.0
	# (From one wall to the next there may be no time to go round it: then the lens stays ahead of it)
	var short := smoothstep(1.2, 0.8, float(g["out"]) - float(g["in"])) if not last and not first else 0.0
	leaves = maxf(leaves, short)
	enters *= 1.0 - short
	var narrow: PackedFloat32Array = g["tight"]
	var x := clampf((u / (MUZZLE_SEC + _fly) * STEPS - int(g["first"])) / maxf(int(g["last"]) - int(g["first"]), 1.0), 0.0, 1.0) * (narrow.size() - 1)
	var tight := lerpf(narrow[floori(x)], narrow[ceili(x)], fposmod(x, 1.0))
	var walls: Array = WALLS.get(style, [WALL_IN, WALL_OUT])
	for j in BEHIND.size():
		k[j] = lerpf(lerpf(lerpf(k[j], walls[1][j], leaves), walls[0][j], enters), BEHIND[j], tight)
	var stands: float = 1.0 - k[6]
	for j in 3:
		k[j] += _perch[j] * stands
	var here := _seen(metres)
	var f := _along(metres)
	var tilt := deg_to_rad(-(float(g["lift"]) + k[7]) * float(g["side"]))
	var right := f.cross(_up(f)).normalized()
	var s := (right * float(g["side"])).rotated(f, tilt)
	var v := right.cross(f).rotated(f, tilt)
	var big: float = lerpf(1.0, _make()[2], smoothstep(MUZZLE_SEC * 0.7, MUZZLE_SEC + 0.24 * _fly, u) * (1.0 - stands))
	var off: float = k[2] * big
	var a := deg_to_rad(k[0])
	var e := deg_to_rad(k[1])
	# To whom it is for: out to the side, a little behind the round, and to a halt there as that goes past, so that both are
	# in the picture
	var w := 0.0
	var beside_it := 0.0
	if last:
		w = 1.0 if g["waits"] else smoothstep(_ahead.x, _ahead.y, u)
		beside_it = smoothstep(lerpf(_ahead.x, _ahead.y, 0.6), _ahead.y, u)
	var wanted := lerpf(metres, g["post"], stands * stands) - cos(a) * cos(e) * off * (1.0 - beside_it) # (squared: no jerk as it comes up to the round)
	var along := maxf(wanted, lo)
	var cushion := minf(2.0, hi - lo) * short
	if WALLS.has(style) and not last:
		cushion = maxf(cushion, minf(1.2, (hi - lo) * 0.45))
	along = _under(along, hi, cushion)
	var out := (s * sin(a) * cos(e) + v * sin(e)) * off + _seen(along) - at(shot, along / way)
	# (where it stands may be behind who fires, or behind whom it is for: there the way is no help, and it is all way out)
	out += f * ((minf(wanted, 0.0) if first else 0.0) + (maxf(wanted - way, 0.0) if last else 0.0)) * stands
	var look := here + f * float(k[4]) * big
	if style == "kinetic_arc": # who fires is in it as much as the round
		look = look.lerp(at(shot, SHOOTER_M / way) - Vector3(0, 0.34, 0), 0.62 * smoothstep(0.7, 1.0, stands))
	elif style == "ground_skim":
		look.y = lerpf(look.y, at(shot, along / way).y + out.y, GROUND * maxf(stands, 0.4))
	var turns := w
	var lens := w
	if last:
		out = _clear_of_them(at(shot, along / way) + out, BODY_ROOM) - at(shot, along / way)
		var stay := _stay(_spot)
		out = out.lerp(_spot - at(shot, stay / way), w)
		if g["waits"]:
			along = stay
			turns = smoothstep(lerpf(g["from"], way, 0.3), way, metres)
		else:
			along = lerpf(_under(along, stay, 1.2 * w), lerpf(along, stay, w), stands)
			if stands > 0.0:
				out = _clear_of_them(at(shot, along / way) + out, BODY_ROOM) - at(shot, along / way)
			if style == "incoming_pull":
				turns = smoothstep(way - 2.8, way - 0.5, metres)
				lens = turns
	# Out of the killer's eye (behind a wall right before them it is out already), or a cut to the other end
	var left := smoothstep(0.0, 0.42, u) if first else 1.0
	if style == "incoming_pull" and first:
		left = float(u >= CUT_SEC)
	return {"here": here, "base": at(shot, along * left / way), "out": (_eye.origin - (shot["from"] as Vector3) if act > EYES else Vector3.ZERO).lerp(out, left),
		"look": look.lerp(_aim, turns), "fov": lerpf(k[3], SPOT_FOV, lens), "sharp": lerpf(float(k[5]) * big, 4.0, lens), "left": left, "leans": k[8] * float(g["side"]), "waits": (maxf(stands, smoothstep(0.4, 1.1, u)) if style == "ground_skim" else stands) * (1.0 - turns),
		"up": Vector3.UP.rotated(f, deg_to_rad(-k[7] * float(g["side"]))) if k[7] != 0.0 and not GameConfig.reduce_motion else Vector3.ZERO}

## `p`, or as far out from there as it takes to be `off` metres from the middle of whom the round is for.
func _clear_of_them(p: Vector3, off: float) -> Vector3:
	var beside := p - (shot["to"] as Vector3)
	beside.y = 0.0
	return p + beside.normalized() * maxf(off - beside.length(), 0.0)

## How much of the way from `a` out along `way` the lens can go without touching the world: 1 all of it; under 0 `a` itself
## is inside something.
func _reach(a: Vector3, way: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	_dot.position = a
	if not space.intersect_point(_dot, 1).is_empty():
		return -1.0
	var far := way.length()
	if far < 0.001:
		return 1.0
	_ray.from = a
	_ray.to = a + way * (1.0 + CLEAR / far)
	var hit := space.intersect_ray(_ray)
	var share := 1.0
	if not hit.is_empty():
		var slant := maxf(absf((way / far).dot(hit["normal"])), 0.25)
		share = clampf((a.distance_to(hit["position"]) - CLEAR / slant) / far, 0.0, 1.0)
	# Nor may a corner beside the way stand in the picture
	for i in 6:
		_ball.transform.origin = a + way * share
		if space.intersect_shape(_ball, 1).is_empty():
			break
		share *= 0.7
	return share

## `p`, or the place nearest to it where the lens touches nothing; where it was when there is none.
func _beside(p: Vector3) -> Vector3:
	for i in 4:
		_bead.transform.origin = p
		var hit := get_world_3d().direct_space_state.get_rest_info(_bead)
		if hit.is_empty():
			return p
		p = (hit["point"] as Vector3) + (hit["normal"] as Vector3) * 0.032
	return _last

## At a step of the plan: the share of the way out there is, how far from the round that is, and if it is seen from there (1).
func _look(i: int) -> Vector3:
	var v := _view((MUZZLE_SEC + _fly) * i / STEPS)
	var share := maxf(_reach(v["base"], v["out"]), 0.0)
	var p: Vector3 = v["base"] + v["out"] * share
	var far := p.distance_to(v["here"])
	return Vector3(share, far, 1.0 if style == "classic_chase" or far < 1.2 or _sees(p, v["here"]) else 0.0) # (the first never leaves its side)

## The next `n` steps as they really are, now that the muzzle is known. (What is further on is still as it was planned.)
func _look_ahead(n: int) -> void:
	for i in range(_looked, mini(_looked + n, STEPS + 1)):
		_free[i] = _look(i).x
	_looked = mini(_looked + n, STEPS + 1)

## Looks at the whole way before it is taken, over which shoulder of the round there is the most air: on the same side after
## a wall as before it, unless that is much worse.
func _plan() -> void:
	_free.resize(STEPS + 1)
	_free.fill(1.0)
	var before := 0.0
	for g in _gaps:
		var best := -INF
		var pick := []
		for side: float in ([1.0, -1.0] if _side == 0.0 else [_side]):
			g["side"] = side
			var waits := _find_spot(g) if is_same(g, _gaps[-1]) else 0.0
			for lift: float in ([0.0, 40.0] if _side == 0.0 else [0.0]):
				g["lift"] = lift
				var room := PackedVector3Array()
				var sum := 0.0
				for i in range(g["first"], int(g["last"]) + 1):
					room.append(_look(i))
					sum += room[-1].x * lerpf(0.4, 1.0, room[-1].z)
				var score := sum / room.size() + waits - lift * 0.002 + (0.25 if side == before else 0.0)
				if score > best:
					best = score
					pick = [side, lift, _spot, room]
		g["side"] = pick[0]
		g["lift"] = pick[1]
		_spot = pick[2]
		before = pick[0]
		g["tight"] = _go_behind(pick[3])
		for i in range(g["first"], int(g["last"]) + 1):
			_free[i] = _look(i).x

## Where a narrow place would press the lens onto the round it goes in behind it, in good time: how far (0 to 1), when.
func _go_behind(room: PackedVector3Array) -> PackedFloat32Array:
	var near := 0.24 * float(_make()[2])
	var most := PackedFloat32Array()
	for i in room.size():
		var worst := 0.0
		for j in range(maxi(i - FAR_EASE, 0), mini(i + FAR_EASE, room.size() - 1) + 1):
			worst = maxf(worst, 1.0 - smoothstep(0.5, 0.95, room[j].y / near))
		most.append(worst)
	var out := PackedFloat32Array()
	for i in room.size():
		var sum := 0.0
		var all := 0.0
		for j in range(-FAR_EASE, FAR_EASE + 1):
			var weight := 1.0 + cos(PI * j / (FAR_EASE + 1))
			sum += most[clampi(i + j, 0, room.size() - 1)] * weight
			all += weight
		out.append(sum / all)
	return out

## The share of the way out the lens takes at `u`: never more than there is within EASE steps of it, and eased over as many,
## so that it draws in ahead of a corner instead of jumping at it.
func _room(u: float) -> float:
	var g := _gap(_gone(u))
	var x := u / (MUZZLE_SEC + _fly) * STEPS
	var sum := 0.0
	var all := 0.0
	for j in range(ceili(x) - EASE, floori(x) + EASE + 1):
		var least := 1.0
		for i in range(clampi(j - EASE, g["first"], g["last"]), mini(j + EASE, g["last"]) + 1):
			least = minf(least, _free[i])
		var weight := 1.0 + cos(PI * (j - x) / (EASE + 1))
		sum += least * weight
		all += weight
	return sum / all

func _sees(a: Vector3, b: Vector3) -> bool:
	_ray.from = a
	_ray.to = b
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()

## How far along the way of the round a place beside the last stretch of it is.
func _stay(p: Vector3) -> float:
	var way: float = shot["distance"]
	return clampf((p - (shot["from"] as Vector3)).dot(_dir()), minf(float(_gaps[-1]["from"]) + CLEAR * 1.5, way), way)

## Where to wait for the round on this side of its way, and how good a place that is: there is air as far out as it should
## be, the ground they fall on is in sight, and the wall it comes through just before them.
func _find_spot(g: Dictionary) -> float:
	var f := _dir()
	f = Vector3(f.x, 0, f.z).normalized() if Vector2(f.x, f.z).length() > 0.1 else Vector3.FORWARD
	var s := f.cross(Vector3.UP) * float(g["side"])
	var to: Vector3 = shot["to"]
	_ray.from = to
	_ray.to = to + Vector3(0, -2.4, 0)
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	var fallen: Vector3 = (floor_hit["position"] if not floor_hit.is_empty() else to + Vector3(0, -1.2, 0)) + Vector3(0, 0.3, 0)
	var best := -INF
	for i in _spots.size():
		var a := deg_to_rad(_spots[i][0])
		var way: Vector3 = (s * sin(a) - f * cos(a)) * minf(_spots[i][1], float(shot["distance"]) * 0.55) + Vector3(0, _spots[i][2] if _spots[i].size() > 2 else 0.16, 0)
		var room := maxf(_reach(to, way), 0.0)
		var p := to + way * room
		var beside := at(shot, _stay(p) / float(shot["distance"]))
		var good := minf(room, _reach(beside, p - beside)) - i * 0.04 + (0.3 if _sees(p, fallen) else 0.0)
		if g["waits"] and _sees(p, at(shot, (float(g["from"]) + 0.03) / float(shot["distance"]))):
			good += 0.5
		if good > best:
			best = good
			_spot = p
	return best

func _film(delta: float) -> void:
	_hands(1.0 - _u / (CUT_SEC if style == "incoming_pull" else HANDS_SEC))
	_look_ahead(EASE)
	var there := MUZZLE_SEC + _fly
	var u := minf(_u, there)
	var v := _view(u)
	var base: Vector3 = v["base"]
	var out: Vector3 = v["out"]
	var look: Vector3 = v["look"]
	var fov: float = v["fov"]
	var room := _room(_u) # (which may still be opening as it strikes)
	var p := base + out * room
	if act == HIT:
		# It draws back a little and goes down with them, as far as there is air
		var t := smoothstep(0.0, 2.2, _u - there)
		var back := out * room * 0.30 + Vector3(0, 0.10, 0)
		if not _halted:
			_halted = not _beside(p + back * t).is_equal_approx(p + back * t)
			if not _halted:
				_back = t
		p = _beside(p + back * _back)
		fov += 5.0 * t
		var body := _body(MatchManager.playback.get("victim_id", ""))
		if body != null and body.avatar != null:
			var mid: Vector3 = body.avatar.limb(AvatarPose.CHEST).origin.lerp(body.avatar.limb(AvatarPose.HIPS).origin, 0.4)
			_aim = _aim.lerp(mid, 1.0 - exp(-2.6 * delta * smoothstep(0.1, 0.7, _u - there)))
		look = _aim
	else:
		p = _beside(_clear_of_them(p, BODY_ROOM * 0.65)) # (something thinner than a step of the plan, or a shot that skims along a wall)
	_last = p
	var ahead := p.direction_to(look)
	var up: Vector3 = v["up"] if v["up"] != Vector3.ZERO else _up(ahead)
	if act != HIT:
		var there_it_is := p.direction_to(v["here"])
		var seen := there_it_is * Basis.looking_at(ahead, up)
		var off := Vector2(atan2(seen.x, -seen.z), (2.5 if seen.y > 0.0 else 3.0) * atan2(seen.y, Vector2(seen.x, seen.z).length())).length()
		var keep := minf(deg_to_rad(KEEP), 0.8 * atan(tan(deg_to_rad(fov) * 0.5) * 16.0 / 9.0)) # (less with a long lens)
		if off > keep:
			ahead = there_it_is.slerp(ahead, keep / off)
	var w: float = v["left"]
	var q := Quaternion(Basis.looking_at(ahead, up))
	var turn := _eye.basis.get_rotation_quaternion().slerp(q, w)
	# No faster than an eye can follow, but at a cut: through a wall, or to the other end of the way
	var part := _gaps.find(_gap(_gone(u)))
	var over := style == "incoming_pull" and _u >= CUT_SEC and _u - delta < CUT_SEC
	if part == _in and not over:
		turn = _turned.slerp(turn, minf(1.0, deg_to_rad(TURN.y if GameConfig.reduce_motion else TURN.x) * delta / maxf(_turned.angle_to(turn), 0.0001)))
	if over: # (the same shot again, as it is seen from there)
		_flash(_seen(_start), _along(_start))
	_in = part
	_turned = turn
	if not GameConfig.reduce_motion:
		turn *= Quaternion(Vector3.BACK, deg_to_rad(v["leans"]) * w)
		var knock := 0.022 * exp(-7.0 * (_u - there)) if act == HIT else 0.012 * exp(-6.0 * _u) * w
		if WALLS.has(style) or _by: # (the wall it has just thrown itself at, or the air of the round)
			knock = maxf(knock, 0.020 * exp(-9.0 * (_u - _burst_u)))
		turn *= Quaternion.from_euler(Vector3(sin(_u * 71.0), sin(_u * 53.0 + 1.0), sin(_u * 87.0 + 2.0)) * knock)
	camera.global_transform = Transform3D(Basis(turn), p)
	camera.fov = lerpf(_eye_fov, fov, w)
	if _lens != null:
		_lens.dof_blur_far_distance = maxf(lerpf(60.0, v["sharp"], w), p.distance_to(v["here"]) * 1.4 if act != HIT else 0.0)
		_lens.dof_blur_far_transition = _lens.dof_blur_far_distance * 1.5
	_glint.visible = act != HIT and _out()
	if act != HIT:
		# Where the lens waits for it: larger, the more the further off it is, and with a glint as it comes
		var from_it := p - (v["here"] as Vector3)
		var f := _along(_gone(u))
		var tall := from_it.length() * tan(deg_to_rad(camera.fov) * 0.5) * 2.0
		var large: float = lerpf(1.0, _larger * sqrt(maxf(tall, 1.0)), v["waits"]) if _larger > 1.0 else 1.0
		_round.global_basis = _round.global_basis.orthonormalized().scaled(Vector3.ONE * large * float(_make()[1]))
		_glint.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * tall * 0.4), (v["here"] as Vector3) + f * float(_round.get_meta("nose")) * large * float(_make()[1]))
		# (in a gap hardly wider than the round the lens is right behind that: there a trail gets as thin as leaves it out)
		var behind := maxf(-from_it.dot(f), 0.0)
		var beside := (from_it + f * behind).length()
		for light: Node3D in _round.get_meta("trail", []):
			var thin := clampf((beside - 0.03) / maxf(0.045 * sqrt(behind * _round.global_basis.z.length() * light.scale.z), 0.001), 0.01, 1.0)
			light.scale = Vector3(thin, thin, 1.0) * light.scale.z
		(_glint.material_override as ShaderMaterial).set_shader_parameter(&"power", 3.0 * float(v["waits"]) * smoothstep(0.8, 3.0, from_it.length()) * smoothstep(0.5, 0.9, from_it.normalized().dot(f)))
	_key.global_position = (v["here"] as Vector3).lerp(p, 0.45) + Vector3(0, 0.12, 0)
	# Nobody sees the inside of a head, nor the bolt that a crossbow's own move throws off its rail: this is that one
	var killer := _body(MatchManager.playback["watch_id"])
	if killer != null and killer.avatar != null:
		killer.visible = killer.visible and p.distance_to(killer.avatar.head_position()) >= HEAD_ROOM
		if killer.avatar._arms.gun != null:
			killer.avatar._arms.gun.show_part("bolt_arrow", false)

## How much is left of what the killer had before their eyes: the weapon fades, and the tube of a scope opens out past the
## lens as it goes through. (The player's own view puts them up again in every picture.)
func _hands(left: float) -> void:
	player.viewmodel.visible = left > 0.0
	player.set_viewmodel_active(left > 0.0)
	(player.vm_canvas.get_child(0) as CanvasItem).modulate.a = clampf(left * 1.5, 0.0, 1.0)
	var glass: ScopeOverlay = player.viewmodel._scope
	glass._mat.set_shader_parameter(&"radius", null if left >= 1.0 else 0.46 / maxf(left, 0.2)) # (null: what it is by itself)

func _body(id: String) -> BotController:
	return bodies.get(id)

# ------------------------------------------------------------------ what is seen of it

## Everything the round is made of, life-size, its nose towards -Z. "Spin" is what turns. `trail`: a Mythic one it wears.
func build(weapon_id: String, trail: Dictionary = {}) -> Node3D:
	var make: String = ROUNDS.get(weapon_id, ROUND)[0]
	var hot: Color = WeaponDB.get_spec(weapon_id)["tracer_color"]
	var all := Node3D.new()
	all.name = make.capitalize()
	var spin := Node3D.new()
	spin.name = "Spin"
	all.add_child(spin)
	var half := 0.0
	var mach := 1.0
	match make:
		"bullet":
			half = 0.0238
			spin.add_child(_part(_lathe(BULLET, 48, half), _mat(METAL, {"skin": Color(0.90, 0.68, 0.55), "groove": Color(0.63, 0.45, 0.31),
				"band": Vector2(-0.002, 0.018), "crimp": 0.0145, "foot": half, "hot": hot.lerp(Color(1.0, 0.36, 0.08), 0.6)})))
		"slug":
			half = 0.0159
			spin.add_child(_part(_lathe(SLUG.slice(0, 8), 64, half), _mat(METAL, {"skin": Color(0.72, 0.71, 0.70), "groove": Color(0.30, 0.30, 0.31),
				"band": Vector2(-0.0055, 0.0085), "lands": 12.0, "twist": 42.0})))
			spin.add_child(_part(_lathe(SLUG.slice(7), 64, half), _mat(METAL, {"skin": Color(0.93, 0.79, 0.50), "groove": Color(0.5, 0.4, 0.2),
				"band": Vector2(1.0, 1.0), "foot": half, "heat": 0.0035, "hot": hot.lerp(Color(1.0, 0.36, 0.08), 0.6)})))
		"dart":
			half = 0.0301
			hot = Color(0.42, 0.70, 1.0)
			var steel := _mat(METAL, {"skin": Color(0.62, 0.63, 0.66), "groove": Color(0.2, 0.2, 0.22), "band": Vector2(-0.010, 0.020), "lands": 3.0,
				"twist": 20.0, "foot": half, "hot": hot, "lit": 9.0})
			spin.add_child(_part(_lathe(DART, 40, half), steel))
			spin.add_child(_part(_fins(4, [[0.038, 0.002], [0.051, 0.0095], [0.060, 0.0095], [0.060, 0.002]], half), _solid(Color(0.30, 0.31, 0.34), 0.95, 0.3)))
			spin.add_child(_part(_lathe(PLASMA, 40, half), _mat(FLARE, {"hot": hot, "power": 4.0, "shell": 1.0})))
		"bolt":
			half = 0.2326
			mach = 0.45 # (slower than sound)
			var carbon := _solid(Color(0.035, 0.037, 0.042), 0.35, 0.32)
			spin.add_child(_part(_lathe(SHAFT, 24, half), carbon))
			spin.add_child(_part(_lathe(FERRULE, 24, half), _solid(Color(0.48, 0.49, 0.52), 0.9, 0.34)))
			spin.add_child(_part(_fins(3, [[0.004, 0.0006], [0.038, 0.0165], [0.046, 0.0140], [0.036, 0.0030]], half), _solid(Color(0.50, 0.51, 0.54), 0.85, 0.38)))
			spin.add_child(_part(_fins(3, [[0.366, 0.0042], [0.386, 0.0165], [0.434, 0.0190], [0.444, 0.0042]], half), _solid(Color(0.95, 0.42, 0.10), 0.0, 0.55)))
			spin.add_child(_part(_lathe(NOCK, 20, half), _solid(Color(0.95, 0.42, 0.10), 0.0, 0.4)))
	var shell := _mat(AIR, {"bend": 0.04 * mach, "bright": 0.4 * mach})
	var bow := _part(_lathe(CONE, 48, half + 0.003), shell)
	all.add_child(bow)
	var stern := _part(bow.mesh, shell)
	stern.scale = Vector3(0.55, 0.55, 0.55)
	stern.position.z = half * 1.5
	all.add_child(stern)
	var vapour := _mat(VAPOUR, {"noise": _noise, "thick": 0.6 if make != "bolt" else 0.3, "tint": Color(1.0, 0.95, 0.86) if make != "dart" else Color(0.72, 0.86, 1.0)})
	all.add_child(_part(_lathe(WAKE, 24, -half), vapour))
	all.set_meta("vapour", [vapour])
	all.set_meta("nose", half)
	if not trail.is_empty():
		_adorn(all, trail, half, 2.0 if make == "bolt" else 1.0)
	elif make != "bolt":
		all.add_child(_part(_lathe(TRACER, 24, 0.003 - half), _mat(FLARE, {"hot": hot.lerp(Color(1.0, 0.42, 0.10), 0.0 if make == "dart" else 0.6)})))
	return all

## A Mythic trail in place of the plain air behind a round, whose own flame it takes the colour of: its light all round the
## way, the thread it hangs on, and for some what leaps from it.
func _adorn(all: Node3D, trail: Dictionary, half: float, large: float) -> void:
	var ink: Color = trail["color"]
	var hot: Color = trail["hot"]
	var kind: int = trail["style"]
	var air: ShaderMaterial = all.get_meta("vapour")[0]
	var glow := func(shader: Shader, more: Dictionary) -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader
		for k: String in more:
			m.set_shader_parameter(k, more[k])
		m.set_shader_parameter("ink", ink)
		m.set_shader_parameter("hot", hot)
		all.get_meta("vapour").append(m)
		return m
	var parts: Array[MeshInstance3D] = [_part(_lathe(AURA, 40, 0.0), glow.call(WAKE_SHADER, {"style": kind}))]
	if kind == 1: # nothing gets out of the middle of this one
		air.set_shader_parameter("tint", Color(0.02, 0.0, 0.05))
		air.set_shader_parameter("thick", 1.0)
	else:
		air.set_shader_parameter("tint", ink.lerp(Color.WHITE, 0.45))
		parts.append(_part(_lathe(THREAD, 20, 0.0), _mat(FLARE, {"hot": ink.lerp(hot, 0.5), "core": Vector3(hot.r, hot.g, hot.b), "power": 3.4})))
	if kind == 2 or kind == 3:
		var arcs := _part(_arcs(16), glow.call(ARC_SHADER, {"jag": 0.0 if kind == 2 else 1.0}))
		arcs.custom_aabb = AABB(Vector3(-0.2, -0.2, -0.1), Vector3(0.4, 0.4, 2.3))
		parts.append(arcs)
	parts.append(_part(_lathe(TRACER, 24, 0.003), _mat(FLARE, {"hot": ink.lerp(hot, 0.35), "core": Vector3(hot.r, hot.g, hot.b).lerp(Vector3.ONE, 0.4), "power": 2.2})))
	for p in parts:
		p.material_override.render_priority = 101 # (over the fog, which goes by how far off what is behind it is)
		p.position.z = half
		p.scale = Vector3(large, large, large)
		all.add_child(p)
	all.set_meta("trail", parts)

## Strips along half a ring each; where they are is their shader's to say (mythic_arc).
func _arcs(count: int) -> ArrayMesh:
	const PIECES := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in count:
		st.set_color(Color(fposmod(n * 0.381966, 1.0), (n + 0.5) / count, 0.55 + 0.45 * fposmod(n * 0.618034, 1.0)))
		for i in PIECES:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				st.set_uv(Vector2(corner.x, (i + corner.y) / PIECES))
				st.add_vertex(Vector3.ZERO)
	return st.commit()

func _mat(code: String, values: Dictionary) -> ShaderMaterial:
	if not _shaders.has(code):
		_shaders[code] = Shader.new()
		_shaders[code].code = code
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	for k: String in values:
		m.set_shader_parameter(k, values[k])
	return m

func _solid(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _part(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

## An outline turned about Z. `half`: how far its nose is in front of the middle.
func _lathe(outline: Array, sides: int, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var n := outline.size()
	var long: float = outline[n - 1][0] - outline[0][0]
	for row: Array in outline:
		for j in sides + 1:
			var a := TAU * j / sides
			st.set_uv(Vector2(float(j) / sides, (float(row[0]) - float(outline[0][0])) / long))
			st.add_vertex(Vector3(cos(a) * float(row[1]), sin(a) * float(row[1]), float(row[0]) - half))
	for r in n - 1:
		for j in sides:
			var a := r * (sides + 1) + j
			for i: int in [a, a + sides + 1, a + 1, a + 1, a + sides + 1, a + sides + 2]:
				st.add_index(i)
	st.generate_normals()
	return st.commit()

## Flat blades about Z, each with this outline: [distance from the nose, radius], convex.
func _fins(count: int, outline: Array, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in count:
		var a := TAU * n / count
		st.set_normal(Vector3(-sin(a), cos(a), 0))
		for i in range(1, outline.size() - 1):
			for j: int in [0, i, i + 1]:
				st.add_vertex(Vector3(cos(a) * float(outline[j][1]), sin(a) * float(outline[j][1]), float(outline[j][0]) - half))
	return st.commit()

func _omni(color: Color, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = reach
	l.light_energy = 0.0
	_set.add_child(l)
	return l

## A ring of pressed air that opens across the way of the shot.
func _ring(pos: Vector3, along: Vector3, size: float, sec: float, strength: float) -> void:
	var quad := QuadMesh.new()
	var m := ShaderMaterial.new()
	m.shader = FXManager.RING_SHADER
	var node := _part(quad, m)
	_set.add_child(node)
	_rings.append({"node": node, "at": Transform3D(Basis.looking_at(along, _up(along)), pos), "size": size, "sec": sec, "age": 0.0, "strength": strength})

func _step_air(delta: float) -> void:
	for r: Dictionary in _rings.duplicate():
		r["age"] += delta
		var x: float = r["age"] / r["sec"]
		if x >= 1.0:
			r["node"].queue_free()
			_rings.erase(r)
			continue
		var size: float = maxf(0.02, float(r["size"]) * (1.0 - (1.0 - x) ** 3))
		r["node"].global_transform = (r["at"] as Transform3D).scaled_local(Vector3(size, size, 1.0))
		if not MatchManager.dedicated:
			r["node"].set_instance_shader_parameter(&"strength", (1.0 - x) * float(r["strength"]))
	var on := 1.0 if act != HIT else maxf(0.0, 1.0 - (_u - MUZZLE_SEC - _fly) * 6.0)
	_key.light_energy = 0.14 * on * smoothstep(0.1, 0.6, _u) * float(_out())
	_glow.light_energy = 0.22 * on * (0.0 if _make()[0] == "bolt" else 1.0)

func _tempo(speed: float, flash: float = -1.0) -> void:
	if is_instance_valid(fx) and fx.pools != null:
		for k in fx.pools._sys.size():
			fx.pools._sys[k].speed_scale = flash if flash > 0.0 and k == FXPools.FLASH else speed

## The muzzle, a moment long and seen for most of a second.
func _blast(pos: Vector3, dir: Vector3) -> void:
	_tempo(FX_FLIGHT, FX_FLASH)
	AudioManager.bullet_cam(true)
	_ring(pos + dir * 0.05, dir, 0.9, 0.7, 0.8)
	if fx == null or not FXManager.GUNS.has(shot["weapon_id"]):
		return
	_ring(pos + dir * 0.02, dir, 1.9, 1.1, 0.5)
	_flash(pos, dir)
	fx.pools.burst(FXPools.SPARK, 34, pos, dir, 0.6, 2.0, 11.0, Color(0.62, 0.34, 0.12, 1.0), 0.004, 0.011)
	fx.pools.burst(FXPools.DUST, 5, pos + dir * 0.06, dir, 0.45, 1.0, 5.0, Color(0.72, 0.69, 0.64, 0.20), 0.05, 0.12)

func _flash(pos: Vector3, dir: Vector3) -> void:
	if fx == null or not FXManager.GUNS.has(shot["weapon_id"]):
		return
	var g: Array = FXManager.GUNS[shot["weapon_id"]]
	var size: float = g[2]
	fx.pools.emit(FXPools.FLASH, pos + dir * size * 0.2, Vector3.ZERO, Color(1.0, 0.72, 0.42, 0.8), size * 0.5)
	fx.pools.emit(FXPools.FLASH, pos + dir * size * 0.45, dir * 2.0, Color(1.0, 0.55, 0.24, 0.6), size * 0.36)
	fx.light(pos + dir * 0.3, Color(1.0, 0.8, 0.55), float(g[3]) * 0.8, 6.0, 0.6)

## Past the lens, or let go: the whistle of it, the air it presses aside, and off the ground what lies there.
func _go_by() -> void:
	_by = true
	_burst_u = _u
	var here := _seen(_gone(_u))
	var f := _along(_gone(_u))
	AudioManager.play_2d("bullet_pass", 1.0, 0.0, "Master", 0.62)
	_ring(here, f, 1.3, 0.6, 0.6)
	if fx == null or style != "ground_skim":
		return
	for i in 5:
		_ray.from = here + f * (i - 2) * 0.55
		_ray.to = _ray.from + Vector3(0, -1.9, 0)
		var ground := get_world_3d().direct_space_state.intersect_ray(_ray)
		if not ground.is_empty():
			fx.pools.burst(FXPools.DUST, 4, ground["position"], (Vector3.UP + f * 0.5).normalized(), 0.7, 0.5, 1.8, Color(0.80, 0.76, 0.68, 0.30), 0.06, 0.16)
			fx.pools.burst(FXPools.CHUNK, 3, ground["position"], (Vector3.UP + f * 0.7).normalized(), 0.6, 0.8, 2.4, Color(0.42, 0.39, 0.34), 0.004, 0.012)

func _burst(wall: Dictionary, out: bool) -> void:
	var dir := _dir()
	var pos: Vector3 = wall["exit"] if out else wall["enter"]
	# (straight back, or with the lens right there to the side it is not on: a spark that comes by the glass covers the picture)
	var aside := (pos - camera.global_position).slide(dir).normalized() if WALLS.has(style) else -dir
	if not out:
		AudioManager.play_3d("impact", pos, 2.0, 60.0, 9.0, "Master", 0.62)
	if fx != null:
		if out:
			fx.exit_puff(pos, dir, wall["look"], dir)
			if WALLS.has(style): # (there is a lens there to see it)
				var col: Color = FXManager.LOOKS.get(wall["look"], FXManager.LOOKS["stone"])[1]
				fx.pools.burst(FXPools.CHUNK, 44, pos, dir, 0.8, 1.0, 9.0, col.darkened(0.12), 0.010, 0.065, 0.06)
				fx.pools.burst(FXPools.DUST, 24, pos, dir, 0.9, 0.6, 5.5, Color(col.r, col.g, col.b, 0.55).lightened(0.2), 0.10, 0.34)
				fx.light(pos + dir * 0.25, Color(1.0, 0.78, 0.5), 1.4, 3.0, 0.5)
		else: fx.impact(pos, -dir, wall["look"], aside.bounce(dir), shot["weapon_id"])
		var away := dir if out else (aside - dir).normalized()
		fx.pools.burst(FXPools.DUST, 14, pos + away * 0.05, away, 0.9, 0.6, 3.6, Color(0.94, 0.90, 0.82, 0.6), 0.08, 0.2)
		fx.pools.burst(FXPools.SPARK, 16, pos + away * 0.03, away, 0.8, 2.0, 9.0, Color(0.8, 0.46, 0.18, 1.0), 0.006, 0.016)
	_ring(pos, dir, 0.7, 0.5, 0.7)
	_burst_u = _u

## The holes this very shot made, and the stain behind whom it hit, are not there yet: they come again with it.
func _fill_holes() -> void:
	if not is_instance_valid(fx) or fx._marks == null:
		return
	var eye: Vector3 = shot["from"]
	var end: Vector3 = shot["event"][2][3] if shot.has("event") else shot["to"] # (where it would have stopped with nobody there)
	var dir := eye.direction_to(end)
	for i in fx._mark_count:
		var hole := fx._marks.get_instance_transform(i).origin
		var m := (hole - eye).dot(dir)
		if m > 0.0 and m < eye.distance_to(end) + 0.3 and hole.distance_to(eye + dir * m) < (0.12 if m < float(shot["distance"]) else 0.5):
			fx._marks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), hole))

func _strike() -> void:
	act = HIT
	progress = 1.0
	shot["left"] = 0.0
	AudioManager.bullet_cam(false)
	_tempo(FALL_SPEED.x)
	var to: Vector3 = shot["to"]
	var dir := _dir()
	_ring(to - dir * 0.05, dir, 1.0, 0.55, 0.7)
	_ring(to - dir * 0.03, dir, 0.45, 0.28, 0.9)
	if _make()[0] != "bolt":
		_round.visible = false
	if fx == null:
		return
	fx.pools.emit(FXPools.FLASH, to - dir * 0.08, Vector3.ZERO, Color(1.0, 0.72, 0.42, 0.55), 0.26)
	fx.pools.burst(FXPools.SPARK, 44, to - dir * 0.04, -dir, 1.2, 1.5, 11.0, Color(0.9, 0.55, 0.22, 1.0), 0.010, 0.028)
	fx.pools.burst(FXPools.CHUNK, 9, to - dir * 0.04, -dir, 0.9, 1.5, 5.0, Color(0.13, 0.14, 0.15), 0.008, 0.02)
	fx.pools.burst(FXPools.DUST, 4, to - dir * 0.05, -dir, 0.7, 0.5, 1.8, Color(0.60, 0.57, 0.52, 0.30), 0.08, 0.16)
	fx.light(to - dir * 0.3, Color(1.0, 0.82, 0.58), 1.6, 4.0, 0.16)

## The line of vapour the weapon view draws the whole way at once belongs to a round that is there at once.
func _drop_vapour() -> void:
	for n in get_tree().current_scene.get_children() if get_tree().current_scene != null else []:
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is CylinderMesh and (n as MeshInstance3D).material_override is ShaderMaterial:
			(n as MeshInstance3D).visible = false

# ------------------------------------------------------------------ and out

## Whatever ends the killcam ends here, at any moment and as often as it likes: the player has their own eyes back.
func stop() -> void:
	if act == OFF:
		return
	var was := act
	act = OFF
	set_process(false)
	_rings.clear()
	RenderingServer.camera_attributes_set_dof_blur_quality(ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_bokeh_quality"), ProjectSettings.get_setting("rendering/camera/depth_of_field/depth_of_field_use_jitter"))
	if is_instance_valid(_set):
		_set.free()
	_tempo(1.0)
	AudioManager.bullet_cam(false, true)
	MatchManager.bullet_cam_active = false
	MatchManager.playback_speed_override = -1.0
	MatchManager.playback_hold_t = INF
	if was == EYES or not is_instance_valid(player):
		return
	if player.camera.is_inside_tree():
		player.camera.current = true
	_hands(1.0) # (as after any other killcam: the player's own view takes them down again itself if its player is dead)
