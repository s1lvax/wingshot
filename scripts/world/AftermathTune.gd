extends RefCounted
## Everything worth turning in how Aftermath looks: colours, light strengths and wear. Where things stand and how they
## are built stays in DressAftermath. A colour above 1 glows. Energies are light_energy, reaches are metres.

# --- sky, sun, haze and grade ----------------------------------------------------------------------------------
# Read by Atmosphere; what each one does is written there. A cold, overcast day after a fire. `low` has neither the
# glow nor the fog volumes, so the cold has to come from the sun, the fill and the grade. Players must stand out from
# what is behind them, so check the plaza, the foot of the escalator and the platform again after a change.
const LOOK := {
	"sun_bearing": 222.0, "sun_elevation": 38.0, "sun_color": Color(0.86, 0.92, 1.0), "sun_energy": 3.1,
	"sun_angle": 0.8, "sun_disc": 0.8, "sun_glow": 0.35,
	"zenith": Color(0.33, 0.40, 0.47), "horizon": Color(0.62, 0.67, 0.71), "haze": Color(0.66, 0.71, 0.75),
	"ground": Color(0.21, 0.23, 0.24), "haze_height": 0.18, "sky_energy": 1.06,
	"cloud_cover": 0.72, "cloud_lit": Color(0.80, 0.84, 0.88), "cloud_dark": Color(0.46, 0.50, 0.55),
	"ridges": 1.0, "ridge_color": Color(0.24, 0.29, 0.32),
	"ambient": 0.86, "bounce": 1.32, "fill": Color(0.74, 0.83, 0.92), "fog_color": Color(0.62, 0.68, 0.73), "fog_density": 0.0040, "fog_sun": 0.12,
	"vol_density": 0.0020, "vol_albedo": Color(0.82, 0.88, 0.93), "vol_sun": 0.32, # (six and five times as thick in the station: more hides the players)
	"exposure": 1.12, "white": 5.5, "glow": 0.30,
	"grade": {"contrast": 1.10, "saturation": 0.94, "greens": -0.38, "shadow_tint": Color(0.36, 0.49, 0.60),
		"highlight_tint": Color(0.94, 0.98, 1.0), "tint_amount": 0.34, "vignette": 0.22},
	"dust": Color(0.82, 0.87, 0.92), "birds": 12, "wetness": 0.42,
}
const FAR_ROOF := Color(0.30, 0.225, 0.20)        # the dead town past the map
const FAR_GROUND := Color(0.24, 0.25, 0.23)
const FAR_SCRUB := Color(0.145, 0.17, 0.135)

# --- paint used all over the map -------------------------------------------------------------------------------
const OCHRE := Color("#efa83a")
const IVORY := Color("#fff0c8")
const TEAL := Color("#17777a")
const ENAMEL := Color("#24525e")
const RUST := Color("#9d502f")
const IRON := Color("#394346")
const GLASS := Color("#142b31")
const ASH := Color("#beb29b")
const LAMP := Color(5.0, 2.25, 0.62)              # the warm bars at the ends of the wall runs

# --- writing. The route words are white in the sheet, the notices have their own colours: these dull or tint them ----
const LETTERS := IVORY
const NOTICE := Color(0.80, 0.81, 0.82)
const NOTICE_SHEET := Color("#5a4a40")            # the metal under a notice that is bolted to a house
const BOARD_RUST := Color(0.7, 0.66, 0.6, 0.64)   # what has run down over the boards: the last number is how strong
const SIGN_CLEAR := 1.2                           # metres in front of a route sign that are kept free of plants

# --- wear above ground. The trims of the wall runs stay bright: they show where one can run --------------------
# Soot and damp in the paving itself, by the start of the floor's name. Multiplies, so white leaves it as it is.
const FLOOR_TINT := {"a_roof_": Color(0.50, 0.53, 0.56), "overpass_": Color(0.56, 0.59, 0.62), "north_retaining": Color(0.80, 0.84, 0.88),
	"plaza_": Color(0.84, 0.88, 0.92), "street_": Color(0.84, 0.88, 0.93), "garage_": Color(0.64, 0.67, 0.70)}
const GARAGE_WALL := Color(0.62, 0.65, 0.68)      # the same for the garage's own walls and piers
const OCHRE_WORN := Color("#a8823f")              # bays, bands and parapets of the parking level
const LINE_FADE := Vector2(0.52, 0.95)            # brightness of the worst and of the best kept piece of a line
const LINE_LOST := 0.17                           # share of the pieces that are gone
const STAIN := Color(1.0, 0.98, 0.95, 0.9)        # damp, oil and soot: the last number is how strong
const ASH_DRIFT := Color(0.44, 0.44, 0.43, 0.66)  # on the dark ground of the streets; pale floors get soot instead
const SOOT := Color(0.075, 0.075, 0.08, 0.92)
const CREEPER := Color(0.50, 0.74, 0.80)          # takes the red out of the creeper on the houses
const DEBRIS := Color("#8d877c")                  # stone off the vault, on the escalator
const DEBRIS_STEEL := Color("#77746c")
const DEBRIS_RUST := Color("#7a5038")
const ESCALATOR_RUST := 0.22                      # on its risers and middle rail: from 0.4 up they look like black shards

# --- the empty block across the ravine --------------------------------------------------------------------------
const SHELL := Color("#8b8780")                   # its frame
const SHELL_BRICK := Color("#77665b")             # what is left of its walls
const SHELL_DARK := Color("#1d1a18")              # its rooms
const SHELL_SOOT := Color(1.0, 1.0, 1.0, 0.95)

# --- A rooftop and the garage: light ---------------------------------------------------------------------------
const WORK_LAMP_SITES: Array[String] = ["A"]      # bomb sites with work lamps on tripods: none on the platform
const WORK_LAMP := Color(1.0, 0.80, 0.56)
const WORK_LAMP_ENERGY := 9.0                     # the beam
const WORK_LAMP_LENS := 6.0                       # the glass one looks into
const WORK_LAMP_SPILL := 1.3                      # the ground round the tripod
const GARAGE_TUBE := Color(1.4, 1.9, 2.0)
const GARAGE_LIGHT := Color("#bbd3e0")
const GARAGE_REACH := 8.2
const GARAGE_ENERGY := 2.8

# --- metro: light ----------------------------------------------------------------------------------------------
const TUBE_GLASS := Color(1.7, 2.1, 2.0)
const TUBE_GLASS_DEAD := Color("#6f7674")
const TUBE_LIGHT := Color("#c9ddd6")
const TUBE_REACH := 7.8
# Every ceiling tube by its x and z; 0 is a dead one. Players must stand out from what is behind them, so check the
# foot of the escalator, the platform and both sides of the train again after a change.
const TUBE_ENERGY := {
	Vector2(12.4, 27): 2.6, Vector2(12.4, 32): 4.6,                              # west; the second is over the foot of the escalator
	Vector2(20.7, 20.8): 0.0, Vector2(20.7, 27): 3.0, Vector2(20.7, 32): 0.0,    # over the site
	Vector2(29.8, 20.8): 2.2, Vector2(29.8, 27): 2.7, Vector2(29.8, 32): 2.2,    # along the train
	Vector2(24.4, 13.2): 2.2, Vector2(14.5, 12): 0.0,                            # north
	Vector2(39.8, 21): 5.0,                                                      # the passage behind the train
}
const FILL_LIGHT := Color("#b3c9d6")              # daylight falling in through the broken roof
const FILL_REACH := 7.3
const FILL_ENERGY := {Vector3(29, -2.6, 17.8): 1.5, Vector3(14, -2.2, 16.9): 2.5, Vector3(20.8, -2.4, 12): 2.5}

# --- metro: tiles. wear = how much of the face is gone, damp = how far the wet has climbed, dry = kept from the rain
const PLATFORM_TINT := Color(0.82, 0.888, 1.0)
const PLATFORM := {"wear": 0.34, "damp": 0.70, "dry": 0.65, "under": "rubble"}
const PLATFORM_DIRT := Color(1.0, 0.97, 0.92, 1.0)  # drifts of dirt: the last number is how strong
const AZULEJO := Color("#35537d")
const AZULEJO_FADE := 0.35
const AZULEJO_WEAR := Vector2(0.55, 0.67)         # from the best kept wall to the worst
const AZULEJO_WET := {"damp": 0.65, "dry": 0.5}

# --- metro: the burnt train ------------------------------------------------------------------------------------
const TRAIN_STEEL := Color("#6b6259")             # corrugated panels under the windows
const TRAIN_ROOF := Color("#5d554d")
const TRAIN_RUST := Color(1.0, 0.96, 0.92)        # doors, window band and ends: tints the rust picture, which is about #6a3d2c
const TRAIN_ASH := Color("#7d766d")               # where the steel burnt pale
const TRAIN_PATCH := Color("#6a3d2c")             # rust breaking out on the panels and the roof
const TRAIN_SOOT := Color("#171514")
const TRAIN_VOID := Color("#101315")              # behind every opening
const TRAIN_SHARD := Color("#4b5450")             # glass left in the window frames
const TRAIN_LAMP_DEAD := Color("#23282a")
const BALLAST := Color("#5f5b55")                 # stones along the track, black with soot

# --- loading: where MapBuilder.draw_ahead() draws the map from once, and what it looks at ------------------------
# Between them these four show every material on the map: both spawns, the square and the overpass.
const WARM_VIEWS: Array[Array] = [
	[Vector3(-28, 1.62, 33.5), Vector3(-37, 2, 20)], [Vector3(33, 1.62, -0.6), Vector3(22, 1.6, 5)],
	[Vector3(6.88, 1.62, 9.33), Vector3(-2.17, 1.9, -0.6)], [Vector3(-8.6, 5.42, -21.4), Vector3(6, 4.2, -26.2)],
]
