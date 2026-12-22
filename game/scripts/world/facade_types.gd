class_name FacadeTypes
extends RefCounted

enum { KIND, BAY, STOREY, FINISH, WINDOW, PITCH, COVER, PALETTE }

const TYPES := {
	"panel": [1, 3.2, 3.15, 0, 4, 0, 4, "concrete"],
	"tower": [1, 3.5, 3.1, 0, 6, 0, 4, "concrete"],
	"retrofit": [1, 3.3, 3.1, 7, 6, 0, 4, "pastel"],
	"walkup": [1, 2.85, 3.3, 9, 0, 0, 4, "sand"],
	"modernist": [2, 3.7, 3.9, 0, 2, 0, 4, "ivory"],
	"kamienica": [2, 3.05, 4.1, 0, 1, 0, 4, "ochre"],
	"restored": [2, 3.2, 4.0, 0, 9, 0, 4, "pastel"],
	"familok": [1, 2.65, 3.4, 2, 1, 1, 3, "brick"],
	"estate": [1, 4.0, 3.45, 0, 3, 0, 4, "ivory"],
	"kostka": [0, 3.65, 3.6, 5, 2, 0, 4, "sand"],
	"villa": [0, 3.5, 3.6, 0, 6, 2, 3, "pastel"],
	"longhouse": [0, 4.3, 3.9, 0, 3, 1, 1, "ivory"],
	"podlasie": [0, 3.0, 4.5, 6, 8, 1, 1, "wood"],
	"farmhouse": [0, 3.1, 4.2, 2, 4, 1, 3, "brick"],
	"foothills": [0, 3.45, 3.7, 9, 5, 1, 1, "sand"],
	"barn": [6, 4.5, 5.0, 0, 0, 1, 2, "wood"],
	"cowshed": [6, 2.7, 5.0, 2, 2, 1, 2, "sand"],
	"silo": [6, 5.2, 5.0, 8, 0, 5, 1, "metal"],
	"gs": [3, 3.4, 6.0, 5, 0, 1, 2, "sand"],
	"pavilion": [3, 3.9, 5.5, 8, 0, 0, 4, "metal"],
	"grocery": [3, 3.15, 4.6, 0, 0, 0, 4, "pastel"],
	"kiosk": [3, 2.5, 4.5, 8, 0, 0, 1, "ivory"],
	"blaszak": [4, 3.1, 4.0, 8, 0, 5, 1, "metal"],
	"garages": [4, 3.2, 4.0, 2, 0, 0, 4, "brick"],
	"osp": [4, 4.8, 4.5, 0, 0, 0, 4, "ivory"],
	"community": [0, 3.85, 4.5, 4, 4, 1, 3, "pastel"],
	"church": [7, 5.0, 7.0, 2, 0, 1, 3, "brick"],
	"school": [1, 3.0, 3.85, 4, 4, 0, 4, "sand"],
	"station": [7, 3.6, 4.2, 2, 0, 1, 3, "brick"],
	"warehouse": [4, 6.0, 7.0, 1, 0, 0, 4, "concrete"],
	"hall": [4, 5.0, 7.0, 8, 0, 1, 1, "metal"]
}
const PAINT := {
	"concrete": [0xbab5a8,0xaaa79c,0xacaeaa,0xcac5b9],
	"pastel": [0xffdaa1,0xe89c7b,0xabcda3,0xd7e2ca,0xe9c476,0xb7cdd7,0xf6e5cb],
	"sand": [0xc5b69c,0xe6d6b3,0xd2c7af,0xe0d5c9,0xcfcfbb],
	"ivory": [0xf8f8ee,0xeaeae6,0xf9eedc,0xd6d9d9],
	"ochre": [0xae774e,0xc38e6f,0xc9a868,0x9ca595,0xbbac97,0xaa846a],
	"brick": [0xae533b,0x914936,0x994531,0xb6654b,0x874737],
	"wood": [0x597c81,0x805a42,0x709690,0x677e58,0xb48149,0x845447],
	"metal": [0x999c99,0xb7c0c6,0xd9d3c9,0x6a7e89]
}
const SPECIAL := {
	"fire_station": "osp", "firestation": "osp", "community_centre": "community",
	"train_station": "station", "fuel": "kiosk", "garage": "garages",
	"apartments": "estate", "place_of_worship": "church", "supermarket": "pavilion"
}

static func paint(palette: String, seed_v: int) -> Color:
	var colors: Array = PAINT[palette]
	return Color.hex((int(colors[absi(seed_v) % colors.size()]) << 8) | 255)


static func options(kind: String, b: Dictionary, span: float, width: float, height: float, rural: bool) -> Array:
	var tag := str(b.get("lk", kind))
	var place := str(b.get("place", b.get("st", ""))).to_lower()
	var village := rural or place in ["vil","village","rural"]
	var region := str(b.get("region", b.get("region_key", ""))).to_lower()
	var rich := int(b.get("wt", 2)) >= 3
	if SPECIAL.has(tag):
		return [SPECIAL[tag]]
	if tag != kind and TYPES.has(tag):
		return [tag]
	if place == "rynek" and kind != "landmark":
		return ["restored","kamienica"]
	match kind:
		"landmark":
			return ["landmark"]
		"blok", "residential":
			if height > 20.0:
				return ["tower","retrofit","estate"] if rich else ["tower","retrofit"]
			if span > 36.0:
				return ["panel","retrofit","estate","panel"]
			if region.contains("slask") or region.contains("śląsk") or region.contains("siles"):
				return ["familok","familok","walkup"]
			return ["estate","walkup","estate"] if rich else ["walkup","panel","familok","retrofit","estate"]
		"kamienica":
			if width < 10.0 or height < 10.0:
				return ["kamienica","restored","familok"]
			return ["restored","modernist","restored","kamienica"] if rich else ["kamienica","restored","modernist","kamienica"]
		"house", "farm":
			if kind == "farm" and span > width * 2.0 and not b.has("door"):
				return ["cowshed","farmhouse","barn","silo"]
			if region.contains("podlas"):
				return ["podlasie","podlasie","farmhouse","kostka"]
			if region.contains("karpat") or region.contains("tatr") or region.contains("mountain"):
				return ["foothills","villa","foothills"]
			if region.contains("west") or region.contains("wielkopol") or region.contains("lubus"):
				return ["farmhouse","kostka","farmhouse","villa"]
			if rich:
				return ["villa","longhouse","kostka","villa"]
			if village or kind == "farm":
				return ["podlasie","farmhouse","kostka","foothills","villa"]
			return ["kostka","villa","longhouse","kostka","villa","farmhouse"]
		"barn":
			return ["barn","cowshed","silo"] if span > 8.0 else ["barn","blaszak"]
		"shop", "retail":
			if span < 11.0:
				return ["kiosk","grocery","gs"]
			if village:
				return ["gs","grocery","pavilion"]
			return ["pavilion","grocery","pavilion","gs"]
		"hall","industrial":
			if width < 7.5 or height < 3.8:
				return ["garages","blaszak"]
			return ["hall","warehouse","silo"] if village else ["hall","warehouse"]
	return [kind] if TYPES.has(kind) else ["panel","walkup"]


static func choose(kind: String, b: Dictionary, span: float, width: float, height: float, seed_v: int, rural: bool, avoid: String) -> String:
	var picks := options(kind, b, span, width, height, rural)
	var start := absi(hash(seed_v)) % picks.size()
	for i in picks.size():
		var pick: String = picks[(start + i) % picks.size()]
		if pick != avoid:
			return pick
	return picks[start]


static func district(blds: Array, rects: Array[Rect2], origin: Vector2) -> Array[Dictionary]:
	var order: Array[int] = []
	var result: Array[Dictionary] = []
	var rural := true
	for i in blds.size():
		var b: Dictionary = blds[i]
		rural = rural and not str(b.get("k","")) in ["kamienica","shop"] and (b.get("k") != "blok" or float(b.h) < 15.0)
		order.append(i)
		result.append({})
	order.sort_custom(func(i: int, j: int) -> bool: return rects[i].get_center() < rects[j].get_center())
	var grid := {}
	for i in order:
		var b: Dictionary = blds[i]
		var kind := str(b.get("k", b.get("kind", "house")))
		var pos := rects[i].get_center()
		var cell := Vector2i((pos / 48.0).floor())
		var best := 48.0 * 48.0
		var avoid := ""
		for x in range(-1, 2):
			for z in range(-1, 2):
				for j: int in grid.get(cell + Vector2i(x,z), []):
					if blds[j].get("k") != kind:
						continue
					var d := rects[j].get_center().distance_squared_to(pos)
					if d < best:
						best = d
						avoid = result[j].type
		var ring: Array = b.get("r", [pos.x, pos.y])
		var seed_v := absi(hash(int(b.get("hs", int(float(ring[0]) * 13.0) * 31 + int(float(ring[1]) * 7.0)))))
		var size := rects[i].size
		var type := choose(kind, b, maxf(size.x,size.y), minf(size.x,size.y), float(b.h), seed_v, rural and blds.size() <= 6, avoid)
		result[i] = {"type":type, "seed":seed_v}
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(i)
	return result
