class_name TrafficMix
extends RefCounted

enum { CITY, TOWN, VILLAGE, RURAL, WILD }

const GRID := 256.0

const GROUPS := {
	"relic": {"brzdac": 3.0, "bis": 2.0, "mewa": 2.0, "bosto": 1.5, "garbuska": 2.0, "stolica": 1.5, "vistula": 1.5,
		"kant": 3.0, "kant_k": 2.0, "jamnik": 0.3},
	"aged": {"borewicz": 2.0, "mazur": 2.0, "mazur_s": 2.0, "mazur_k": 2.0, "piatka": 3.0, "beskid": 1.5},
	"common": {"szostka": 2.0, "mis": 2.0, "kropla": 2.0, "plus": 1.5, "fala": 2.0, "fala_s": 1.5, "bursztyn": 2.0,
		"polo": 2.0, "tik": 2.0, "lipa": 1.5, "kropka": 2.0, "szosa": 1.0, "zajac": 1.0, "wektor": 1.5, "sport": 0.2,
		"stratos": 0.2},
	"modern": {"morawa": 3.0, "klin": 3.0, "smuga": 2.0, "perla": 2.5, "szlak": 2.0, "szlak_s": 1.5, "iskra": 2.5, "zuk_a": 1.0},
	"premium": {"trakt": 3.0, "szlak_x": 3.0, "morawa_rs": 2.0, "luk": 2.0, "bawaria": 2.0, "grot": 0.5, "zar": 0.3,
		"zar_am": 0.3, "stolica_gt": 0.4},
	"field": {"tarpan": 2.0, "puszcza": 2.0, "odra": 0.5, "step": 1.0},
	"tractor": {"tractor_old": 2.0, "tractor_big": 1.0},
	"pickup": {"pickup": 3.0, "flatbed": 1.0},
	"delivery": {"van_small": 6.0, "van": 3.0, "high_van": 2.0},
	"freight": {"box_truck": 3.0, "curtain": 3.0, "tanker": 1.0},
	"site": {"timber": 2.0, "tipper": 1.0},
	"service": {"garbage": 1.0, "recovery": 1.0, "minibus": 2.0, "camper": 1.0},
	"taxi": {"@taxi": 1.0},
	"police": {"@police": 1.0},
	"ambulance": {"@ambulance": 1.0},
	"school": {"@school": 1.0},
	"brigade": {"fire_truck": 1.0},
	"bicycle": {"bicycle": 1.0},
	"moped": {"scooter": 1.0},
	"sportbike": {"moto_sport": 1.0},
	"oldbike": {"moto_old": 1.0, "junak": 1.0},
}

const SHARES := {
	CITY: {"relic": 1.5, "aged": 4.0, "common": 24.0, "modern": 28.0, "premium": 12.0, "field": 0.3, "pickup": 0.8,
		"delivery": 11.0, "freight": 2.0, "service": 3.0, "taxi": 9.0, "police": 2.5, "ambulance": 0.8, "school": 2.0,
		"brigade": 0.3, "bicycle": 3.0, "moped": 3.0, "sportbike": 1.5, "oldbike": 0.2},
	TOWN: {"relic": 6.0, "aged": 14.0, "common": 30.0, "modern": 18.0, "premium": 4.0, "field": 2.0, "tractor": 0.6,
		"pickup": 4.0, "delivery": 10.0, "freight": 3.0, "site": 1.0, "service": 3.0, "taxi": 3.0, "police": 2.0,
		"ambulance": 0.6, "school": 1.0, "brigade": 0.2, "bicycle": 4.0, "moped": 2.0, "sportbike": 1.0, "oldbike": 1.0},
	VILLAGE: {"relic": 18.0, "aged": 20.0, "common": 14.0, "modern": 3.0, "premium": 0.2, "field": 9.0, "tractor": 12.0,
		"pickup": 8.0, "delivery": 4.0, "freight": 0.4, "site": 1.0, "service": 0.6, "police": 0.8, "ambulance": 0.3,
		"bicycle": 11.0, "moped": 6.0, "sportbike": 0.6, "oldbike": 4.0},
	RURAL: {"relic": 3.0, "aged": 8.0, "common": 20.0, "modern": 22.0, "premium": 6.0, "field": 2.0, "tractor": 0.8,
		"pickup": 3.0, "delivery": 10.0, "freight": 18.0, "site": 4.0, "service": 3.0, "police": 1.5,
		"ambulance": 0.4, "bicycle": 0.5, "sportbike": 3.0, "oldbike": 0.5},
	WILD: {"relic": 36.0, "aged": 18.0, "common": 7.0, "modern": 1.0, "premium": 0.1, "field": 14.0, "tractor": 15.0,
		"pickup": 10.0, "delivery": 2.0, "site": 9.0, "police": 0.3, "bicycle": 4.0, "moped": 4.0, "oldbike": 5.0},
}

const PARKED_SHARES := {
	CITY: {"relic": 2.0, "aged": 5.0, "common": 30.0, "modern": 32.0, "premium": 14.0, "field": 0.3, "pickup": 0.8,
		"delivery": 9.0, "taxi": 3.0, "police": 1.0, "school": 1.0, "oldbike": 0.2},
	TOWN: {"relic": 8.0, "aged": 17.0, "common": 36.0, "modern": 20.0, "premium": 4.0, "field": 2.0, "pickup": 4.0,
		"delivery": 9.0, "taxi": 1.5, "police": 0.8, "oldbike": 0.5},
	VILLAGE: {"relic": 24.0, "aged": 24.0, "common": 17.0, "modern": 3.0, "premium": 0.2, "field": 10.0, "tractor": 10.0,
		"pickup": 9.0, "delivery": 4.0, "oldbike": 1.0},
	RURAL: {"relic": 10.0, "aged": 16.0, "common": 26.0, "modern": 18.0, "premium": 4.0, "field": 6.0, "tractor": 4.0,
		"pickup": 7.0, "delivery": 9.0, "oldbike": 0.5},
	WILD: {"relic": 34.0, "aged": 20.0, "common": 6.0, "modern": 0.6, "field": 16.0, "tractor": 14.0, "pickup": 10.0,
		"delivery": 1.0, "oldbike": 2.0},
}

static var TABLES := _build(SHARES)
static var PARKED := _build(PARKED_SHARES)

const TAXI_MODELS := [["morawa", 45.0], ["szlak", 30.0], ["klin", 20.0], ["wektor", 5.0]]
const TAXI_SCHEMES := ["taxi_w", "taxi_y", "taxi_k"]
const POLICE_MODELS := ["morawa", "szlak", "trakt", "van_small", "iskra"]

var r_village := 80.0

var _centers: Array = []
var _villages: Dictionary = {}


static func _build(shares: Dictionary) -> Dictionary:
	var out := {}
	for area: int in shares:
		var table := {}
		for group: String in shares[area]:
			var members: Dictionary = GROUPS[group]
			var total := 0.0
			for key: String in members:
				total += float(members[key])
			for key: String in members:
				table[key] = float(shares[area][group]) * float(members[key]) / total
		out[area] = table
	return out


func setup(region: Dictionary) -> void:
	_centers.clear()
	_villages.clear()
	for c in region.get("centers", []):
		_centers.append({
			"name": String(c["name"]), "city": String(c["kind"]) == "city",
			"pos": Vector2(c["pos"][0], c["pos"][1]), "core": float(c["core"]),
		})
	var pts: Array = []
	var hamlet: Array = []
	for pl in region.get("places", []):
		var t := String(pl["type"])
		if t != "village" and t != "hamlet":
			continue
		pts.append(Vector2(pl["pos"][0], pl["pos"][1]))
		hamlet.append(t == "hamlet")
	var nn := []
	for i in pts.size():
		var best := INF
		for j in pts.size():
			if i != j:
				best = minf(best, (pts[i] as Vector2).distance_squared_to(pts[j]))
		if best < INF:
			nn.append(sqrt(best))
	if not nn.is_empty():
		nn.sort()
		r_village = clampf(0.45 * float(nn[nn.size() / 2]), 60.0, 140.0)
	for i in pts.size():
		var p: Vector2 = pts[i]
		var key := Vector2i(floori(p.x / GRID), floori(p.y / GRID))
		if not _villages.has(key):
			_villages[key] = []
		_villages[key].append([p, r_village * (0.7 if hamlet[i] else 1.0)])


func _reach(c: Dictionary) -> float:
	var core: float = c["core"]
	if c["city"]:
		return core * 1.6
	return maxf(core * 1.9, core + 100.0)


func glow_at(p: Vector2) -> float:
	var g := 0.0
	for c in _centers:
		var t := (c["pos"] as Vector2).distance_to(p) / _reach(c)
		g = maxf(g, (1.0 if c["city"] else 0.78) * (1.0 - smoothstep(0.55, 1.35, t)))
	if g >= 0.99:
		return g
	var cx := floori(p.x / GRID)
	var cz := floori(p.y / GRID)
	for ix in range(cx - 1, cx + 2):
		for iz in range(cz - 1, cz + 2):
			for v in _villages.get(Vector2i(ix, iz), []):
				var t := (v[0] as Vector2).distance_to(p) / float(v[1])
				g = maxf(g, 0.3 * (1.0 - smoothstep(0.6, 1.5, t)))
	return g


func town_at(p: Vector2) -> String:
	var best := ""
	var best_t := INF
	for c in _centers:
		var t := (c["pos"] as Vector2).distance_to(p) / _reach(c)
		if t < 1.0 and t < best_t:
			best_t = t
			best = c["name"]
	return best


func area_at(p: Vector2) -> int:
	var town := false
	for c in _centers:
		var d := (c["pos"] as Vector2).distance_to(p)
		if c["city"]:
			if d < _reach(c):
				return CITY
		elif d < _reach(c):
			town = true
	if town:
		return TOWN
	var cx := floori(p.x / GRID)
	var cz := floori(p.y / GRID)
	for ix in range(cx - 1, cx + 2):
		for iz in range(cz - 1, cz + 2):
			for v in _villages.get(Vector2i(ix, iz), []):
				if (v[0] as Vector2).distance_to(p) < float(v[1]):
					return VILLAGE
	return RURAL


func near_village(p: Vector2, stretch: float) -> bool:
	var cx := floori(p.x / GRID)
	var cz := floori(p.y / GRID)
	for ix in range(cx - 1, cx + 2):
		for iz in range(cz - 1, cz + 2):
			for v in _villages.get(Vector2i(ix, iz), []):
				if (v[0] as Vector2).distance_to(p) < float(v[1]) * stretch:
					return true
	return false


func pedestrian_density(p: Vector2) -> float:
	var area := area_at(p)
	var proximity := 1.0
	if area == CITY or area == TOWN:
		for c: Dictionary in _centers:
			if bool(c["city"]) == (area == CITY):
				proximity = minf(proximity, (c["pos"] as Vector2).distance_to(p) / _reach(c))
		return lerpf(2.4, 0.65, proximity) if area == CITY else lerpf(1.5, 0.35, proximity)
	if area == VILLAGE:
		var cell := Vector2i(floori(p.x / GRID), floori(p.y / GRID))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for v: Array in _villages.get(cell + Vector2i(dx, dz), []):
					proximity = minf(proximity, (v[0] as Vector2).distance_to(p) / float(v[1]))
		return lerpf(0.35, 0.12, proximity)
	return 0.0

func _spec_of(key: String) -> Dictionary:
	if key == "@ambulance":
		return VehicleModels.spec("van")
	if key.begins_with("@"):
		return VehicleModels.spec("morawa")
	return VehicleModels.spec(key)


func _weight(key: String, w: float, area: int, cls: String, lane_w: float, night: float, riders_ok: bool) -> float:
	var sp := _spec_of(key)
	var ln: float = sp["L"]
	var cat: String = sp["cat"]
	if sp["two_wheel"] and not riders_ok:
		return 0.0
	var fast := cls == "motorway" or cls == "trunk" or cls == "trunk_link"
	if key == "shuttle" and (fast or cls == "residential" or lane_w < 3.0):
		return 0.0
	if (cat == "truck" or key == "high_van") and cls in ["primary", "secondary", "trunk", "motorway"]:
		w *= 1.4
	if fast and (key == "bicycle" or key == "scooter" or cat == "tractor"):
		return 0.0
	var small := cls == "residential" or cls == "unclassified"
	if small and ln >= 9.0 and not (area == WILD and cls == "unclassified"):
		return 0.0
	if lane_w < 3.0 and ln >= 7.5:
		return 0.0
	if key == "bicycle":
		if small:
			w *= 1.5
		elif cls == "primary" or cls == "secondary":
			w *= 0.4
	if key == "bicycle" or key == "scooter" or cat == "tractor":
		w *= 1.0 - 0.7 * night
	if cat == "truck":
		w *= 1.0 - 0.3 * night
	if key == "@taxi" and area == CITY:
		w *= 1.0 + 0.6 * night
	if key == "@police":
		w *= 1.0 + 0.2 * night
	return w


func pick(area: int, cls: String, lane_w: float, night: float, riders_ok: bool, rng: RandomNumberGenerator, town := "") -> Dictionary:
	var table: Dictionary = TABLES[area]
	var keys: Array = []
	var ws: Array = []
	var total := 0.0
	for k in table:
		var w := _weight(k, float(table[k]), area, cls, lane_w, night, riders_ok)
		if w <= 0.0:
			continue
		keys.append(k)
		ws.append(w)
		total += w
	var r := rng.randf() * total
	var key: String = keys[keys.size() - 1]
	for i in keys.size():
		r -= float(ws[i])
		if r <= 0.0:
			key = keys[i]
			break
	return _resolve(key, area, rng, town)


func _resolve(key: String, area: int, rng: RandomNumberGenerator, town: String) -> Dictionary:
	match key:
		"@taxi":
			var m := _taxi_model(rng.randf())
			return {"model": m, "livery": _taxi_livery(m, town, rng.randf()), "role": "traffic"}
		"@school":
			return {"model": "klin" if rng.randf() < 0.7 else "morawa", "livery": "school", "role": "traffic"}
		"@police":
			return {"model": "", "livery": "police", "role": "police"}
		"@ambulance":
			return {"model": "van", "livery": "ambulance", "role": "ambulance_call" if rng.randf() < 0.35 else "traffic"}
		"garbage":
			return {"model": key, "livery": "municipal", "role": "traffic"}
		"fire_truck":
			return {"model": key, "livery": "fire", "role": "traffic"}
		"van_small", "van", "high_van":
			var lv := ""
			var roll := rng.randf()
			if roll < 0.04:
				lv = "gas"
			elif roll < 0.12:
				lv = "works"
			elif roll < 0.32:
				lv = "courier"
			elif roll < 0.57 and area in [CITY, TOWN] and key != "high_van":
				lv = "delivery"
			return {"model": key, "livery": lv, "role": "traffic"}
	return {"model": key, "livery": "", "role": "traffic"}


func _taxi_model(h: float) -> String:
	var r := h * 100.0
	for e in TAXI_MODELS:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return "morawa"


func _taxi_livery(model: String, town: String, h: float) -> String:
	if h >= 0.92:
		return "taxi_mint"
	var dom := 0
	if town != "":
		dom = absi(town.hash()) % 3
	var idx := dom
	if h >= 0.7:
		var other := (dom + 1) % 3 if h < 0.85 else (dom + 2) % 3
		idx = other
	var lv: String = TAXI_SCHEMES[idx]
	var allowed: Array = VehicleModels.spec(model)["liv"]
	if not allowed.has(lv):
		lv = "taxi_w"
	return lv


func parked_pick(area: int, h: float, h2: float) -> Dictionary:
	var table: Dictionary = PARKED[area]
	var keys: Array = []
	var ws: Array = []
	var total := 0.0
	for k in table:
		if float(_spec_of(k)["L"]) > 6.1:
			continue
		keys.append(k)
		ws.append(float(table[k]))
		total += float(table[k])
	var r := h * total
	var key: String = keys[keys.size() - 1]
	for i in keys.size():
		r -= float(ws[i])
		if r < 0.0:
			key = keys[i]
			break
	match key:
		"@taxi":
			var m := _taxi_model(h2)
			return {"model": m, "livery": _taxi_livery(m, "", fposmod(h2 * 7.31, 1.0))}
		"@school":
			return {"model": "klin" if h2 < 0.7 else "morawa", "livery": "school"}
		"@police":
			var id: String = POLICE_MODELS[mini(int(h2 * POLICE_MODELS.size()), POLICE_MODELS.size() - 1)]
			return {"model": id, "livery": "patrol" if id == "iskra" else "police"}
	return {"model": key, "livery": ""}
