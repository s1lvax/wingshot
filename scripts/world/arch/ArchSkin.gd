class_name ArchSkin
extends RefCounted
## One finish in the state the years left it in: a material and the per-vertex facts that go with it.

var key: String = ""       # material: "layer|under"
var layer: String = ""
var color: Color = Color.WHITE  # linear rgb = paint or pigment, a = wear (how much has come away)
var damp: float = 0.4
var seed: float = 0.0
var dry: float = 0.0       # 1 indoors under a roof: no rain streaks, little moss
