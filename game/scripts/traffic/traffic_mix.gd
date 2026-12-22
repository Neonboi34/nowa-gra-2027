class_name TrafficMix
extends RefCounted

enum { CITY, TOWN, VILLAGE, RURAL }

const GRID := 256.0

const TABLES := {
	CITY: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 0.4, "bosto": 0.4,
		"sport": 0.18, "garbuska": 0.4, "stolica": 0.4, "vistula": 0.4, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 0.4, "puszcza": 0.4, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 0.5, "high_van": 2.0, "flatbed": 1.0, "tanker": 0.4, "recovery": 0.5,
		"pickup": 1.0, "van_small": 7.0, "van": 5.0, "minibus": 1.0, "box_truck": 2.5,
		"garbage": 0.6, "moto_sport": 1.5, "scooter": 2.5, "bicycle": 3.0, "@taxi": 7.0,
		"@police": 2.5, "@ambulance": 0.8, "fire_truck": 0.3, "@school": 2.0, "zuk_a": 2.88,
		"trakt": 5.76, "klin": 8.65, "szlak_s": 3.84, "szlak_x": 5.76, "perla": 8.65,
		"morawa": 7.69, "morawa_rs": 6.72, "smuga": 5.76, "luk": 3.84, "grot": 0.67,
		"zar": 0.38, "zar_am": 0.38, "step": 1.92, "iskra": 6.72, "bawaria": 4.8,
		"tik": 1.92, "wektor": 3.84, "kropka": 4.8, "lipa": 1.92, "szosa": 1.92,
		"zajac": 0.96, "stolica_gt": 0.58, "junak": 0.7,
	},
	TOWN: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 0.4, "bosto": 0.4,
		"sport": 0.18, "garbuska": 0.4, "stolica": 0.4, "vistula": 0.4, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 0.4, "puszcza": 0.4, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 1.0, "high_van": 2.0, "flatbed": 1.5, "tanker": 0.6, "recovery": 0.5,
		"pickup": 3.0, "van_small": 7.0, "van": 4.0, "minibus": 2.0, "box_truck": 2.5,
		"tipper": 1.0, "timber": 1.0, "garbage": 0.4, "moto_old": 1.5, "moto_sport": 1.0,
		"scooter": 1.5, "bicycle": 4.0, "tractor_old": 1.5, "tractor_big": 0.7, "@taxi": 3.0,
		"@police": 2.0, "@ambulance": 0.6, "fire_truck": 0.2, "@school": 1.0, "zuk_a": 2.71,
		"trakt": 5.41, "klin": 8.12, "szlak_s": 3.61, "szlak_x": 5.41, "perla": 8.12,
		"morawa": 7.22, "morawa_rs": 6.32, "smuga": 5.41, "luk": 3.61, "grot": 0.63,
		"zar": 0.36, "zar_am": 0.36, "step": 1.8, "iskra": 6.32, "bawaria": 4.51,
		"tik": 1.8, "wektor": 3.61, "kropka": 4.51, "lipa": 1.8, "szosa": 1.8,
		"zajac": 0.9, "stolica_gt": 0.54, "junak": 1.05,
	},
	VILLAGE: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 1.45, "bosto": 1.45,
		"sport": 0.18, "garbuska": 1.45, "stolica": 1.45, "vistula": 1.45, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 1.45, "puszcza": 1.45, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 1.0, "high_van": 1.0, "flatbed": 2.0, "tanker": 0.6, "recovery": 0.3,
		"pickup": 7.0, "van_small": 7.0, "van": 2.0, "minibus": 1.5, "tipper": 1.5,
		"timber": 1.5, "moto_old": 3.0, "scooter": 1.0, "bicycle": 7.0, "tractor_old": 8.0,
		"tractor_big": 4.0, "@police": 1.0, "@ambulance": 0.3, "zuk_a": 1.79, "trakt": 4.49,
		"klin": 7.18, "szlak_s": 6.28, "szlak_x": 2.69, "perla": 6.28, "morawa": 8.08,
		"morawa_rs": 3.59, "smuga": 3.59, "luk": 1.79, "grot": 0.54, "zar": 0.36,
		"zar_am": 0.27, "step": 4.49, "iskra": 3.59, "bawaria": 4.49, "tik": 3.59,
		"wektor": 4.49, "kropka": 4.49, "lipa": 3.59, "szosa": 3.59, "zajac": 0.9,
		"stolica_gt": 0.36, "junak": 2.1,
	},
	RURAL: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 1.45, "bosto": 1.45,
		"sport": 0.18, "garbuska": 1.45, "stolica": 1.45, "vistula": 1.45, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 1.45, "puszcza": 1.45, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 2.0, "high_van": 3.0, "flatbed": 2.0, "tanker": 1.6, "recovery": 0.6,
		"pickup": 5.0, "van_small": 6.0, "van": 6.0, "minibus": 2.0, "box_truck": 3.0,
		"curtain": 4.0, "tipper": 2.5, "timber": 3.0, "moto_sport": 2.0, "moto_old": 1.5,
		"bicycle": 2.0, "tractor_old": 3.0, "tractor_big": 2.0, "@police": 1.5, "@ambulance": 0.4,
		"zuk_a": 1.67, "trakt": 4.16, "klin": 6.66, "szlak_s": 5.83, "szlak_x": 2.5,
		"perla": 5.83, "morawa": 7.49, "morawa_rs": 3.33, "smuga": 3.33, "luk": 1.67,
		"grot": 0.5, "zar": 0.33, "zar_am": 0.25, "step": 4.16, "iskra": 3.33,
		"bawaria": 4.16, "tik": 3.33, "wektor": 4.16, "kropka": 4.16, "lipa": 3.33,
		"szosa": 3.33, "zajac": 0.83, "stolica_gt": 0.33, "junak": 1.05,
	},
}

const PARKED := {
	CITY: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 0.4, "bosto": 0.4,
		"sport": 0.18, "garbuska": 0.4, "stolica": 0.4, "vistula": 0.4, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 0.4, "puszcza": 0.4, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 0.5, "high_van": 1.0, "van_small": 7.0, "van": 3.0, "pickup": 1.0,
		"@taxi": 2.5, "@police": 1.0, "@school": 1.0, "zuk_a": 3.16, "trakt": 6.31,
		"klin": 9.47, "szlak_s": 4.21, "szlak_x": 6.31, "perla": 9.47, "morawa": 8.42,
		"morawa_rs": 7.36, "smuga": 6.31, "luk": 4.21, "grot": 0.74, "zar": 0.42,
		"zar_am": 0.42, "step": 2.1, "iskra": 7.36, "bawaria": 5.26, "tik": 2.1,
		"wektor": 4.21, "kropka": 5.26, "lipa": 2.1, "szosa": 2.1, "zajac": 1.05,
		"stolica_gt": 0.63, "junak": 0.7,
	},
	TOWN: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 0.4, "bosto": 0.4,
		"sport": 0.18, "garbuska": 0.4, "stolica": 0.4, "vistula": 0.4, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 0.4, "puszcza": 0.4, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 1.0, "high_van": 2.0, "pickup": 4.0, "van_small": 8.0, "van": 3.0,
		"@taxi": 1.5, "@police": 0.8, "zuk_a": 2.87, "trakt": 5.73, "klin": 8.6,
		"szlak_s": 3.82, "szlak_x": 5.73, "perla": 8.6, "morawa": 7.64, "morawa_rs": 6.69,
		"smuga": 5.73, "luk": 3.82, "grot": 0.67, "zar": 0.38, "zar_am": 0.38,
		"step": 1.91, "iskra": 6.69, "bawaria": 4.78, "tik": 1.91, "wektor": 3.82,
		"kropka": 4.78, "lipa": 1.91, "szosa": 1.91, "zajac": 0.96, "stolica_gt": 0.57,
		"junak": 0.7,
	},
	VILLAGE: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 1.45, "bosto": 1.45,
		"sport": 0.18, "garbuska": 1.45, "stolica": 1.45, "vistula": 1.45, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 1.45, "puszcza": 1.45, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 1.0, "high_van": 1.0, "pickup": 9.0, "van_small": 8.0, "van": 2.0,
		"tractor_old": 6.0, "tractor_big": 2.0, "zuk_a": 1.91, "trakt": 4.77, "klin": 7.63,
		"szlak_s": 6.67, "szlak_x": 2.86, "perla": 6.67, "morawa": 8.58, "morawa_rs": 3.81,
		"smuga": 3.81, "luk": 1.91, "grot": 0.57, "zar": 0.38, "zar_am": 0.29,
		"step": 4.77, "iskra": 3.81, "bawaria": 4.77, "tik": 3.81, "wektor": 4.77,
		"kropka": 4.77, "lipa": 3.81, "szosa": 3.81, "zajac": 0.95, "stolica_gt": 0.38,
		"junak": 0.7,
	},
	RURAL: {
		"brzdac": 1.1, "bis": 1.1, "beskid": 1.1, "mewa": 1.45, "bosto": 1.45,
		"sport": 0.18, "garbuska": 1.45, "stolica": 1.45, "vistula": 1.45, "kant": 1.1,
		"kant_k": 1.1, "jamnik": 0.18, "borewicz": 1.1, "mazur": 1.1, "mazur_s": 1.1,
		"mazur_k": 1.1, "stratos": 0.18, "tarpan": 1.45, "puszcza": 1.45, "piatka": 2.1,
		"szostka": 2.1, "mis": 2.1, "kropla": 2.1, "plus": 2.1, "fala": 2.1,
		"fala_s": 2.1, "odra": 0.18, "bursztyn": 2.1, "polo": 2.1, "szlak": 2.1,
		"camper": 2.0, "high_van": 1.0, "pickup": 9.0, "van_small": 8.0, "van": 2.0,
		"tractor_old": 6.0, "tractor_big": 2.0, "zuk_a": 1.79, "trakt": 4.49, "klin": 7.18,
		"szlak_s": 6.28, "szlak_x": 2.69, "perla": 6.28, "morawa": 8.08, "morawa_rs": 3.59,
		"smuga": 3.59, "luk": 1.79, "grot": 0.54, "zar": 0.36, "zar_am": 0.27,
		"step": 4.49, "iskra": 3.59, "bawaria": 4.49, "tik": 3.59, "wektor": 4.49,
		"kropka": 4.49, "lipa": 3.59, "szosa": 3.59, "zajac": 0.9, "stolica_gt": 0.36,
		"junak": 0.7,
	},
}

const TAXI_MODELS := [["morawa", 45.0], ["szlak", 30.0], ["klin", 20.0], ["wektor", 5.0]]
const TAXI_SCHEMES := ["taxi_w", "taxi_y", "taxi_k"]
const POLICE_MODELS := ["morawa", "szlak", "trakt", "van_small", "iskra"]

var r_village := 80.0

var _centers: Array = []
var _villages: Dictionary = {}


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
	if small and ln >= 9.0:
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
