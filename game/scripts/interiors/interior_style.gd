class_name InteriorStyle
extends RefCounted

const IDS: Array[String] = ["prl", "nineties", "budget", "modern", "village", "student", "elderly"]
const P := InteriorMesh.Pat

const STYLES := {
	"prl": {
		"wall": [Color(0.79, 0.66, 0.44), Color(0.66, 0.69, 0.5), Color(0.74, 0.58, 0.45)], "wall_pat": P.GEO,
		"floor": Color(0.55, 0.36, 0.19), "floor_pat": P.HERRING, "kit_floor": Color(0.66, 0.5, 0.36), "kit_pat": P.LINO,
		"wood": Color(0.42, 0.22, 0.11), "fabric": [Color(0.55, 0.14, 0.12), Color(0.34, 0.36, 0.16), Color(0.52, 0.3, 0.12)],
		"rug": Color(0.52, 0.1, 0.1), "curtain": Color(0.62, 0.36, 0.14), "front": Color(0.82, 0.77, 0.62),
		"storage": "wallunit", "tv": "crt", "seat": "wersalka", "panel": 0.0, "heat": "radiator",
		"clutter": ["crystal_glass", "crystal_bowl", "vase", "doily", "radio_set", "newspaper", "ashtray", "photo_frames", "jar", "book_stack"],
	},
	"nineties": {
		"wall": [Color(0.78, 0.6, 0.55), Color(0.56, 0.67, 0.7), Color(0.7, 0.68, 0.46)], "wall_pat": P.STRIPE,
		"floor": Color(0.5, 0.38, 0.28), "floor_pat": P.PLANK, "kit_floor": Color(0.7, 0.66, 0.6), "kit_pat": P.TILE,
		"wood": Color(0.25, 0.16, 0.14), "fabric": [Color(0.16, 0.36, 0.38), Color(0.4, 0.17, 0.35), Color(0.2, 0.22, 0.42)],
		"rug": Color(0.16, 0.3, 0.36), "curtain": Color(0.45, 0.16, 0.2), "front": Color(0.62, 0.42, 0.24),
		"storage": "wallunit", "tv": "crt", "seat": "sofa", "panel": 0.45, "heat": "radiator",
		"clutter": ["magazine", "remote", "game_pad", "can", "candle", "cactus", "photo_frames", "mug", "phone", "globe"],
	},
	"budget": {
		"wall": [Color(0.8, 0.77, 0.67), Color(0.7, 0.74, 0.68), Color(0.82, 0.72, 0.6)], "wall_pat": P.PLAIN,
		"floor": Color(0.68, 0.52, 0.33), "floor_pat": P.PLANK, "kit_floor": Color(0.72, 0.7, 0.65), "kit_pat": P.TILE,
		"wood": Color(0.72, 0.55, 0.34), "fabric": [Color(0.32, 0.34, 0.38), Color(0.24, 0.38, 0.52), Color(0.56, 0.46, 0.34)],
		"rug": Color(0.3, 0.34, 0.42), "curtain": Color(0.3, 0.42, 0.5), "front": Color(0.86, 0.86, 0.83),
		"storage": "bookshelf", "tv": "flat", "seat": "sofa", "panel": 0.0, "heat": "radiator",
		"clutter": ["mug", "laptop", "phone", "remote", "bottle", "flower_pot", "book_stack", "fruit_bowl", "paper_stack", "can"],
	},
	"modern": {
		"wall": [Color(0.82, 0.8, 0.75), Color(0.42, 0.5, 0.5), Color(0.76, 0.7, 0.62)], "wall_pat": P.PLAIN,
		"floor": Color(0.42, 0.29, 0.18), "floor_pat": P.HERRING, "kit_floor": Color(0.5, 0.5, 0.5), "kit_pat": P.TERRAZZO,
		"wood": Color(0.56, 0.4, 0.25), "fabric": [Color(0.14, 0.3, 0.3), Color(0.62, 0.42, 0.14), Color(0.22, 0.23, 0.26)],
		"rug": Color(0.7, 0.66, 0.56), "curtain": Color(0.16, 0.25, 0.28), "front": Color(0.22, 0.3, 0.3),
		"storage": "bookshelf", "tv": "flat", "seat": "sofa", "panel": 0.0, "heat": "radiator",
		"clutter": ["vase", "book_single", "laptop", "fern", "candle", "fruit_bowl", "magazine", "globe", "glass", "bottle"],
	},
	"village": {
		"wall": [Color(0.7, 0.76, 0.66), Color(0.83, 0.74, 0.54), Color(0.64, 0.7, 0.78)], "wall_pat": P.FLOWER,
		"floor": Color(0.52, 0.3, 0.14), "floor_pat": P.PLANK, "kit_floor": Color(0.66, 0.36, 0.22), "kit_pat": P.TILE,
		"wood": Color(0.5, 0.3, 0.14), "fabric": [Color(0.62, 0.12, 0.1), Color(0.18, 0.3, 0.18), Color(0.2, 0.24, 0.45)],
		"rug": Color(0.6, 0.14, 0.1), "curtain": Color(0.66, 0.12, 0.12), "front": Color(0.36, 0.52, 0.46),
		"storage": "bookshelf", "tv": "crt", "seat": "wersalka", "panel": 0.0, "heat": "tiled_stove",
		"clutter": ["jar", "bread", "pot", "candle", "crystal_glass", "flower_pot", "basket", "knitting", "doily", "plate_stack"],
	},
	"student": {
		"wall": [Color(0.76, 0.76, 0.72), Color(0.68, 0.72, 0.56), Color(0.8, 0.66, 0.4)], "wall_pat": P.PLAIN,
		"floor": Color(0.46, 0.4, 0.3), "floor_pat": P.LINO, "kit_floor": Color(0.62, 0.6, 0.5), "kit_pat": P.LINO,
		"wood": Color(0.66, 0.5, 0.3), "fabric": [Color(0.66, 0.24, 0.1), Color(0.18, 0.44, 0.32), Color(0.28, 0.2, 0.5)],
		"rug": Color(0.24, 0.24, 0.28), "curtain": Color(0.55, 0.5, 0.16), "front": Color(0.7, 0.62, 0.42),
		"storage": "bookshelf", "tv": "flat", "seat": "wersalka", "panel": 0.0, "heat": "radiator",
		"clutter": ["pizza_box", "can", "beer_bottle", "paper_stack", "laptop", "game_pad", "mug", "book_stack", "backpack", "phone"],
	},
	"elderly": {
		"wall": [Color(0.8, 0.68, 0.58), Color(0.66, 0.72, 0.64), Color(0.78, 0.72, 0.52)], "wall_pat": P.FLOWER,
		"floor": Color(0.46, 0.27, 0.14), "floor_pat": P.HERRING, "kit_floor": Color(0.68, 0.58, 0.46), "kit_pat": P.LINO,
		"wood": Color(0.34, 0.18, 0.09), "fabric": [Color(0.42, 0.14, 0.18), Color(0.26, 0.32, 0.22), Color(0.46, 0.34, 0.2)],
		"rug": Color(0.4, 0.08, 0.12), "curtain": Color(0.3, 0.3, 0.16), "front": Color(0.56, 0.38, 0.22),
		"storage": "wallunit", "tv": "crt", "seat": "wersalka", "panel": 0.45, "heat": "radiator",
		"clutter": ["knitting", "doily", "crystal_bowl", "photo_frames", "flower_pot", "fern", "newspaper", "radio_set", "candle", "kettle"],
	},
}


static func get_style(id: String) -> Dictionary:
	return STYLES.get(id, STYLES["budget"])


static func pick(hs: int, building_kind: String, salt := 0) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hs * 92821 + salt * 6151 + 17
	rng.randi()
	var pool: Array[String] = IDS
	match building_kind:
		"farm":
			pool = ["village", "village", "village", "elderly", "prl", "nineties"]
		"house":
			pool = ["village", "prl", "nineties", "budget", "modern", "elderly"]
		"kamienica":
			pool = ["modern", "student", "elderly", "prl", "budget"]
		"blok":
			pool = ["prl", "nineties", "budget", "modern", "student", "elderly"]
	return pool[rng.randi() % pool.size()]
