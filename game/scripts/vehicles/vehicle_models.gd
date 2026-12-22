class_name VehicleModels
extends RefCounted

const BASE_IDS := ["pickup", "van_small", "van", "minibus", "box_truck", "tipper", "timber",
	"curtain", "fire_truck", "garbage", "bus", "tractor_old", "tractor_big", "moto_sport",
	"moto_old", "scooter", "bicycle", "camper", "high_van", "flatbed", "tanker",
	"recovery", "junak"]

const LOCAL_MODELS := {
	"brzdac": ["mini", 3.054, 1.377, 0.94, -0.65, 1.35, 0.27, 0.23, 0.09, 640, 46, 108, true],
	"bis": ["vent", 3.15, 1.51, 1.08, -0.64, 1.44, 0.3, 0.26, 0.1, 690, 55, 118, true],
	"beskid": ["aero", 3.32, 1.56, 1.16, -0.99, 1.54, 0.63, 0.34, 0.2, 735, 65, 134, true],
	"mewa": ["round", 4.04, 1.57, 1.18, -0.66, 1.34, 0.24, 0.37, 0.26, 945, 82, 125, true],
	"bosto": ["panel", 4.12, 1.61, 1.36, -0.69, 1.93, 0.26, 0.07, 0.18, 1050, 86, 119, true],
	"sport": ["coupe", 3.84, 1.65, 0.98, -0.55, 1.58, 0.42, 0.84, 0.28, 785, 88, 149, true],
	"garbuska": ["round", 4.67, 1.84, 1.25, -0.75, 2.08, 0.32, 1.09, 0.32, 1480, 125, 110, true],
	"stolica": ["round", 4.74, 1.82, 1.21, -0.81, 1.43, 0.3, 0.33, 0.29, 1430, 150, 132, true],
	"vistula": ["estate", 4.78, 1.83, 1.24, -0.82, 2.22, 0.29, 0.19, 0.25, 1510, 153, 126, true],
	"kant": ["twin", 4.25, 1.65, 1.11, -0.79, 1.31, 0.36, 0.32, 0.08, 1010, 112, 149, true],
	"kant_k": ["estate", 4.32, 1.66, 1.14, -0.8, 2.03, 0.35, 0.11, 0.09, 1100, 116, 144, true],
	"jamnik": ["limo", 5.19, 1.68, 1.13, -1.23, 1.79, 0.37, 0.35, 0.08, 1330, 137, 138, true],
	"borewicz": ["twin", 4.3, 1.73, 1.1, -0.86, 1.94, 0.43, 0.87, 0.11, 1140, 115, 148, true],
	"mazur": ["lift", 4.33, 1.74, 1.13, -0.91, 2.01, 0.49, 0.83, 0.12, 1160, 127, 158, true],
	"mazur_s": ["saloon", 4.39, 1.74, 1.12, -0.88, 1.38, 0.48, 0.38, 0.12, 1180, 132, 163, true],
	"mazur_k": ["rails", 4.43, 1.75, 1.17, -0.89, 2.09, 0.46, 0.18, 0.13, 1230, 135, 155, true],
	"stratos": ["coupe", 4.28, 1.75, 1.06, -0.81, 1.97, 0.48, 0.96, 0.1, 1105, 149, 175, true],
	"tarpan": ["panel", 4.71, 1.87, 1.43, -0.89, 2.19, 0.22, 0.06, 0.07, 1540, 158, 115, true],
	"puszcza": ["field", 4.69, 1.93, 1.55, -0.72, 2.23, 0.16, 0.04, 0.06, 1960, 210, 119, true],
	"piatka": ["mini", 3.25, 1.52, 1.1, -0.77, 1.51, 0.37, 0.13, 0.1, 725, 67, 141, false],
	"szostka": ["vent", 3.37, 1.54, 1.12, -0.82, 1.58, 0.45, 0.19, 0.17, 755, 88, 151, false],
	"mis": ["rails", 3.55, 1.59, 1.23, -0.94, 1.65, 0.43, 0.11, 0.15, 890, 101, 155, false],
	"kropla": ["round", 3.57, 1.63, 1.17, -0.83, 1.69, 0.46, 0.49, 0.24, 935, 109, 165, false],
	"plus": ["aero", 3.51, 1.51, 1.24, -1.02, 1.63, 0.52, 0.17, 0.21, 820, 71, 143, false],
	"fala": ["lift", 4.08, 1.69, 1.11, -1.01, 1.87, 0.55, 0.46, 0.22, 1040, 130, 171, false],
	"fala_s": ["saloon", 4.24, 1.68, 1.1, -0.96, 1.42, 0.57, 0.44, 0.23, 1090, 136, 175, false],
	"odra": ["field", 4.48, 1.82, 1.29, -0.84, 2.12, 0.42, 0.12, 0.11, 1470, 170, 142, true],
	"bursztyn": ["rails", 4.29, 1.71, 1.16, -0.98, 2.03, 0.53, 0.24, 0.14, 1145, 148, 179, false],
	"polo": ["twin", 3.99, 1.67, 1.12, -0.84, 1.83, 0.37, 0.31, 0.11, 940, 123, 169, true],
	"szlak": ["rails", 4.68, 1.77, 1.15, -1.04, 2.17, 0.59, 0.32, 0.18, 1380, 235, 194, false],
	"zuk_a": ["round", 4.09, 1.73, 1.24, -1.32, 1.72, 0.94, 1.02, 0.39, 1210.0, 172.0, 183.0, false],
	"trakt": ["saloon", 4.72, 1.84, 1.12, -1.05, 1.61, 0.65, 0.67, 0.17, 1490.0, 320.0, 226.0, false],
	"klin": ["aero", 4.27, 1.79, 1.16, -1.11, 1.98, 0.65, 0.35, 0.16, 1260.0, 205.0, 201.0, false],
	"szlak_s": ["saloon", 4.69, 1.75, 1.13, -0.95, 1.48, 0.54, 0.49, 0.14, 1330.0, 210.0, 192.0, false],
	"szlak_x": ["rails", 4.92, 1.86, 1.19, -1.19, 2.32, 0.74, 0.43, 0.21, 1670.0, 360.0, 224.0, false],
	"perla": ["saloon", 4.63, 1.78, 1.14, -1.18, 1.65, 0.72, 0.64, 0.24, 1330.0, 177.0, 184.0, false],
	"morawa": ["lift", 4.57, 1.77, 1.15, -1.01, 2.04, 0.61, 0.83, 0.14, 1320.0, 235.0, 198.0, false],
	"morawa_rs": ["lift", 4.71, 1.83, 1.12, -1.13, 2.18, 0.74, 1.05, 0.19, 1470.0, 340.0, 234.0, false],
	"smuga": ["aero", 4.46, 1.8, 1.11, -0.89, 1.97, 0.68, 0.49, 0.32, 1370.0, 213.0, 205.0, false],
	"luk": ["aero", 4.69, 1.84, 1.05, -1.08, 1.84, 0.78, 0.89, 0.28, 1510.0, 280.0, 229.0, false],
	"grot": ["coupe", 4.88, 1.86, 0.99, -0.64, 2.16, 0.72, 1.24, 0.08, 1530.0, 370.0, 221.0, true],
	"zar": ["coupe", 5.01, 1.88, 1.01, -0.59, 1.89, 0.54, 0.86, 0.23, 1650.0, 405.0, 206.0, true],
	"zar_am": ["coupe", 5.04, 1.91, 0.98, -0.58, 1.95, 0.58, 0.94, 0.21, 1620.0, 455.0, 224.0, true],
	"step": ["field", 4.58, 1.78, 1.48, -0.82, 2.19, 0.39, 0.11, 0.09, 1860.0, 278.0, 158.0, false],
	"iskra": ["rails", 4.42, 1.83, 1.29, -1.14, 2.05, 0.68, 0.41, 0.24, 1480.0, 260.0, 177.0, false],
	"bawaria": ["rails", 4.91, 1.86, 1.15, -0.91, 2.29, 0.62, 0.51, 0.17, 1790.0, 455.0, 240.0, false],
	"tik": ["compact", 3.34, 1.41, 1.12, -0.79, 1.56, 0.36, 0.15, 0.06, 655.0, 62.0, 142.0, false],
	"wektor": ["saloon", 4.48, 1.71, 1.09, -0.99, 1.46, 0.56, 0.54, 0.2, 1250.0, 164.0, 192.0, false],
	"kropka": ["aero", 3.84, 1.66, 1.21, -1.05, 1.81, 0.58, 0.21, 0.18, 955.0, 112.0, 168.0, false],
	"lipa": ["compact", 3.86, 1.64, 1.13, -0.88, 1.82, 0.46, 0.32, 0.1, 945.0, 109.0, 161.0, false],
	"szosa": ["saloon", 4.47, 1.69, 1.08, -0.89, 1.39, 0.47, 0.42, 0.14, 1140.0, 151.0, 184.0, false],
	"zajac": ["compact", 3.73, 1.61, 1.11, -0.74, 1.73, 0.32, 0.19, 0.06, 825.0, 94.0, 153.0, true],
	"stolica_gt": ["coupe", 4.94, 1.96, 1.1, -0.72, 2.04, 0.62, 1.13, 0.34, 1820.0, 510.0, 248.0, false],
}
static var IDS := BASE_IDS + LOCAL_MODELS.keys()

const LIVERIES := {
	"taxi_mint": {"paint": Color("#98d5be")},
	"patrol": {"paint": Color("#213a68"), "paint2": Color("#e6f651"), "bar": "blue", "police": true},
	"works": {"paint": Color("#f0eee3"), "paint2": Color("#21966b"), "bar": "amber"},
	"courier": {"paint": Color("#513881"), "paint2": Color("#ffb332")},
	"gas": {"paint": Color("#fbd038"), "paint2": Color("#c52d20"), "bar": "amber"},
	"taxi_w": {"paint": Color(0.93, 0.93, 0.92)},
	"taxi_y": {"paint": Color(0.95, 0.76, 0.05)},
	"taxi_k": {"paint": Color(0.05, 0.05, 0.06)},
	"police": {"paint": Color(0.86, 0.88, 0.90), "paint2": Color(0.10, 0.20, 0.55), "bar": "blue", "police": true},
	"ambulance": {"paint": Color(0.95, 0.85, 0.15), "paint2": Color(0.80, 0.07, 0.07), "bar": "blue"},
	"fire": {"paint": Color(0.72, 0.08, 0.06), "paint2": Color(0.92, 0.92, 0.90), "bar": "blue"},
	"school": {},
	"municipal": {"paint": Color(0.95, 0.50, 0.08), "paint2": Color(0.93, 0.93, 0.90), "bar": "amber"},
	"delivery": {"paint": Color(0.93, 0.93, 0.92), "strong": true},
}

const PALETTES := {
	"executive": [[22.0,Color("#272a32")],[16.0,Color("#414951")],[15.0,Color("#b4b8bc")],
		[14.0,Color("#1e344e")],[12.0,Color("#f0eee7")],[7.0,Color("#5e2031")],[6.0,Color("#294943")]],
	"city": [[14.0,Color("#c84232")],[12.0,Color("#506e89")],[11.0,Color("#efe5cd")],
		[10.0,Color("#80a697")],[9.0,Color("#c99733")],[15.0,Color("#afb1b9")],[9.0,Color("#324352")]],
	"modern": [[4.0, Color("#59747a")], [3.0, Color("#822e51")], [3.0, Color("#9bafa3")],
		[14.0, Color(0.72, 0.73, 0.75)], [12.0, Color(0.28, 0.29, 0.31)], [15.0, Color(0.93, 0.93, 0.92)],
		[12.0, Color(0.06, 0.06, 0.07)], [7.0, Color(0.55, 0.56, 0.58)], [8.0, Color(0.08, 0.14, 0.30)],
		[7.0, Color(0.60, 0.07, 0.08)], [5.0, Color(0.07, 0.22, 0.14)], [3.0, Color(0.45, 0.32, 0.22)],
		[4.0, Color(0.78, 0.70, 0.55)], [2.0, Color(0.90, 0.45, 0.10)], [1.5, Color(0.95, 0.80, 0.10)],
		[2.0, Color(0.10, 0.55, 0.60)], [2.5, Color(0.10, 0.35, 0.80)]],
	"old": [[9.0, Color("#76503a")], [7.0, Color("#c09839")], [7.0, Color("#bd6254")],
		[6.0, Color("#d9c9ad")], [6.0, Color("#83aeba")],
		[16.0, Color(0.80, 0.72, 0.55)], [14.0, Color(0.55, 0.72, 0.85)], [14.0, Color(0.62, 0.10, 0.09)],
		[14.0, Color(0.90, 0.90, 0.86)], [12.0, Color(0.12, 0.30, 0.18)], [10.0, Color(0.90, 0.62, 0.12)],
		[10.0, Color(0.35, 0.07, 0.10)], [10.0, Color(0.15, 0.22, 0.38)]],
	"van": [[60.0, Color(0.93, 0.93, 0.92)], [12.0, Color(0.72, 0.73, 0.75)], [6.0, Color(0.40, 0.41, 0.43)],
		[6.0, Color(0.10, 0.20, 0.50)], [5.0, Color(0.60, 0.07, 0.08)], [4.0, Color(0.10, 0.30, 0.18)],
		[4.0, Color(0.95, 0.78, 0.10)], [3.0, Color(0.06, 0.06, 0.07)]],
	"truck": [[22.0, Color(0.93, 0.93, 0.92)], [16.0, Color(0.62, 0.08, 0.08)], [16.0, Color(0.12, 0.25, 0.55)],
		[12.0, Color(0.10, 0.35, 0.18)], [10.0, Color(0.90, 0.45, 0.10)], [14.0, Color(0.50, 0.52, 0.54)],
		[10.0, Color(0.92, 0.75, 0.10)]],
	"tractor": [[28.0, Color(0.72, 0.10, 0.08)], [22.0, Color(0.12, 0.25, 0.62)], [22.0, Color(0.15, 0.42, 0.15)],
		[14.0, Color(0.90, 0.45, 0.10)], [14.0, Color(0.55, 0.72, 0.15)]],
	"moto": [[16.0, Color(0.85, 0.08, 0.08)], [14.0, Color(0.95, 0.80, 0.08)], [16.0, Color(0.10, 0.30, 0.80)],
		[12.0, Color(0.10, 0.60, 0.25)], [12.0, Color(0.95, 0.45, 0.08)], [14.0, Color(0.93, 0.93, 0.92)],
		[8.0, Color(0.06, 0.06, 0.07)], [8.0, Color(0.85, 0.25, 0.55)]],
	"bike": [[14.0, Color(0.15, 0.45, 0.25)], [14.0, Color(0.15, 0.30, 0.65)], [14.0, Color(0.70, 0.10, 0.10)],
		[14.0, Color(0.08, 0.08, 0.09)], [12.0, Color(0.92, 0.92, 0.90)], [12.0, Color(0.90, 0.50, 0.12)],
		[10.0, Color(0.45, 0.78, 0.65)], [10.0, Color(0.55, 0.40, 0.25)]],
	"ute68": [[40.0, Color(0.62, 0.06, 0.08)], [14.0, Color(0.92, 0.92, 0.88)], [14.0, Color(0.10, 0.45, 0.50)],
		[12.0, Color(0.85, 0.65, 0.12)], [10.0, Color(0.08, 0.08, 0.09)], [10.0, Color(0.12, 0.25, 0.55)]],
}

const BOX_COLORS := [[60.0, Color(0.93, 0.93, 0.92)], [14.0, Color(0.78, 0.80, 0.82)], [8.0, Color(0.15, 0.30, 0.60)],
	[6.0, Color(0.65, 0.10, 0.10)], [6.0, Color(0.15, 0.45, 0.22)], [6.0, Color(0.92, 0.75, 0.12)]]
const STRONG_COLORS := [[1.0, Color(0.85, 0.10, 0.10)], [1.0, Color(0.10, 0.35, 0.80)], [1.0, Color(0.10, 0.60, 0.25)],
	[1.0, Color(0.95, 0.55, 0.08)], [1.0, Color(0.55, 0.15, 0.65)], [1.0, Color(0.05, 0.60, 0.65)]]
const SCOOTER_BOX := [[1.0, Color(0.10, 0.60, 0.25)], [1.0, Color(0.95, 0.50, 0.08)], [1.0, Color(0.90, 0.30, 0.55)],
	[1.0, Color(0.05, 0.60, 0.65)]]

const LIFT_CAT := {"car": 1.85, "van": 1.4, "truck": 1.3, "bus": 1.3, "tractor": 1.28}
const LIFT_ID := {"suv": 1.7, "mpv": 1.75, "pickup": 1.6, "van_small": 1.45, "van": 1.35, "minibus": 1.35,
	"cross": 1.7, "scout": 1.6, "panel": 1.55, "camper": 1.35, "high_van": 1.35}

static var _cache: Dictionary = {}


static func ids() -> PackedStringArray:
	return PackedStringArray(IDS)


static func livery(id: String) -> Dictionary:
	return LIVERIES.get(id, {})


static func spec(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var s: Dictionary
	match id:
		"sedan": s = _m_sedan()
		"micro": s = _m_micro()
		"hatch": s = _m_hatch()
		"wagon": s = _m_wagon()
		"suv": s = _m_suv()
		"mpv": s = _m_mpv()
		"coupe": s = _m_coupe()
		"old_sedan": s = _m_old_sedan()
		"old_wagon": s = _m_old_wagon()
		"luxury": s = _m_luxury()
		"pickup": s = _m_pickup()
		"ute68": s = _m_ute68()
		"van_small": s = _m_van_small()
		"van": s = _m_van()
		"minibus": s = _m_minibus()
		"box_truck": s = _m_box_truck()
		"tipper": s = _m_tipper()
		"timber": s = _m_timber()
		"curtain": s = _m_curtain()
		"fire_truck": s = _m_fire_truck()
		"garbage": s = _m_garbage()
		"bus": s = _m_bus()
		"tractor_old": s = _m_tractor_old()
		"tractor_big": s = _m_tractor_big()
		"moto_sport": s = _m_moto_sport()
		"moto_old", "junak": s = _m_moto_old()
		"scooter": s = _m_scooter()
		"bicycle": s = _m_bicycle()
		"fastback90": s = _m_fastback90()
		"hatch90": s = _m_hatch90()
		"state_limo": s = _m_state_limo()
		"scout": s = _m_scout()
		"cross": s = _m_cross()
		"targa": s = _m_targa()
		"panel": s = _m_panel()
		"city_pod": s = _m_city_pod()
		"camper": s = _m_camper()
		"high_van": s = _m_high_van()
		"shuttle": s = _m_shuttle()
		"flatbed": s = _m_flatbed()
		"tanker": s = _m_tanker()
		"recovery": s = _m_recovery()
		"orchard": s = _m_orchard()
		_:
			if not LOCAL_MODELS.has(id):
				return spec("sedan")
			s = _local_model(id, LOCAL_MODELS[id])
	_signature(id, s)
	var d := _defaults()
	d.merge(s, true)
	if d["kind"] == "":
		d["kind"] = d["cat"]
	d["id"] = id
	_road_tuning(id, d)
	_lift(d)
	if not d["two_wheel"] and not d["mirrors"].is_empty():
		var door := VehicleBody._door_layout(d)
		for point: Array in d["mirrors"]:
			if not door.is_empty():
				point[2] = float(door["front"]) - 0.045
			var half := surface_half(d, point[2], d["belt"])
			point[0] = signf(point[0]) * (half + (0.18 if d["heavy"] else 0.135))
			point[1] = minf(point[1], float(d["belt"]) + (0.24 if d["heavy"] else 0.14))
	_variety(d)
	_tune(d)
	VehicleCharacter.apply(id, d)
	if d["cat"] == "car" or d["cat"] == "van":
		_size_road_body(d, 1.14 if d["cat"] == "car" else 1.07)
	d["decals"] = (d["decals"] as Array) + _details(d)
	_cache[id] = d
	return d


static func _variety(s: Dictionary) -> void:
	var id: String = s["id"]
	var opts: Array = s["opts"]
	var a: Dictionary = s["anchors"]
	var hl := float(s["L"]) * 0.5
	var hw := float(s["W"]) * 0.5
	var trim := {"side": "trim", "top": "trim"}
	if id in ["sedan", "wagon", "old_sedan", "hatch"]:
		s["liv"].append("taxi_mint")
	if id in ["van", "van_small"]:
		s["liv"].append_array(["courier", "gas", "works"])
	if id in ["morawa", "szlak", "klin", "wektor"]:
		s["liv"] = ["taxi_w", "taxi_y", "taxi_k", "taxi_mint", "police", "school"]
	if id in ["cross", "iskra", "trakt"]:
		s["liv"] = ["police", "patrol"]
	if id in ["micro", "old_sedan", "old_wagon", "hatch90", "fastback90", "scout", "panel"]:
		var hood: Array = a["hood"]
		var z0 := float(hood[1]) + 0.14
		var z1 := float(hood[3]) - 0.02
		var x := hw - 0.2
		opts.append(_opt("salvage", 0.14, [], [_dr(-x, z0, x, z1, hood[4], "paint2", {"r": 0.06})]))
		opts.append(_opt("primer", 0.09, [], [
			_dr(-x, z0, -0.07, z1, hood[4], "#797d80", {"r": 0.08}),
			_dr(-0.2, z0 + 0.04, 0.09, z0 + 0.17, hood[4], "#797d80", {"r": 0.04})]))
	if id in ["van", "van_small", "high_van"]:
		for item in ["rack", "box"]:
			opts.append(_car_opt(item, 0.12, a, hl, s["belt"], hw))
		if id != "van":
			var roof: Array = a["roof"]
			var y: float = roof[4]
			var ladder := []
			for x in [-0.31, 0.25]:
				ladder.append(_bx(x, x + 0.06, roof[1] + 0.1, roof[3] - 0.1, y, y + 0.09, trim))
			for i in 8:
				var z := lerpf(roof[1] + 0.24, roof[3] - 0.28, i / 7.0)
				ladder.append(_b(0.25, z, z + 0.04, y, y + 0.06, {"top": "chrome"}))
			opts.append(_opt("ladder", 0.15, ladder))
	if id in ["hatch", "hatch90", "fastback90"]:
		var z: float = a["roof"][3]
		var y: float = s["roof"]
		opts.append(_opt("lip", 0.18, [_b(hw - 0.13, z - 0.1, z + 0.19, y, y + 0.07, trim)]))
	if id in ["scout", "suv", "pickup"]:
		var guard := [_b(0.69, -hl - 0.041, -hl + 0.02, 0.78, 0.84, trim)]
		for x in [-0.49, 0.42]:
			guard.append(_bx(x, x + 0.07, -hl - 0.043, -hl + 0.04, 0.4, 0.79, trim))
		opts.append(_opt("guard", 0.19, guard))
	if id in ["scout", "pickup", "old_wagon", "wagon", "panel"]:
		var gear := [_b(0.075, hl - 0.19, hl + 0.04, 0.22, 0.29, trim),
			_b(0.045, hl - 0.05, hl + 0.04, 0.29, 0.38, {"top": "chrome", "side": "chrome"})]
		var axle: Dictionary = s["axles"][1]
		var z := float(axle["z"]) + float(axle["r"]) + 0.025
		for x in [-hw, hw - 0.24]:
			gear.append(_bx(x, x + 0.24, z, z + 0.04, 0.12, 0.44, trim))
		opts.append(_opt("tow", 0.1 if id == "pickup" else 0.21, gear))
	if id in ["targa", "cross", "state_limo", "luxury", "coupe", "mpv"]:
		opts.append(_opt("tint", 0.26))


static func _defaults() -> Dictionary:
	return {"cat": "car", "kind": "", "era": "modern", "palette": "modern", "paint2": "dark", "liv": [], "opts": [],
		"anchors": {}, "L": 4.4, "W": 1.85, "roof": 1.1, "body_h": 1.45, "track": 1.55, "cgf": 1.25, "cgr": 1.35,
		"cgh": 0.55, "wr": 0.31, "bottom": 0.26, "belt": 0.7, "roof_w": 0.68, "phys": {}, "ai_vmax": INF,
		"vmax_kmh": 200.0, "engine": {"cyl": 4, "sound": "petrol"}, "uses_fuel": true, "two_wheel": false,
		"heavy": false, "stiff_k": 1.0, "part_hp_k": 1.0, "crash_k": 1.0, "beam": [9.0, 18.0], "blocks": [],
		"decals": [], "lamps": {"head": [], "tail": [], "size": [0.34, 0.14]},
		"bumpers": {"style": "none", "y": 0.42, "w": 1.8, "z": [-2.2, 2.2]}, "mirrors": [], "axles": [], "bar": ""}


static func torque_factor(x: float, idle: float, pk: float, red: float) -> float:
	var c := clampf(x, idle, red)
	if c < pk:
		return lerpf(0.55, 1.0, (c - idle) / (pk - idle))
	return lerpf(1.0, 0.72, (c - pk) / (red - pk))


const ROAD_TUNING := {
	"brzdac":     [0.69, 3.65, 0.94, 1.01, 0.88, 8.3, 0.36, 1.03, true],
	"bis":        [0.66, 3.43, 0.99, 1.04, 0.94, 8.7, 0.31, 1.10, true],
	"piatka":     [0.72, 3.85, 1.08, 1.08, 0.84, 9.5, 0.24, 1.16, false],
	"szostka":    [0.68, 4.12, 1.18, 1.06, 0.83, 10.3, 0.19, 1.28, false],
	"tik":        [0.71, 3.68, 0.98, 1.08, 0.82, 8.8, 0.28, 1.15, false],
	"lipa":       [0.62, 3.06, 1.09, 1.09, 1.03, 9.8, 0.26, 1.17, false],
	"zajac":      [0.64, 3.55, 1.07, 1.03, 0.90, 9.1, 0.27, 1.19, false],
	"beskid":     [0.67, 3.28, 1.00, 1.10, 0.87, 8.9, 0.32, 1.09, false],
	"plus":       [0.69, 3.33, 1.03, 1.11, 0.93, 9.2, 0.25, 1.14, false],
	"mis":        [0.68, 3.14, 1.10, 1.12, 1.01, 10.1, 0.22, 1.21, false],
	"kant":       [0.61, 2.64, 1.00, 1.02, 1.15, 8.7, 0.32, 1.14, true],
	"kant_k":     [0.60, 2.47, 1.02, 1.08, 1.26, 8.6, 0.34, 1.12, true],
	"jamnik":     [0.55, 2.05, 0.96, 1.10, 1.43, 8.1, 0.39, 1.06, true],
	"borewicz":   [0.62, 2.85, 1.02, 0.99, 1.09, 9.0, 0.30, 1.19, true],
	"mazur":      [0.61, 3.03, 1.07, 1.03, 1.04, 9.6, 0.25, 1.22, true],
	"stratos":    [0.59, 3.68, 1.16, 1.00, 0.91, 10.5, 0.20, 1.31, true],
	"mazur_s":    [0.60, 2.94, 1.09, 1.05, 1.13, 9.8, 0.24, 1.21, true],
	"mazur_k":    [0.59, 2.72, 1.08, 1.11, 1.25, 9.5, 0.28, 1.16, true],
	"bursztyn":   [0.62, 2.99, 1.12, 1.10, 1.17, 10.4, 0.23, 1.21, false],
	"fala":       [0.64, 3.49, 1.14, 1.07, 0.98, 10.3, 0.21, 1.25, false],
	"fala_s":     [0.61, 3.04, 1.11, 1.10, 1.12, 10.0, 0.24, 1.20, false],
	"kropka":     [0.68, 3.77, 1.15, 1.09, 0.92, 10.5, 0.19, 1.24, false],
	"szosa":      [0.59, 2.96, 1.13, 1.08, 1.16, 10.2, 0.25, 1.22, false],
	"perla":      [0.62, 3.22, 1.19, 1.12, 1.07, 11.1, 0.16, 1.19, false],
	"smuga":      [0.64, 3.81, 1.25, 1.05, 0.93, 11.6, 0.16, 1.29, false],
	"bawaria":    [0.59, 3.12, 1.23, 1.04, 1.26, 11.4, 0.14, 1.25, true],
	"morawa_rs":  [0.61, 4.08, 1.33, 1.08, 0.94, 12.6, 0.10, 1.34, false],
	"luk":        [0.57, 3.72, 1.28, 1.07, 1.01, 12.0, 0.12, 1.27, false],
	"grot":       [0.57, 3.16, 1.16, 0.99, 1.14, 10.6, 0.22, 1.32, true],
	"zar_am":     [0.56, 3.42, 1.21, 0.98, 1.09, 11.3, 0.17, 1.33, true],
	"stolica_gt": [0.58, 3.85, 1.32, 1.03, 1.03, 12.9, 0.11, 1.35, true],
	"zar":        [0.55, 2.78, 1.08, 1.00, 1.24, 9.6, 0.29, 1.28, true],
	"zuk_a":      [0.64, 3.17, 1.14, 1.11, 1.08, 10.6, 0.24, 1.19, false],
	"polo":       [0.63, 3.52, 1.12, 1.04, 0.94, 9.9, 0.23, 1.23, false],
	"klin":       [0.64, 3.71, 1.24, 1.07, 0.98, 11.4, 0.15, 1.28, false],
	"szlak":      [0.61, 2.85, 1.14, 1.12, 1.23, 10.2, 0.24, 1.18, false],
	"szlak_s":    [0.62, 3.08, 1.16, 1.09, 1.12, 10.6, 0.21, 1.21, false],
	"szlak_x":    [0.60, 3.18, 1.24, 1.13, 1.26, 11.6, 0.14, 1.26, false],
	"sport":      [0.65, 3.92, 1.12, 1.04, 0.86, 9.7, 0.23, 1.24, false],
	"morawa":     [0.62, 3.39, 1.19, 1.09, 1.05, 11.0, 0.17, 1.24, false],
	"iskra":      [0.63, 3.24, 1.18, 1.12, 1.12, 11.2, 0.12, 1.25, false],
	"trakt":      [0.59, 3.52, 1.26, 1.06, 1.12, 11.9, 0.13, 1.29, true],
	"wektor":     [0.62, 3.01, 1.11, 1.09, 1.08, 10.1, 0.24, 1.20, false],
	"step":       [0.58, 2.31, 1.04, 1.12, 1.36, 9.1, 0.29, 1.14, true],
	"kropla":     [0.70, 3.84, 1.15, 1.09, 0.89, 10.4, 0.20, 1.23, false],
	"odra":       [0.61, 2.53, 1.02, 1.10, 1.23, 8.8, 0.32, 1.14, true],
	"mewa":       [0.65, 2.89, 0.96, 1.09, 1.05, 8.2, 0.37, 1.07, false],
	"bosto":      [0.63, 2.68, 0.95, 1.12, 1.18, 8.0, 0.40, 1.05, false],
	"garbuska":   [0.57, 2.17, 0.93, 1.07, 1.35, 7.8, 0.41, 1.04, true],
	"stolica":    [0.59, 2.39, 0.98, 1.06, 1.27, 8.3, 0.36, 1.10, true],
	"vistula":    [0.58, 2.26, 0.98, 1.11, 1.34, 8.2, 0.38, 1.08, true],
	"tarpan":     [0.58, 2.22, 0.97, 1.12, 1.37, 8.2, 0.39, 1.09, true],
	"puszcza":    [0.56, 2.06, 0.98, 1.13, 1.44, 8.0, 0.42, 1.06, true],
}


static func _road_tuning(id: String, s: Dictionary) -> void:
	if not ROAD_TUNING.has(id):
		return
	var t: Array = ROAD_TUNING[id]
	var p: Dictionary = s["phys"]
	p.merge({"steer_max": t[0], "steer_rate": t[1], "steer_return": float(t[1]) * 1.55,
		"tire_mu": t[2], "rear_grip_factor": t[3], "yaw_inertia_k": t[4],
		"brake_torque_force": float(t[5]) * float(p["vehicle_mass"]), "shift_time": t[6],
		"accel_k": t[7], "rear_drive": t[8]}, true)
	p["cg_rear_offset"] = -0.054 if not t[8] else -0.019
	if id in ["brzdac", "bis"]:
		p["cg_rear_offset"] = 0.08 if id == "brzdac" else 0.064
		s["engine"] = {"cyl": 2, "sound": "petrol"}
		p.merge({"peak_rpm": 2950.0, "redline": 5200.0, "brake_front_bias": 0.57,
			"gears": PackedFloat32Array([3.25, 2.07, 1.30, 0.87]), "stability": 1.35}, true)
	elif id in ["tik", "plus", "beskid", "sport", "mewa", "bosto"]:
		s["engine"] = {"cyl": 3, "sound": "petrol"}
	elif id in ["zar", "grot", "zar_am", "stolica_gt"]:
		s["engine"] = {"cyl": 8, "sound": "petrol"}
		p["stability"] = 1.55 if id == "stolica_gt" else 1.12
		p["drift_stability_cut"] = 0.78
		s["cgh"] = 0.46
	elif id in ["morawa_rs", "luk", "smuga", "klin"]:
		p["gears"] = PackedFloat32Array([3.55, 2.21, 1.57, 1.19, 0.95, 0.79])
		p["slip_peak"] = 0.115
		s["cgh"] = 0.48
	elif id in ["kant_k", "jamnik", "mazur_k", "szlak_x", "szlak"]:
		p.merge({"stability": 2.15, "cornering_drag": 0.105}, true)
	if id == "brzdac":
		s["cgf"] = 0.92
		s["cgr"] = 0.92
		s["cgh"] = 0.47
		for ax: Dictionary in s["axles"]:
			ax["z"] = signf(ax["z"]) * 0.92
			ax["w"] = 0.15
			ax["x"] = 0.582
		s["bumpers"]["style"] = "chrome"
		s["bumpers"]["y"] = 0.367


static func _tune(s: Dictionary) -> void:
	var p: Dictionary = s["phys"]
	if not p.has("gears"):
		return
	var wr: float = s["wr"]
	var v: float = float(s["vmax_kmh"]) / 3.6
	var gears: PackedFloat32Array = p["gears"]
	var red: float = p["redline"]
	var pk: float = p["peak_rpm"]
	var idle: float = p["idle_rpm"]
	var m: float = p["vehicle_mass"]
	var top: float = gears[gears.size() - 1]
	if not p.has("final_drive"):
		p["final_drive"] = 0.92 * red * TAU / 60.0 * wr / (v * top)
	var ratio: float = float(p["final_drive"]) * top
	var rpm_t := v / wr * 60.0 / TAU * ratio
	var tf := torque_factor(rpm_t, idle, pk, red)
	var roll := float(p.get("rolling_coef", 0.013)) * m * 9.81
	if p.has("peak_torque") and not p.has("drag_coef"):
		var f := float(p["peak_torque"]) * tf * ratio * 0.85 / wr
		p["drag_coef"] = maxf((f - roll) / (v * v), 0.1)
	elif not p.has("peak_torque"):
		var f2 := float(p["drag_coef"]) * v * v + roll
		var margin := 1.6 if (s["heavy"] or s["cat"] == "tractor") else 1.25
		p["peak_torque"] = f2 * wr / (ratio * 0.85 * tf) * margin


static func _pal(name: String) -> Array:
	match name:
		"box":
			return BOX_COLORS
		"strong":
			return STRONG_COLORS
		"scooter_box":
			return SCOOTER_BOX
	return PALETTES.get(name, PALETTES["modern"])


static func _weighted(list: Array, rng: RandomNumberGenerator) -> Color:
	var total := 0.0
	for e in list:
		total += float(e[0])
	var r := rng.randf() * total
	for e in list:
		r -= float(e[0])
		if r <= 0.0:
			return e[1]
	return list[list.size() - 1][1]


static func pick_color(sp: Dictionary, rng: RandomNumberGenerator) -> Color:
	var palette: String = sp["palette"]
	if sp["id"] in ["bawaria","trakt","stolica_gt","szlak_x","luk","perla"]:
		palette = "executive"
	elif sp["id"] in ["kropka","plus","kropla","tik","lipa","szostka","piatka"]:
		palette = "city"
	var c := _weighted(_pal(palette), rng)
	var h := fposmod(c.h + rng.randf_range(-0.015, 0.015), 1.0)
	var sat := clampf(c.s * rng.randf_range(0.9, 1.1), 0.0, 1.0)
	var val := clampf(c.v * rng.randf_range(0.92, 1.06), 0.0, 1.0)
	return Color.from_hsv(h, sat, val)


static func pick_paint2(sp: Dictionary, rng: RandomNumberGenerator, liv := "") -> Color:
	var lv := livery(liv)
	if lv.has("paint2"):
		return lv["paint2"]
	if lv.get("strong", false):
		return _weighted(STRONG_COLORS, rng)
	match String(sp["paint2"]):
		"box":
			return _weighted(BOX_COLORS, rng)
		"scooter_box":
			return _weighted(SCOOTER_BOX, rng)
		"strong":
			return _weighted(STRONG_COLORS, rng)
	return Color(0.09, 0.09, 0.10)


static func pick_wear(sp: Dictionary, rng: RandomNumberGenerator) -> Vector4:
	var dirt := 0.0
	var rust := 0.0
	var fade := 0.0
	if sp["heavy"] or sp["cat"] == "tractor":
		dirt = rng.randf_range(0.3, 0.8)
		fade = rng.randf_range(0.0, 0.2)
	elif sp["era"] == "old":
		dirt = rng.randf_range(0.1, 0.6)
		rust = rng.randf_range(0.2, 0.5) if rng.randf() < 0.3 else rng.randf_range(0.0, 0.2)
		fade = rng.randf_range(0.1, 0.4)
		if dirt > 0.5:
			dirt += 0.24
			rust += 0.22
		if fade > 0.34:
			fade += 0.25
	else:
		dirt = rng.randf_range(0.0, 0.25)
		fade = rng.randf_range(0.0, 0.1)
	var rural: bool = sp["id"] in ["pickup","step","odra","puszcza","tarpan","timber","tipper"] or sp["cat"] == "tractor"
	if rural:
		dirt = maxf(0.35, dirt)
	else:
		dirt *= 0.18
	if sp["id"] in ["bawaria","trakt","stolica_gt","szlak_x","luk","morawa_rs"]:
		fade *= 0.32
		dirt *= 0.3
	return Vector4(dirt, rust, fade, rng.randf() * 100.0)


static func pick_opt(sp: Dictionary, rng: RandomNumberGenerator) -> int:
	var r := rng.randf()
	var acc := 0.0
	var opts: Array = sp["opts"]
	for i in opts.size():
		acc += float(opts[i]["p"])
		if r < acc:
			return i + 1
	return 0


static func bar_kind(sp: Dictionary, liv: String, variant: int) -> String:
	var opts: Array = sp["opts"]
	if variant > 0 and variant <= opts.size() and opts[variant - 1].has("bar"):
		return opts[variant - 1]["bar"]
	var lv := livery(liv)
	if lv.has("bar"):
		return lv["bar"]
	return sp["bar"]


static func assemble(id: String, liv: String, variant: int) -> Dictionary:
	var sp := spec(id)
	var blocks: Array = sp["blocks"].duplicate()
	var decals: Array = sp["decals"].duplicate()
	var opts: Array = sp["opts"]
	if variant > 0 and variant <= opts.size():
		if opts[variant - 1]["name"] == "tint":
			blocks = blocks.duplicate(true)
			for block: Dictionary in blocks:
				block["tint"] = true
		blocks.append_array(opts[variant - 1].get("blocks", []))
		decals.append_array(opts[variant - 1].get("decals", []))
	if liv != "":
		var lp := _livery_parts(liv, sp["anchors"])
		blocks.append_array(lp["blocks"])
		decals.append_array(lp["decals"])
	if not sp["two_wheel"]:
		var opt: String = opts[variant - 1]["name"] if variant > 0 and variant <= opts.size() else ""
		_coachwork(sp, blocks, decals, liv, opt)
	return {"blocks": blocks, "decals": decals}


static func _coachwork(sp: Dictionary, b: Array, d: Array, liv: String, opt: String) -> void:
	var id: String = sp["id"]
	var roof: Array = sp["anchors"]["roof"]
	var y: float = roof[4]
	var x: float = roof[2]
	var f: float = roof[1]
	var r: float = roof[3]
	var trim := {"side": "trim", "top": "trim"}
	var metal := {"side": "trim", "top": "chrome"}
	match sp["cat"]:
		"tractor":
			_farm_parts(sp, b, d)
			return
		"truck":
			_truck_parts(sp, b, d)
			return
		"van", "bus":
			_transit_parts(sp, b, d, liv, opt)
			return
	var hood: Array = sp["anchors"]["hood"]
	var h: float = hood[4]
	var nose: float = b[1]["z"][0]
	var belt: float = sp["belt"]
	var style: String = LOCAL_MODELS[id][0] if LOCAL_MODELS.has(id) else ""
	var classic := style in ["round", "twin", "estate", "limo"] or id in ["old_sedan", "old_wagon", "ute68", "luxury", "state_limo"]
	var sport := style in ["coupe", "lift"] or id in ["coupe", "fastback90", "targa", "hatch90"]
	var wide := style in ["field", "panel"] or id in ["suv", "pickup", "scout"]
	var w := float(sp["W"]) * 0.5
	if style in ["round", "twin", "field", "limo"] or id in ["micro", "old_sedan", "old_wagon", "hatch90", "scout"]:
		for side: float in [-1.0, 1.0]:
			var lens := side * (w - 0.34)
			d.append({"circle": [lens, nose + 0.131, 0.124], "y": belt, "role": "trim"})
			d.append({"circle": [lens, nose + 0.131, 0.094], "y": belt, "role": "light"})
			if style in ["twin", "limo"]:
				var inner := lens - side * 0.215
				d.append({"circle": [inner, nose + 0.131, 0.096], "y": belt, "role": "light"})
	elif sport or id in ["hatch", "cross"]:
		d.append(_dr(-w + 0.39, -nose - 0.13, w - 0.39, -nose - 0.059, belt, "#862b25"))
	var grille := 0.31 if id in ["city_pod", "micro"] else (0.46 if wide else 0.38)
	var depth := 0.29 if classic or wide else 0.17
	b.append(_b(grille, nose - 0.032, nose + 0.012, belt - depth, belt - 0.018, metal if classic else trim))
	if classic or wide:
		var n := 9 if id == "state_limo" else 5
		for i in n:
			var u := lerpf(-grille + 0.06, grille - 0.06, float(i) / (n - 1))
			d.append(_pd("z", nose - 0.036, _prect(u - 0.022, belt - depth + 0.025, u + 0.022, belt - 0.04), "chrome" if classic else "dark", false))
	else:
		d.append(_pd("z", nose - 0.036, _prect(-grille + 0.04, belt - 0.1, grille - 0.04, belt - 0.07), "red" if sport else "chrome", false))
	var sill: float = b[1]["y"][0] if id == "pickup" else b[0]["y"][0]
	var front: Dictionary = sp["axles"][0]
	var rear: Dictionary = sp["axles"][1]
	var z0 := float(front["z"]) + float(front["r"]) + 0.09
	var z1 := float(rear["z"]) - float(rear["r"]) - 0.09
	for side: float in [-1.0, 1.0]:
		var sx := side * (w - 0.014)
		b.append(_bx(sx - 0.055, sx + 0.055, z0, z1, sill, sill + (0.15 if wide else 0.085), metal if classic or wide else trim))
		if classic:
			var edge := side * (x - 0.045)
			d.append(_dr(edge - 0.022, f + 0.09, edge + 0.022, r - 0.09, y, "chrome"))
		if liv.begins_with("taxi"):
			for i in 6:
				var u := side * 0.33 + (i % 2) * 0.085
				var z := float(hood[1]) + 0.16 + i * 0.085
				d.append(_dr(u - 0.043, z, u + 0.043, z + 0.085, h, "white" if liv == "taxi_k" else "dark"))
	if liv in ["police", "patrol"]:
		for u: float in [-0.38, 0.38]:
			b.append(_bx(u - 0.105, u + 0.105, nose - 0.044, nose + 0.01, belt - 0.39, belt - 0.31, {"side": "#305adb", "top": "chrome"}))
	match id:
		"mewa":
			b.append(_b(x - 0.045, f + 0.045, r - 0.045, y, y + 0.044, {"r": 0.23, "top": "#e9dbad", "side": "chrome"}))
			b.append(_b(0.03, nose + 0.26, hood[3], h, h + 0.045, metal))
		"bosto":
			b.append(_b(x + 0.017, f + 0.92, r, y, y + 0.183, {"r": 0.11, "in": [0.21, 0.05, 0.04], "top": "#cbc9bc"}))
			for j in 3:
				var z := f + 1.27 + j * 0.396
				b.append(_b(x - 0.12, z, z + 0.06, y + 0.183, y + 0.213, metal))
		"garbuska":
			var end: float = b[2]["z"][1]
			for i in 12:
				var t := float(i) / 12.0
				var z := lerpf(r, end, t)
				var level := lerpf(float(b[2]["y"][1]), belt, t)
				b.append(_b(0.036, z - 0.018, z + (end-r)/12.0, level - 0.091, level + 0.019, metal))
			for u: float in [-0.49, 0.49]:
				b.append(_bx(u-0.09, u+0.09, nose+0.26, hood[3], h, h+0.078, {"r": 0.08, "in": [0.1, 0.35, 0.058]}))
		"stolica":
			b.append(_b(x - 0.047, f + 0.53, r - 0.044, y, y + 0.038, {"r": 0.085, "side": "chrome", "top": "#463534"}))
			b.append(_b(0.53, -nose - 0.39, -nose - 0.26, belt + 0.05, belt + 0.123, metal))
		"vistula":
			for z: float in [f + 0.32, r - 0.37]:
				b.append(_b(x + 0.06, z, z + 0.073, y + 0.057, y + 0.105, metal))
			for u: float in [-0.38, 0.38]:
				b.append(_bx(u-0.125, u+0.125, f+0.08, r-0.09, y+0.105, y+0.16, {"r": 0.115, "top": "#945937", "side": "trim"}))
		"tarpan":
			b.append(_b(x, f + 1.13, r, y, y + 0.104, {"side": "trim", "top": "#575844", "r": 0.067}))
			for i in 4:
				var z := lerpf(f + 1.21, r - 0.11, i / 3.0)
				b.append(_b(x, z, z + 0.066, y + 0.104, y + 0.139, trim))
		"puszcza":
			b.append(_b(x - 0.14, f + 0.04, r - 0.075, y, y + 0.099, {"top": "#4c5445", "side": "trim"}))
			b.append(_b(0.42, f + 0.33, f + 1.17, y + 0.099, y + 0.174, {"r": 0.398, "top": "#73755e", "side": "dark"}))
			for u: float in [-0.41, 0.41]:
				b.append(_bx(u-0.084, u+0.084, r-0.782, r-0.167, y + 0.099, y + 0.164, trim))
		"kropla":
			b.append(_b(x - 0.067, f + 0.123, r - 0.109, y, y + 0.047, {"r": 0.325, "side": "trim", "top": "#822535"}))
			for j in 4:
				var z := r - 0.51 + j * 0.085
				b.append(_b(0.26, z, z + 0.028, y + 0.047, y + 0.068, {"top": "#58222a"}))
		"odra":
			for z: float in [f+0.18, r-0.28]:
				b.append(_b(x + 0.024, z, z+0.1, y+0.054, y+0.147, trim))
			for i in 4:
				var u := -0.417 + i * 0.278
				b.append(_bx(u-0.105, u+0.105, f+0.075, f+0.226, y+0.094, y+0.254, {"front": "light", "top": "trim", "r": 0.045}))
			b.append(_b(0.292, nose+0.457, hood[3]-0.055, h, h+0.13, {"front": "dark", "in": [0.045, 0.35, 0.045]}))
		"step":
			b.append(_b(x-0.155, f+0.17, f+0.941, y, y+0.042, {"top": "glass", "r": 0.108}))
			for z: float in [r-1.026, r-0.261]:
				b.append(_b(x+0.07, z, z+0.09, y+0.063, y+0.141, metal))
		"iskra":
			b.append(_b(x, r-0.24, r+0.114, y, y+0.087, {"top": "paint", "front": "trim", "back": "red"}))
			b.append(_b(x-0.1, f+0.513, f+0.567, y, y+0.028, metal))
		"trakt":
			if liv == "":
				b.append(_b(x-0.072, f+0.09, r-0.107, y, y+0.045, {"top": "glass", "r": 0.115}))
			b.append(_b(0.581, nose-0.044, nose+0.013, belt-0.427, belt-0.042, trim))
			for i in 5:
				var level := belt-0.383+i*0.069
				b.append(_b(0.51, nose-0.048, nose-0.042, level, level+0.021, metal))
		"morawa":
			for u: float in [-0.50, 0.50]:
				b.append(_bx(u-0.075, u+0.075, nose+0.31, hood[3], h, h+0.051, {"r": 0.06, "in": [0.14,0.0,0.043]}))
			b.append(_b(x+0.037, r-0.109, r+0.129, y, y+0.081, trim))
		"wektor":
			b.append(_b(0.824, -nose-0.253, -nose-0.108, belt+0.053, belt+0.141, {"r": 0.059,"top": "trim"}))
			if liv == "":
				b.append(_b(x-0.17, f+0.112, f+0.634, y, y+0.035, {"r": 0.051,"top": "glass"}))
		"grot", "zar", "zar_am":
			var end := -nose - 0.06
			var height := belt
			b.append(_b(w-0.09, end-0.16, end, height, height+0.12, {"top": "paint", "side": "paint"}))
			if id == "grot":
				for u: float in [-0.31, 0.31]:
					d.append(_dr(u-0.16, nose+0.22, u+0.16, hood[3]-0.04, h, "trim"))
			else:
				b.append(_b(0.24, hood[3]-0.73, hood[3]-0.09, h, h+0.11, {"in": [0.07, 0.28, 0.04], "front": "dark"}))
				if id == "zar_am":
					for side: float in [-1.0, 1.0]:
						for i in 5:
							var z := nose+0.32+i*0.12
							var u := side*(0.62-i*0.063)
							d.append(_dr(u-0.12, z, u+0.12, z+0.079, h, "#dfaa48"))
		"zajac", "polo":
			b.append(_b(w-0.09, nose-0.044, nose+0.015, belt-0.25, belt, trim))
			for side: float in [-1.0, 1.0]:
				var u := side*(w-0.29)
				d.append({"circle": [u, nose+0.13, 0.108], "y": belt, "role": "light"})
		"morawa_rs", "szlak_x", "luk", "stolica_gt":
			d.append(_dr(-w+0.21, -nose-0.115, w-0.21, -nose-0.062, belt, "#ac2220"))
			b.append(_b(w-0.26, nose-0.045, nose, belt-0.23, belt-0.04, trim))
		"bawaria":
			for u: float in [-0.17, 0.17]:
				b.append(_bx(u-0.15, u+0.15, nose-0.044, nose, belt-0.27, belt, metal))
		"sedan", "luxury", "state_limo":
			var deck: Array = sp["anchors"]["rear"]
			var z: float = deck[3]
			var top: float = deck[4]
			b.append(_b(w - 0.28, z - 0.12, z + 0.045, top, top + 0.055, metal if classic else {"side": "trim", "top": "paint"}))
			if classic:
				d.append(_dr(-0.027, hood[1] + 0.14, 0.027, hood[3] - 0.04, h, "chrome"))
			if id == "state_limo":
				b.append(_b(x - 0.01, f + 0.78, f + 0.86, y, y + 0.035, metal))
			elif id == "luxury":
				d.append(_dr(-x + 0.09, f + 0.1, x - 0.09, r - 0.16, y, "glass", {"r": 0.12}))
			else:
				for u: float in [-0.44, 0.34]:
					d.append(_dr(u, hood[1] + 0.18, u + 0.1, hood[3] - 0.06, h, "paint", {"shade": 0.76}))
		"micro", "city_pod":
			if opt != "rack":
				d.append(_dr(-x + 0.08, f + 0.11, x - 0.08, r - 0.14, y, "#443b32" if id == "micro" else "glass", {"r": 0.14}))
			if id == "micro":
				for i in 3:
					var z := -0.98 + i * 0.09
					d.append(_dr(-0.28, z, 0.28, z + 0.045, h, "trim"))
			else:
				b.append(_b(x, r - 0.1, r + 0.12, y, y + 0.075, trim))
		"hatch", "hatch90", "fastback90", "cross":
			if opt != "lip":
				b.append(_b(x + 0.035, r - 0.12, r + (0.22 if sport else 0.115), y, y + 0.085,
					{"side": "trim", "top": "paint" if id == "hatch" else "trim", "in": [0.06, 0.0, 0.04]}))
			if id == "hatch":
				b.append(_b(0.055, r - 0.43, r - 0.19, y, y + 0.105, {"side": "trim", "top": "trim", "in": [0.15, 0.0, 0.025]}))
				for u: float in [-0.46, 0.18]:
					d.append(_dr(u, hood[3] - 0.16, u + 0.28, hood[3] - 0.06, h, "trim"))
			elif id == "fastback90":
				for i in 4:
					var z := -1.42 + i * 0.1
					d.append(_dr(-0.45, z, -0.1, z + 0.053, h, "trim"))
			elif id == "hatch90":
				d.append(_dr(0.24, f + 0.05, 0.42, r - 0.13, y, "trim"))
			elif id == "cross" and liv == "" and opt != "twotone":
				d.append(_dr(-x + 0.13, f + 0.08, x - 0.13, r - 0.16, y, "glass", {"r": 0.16}))
		"old_wagon", "scout", "wagon", "suv", "mpv":
			if opt != "rails":
				for u: float in [-x + 0.08, x - 0.08]:
					b.append(_bx(u - 0.04, u + 0.04, f + 0.12, r - 0.12, y, y + 0.08, metal if classic else trim))
				if id in ["old_wagon", "scout"]:
					for z: float in [f + 0.19, r - 0.28]:
						b.append(_b(x, z, z + 0.09, y + 0.08, y + 0.14, metal))
					for u: float in [-0.29, 0.0, 0.29]:
						b.append(_bx(u - 0.047, u + 0.047, f + 0.14, r - 0.14, y + 0.14, y + 0.18, {"side": "trim", "top": "#a67849" if classic else "trim"}))
			if id == "wagon" and opt != "box" and liv == "":
				for z: float in [f + 0.24, r - 0.32]:
					var height := y + (0.045 if opt == "rails" else 0.08)
					b.append(_b(x - 0.025, z, z + 0.08, height, height + 0.055, metal))
			if id == "mpv":
				for z: float in [f + 0.17, r - 0.94]:
					d.append(_dr(-x + 0.16, z, x - 0.16, z + 0.76, y, "glass", {"r": 0.1}))
			if wide:
				b.append(_b(0.33, hood[1] + 0.19, hood[3] - 0.06, h, h + 0.085, {"in": [0.19, 0.03, 0.06], "front": "trim", "tshade": 0.8}))
		"coupe", "targa":
			for u: float in [-0.5, 0.27]:
				b.append(_bx(u, u + 0.23, -1.47, -0.81, h, h + 0.07, {"in": [0.04, 0.28, 0.03], "front": "dark", "top": "trim"}))
			if id == "targa":
				b.append(_b(x + 0.025, r - 0.19, r + 0.015, y, y + 0.055, metal))
		"old_sedan":
			d.append(_dr(-x + 0.08, f + 0.06, x - 0.08, r - 0.06, y, "#514238", {"r": 0.08}))
			for u: float in [-0.42, 0.42]:
				b.append(_bx(u - 0.042, u + 0.042, nose - 0.043, nose + 0.06, belt - 0.52, belt - 0.24, metal))
		"pickup", "ute68":
			var rail := lift_y(sp, 1.0 if id == "pickup" else 0.9)
			for u: float in [-w + 0.06, w - 0.06]:
				b.append(_bx(u - 0.045, u + 0.045, 1.01, -nose - 0.1, rail, rail + 0.065, metal))
				if id == "pickup":
					b.append(_bx(u - 0.05, u + 0.05, 1.05, 1.22, rail + 0.065, y, trim))
			if id == "pickup":
				b.append(_b(w - 0.01, 1.05, 1.22, y, y + 0.09, metal))
		"panel":
			var top := lift_y(sp, 1.45)
			for u: float in [-0.56, -0.28, 0.0, 0.28, 0.56]:
				b.append(_bx(u - 0.036, u + 0.036, 0.63, 1.97, top, top + 0.045, {"top": "paint2", "side": "trim"}))
			d.append(_pd("z", 2.086, _prect(-0.022, belt, 0.022, top), "trim", false))


static func _truck_parts(sp: Dictionary, b: Array, d: Array) -> void:
	var id: String = sp["id"]
	var roof: Dictionary = b[3]
	var y: float = roof["y"][1]
	var f: float = roof["z"][0]
	var nose: float = b[1]["z"][0]
	var belt: float = sp["belt"]
	var metal := {"side": "trim", "top": "chrome"}
	var rubber := {"side": "dark", "top": "trim"}
	b.append(_b(0.99, f - 0.28, f + 0.04, y - 0.095, y + 0.01, rubber))
	for i in 5:
		var x := (i - 2) * 0.36
		b.append(_bx(x - 0.065, x + 0.065, f - 0.25, f - 0.12, y + 0.01, y + 0.076, {"side": "amber", "top": "amber"}))
	b.append(_b(0.55, nose - 0.026, nose + 0.018, belt - 0.67, belt - 0.19, rubber))
	for i in 3:
		var v := belt - 0.6 + i * 0.155
		d.append(_pd("z", nose - 0.032, _prect(-0.49, v, 0.49, v + 0.046), "chrome", false))
	for side: float in [-1.0, 1.0]:
		var x := side * 0.96
		b.append(_bx(x - 0.15, x + 0.15, -1.25, 0.19, lift_y(sp, 0.48), lift_y(sp, 0.79), {"side": "#959692", "top": "trim"}))
	for z: float in [-1.08, -0.12]:
		d.append(_pd("x", 1.116, _prect(z, lift_y(sp, 0.48), z + 0.08, lift_y(sp, 0.79)), "trim"))
	match id:
		"box_truck", "curtain":
			var rise := 0.49 if id == "box_truck" else 0.88
			b.append(_b(0.87, f + 0.05, roof["z"][1], y, y + rise, {"in": [0.55, 0.0, 0.06], "r": 0.07}))
			var top: float = b[4]["y"][1]
			var edge := float(b[4]["x"][1]) - 0.09
			for u: float in [-edge, edge]:
				d.append(_dr(u - 0.05, b[4]["z"][0] + 0.12, u + 0.05, b[4]["z"][1] - 0.32, top, "trim"))
			if id == "box_truck":
				b.append(_b(0.763, -1.592, -0.284, top, top+0.171, {"r": 0.118, "side": "trim", "top": "#e0e0df"}))
				for i in 2:
					d.append({"circle": [-0.357+i*0.714, -0.93, 0.277], "y": top+0.171, "role": "trim"})
			if id == "curtain":
				for i in 9:
					var z := -2.94 + i * 0.94
					d.append(_pd("x", 1.282, _prect(z, lift_y(sp, 0.95), z + 0.075, lift_y(sp, 1.46)), "trim"))
		"tipper":
			for i in 5:
				var z := -1.58 + i * 1.28
				for u: float in [-1.25, 1.25]:
					b.append(_bx(u - 0.038, u + 0.038, z, z + 0.13, lift_y(sp, 1.04), lift_y(sp, 2.21), metal))
			b.append(_b(1.2, -2.0, -1.74, lift_y(sp, 2.2), lift_y(sp, 2.29), rubber))
		"timber":
			for z: float in [-2.3, 0.9, 3.92]:
				b.append(_b(0.92, z, z + 0.125, lift_y(sp, 2.55), lift_y(sp, 2.59), {"top": "#d68b31", "side": "trim"}))
		"fire_truck":
			for i in 12:
				var z := -1.3 + i * 0.403
				b.append(_b(0.76, z, z+0.066, y+0.068, y+0.124, metal))
			for u: float in [-0.79, 0.79]:
				b.append(_bx(u - 0.12, u + 0.12, -1.39, 3.4, y, y + 0.14, metal))
			for i in 5:
				var z := -1.89 + i * 1.17
				d.append(_pd("x", 1.207, _prect(z, lift_y(sp, 1.2), z + 1.02, lift_y(sp, 2.18)), "#aaa9a1"))
				d.append(_pd("x", 1.211, _prect(z + 0.3, lift_y(sp, 1.27), z + 0.72, lift_y(sp, 1.35)), "trim"))
		"garbage":
			var top := lift_y(sp, 2.4)
			for z: float in [-1.68, 0.53, 2.74]:
				b.append(_b(0.87, z, z + 0.17, top, top + 0.1, rubber))
			b.append(_b(0.82, 3.84, 4.19, top - 0.08, top + 0.09, metal))
		"tanker":
			var top := lift_y(sp, 2.79)
			for u: float in [-0.44, 0.44]:
				b.append(_bx(u - 0.045, u + 0.045, -1.05, 2.98, top, top + 0.095, metal))
			for z: float in [-0.87, 0.86, 2.65]:
				d.append(_pd("x", 1.096, _prect(z, lift_y(sp, 1.07), z + 0.13, lift_y(sp, 1.97)), "trim"))
		"flatbed", "recovery":
			var base := lift_y(sp, 1.03)
			var high := lift_y(sp, 2.36)
			for u: float in [-0.95, 0.95]:
				b.append(_bx(u - 0.075, u + 0.075, -1.69, -1.54, base, high, rubber))
			b.append(_b(1.05, -1.69, -1.54, high, high + 0.13, metal))
			if id == "recovery":
				for u: float in [-0.74, 0.74]:
					b.append(_bx(u - 0.11, u + 0.11, -1.69, -1.54, high + 0.13, high + 0.24, {"side": "amber", "top": "amber"}))


static func _farm_parts(sp: Dictionary, b: Array, d: Array) -> void:
	var big: bool = sp["id"] == "tractor_big"
	b.append({"mudguards": sp["axles"][1], "cab_half": b[3]["x"][1]})
	var orchard: bool = sp["id"] == "orchard"
	var y: float = sp["roof"]
	var h: float = b[1]["y"][1]
	var x := 0.34 if big else 0.21
	var f := -1.88 if big else -1.43
	var z := -0.8 if big else -0.97
	var metal := {"side": "trim", "top": "chrome"}
	if not big:
		b[2] = _bx(x - 0.045, x + 0.045, z - 0.045, z + 0.045, h, y - 0.13, metal)
	else:
		b.append(_bx(x - 0.05, x + 0.05, z - 0.05, z + 0.05, h, y - 0.13, metal))
	b.append(_bx(x - 0.09, x + 0.09, z - 0.09, z + 0.09, h + 0.12, y - 0.39, {"side": "trim", "top": "trim"}))
	b.append(_bx(x - 0.08, x + 0.08, z - 0.08, z + 0.12, y - 0.13, y - 0.065, metal))
	for i in 5:
		var u := f + i * (0.165 if big else 0.099)
		d.append(_dr(-0.27 if big else -x - 0.04, u, x - 0.11, u + 0.054, h + 0.11 if big else h, "chrome" if big else "trim"))
	var edge := 0.92 if big else 0.66
	var front := -0.5 if big else -0.2
	b.append(_b(edge, front - 0.14, front + 0.09, y - 0.09, y + 0.015, {"top": "#e6bc46" if orchard else "#ded9c6", "side": "trim"}))
	for u: float in [-edge + 0.15, edge - 0.15]:
		b.append(_bx(u - 0.09, u + 0.09, front - 0.135, front, y + 0.015, y + 0.13, {"side": "trim", "front": "light", "top": "trim"}))
	if big:
		b.append(_b(0.4, -2.09, -1.16, h, h + 0.11, {"in": [0.19, 0.0, 0.08], "top": "trim"}))
		for i in 5:
			var u := -0.48 + i * 0.22
			d.append(_pd("z", -2.457, _prect(u, lift_y(sp, 0.85), u + 0.075, lift_y(sp, 1.36)), "dark", false))
	elif orchard:
		for u: float in [-0.46, 0.46]:
			b.append(_bx(u - 0.056, u + 0.056, 1.17, 1.87, lift_y(sp, 1.66), lift_y(sp, 1.71), metal))
	else:
		b.append(_b(0.29, -1.69, -1.48, lift_y(sp, 0.52), lift_y(sp, 0.8), metal))


static func _transit_parts(sp: Dictionary, b: Array, d: Array, liv: String, opt: String) -> void:
	var id: String = sp["id"]
	var roof: Array = sp["anchors"]["roof"]
	var y: float = roof[4]
	var f: float = roof[1]
	var r: float = roof[3]
	var x: float = roof[2]
	var trim := {"side": "trim", "top": "trim"}
	var metal := {"side": "trim", "top": "chrome"}
	var nose: float = b[0]["z"][0]
	var belt: float = sp["belt"]
	if id in ["bus", "shuttle", "minibus"]:
		var sign := -6.0 if id == "bus" else -2.63
		var sy := lift_y(sp, 3.0 if id == "bus" else 2.2)
		if id != "shuttle":
			b.append(_b(0.86, sign - 0.035, sign + 0.55, sy - 0.07, sy + 0.19, trim))
		else:
			sy -= 0.19
		for i in 7:
			var u := -0.69 + i * 0.19
			d.append(_pd("z", sign - (0.006 if id == "shuttle" else 0.041), _prect(u, sy, u + 0.14, sy + 0.11), "amber", false))
		b.append(_b(0.58, nose - 0.03, nose + 0.02, belt - 0.43, belt - 0.2, metal))
		if id == "bus":
			for z: float in [-2.65, 2.15]:
				var top := lift_y(sp, 3.14)
				d.append({"circle": [0.0, z, 0.56], "y": top, "role": "trim"})
				d.append({"circle": [0.0, z, 0.21], "y": top, "role": "chrome"})
			for i in 6:
				var v := lift_y(sp, 1.65) + i * 0.17
				d.append(_pd("z", 6.006, _prect(-0.88, v, 0.88, v + 0.078), "trim", false))
			for u: float in [-1.12, 1.12]:
				d.append(_dr(u - 0.065, -5.68, u + 0.065, 5.68, y, "paint"))
		elif id == "minibus":
			for z: float in [-1.15, 1.64]:
				b.append(_b(0.54, z, z + 0.86, y, y + 0.11, {"side": "trim", "top": "glass", "r": 0.09}))
		else:
			d.append({"circle": [0.0, 0.08, 0.39], "y": y, "role": "trim"})
			d.append({"circle": [0.0, 0.08, 0.14], "y": y, "role": "chrome"})
		return
	if id == "camper":
		for z: float in [-1.4, -0.73]:
			b.append(_b(0.68, z, z + 0.59, y, y + 0.05, {"side": "chrome", "top": "#293547"}))
			for i in 5:
				var u := -0.46 + i * 0.23
				d.append(_dr(u, z, u + 0.021, z + 0.59, y + 0.05, "chrome"))
		for i in 2:
			var v := lift_y(sp, 0.77 + i * 0.11)
			d.append(_pd("x", 1.006, _prect(-0.71, v, 2.75, v + 0.11), "#be652d" if i == 0 else "#e1b254"))
		return
	if liv == "" and opt in ["", "combi"]:
		if id == "van_small":
			b.append(_b(x-0.157, f+0.193, f+1.251, y, y+0.064, {"r": 0.146, "top": "glass", "side": "trim"}))
		if id == "van":
			for z: float in [f+0.56, r-0.742]:
				b.append(_b(x-0.015, z, z+0.098, y+0.062, y+0.131, metal))
		var count := 3 if id == "van_small" else 5
		for i in count:
			var u := (i - (count - 1) * 0.5) * 0.25
			b.append(_bx(u - 0.045, u + 0.045, f + (1.39 if id == "van_small" else 0.32), r - 0.37, y, y + 0.043, {"side": "trim", "tshade": 0.79}))
		if id == "high_van":
			b.append(_b(0.44, r - 1.33, r - 0.53, y + 0.043, y + 0.18, {"side": "trim", "top": "chrome", "r": 0.1}))
			for i in 5:
				var z := r - 1.22 + i * 0.13
				d.append(_dr(-0.31, z, 0.31, z + 0.067, y + 0.18, "trim"))
	if opt not in ["rack", "ladder"]:
		for u: float in [-x + 0.075, x - 0.075]:
			b.append(_bx(u - 0.04, u + 0.04, f + 0.11, r - 0.27, y, y + 0.066, metal if id == "high_van" else trim))
	if id == "high_van":
		for i in 4:
			var v := lift_y(sp, 2.24) + i * 0.093
			d.append(_pd("z", 3.006 - (v - lift_y(sp, 2.18)) * 0.06 / (y - lift_y(sp, 2.18)), _prect(-0.49, v, 0.49, v + 0.041), "trim", false))
	elif id == "van":
		for u: float in [-0.62, 0.62]:
			b.append(_bx(u - 0.047, u + 0.047, 2.99, 3.035, lift_y(sp, 0.64), lift_y(sp, 1.95), metal))
	else:
		b.append(_b(0.49, r - 0.15, r + 0.043, y, y + 0.055, trim))
	for u: float in [-0.33, 0.33]:
		b.append(_bx(u - 0.13, u + 0.13, nose - 0.039, nose + 0.025, belt - 0.56, belt - 0.45, {"side": "trim", "front": "light"}))


static func _b(hx: float, z0: float, z1: float, y0: float, y1: float, o: Dictionary = {}) -> Dictionary:
	var d := {"x": [-hx, hx], "z": [z0, z1], "y": [y0, y1]}
	d.merge(o, true)
	return d


static func _bx(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, o: Dictionary = {}) -> Dictionary:
	var d := {"x": [x0, x1], "z": [z0, z1], "y": [y0, y1]}
	d.merge(o, true)
	return d


static func _tub(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, t: float, role: String) -> Array:
	var o := {"side": role, "top": role, "shade": 0.88}
	return [_bx(x0, x0 + t, z0, z1, y0, y1, o), _bx(x1 - t, x1, z0, z1, y0, y1, o),
		_bx(x0 + t, x1 - t, z0, z0 + t, y0, y1, o), _bx(x0 + t, x1 - t, z1 - t, z1, y0, y1, o)]


static func _dr(x0: float, z0: float, x1: float, z1: float, y: float, role: String, o: Dictionary = {}) -> Dictionary:
	var d := {"rect": [x0, z0, x1, z1], "y": y, "role": role}
	d.merge(o, true)
	return d


static func _ax(z: float, r: float, w: float, x: float, pair: int, dual := false) -> Dictionary:
	return {"z": z, "r": r, "w": w, "x": x, "pair": pair, "dual": dual}


static func _gears(n: int, kind := "car") -> PackedFloat32Array:
	if kind == "truck":
		return PackedFloat32Array([6.4, 3.9, 2.4, 1.5, 1.0])
	if kind == "tractor":
		return PackedFloat32Array([6.0, 3.6, 2.2, 1.4, 1.0])
	if kind == "moto":
		return PackedFloat32Array([2.6, 1.9, 1.5, 1.25, 1.1, 1.0])
	if kind == "old":
		return PackedFloat32Array([3.6, 2.2, 1.5, 1.0])
	if kind == "diesel":
		return PackedFloat32Array([3.8, 2.2, 1.5, 1.1, 0.85, 0.7])
	return PackedFloat32Array([3.3, 2.1, 1.45, 1.1, 0.88])


static func _ph(cls: String, mass: float, over: Dictionary = {}) -> Dictionary:
	var p := {"vehicle_mass": mass, "rolling_coef": 0.013}
	match cls:
		"car":
			p.merge({"accel_k": 1.25, "brake_torque_force": mass * 11.0, "handbrake_force": mass * 5.2, "tire_mu": 1.25, "steer_max": 0.62,
				"steer_rate": 3.2, "gears": _gears(5), "redline": 6500.0, "peak_rpm": 3800.0, "idle_rpm": 900.0,
				"drag_coef": 0.42, "max_hp": 700.0, "fuel_capacity": 50.0}, true)
		"old":
			p.merge({"accel_k": 1.25, "brake_torque_force": mass * 10.0, "handbrake_force": mass * 5.0, "tire_mu": 1.1, "steer_max": 0.62,
				"steer_rate": 3.0, "gears": _gears(4, "old"), "redline": 5500.0, "peak_rpm": 3200.0, "idle_rpm": 850.0,
				"drag_coef": 0.5, "max_hp": 600.0, "fuel_capacity": 45.0}, true)
		"diesel":
			p.merge({"accel_k": 1.25, "brake_torque_force": mass * 11.0, "handbrake_force": mass * 5.2, "tire_mu": 1.22, "steer_max": 0.62,
				"steer_rate": 3.0, "gears": _gears(6, "diesel"), "redline": 4800.0, "peak_rpm": 2200.0, "idle_rpm": 800.0,
				"drag_coef": 0.45, "max_hp": 750.0, "fuel_capacity": 60.0}, true)
		"van":
			p.merge({"accel_k": 1.25, "brake_torque_force": mass * 10.0, "handbrake_force": mass * 5.0, "tire_mu": 1.15, "steer_max": 0.66,
				"steer_rate": 2.8, "gears": _gears(6, "diesel"), "redline": 4500.0, "peak_rpm": 2000.0, "idle_rpm": 800.0,
				"drag_coef": 0.7, "max_hp": 900.0, "fuel_capacity": 80.0}, true)
		"truck":
			p.merge({"accel_k": 1.15, "brake_torque_force": mass * 8.0, "handbrake_force": mass * 3.5, "tire_mu": 1.02, "steer_max": 0.72,
				"steer_rate": 2.2, "steer_return": 3.5, "gears": _gears(5, "truck"), "redline": 2400.0, "peak_rpm": 1400.0,
				"idle_rpm": 600.0, "shift_time": 0.35, "drag_coef": 1.5, "yaw_inertia_k": 1.0, "cornering_drag": 0.1,
				"max_hp": 1600.0, "fuel_capacity": 200.0}, true)
		"tractor":
			p.merge({"accel_k": 1.15, "brake_torque_force": mass * 9.0, "handbrake_force": mass * 4.0, "tire_mu": 1.0, "steer_max": 0.75,
				"steer_rate": 2.2, "steer_return": 3.5, "gears": _gears(5, "tractor"), "redline": 2400.0, "peak_rpm": 1500.0,
				"idle_rpm": 700.0, "shift_time": 0.4, "drag_coef": 0.9, "max_hp": 1200.0, "fuel_capacity": 120.0}, true)
		"moto":
			p.merge({"brake_torque_force": mass * 8.0, "handbrake_force": mass * 3.0, "tire_mu": 1.45, "steer_max": 0.5,
				"steer_rate": 4.0, "steer_return": 6.0, "gears": _gears(6, "moto"), "redline": 11000.0, "peak_rpm": 8500.0,
				"idle_rpm": 1200.0, "drag_coef": 0.22, "max_hp": 250.0, "fuel_capacity": 15.0, "stability": 2.4}, true)
		"bike":
			p.merge({"brake_torque_force": mass * 8.0, "handbrake_force": mass * 2.0, "tire_mu": 1.0, "steer_max": 0.5,
				"steer_rate": 4.0, "steer_return": 6.0, "gears": PackedFloat32Array([2.4, 1.6, 1.0]), "redline": 140.0,
				"peak_rpm": 60.0, "idle_rpm": 20.0, "reverse_ratio": 2.4, "drag_coef": 0.3, "rolling_coef": 0.01,
				"max_hp": 80.0, "fuel_capacity": 1.0, "stability": 2.4, "shift_time": 0.1}, true)
	p.merge(over, true)
	return p


static func _car(o: Dictionary) -> Dictionary:
	var L: float = o.get("L", 4.4)
	var W: float = o.get("W", 1.85)
	var hl := L * 0.5
	var hw := W * 0.5
	var bhl: float = o.get("bhl", hl)
	var sill: float = o.get("sill", 0.26)
	var y0: float = o.get("y0", 0.36)
	var belt: float = o.get("belt", 0.70)
	var gy: float = o.get("gy", 1.04)
	var roof: float = o.get("roof", 1.10)
	var gz0: float = o.get("gz0", -0.80)
	var gz1: float = o.get("gz1", 1.30)
	var gin: Array = o.get("gin", [0.42, 0.34, 0.12])
	var gr: float = o.get("gr", 0.12)
	var r: float = o.get("r", 0.22)
	var win: Array = o.get("win", [[-0.78, 0.18], [0.28, 1.0]])
	var gw: float = o.get("gw", hw - 0.125)
	var chrome: bool = o.get("chrome", false)
	var bn: float = o.get("bonnet", 0.0)
	var bt: float = o.get("boot", 0.0)
	var blocks := []
	blocks.append(_b(hw, -bhl, bhl, sill, y0, {"r": r, "side": "trim", "top": ""}))
	blocks.append(_b(hw, -bhl, bhl, y0, belt, {"r": r}))
	blocks.append(_b(gw, gz0, gz1, belt, gy, {"r": gr, "in": gin, "front": "glass", "back": "glass", "win": win, "top": ""}))
	var rx: float = gw - float(gin[2])
	var rz0: float = gz0 + float(gin[0])
	var rz1: float = gz1 - float(gin[1])
	blocks.append(_b(rx, rz0, rz1, gy, roof, {"r": gr, "lift": 0.12}))
	# Keep the fascia between the rounded corners and above the bumper.
	var grille_w := minf(hw - r - 0.03, hw * (0.50 if chrome else 0.42))
	var grille_y := belt - 0.065
	blocks.append(_b(grille_w, -bhl - 0.018, -bhl + 0.008, grille_y - 0.040, grille_y + 0.035,
		{"side": "dark", "top": "trim", "r": 0.008}))
	blocks.append(_b(grille_w - 0.035, -bhl - 0.024, -bhl - 0.012, grille_y - 0.005, grille_y + 0.008,
		{"side": "chrome" if chrome else "trim", "top": "chrome" if chrome else "trim"}))
	blocks.append(_b(0.17, bhl - 0.007, bhl + 0.016, grille_y - 0.043, grille_y + 0.035,
		{"side": "dark", "top": "trim", "r": 0.006}))
	blocks.append(_b(0.145, bhl + 0.011, bhl + 0.022, grille_y - 0.031, grille_y + 0.023,
		{"side": "white", "top": "white", "r": 0.004}))
	if bn > 0.0:
		blocks.append(_b(hw - 0.09, -bhl + 0.28, gz0 - 0.05, belt, belt + bn, {"r": 0.08, "in": [0.12, 0.0, 0.07]}))
	if bt > 0.0 and bhl - gz1 > 0.55:
		blocks.append(_b(hw - 0.09, gz1 + 0.06, bhl - 0.28, belt, belt + bt, {"r": 0.08, "in": [0.0, 0.12, 0.07]}))
	var lens_x := hw - 0.44
	var decals := [
		_dr(-0.35, -bhl + 0.45, 0.35, gz0 - 0.1, belt + bn, "paint", {"shade": 0.96, "r": 0.10}),
		_dr(-0.45, -bhl + 0.02, 0.45, -bhl + 0.1, belt, "chrome" if chrome else "trim"),
		_dr(lens_x - 0.14, -bhl + 0.04, lens_x + 0.14, -bhl + 0.15, belt, "light"),
		_dr(-lens_x - 0.14, -bhl + 0.04, -lens_x + 0.14, -bhl + 0.15, belt, "light"),
		_dr(lens_x - 0.14, bhl - 0.15, lens_x + 0.14, bhl - 0.04, belt, "red"),
		_dr(-lens_x - 0.14, bhl - 0.15, -lens_x + 0.14, bhl - 0.04, belt, "red"),
	]
	var anchors := {"roof": [-rx, rz0, rx, rz1, roof], "hood": [-(hw - 0.12), -bhl + 0.3, hw - 0.12, gz0 - 0.08, belt + bn],
		"shoulder": [gw + 0.02, gz0 + 0.62, hw - 0.03, gz1 - 0.38, belt]}
	if bhl - 0.12 - (gz1 + 0.08) > 0.3:
		anchors["rear"] = [-(hw - 0.12), gz1 + 0.1, hw - 0.12, bhl - 0.3, belt + bt]
	var opts := []
	for e in o.get("opts", []):
		opts.append(_car_opt(String(e[0]), float(e[1]), anchors, bhl, belt, hw))
	var lx: float = hw - 0.285
	var s := {"L": L, "W": W, "roof": roof, "belt": belt, "roof_w": rx, "body_h": roof + 0.35, "blocks": blocks,
		"decals": decals, "anchors": anchors, "opts": opts,
		"lamps": {"head": [[lx, belt + 0.02, -(bhl - 0.1)], [-lx, belt + 0.02, -(bhl - 0.1)]],
			"tail": [[lx + 0.02, belt + 0.02, bhl - 0.1], [-lx - 0.02, belt + 0.02, bhl - 0.1]], "size": [0.34, 0.14]},
		"bumpers": {"y": 0.42, "style": "chrome" if chrome else "trim", "w": W * 0.97, "z": [-(bhl - 0.02), bhl - 0.02]},
		"mirrors": [[hw + 0.065, belt + 0.10, gz0 + 0.18], [-hw - 0.065, belt + 0.10, gz0 + 0.18]]}
	return s


static func _car_opt(name: String, p: float, a: Dictionary, bhl: float, belt: float, hw: float) -> Dictionary:
	var roof: Array = a["roof"]
	var rx: float = roof[2]
	var rz0: float = roof[1]
	var rz1: float = roof[3]
	var ry: float = roof[4]
	var o := {"p": p, "name": name, "blocks": [], "decals": []}
	match name:
		"sunroof":
			o["decals"] = [_dr(-rx + 0.14, rz0 + 0.12, rx - 0.14, rz0 + (rz1 - rz0) * 0.55, ry, "glass")]
		"twotone":
			o["decals"] = [_dr(-rx + 0.03, rz0 + 0.03, rx - 0.03, rz1 - 0.03, ry, "paint2")]
		"rack":
			o["blocks"] = [_bx(rx - 0.12, rx - 0.06, rz0 + 0.08, rz1 - 0.08, ry, ry + 0.05, {"side": "trim", "top": "trim"}),
				_bx(-rx + 0.06, -rx + 0.12, rz0 + 0.08, rz1 - 0.08, ry, ry + 0.05, {"side": "trim", "top": "trim"}),
				_b(rx - 0.06, rz0 + 0.15, rz0 + 0.21, ry + 0.05, ry + 0.08, {"side": "trim", "top": "trim"}),
				_b(rx - 0.06, rz1 - 0.21, rz1 - 0.15, ry + 0.05, ry + 0.08, {"side": "trim", "top": "trim"})]
		"rails":
			o["blocks"] = [_bx(rx - 0.1, rx - 0.05, rz0 + 0.1, rz1 - 0.1, ry, ry + 0.045, {"side": "chrome", "top": "chrome"}),
				_bx(-rx + 0.05, -rx + 0.1, rz0 + 0.1, rz1 - 0.1, ry, ry + 0.045, {"side": "chrome", "top": "chrome"})]
		"box":
			var cz := (rz0 + rz1) * 0.5
			o["blocks"] = [_b(0.45, cz - 0.9, cz + 0.9, ry, ry + 0.28, {"r": 0.15, "side": "#2a2a2c", "top": "#2a2a2c", "lift": 0.1})]
		"spare":
			o["blocks"] = [_b(0.34, bhl, bhl + 0.075, 0.55, 1.15, {"r": 0.1, "side": "dark", "top": "dark"})]
		"spoiler":
			var wz := bhl - 0.45
			o["blocks"] = [_b(0.72, wz, wz + 0.2, belt + 0.12, belt + 0.16, {"r": 0.02, "top": "paint2", "side": "paint2"}),
				_bx(0.62, 0.68, wz + 0.04, wz + 0.16, belt, belt + 0.12, {"side": "trim", "top": "trim"}),
				_bx(-0.68, -0.62, wz + 0.04, wz + 0.16, belt, belt + 0.12, {"side": "trim", "top": "trim"})]
		"stripes":
			var hood: Array = a["hood"]
			var d := []
			for sx in [-1.0, 1.0]:
				var xa: float = 0.07 if sx > 0.0 else -0.2
				d.append(_dr(xa, hood[1] + 0.05, xa + 0.13, hood[3], hood[4], "paint2"))
				d.append(_dr(xa, rz0 + 0.02, xa + 0.13, rz1 - 0.02, ry, "paint2"))
				d.append(_dr(xa, a["rear"][1] if a.has("rear") else rz1 + 0.1, xa + 0.13, bhl - 0.3, a["rear"][4] if a.has("rear") else belt, "paint2"))
			o["decals"] = d
	return o


static func _opt(name: String, p: float, blocks: Array = [], decals: Array = [], bar := "") -> Dictionary:
	var o := {"p": p, "name": name, "blocks": blocks, "decals": decals}
	if bar != "":
		o["bar"] = bar
	return o


static func _passenger(shape: Dictionary, mass: float, torque: float, grip: float, speed: float, radius: float, old := false, rear := false) -> Dictionary:
	var s := _car(shape)
	var axle := float(s["L"]) * 0.305
	var track := float(s["W"]) - 0.26
	var x := track * 0.5 + 0.05
	var p := _ph("old" if old else "car", mass, {"peak_torque": torque, "tire_mu": grip, "rear_drive": rear})
	p.erase("drag_coef")
	s.merge({"track": track, "cgf": axle, "cgr": axle, "wr": radius, "phys": p, "vmax_kmh": speed,
		"axles": [_ax(-axle, radius, 0.21, x, 0), _ax(axle, radius, 0.21, x, 1)]}, true)
	if old:
		s["era"] = "old"
		s["palette"] = "old"
	return s


static func _signature(id: String, s: Dictionary) -> void:
	var b: Array = s["blocks"]
	var black := {"side": "trim", "top": "trim"}
	var silver := {"side": "chrome", "top": "chrome"}
	match id:
		"moto_old", "junak":
			var touring := id == "moto_old"
			s["engine"] = {"cyl": 2 if touring else 1, "sound": "petrol"}
			s["vmax_kmh"] = 102.0 if touring else 116.0
			b.append(_b(0.17 if touring else 0.145, -0.48, 0.02, 0.62, 0.87, {"r": 0.13, "top": "paint"}))
			for side: float in [-1.0, 1.0]:
				var x := side * 0.19
				if touring:
					b.append(_bx(x-0.085, x+0.085, 0.31, 0.72, 0.42, 0.69, {"r": 0.045, "top": "#69432c", "side": "#43291c"}))
				if touring or side > 0.0:
					b.append(_bx(x-0.036, x+0.036, -0.22, 0.78, 0.22, 0.3, silver))
		"van_small":
			b[1]["win"].append([-0.48, 0.68])
			s["cargo"]["z0"] = 0.74
			s["opts"] = []
		"van":
			b[1]["in"][0] = 0.86
			b[2]["z"][0] = -1.24
			b.append(_b(0.54, -3.015, -2.97, 0.58, 0.91, black))
		"high_van":
			for i in 4:
				var x := -0.54 + i * 0.36
				b.append(_bx(x-0.035, x+0.035, -0.4, 2.82, 2.6, 2.64, {"top": "paint"}))
		"pickup":
			for x: float in [-0.915, 0.915]:
				b.append(_bx(x-0.07, x+0.07, -1.12, 1.12, 0.32, 0.39, silver))
			b.append(_b(0.51, -2.67, -2.63, 0.67, 0.94, silver))
		"tractor_old":
			b.append(_b(0.29, -1.67, -1.62, 0.71, 1.18, black))
			for i in 6:
				var y := 0.75 + i * 0.075
				b.append(_b(0.27, -1.68, -1.66, y, y+0.021, silver))
		"bus":
			for z: float in [-5.1, -0.4, 4.65]:
				for offset: float in [-0.31, 0.31]:
					var mid := z + offset
					b.append(_bx(1.272, 1.294, mid-0.29, mid+0.29, 0.38, 2.74, {"side": "glass", "top": "trim"}))
		"step":
			s["engine"] = {"cyl": 4, "sound": "diesel"}
			b.append(_b(0.34, 2.21, 2.33, 0.64, 1.32, {"r": 0.07, "side": "dark", "top": "trim"}))
		"grot", "zar", "zar_am", "stolica_gt":
			s["engine"] = {"cyl": 8, "sound": "petrol"}
			s["phys"]["rear_drive"] = true
		"bawaria", "luk", "iskra":
			b[3]["top"] = "glass"
		"zuk_a":
			for axle: Dictionary in s["axles"]:
				var z: float = axle["z"]
				for x: float in [-0.74, 0.74]:
					b.append(_bx(x-0.16, x+0.16, z-0.48, z+0.48, 0.42, 0.81, {"r": 0.15, "in": [0.19, 0.19, 0.04]}))


static func _local_model(id: String, row: Array) -> Dictionary:
	var style: String = row[0]
	var front: float = row[4]
	var rear: float = row[5]
	var roof: float = row[3]
	var old: bool = row[12]
	var classic := style in ["round", "twin", "estate", "limo"]
	var utility := style in ["field", "panel"]
	var two_door := style in ["mini", "vent", "coupe"] or (style != "compact" and float(row[1]) < 3.4)
	var split := front + (1.14 if two_door else 0.96)
	var windows := [[front + 0.09, split]]
	if style == "limo":
		windows.append([split + 0.09, split + 0.92])
		split += 0.92
	if style != "panel" and rear - split > 0.42:
		windows.append([split + 0.09, rear - 0.10])
	var belt := clampf(roof * 0.62, 0.63, 0.86)
	var shape := {"L": row[1], "W": row[2], "roof": roof, "gy": roof - 0.065,
		"gz0": front, "gz1": rear, "gin": [row[6], row[7], 0.055 if utility else 0.105],
		"r": row[8], "gr": minf(0.13, row[8]), "win": windows, "belt": belt,
		"chrome": classic, "bonnet": 0.058 if classic else 0.025, "boot": 0.035}
	match id:
		"mewa", "kropla", "garbuska":
			shape["gr"] = 0.226
			shape["gin"][2] = 0.161 if id != "kropla" else 0.192
			shape["gy"] = roof - 0.117
		"bosto", "puszcza", "tarpan":
			shape["gw"] = float(row[2])*0.5 - 0.064
			shape["gr"] = 0.049
		"trakt", "wektor":
			shape["gin"][2] = 0.155 if id == "trakt" else 0.084
			shape["gr"] = 0.164 if id == "trakt" else 0.075
		"step":
			shape["gin"][1] = 0.24
			shape["gr"] = 0.154
	var radius := 0.35 if utility else clampf(float(row[2]) * 0.17, 0.25, 0.32)
	var car := _passenger(shape, row[9], row[10], 1.04 if old else 1.16, row[11], radius,
		old, old and style not in ["aero", "panel", "round"])
	var top: Array = car["anchors"]["roof"]
	var trim := {"side": "trim", "top": "trim"}
	if style in ["rails", "field", "estate"]:
		for side: float in [-1.0, 1.0]:
			var x := side * (float(top[2]) - 0.09)
			car["blocks"].append(_bx(x-0.027, x+0.027, top[1]+0.12, top[3]-0.12, roof, roof+0.065, trim))
	elif style in ["mini", "vent", "coupe"]:
		for i in 4:
			var z := float(top[3]) - 0.32 + i * 0.056
			car["decals"].append(_dr(-0.31, z, 0.31, z+0.025, roof, "trim"))
	elif style == "lift":
		car["blocks"].append(_b(0.62, rear-0.11, rear+0.045, belt, belt+0.07, trim))
	return car


static func _m_fastback90() -> Dictionary:
	return _passenger({"L": 4.25, "W": 1.71, "gz0": -0.83, "gz1": 1.88, "gin": [0.52, 0.75, 0.1],
		"win": [[-0.74, 0.26], [0.35, 1.42]], "r": 0.12, "bonnet": 0.035}, 1080.0, 124.0, 1.12, 168.0, 0.29, true)


static func _m_hatch90() -> Dictionary:
	return _passenger({"L": 3.64, "W": 1.63, "gz0": -0.66, "gz1": 1.67, "gin": [0.32, 0.12, 0.08],
		"win": [[-0.58, 0.55], [0.65, 1.52]], "r": 0.09, "gr": 0.06}, 895.0, 96.0, 1.09, 151.0, 0.27, true)


static func _m_state_limo() -> Dictionary:
	var s := _passenger({"L": 5.65, "W": 1.99, "gz0": -1.12, "gz1": 1.68, "gin": [0.28, 0.26, 0.08],
		"win": [[-1.0, -0.12], [0.0, 0.54], [0.67, 1.52]], "chrome": true, "r": 0.11, "boot": 0.07,
		"bonnet": 0.06}, 2130.0, 335.0, 1.14, 193.0, 0.35, true, true)
	s["engine"] = {"cyl": 8, "sound": "petrol"}
	s["blocks"][3]["top"] = "dark"
	return s


static func _m_scout() -> Dictionary:
	var s := _passenger({"L": 3.87, "W": 1.84, "gz0": -0.67, "gz1": 1.76, "gin": [0.13, 0.04, 0.04],
		"win": [[-0.58, 0.36], [0.54, 1.52]], "r": 0.06, "gr": 0.04, "belt": 0.9, "gy": 1.49,
		"roof": 1.57, "bonnet": 0.055}, 1640.0, 178.0, 1.04, 129.0, 0.38, true, true)
	s["blocks"][3]["top"] = "#454634"
	s["cgh"] = 0.72
	return s


static func _m_cross() -> Dictionary:
	return _passenger({"L": 4.12, "W": 1.83, "gz0": -0.9, "gz1": 1.88, "gin": [0.55, 0.39, 0.15],
		"win": [[-0.8, 0.21], [0.31, 1.55]], "r": 0.31, "belt": 0.83, "gy": 1.25, "roof": 1.33,
		"opts": [["twotone", 0.32], ["rails", 0.25]]}, 1390.0, 207.0, 1.23, 184.0, 0.34)


static func _m_targa() -> Dictionary:
	var s := _passenger({"L": 4.08, "W": 1.9, "belt": 0.61, "gy": 0.95, "roof": 1.01, "gz0": -0.54,
		"gz1": 1.06, "gin": [0.54, 0.15, 0.14], "win": [[-0.47, 0.82]], "boot": 0.065,
		"r": 0.3}, 1250.0, 288.0, 1.39, 232.0, 0.32, false, true)
	s["blocks"][3]["top"] = "glass"
	for i in 4:
		var z := 1.19 + i * 0.095
		s["decals"].append(_dr(-0.49, z, 0.49, z + 0.047, 0.675, "trim"))
	return s


static func _m_panel() -> Dictionary:
	var s := _passenger({"L": 4.18, "W": 1.68, "gz0": -0.72, "gz1": 0.52, "gin": [0.34, 0.0, 0.06],
		"win": [[-0.64, 0.42]], "r": 0.12}, 1120.0, 119.0, 1.08, 141.0, 0.3, true)
	s["blocks"].append(_b(0.82, 0.52, 2.08, 0.7, 1.45, {"r": 0.06, "side": "paint2", "top": "paint2"}))
	s["paint2"] = "box"
	s["roof"] = 1.45
	s["body_h"] = 1.57
	s["cargo"] = {"z0": 0.54, "z1": 2.08, "y0": 0.72, "y1": 1.44, "rail": 0.08}
	return s


static func _m_city_pod() -> Dictionary:
	var s := _passenger({"L": 2.94, "W": 1.58, "gz0": -0.8, "gz1": 1.3, "gin": [0.5, 0.19, 0.09],
		"win": [[-0.71, 0.82]], "r": 0.27, "belt": 0.76, "gy": 1.17, "roof": 1.24,
		"opts": [["twotone", 0.48]]}, 840.0, 104.0, 1.19, 139.0, 0.27)
	s["engine"] = {"cyl": 3, "sound": "petrol"}
	return s


static func _commercial(s: Dictionary, mass: float, torque: float, grip: float, speed: float) -> Dictionary:
	var p := _ph("truck" if s["cat"] == "bus" else s["cat"], mass, {"peak_torque": torque, "tire_mu": grip})
	p.erase("drag_coef")
	s["phys"] = p
	s["vmax_kmh"] = speed
	return s


static func compatible_variant(s: Dictionary, livery_id: String, variant: int) -> int:
	if variant <= 0 or variant > s["opts"].size():
		return 0
	var option: String = s["opts"][variant - 1]["name"]
	if livery_id != "" and option in ["salvage", "primer", "box", "rack", "ladder", "twotone", "sunroof"]:
		return 0
	return variant


static func _m_camper() -> Dictionary:
	var s := _m_van()
	s.erase("cargo")
	s["liv"] = []
	s["opts"] = []
	s["blocks"][1]["win"].append_array([[0.1, 1.0], [1.65, 2.56]])
	s["blocks"].append(_b(0.9, -1.92, 0.19, 2.18, 2.64, {"in": [0.34, 0.12, 0.06], "r": 0.13, "front": "glass", "wipers": false}))
	s["blocks"].append(_b(0.42, 1.28, 2.14, 2.18, 2.31, {"r": 0.08, "top": "glass"}))
	s["blocks"].append(_bx(0.9, 1.03, -0.8, 2.89, 2.04, 2.16, {"side": "chrome"}))
	s["roof"] = 2.64
	s["body_h"] = 2.69
	s["anchors"]["roof"] = [-0.84, -1.58, 0.84, 0.07, 2.64]
	return _commercial(s, 3460.0, 330.0, 1.09, 135.0)


static func _m_high_van() -> Dictionary:
	var s := _m_van()
	s["blocks"].append(_b(0.95, -1.0, 3.0, 2.18, 2.6, {"in": [0.43, 0.06, 0.09], "r": 0.1}))
	s["anchors"]["roof"] = [-0.86, -0.57, 0.86, 2.94, 2.6]
	s["roof"] = 2.6
	s["body_h"] = 2.68
	s["liv"] = ["courier", "gas", "works"]
	s["opts"] = []
	return _commercial(s, 2950.0, 312.0, 1.12, 144.0)


static func _m_shuttle() -> Dictionary:
	var s := _m_minibus()
	s["cat"] = "bus"
	s["kind"] = "bus"
	s["engine"] = {"cyl": 6, "sound": "diesel"}
	s["heavy"] = true
	s["ai_vmax"] = 16.0
	s["blocks"].append(_b(0.72, -0.4, 1.72, 2.2, 2.46, {"r": 0.13, "side": "trim", "top": "#c9cbd0"}))
	for i in 6:
		var z := 0.64 + i * 0.13
		s["decals"].append(_dr(-0.49, z, 0.49, z + 0.07, 2.46, "trim"))
	s["blocks"].append(_b(0.83, -2.63, -2.17, 1.98, 2.2, {"front": "dark", "top": "paint2"}))
	s["roof"] = 2.46
	s["body_h"] = 2.5
	s["anchors"]["roof"] = [-0.72, -0.4, 0.72, 1.72, 2.46]
	return _commercial(s, 4850.0, 390.0, 1.08, 105.0)


static func _deck() -> Dictionary:
	var s := _m_box_truck()
	s.erase("cargo")
	s["blocks"].pop_back()
	s["blocks"].append(_b(1.14, -1.81, 3.7, 0.8, 1.03, {"side": "paint2", "top": "#575454"}))
	s["roof"] = 2.45
	s["body_h"] = 2.45
	for lamp: Array in s["lamps"]["tail"]:
		lamp[1] = 0.92
	return s


static func _m_flatbed() -> Dictionary:
	var s := _deck()
	for i in 7:
		var x := -0.98 + i * 0.31
		s["decals"].append(_dr(x, -1.72, x + 0.29, 3.65, 1.03, "#946b44"))
	s["blocks"].append(_b(1.12, -1.79, -1.7, 1.03, 2.09, {"side": "paint2"}))
	for x in [-1.12, 1.04]:
		for z in [-0.75, 1.23, 3.49]:
			s["blocks"].append(_bx(x, x + 0.08, z, z + 0.1, 1.03, 1.52, {"side": "trim"}))
	return _commercial(s, 5200.0, 560.0, 1.06, 112.0)


static func _m_tanker() -> Dictionary:
	var s := _deck()
	s["blocks"].append(_b(1.09, -1.66, 3.58, 1.03, 1.98, {"r": 0.59, "side": "paint2", "top": ""}))
	s["blocks"].append(_b(1.09, -1.66, 3.58, 1.98, 2.79, {"r": 0.59, "in": [0.39, 0.39, 0.48], "side": "paint2", "top": "paint2"}))
	for z in [-0.67, 0.91, 2.46]:
		s["blocks"].append(_b(0.32, z - 0.32, z + 0.32, 2.79, 2.91, {"r": 0.3, "side": "trim", "top": "chrome"}))
	s["roof"] = 2.91
	s["body_h"] = 2.91
	s["ai_vmax"] = 19.0
	return _commercial(s, 12600.0, 1040.0, 1.01, 93.0)


static func _m_recovery() -> Dictionary:
	var s := _deck()
	s["bar"] = "amber"
	for x in [-0.96, 0.38]:
		s["blocks"].append(_bx(x, x + 0.58, -1.14, 3.68, 1.03, 1.11, {"top": "chrome", "side": "trim"}))
		for i in 12:
			var z := -1.0 + 0.39 * i
			s["decals"].append(_dr(x + 0.05, z, x + 0.53, z + 0.08, 1.11, "trim"))
	s["blocks"].append(_b(0.58, -1.75, -1.22, 1.03, 1.62, {"r": 0.1, "side": "trim", "top": "amber"}))
	return _commercial(s, 5900.0, 640.0, 1.09, 118.0)


static func _m_orchard() -> Dictionary:
	var s := _m_tractor_old()
	s["L"] = 3.92
	s["W"] = 2.02
	s["blocks"].append(_b(0.65, -1.95, -1.53, 0.44, 0.88, {"r": 0.05, "side": "trim", "top": "dark"}))
	s["blocks"].append(_b(0.76, 1.09, 1.95, 0.63, 1.66, {"r": 0.21, "side": "#e6bb40", "top": "#e6bb40"}))
	s["blocks"].append(_b(0.23, 1.28, 1.75, 1.66, 1.74, {"r": 0.22, "side": "trim", "top": "trim"}))
	s["ai_vmax"] = 9.0
	return _commercial(s, 2870.0, 215.0, 1.03, 36.0)


static func _m_sedan() -> Dictionary:
	var s := _car({"bonnet": 0.04, "boot": 0.06, "opts": [["sunroof", 0.18], ["twotone", 0.08]]})
	s.merge({"cat": "car", "liv": ["taxi_w", "taxi_y", "taxi_k", "police", "school"], "vmax_kmh": 205.0,
		"track": 1.55, "cgf": 1.25, "cgr": 1.35, "cgh": 0.55, "wr": 0.31,
		"phys": _ph("car", 1350.0, {"brake_torque_force": 15000.0, "tire_mu": 1.28, "peak_torque": 225.0, "final_drive": 3.9,
			"drag_coef": 0.42}),
		"axles": [_ax(-1.25, 0.31, 0.22, 0.865, 0), _ax(1.35, 0.31, 0.22, 0.865, 1)]}, true)
	return s


static func _m_micro() -> Dictionary:
	var s := _car({"L": 3.1, "W": 1.45, "r": 0.35, "sill": 0.24, "y0": 0.32, "belt": 0.66, "gy": 0.97, "roof": 1.0,
		"gz0": -0.55, "gz1": 1.3, "gin": [0.45, 0.2, 0.1], "gw": 0.625, "gr": 0.15, "win": [[-0.5, 0.15], [0.25, 1.2]],
		"opts": [["rack", 0.2]]})
	s.merge({"cat": "car", "era": "old", "palette": "old", "vmax_kmh": 115.0, "track": 1.2, "cgf": 0.95, "cgr": 1.0,
		"cgh": 0.45, "wr": 0.26, "body_h": 1.3, "bottom": 0.22,
		"engine": {"cyl": 2, "sound": "petrol"},
		"phys": _ph("old", 680.0, {"tire_mu": 1.1, "peak_rpm": 3600.0, "redline": 5800.0, "drag_coef": 0.38, "fuel_capacity": 30.0}),
		"axles": [_ax(-0.95, 0.26, 0.16, 0.6, 0), _ax(1.0, 0.26, 0.16, 0.6, 1)]}, true)
	s["bumpers"]["y"] = 0.36
	return s


static func _m_hatch() -> Dictionary:
	var s := _car({"L": 3.95, "W": 1.76, "y0": 0.34, "belt": 0.68, "gy": 1.0, "roof": 1.08, "gz0": -0.62, "gz1": 1.75,
		"gin": [0.4, 0.16, 0.12], "gw": 0.76, "win": [[-0.6, 0.2], [0.3, 1.65]], "r": 0.22, "bonnet": 0.03})
	s.merge({"cat": "car", "liv": ["taxi_w", "taxi_y", "school"], "vmax_kmh": 175.0, "track": 1.45, "cgf": 1.15, "cgr": 1.3,
		"cgh": 0.5, "wr": 0.29, "body_h": 1.4,
		"phys": _ph("car", 1120.0, {"rear_drive": false, "drag_coef": 0.4}),
		"axles": [_ax(-1.15, 0.29, 0.2, 0.8, 0), _ax(1.3, 0.29, 0.2, 0.8, 1)]}, true)
	return s


static func _m_wagon() -> Dictionary:
	var s := _car({"L": 4.6, "W": 1.8, "y0": 0.36, "belt": 0.72, "gy": 1.06, "roof": 1.12, "gz0": -0.85, "gz1": 2.05,
		"gin": [0.45, 0.1, 0.12], "gw": 0.775, "win": [[-0.8, 0.1], [0.2, 0.95], [1.05, 1.95]], "bonnet": 0.03,
		"opts": [["rails", 0.45], ["box", 0.06]]})
	s.merge({"cat": "car", "liv": ["taxi_w", "taxi_y", "taxi_k", "police"], "vmax_kmh": 185.0, "track": 1.52,
		"cgf": 1.3, "cgr": 1.45, "cgh": 0.55, "wr": 0.32, "engine": {"cyl": 4, "sound": "diesel"},
		"phys": _ph("diesel", 1450.0, {"drag_coef": 0.43}),
		"axles": [_ax(-1.3, 0.32, 0.22, 0.83, 0), _ax(1.45, 0.32, 0.22, 0.83, 1)]}, true)
	return s


static func _m_suv() -> Dictionary:
	var s := _car({"L": 4.55, "W": 1.88, "bhl": 2.2, "sill": 0.3, "y0": 0.48, "belt": 0.95, "gy": 1.32, "roof": 1.38,
		"gz0": -0.95, "gz1": 1.95, "gin": [0.5, 0.12, 0.12], "gw": 0.815, "win": [[-0.9, 0.15], [0.25, 0.95], [1.05, 1.85]], "bonnet": 0.09,
		"opts": [["rails", 0.6], ["spare", 0.1]]})
	s.merge({"cat": "car", "liv": ["police"], "vmax_kmh": 185.0, "track": 1.6, "cgf": 1.35, "cgr": 1.45, "cgh": 0.7,
		"wr": 0.36, "bottom": 0.3, "engine": {"cyl": 4, "sound": "diesel"}, "stiff_k": 1.2,
		"phys": _ph("diesel", 1700.0, {"drag_coef": 0.6, "tire_mu": 1.2}),
		"axles": [_ax(-1.35, 0.36, 0.26, 0.88, 0), _ax(1.45, 0.36, 0.26, 0.88, 1)]}, true)
	s["bumpers"]["y"] = 0.5
	return s


static func _m_mpv() -> Dictionary:
	var s := _car({"L": 4.5, "W": 1.82, "y0": 0.38, "belt": 0.78, "gy": 1.24, "roof": 1.3, "gz0": -1.25, "gz1": 1.9,
		"gin": [0.6, 0.1, 0.12], "gw": 0.785, "win": [[-1.2, -0.3], [-0.2, 0.7], [0.8, 1.8]]})
	s.merge({"cat": "car", "vmax_kmh": 175.0, "track": 1.55, "cgf": 1.3, "cgr": 1.45, "cgh": 0.62, "wr": 0.33,
		"engine": {"cyl": 4, "sound": "diesel"},
		"phys": _ph("diesel", 1550.0, {"drag_coef": 0.55}),
		"axles": [_ax(-1.3, 0.33, 0.22, 0.85, 0), _ax(1.45, 0.33, 0.22, 0.85, 1)]}, true)
	return s


static func _m_coupe() -> Dictionary:
	var s := _car({"L": 4.45, "W": 1.86, "r": 0.25, "sill": 0.24, "y0": 0.32, "belt": 0.66, "gy": 0.97, "roof": 1.0,
		"gz0": -0.45, "gz1": 1.25, "gin": [0.55, 0.62, 0.12], "gw": 0.8, "win": [[-0.4, 0.1], [0.2, 0.6]], "bonnet": 0.06, "boot": 0.03,
		"opts": [["stripes", 0.2], ["spoiler", 0.12]]})
	s.merge({"cat": "car", "vmax_kmh": 245.0, "track": 1.56, "cgf": 1.25, "cgr": 1.4, "cgh": 0.45, "wr": 0.33,
		"body_h": 1.2, "engine": {"cyl": 6, "sound": "petrol"},
		"phys": _ph("car", 1400.0, {"tire_mu": 1.3, "drag_coef": 0.36, "gears": PackedFloat32Array([3.4, 2.3, 1.7, 1.3, 1.05, 0.85])}),
		"axles": [_ax(-1.25, 0.33, 0.25, 0.85, 0), _ax(1.4, 0.33, 0.27, 0.85, 1)]}, true)
	return s


static func _m_old_sedan() -> Dictionary:
	var s := _car({"L": 4.25, "W": 1.7, "r": 0.06, "sill": 0.24, "y0": 0.34, "belt": 0.72, "gy": 1.0, "roof": 1.06,
		"gz0": -0.7, "gz1": 1.25, "gin": [0.28, 0.22, 0.07], "gw": 0.75, "gr": 0.05, "chrome": true, "bonnet": 0.05, "boot": 0.07,
		"win": [[-0.66, 0.18], [0.3, 1.15]]})
	s.merge({"cat": "car", "era": "old", "palette": "old", "liv": ["taxi_w", "taxi_y", "taxi_k"], "vmax_kmh": 145.0,
		"track": 1.35, "cgf": 1.2, "cgr": 1.4, "cgh": 0.55, "wr": 0.3,
		"phys": _ph("old", 1050.0, {"drag_coef": 0.5}),
		"axles": [_ax(-1.2, 0.3, 0.2, 0.78, 0), _ax(1.4, 0.3, 0.2, 0.78, 1)]}, true)
	return s


static func _m_old_wagon() -> Dictionary:
	var s := _car({"L": 4.25, "W": 1.7, "r": 0.06, "sill": 0.24, "y0": 0.34, "belt": 0.72, "gy": 1.0, "roof": 1.06,
		"gz0": -0.7, "gz1": 1.9, "gin": [0.28, 0.1, 0.07], "gw": 0.75, "gr": 0.05, "chrome": true, "bonnet": 0.05,
		"win": [[-0.66, 0.1], [0.2, 0.9], [1.0, 1.8]]})
	s.merge({"cat": "car", "era": "old", "palette": "old", "vmax_kmh": 140.0, "track": 1.35, "cgf": 1.2, "cgr": 1.4,
		"cgh": 0.55, "wr": 0.3,
		"phys": _ph("old", 1150.0, {"drag_coef": 0.52}),
		"axles": [_ax(-1.2, 0.3, 0.2, 0.78, 0), _ax(1.4, 0.3, 0.2, 0.78, 1)]}, true)
	return s


static func _m_luxury() -> Dictionary:
	var s := _car({"L": 5.05, "W": 1.9, "y0": 0.38, "belt": 0.74, "gy": 1.06, "roof": 1.12, "gz0": -0.9, "gz1": 1.75,
		"gin": [0.5, 0.4, 0.12], "gw": 0.825, "chrome": true, "win": [[-0.85, 0.25], [0.35, 1.65]], "bonnet": 0.05, "boot": 0.07})
	s.merge({"cat": "car", "vmax_kmh": 235.0, "track": 1.58, "cgf": 1.4, "cgr": 1.6, "cgh": 0.55, "wr": 0.34,
		"engine": {"cyl": 8, "sound": "petrol"},
		"phys": _ph("car", 1900.0, {"tire_mu": 1.25, "drag_coef": 0.5, "gears": PackedFloat32Array([3.4, 2.3, 1.7, 1.3, 1.0, 0.8])}),
		"axles": [_ax(-1.4, 0.34, 0.24, 0.86, 0), _ax(1.6, 0.34, 0.24, 0.86, 1)]}, true)
	return s


static func _m_pickup() -> Dictionary:
	var bl := []
	bl.append(_b(0.82, -2.5, 2.5, 0.30, 0.55, {"side": "dark", "top": ""}))
	bl.append(_b(0.95, -2.65, 0.95, 0.42, 1.0, {"r": 0.2}))
	bl.append(_b(0.84, -0.85, 0.92, 1.0, 1.42, {"r": 0.1, "in": [0.45, 0.08, 0.1], "front": "glass", "back": "glass",
		"win": [[-0.8, 0.3], [0.4, 0.88]], "top": ""}))
	bl.append(_b(0.74, -0.4, 0.84, 1.42, 1.48, {"r": 0.1, "lift": 0.12}))
	bl.append_array(_tub(-0.95, 0.95, 0.95, 2.65, 0.42, 1.0, 0.1, "paint"))
	bl.append(_b(0.85, 1.05, 2.55, 0.62, 0.72, {"side": "dark", "top": "dark"}))
	var dec := [_dr(-0.55, -2.63, 0.55, -2.53, 1.0, "trim"), _dr(-0.35, -2.4, 0.35, -1.2, 1.0, "paint", {"shade": 0.92}),
		_dr(0.55, -2.63, 0.85, -2.5, 1.0, "light"), _dr(-0.85, -2.63, -0.55, -2.5, 1.0, "light")]
	var roof := [-0.74, -0.4, 0.74, 0.84, 1.48]
	var opts := [
		_opt("tonneau", 0.3, [_b(0.85, 1.07, 2.53, 0.72, 0.9, {"r": 0.03, "lift": 0.05})]),
		_opt("cargo", 0.3, [_b(0.55, 1.2, 1.9, 0.72, 1.2, {"r": 0.04, "side": "#8a6a3a", "top": "#a0804a"}),
			_b(0.35, 2.0, 2.4, 0.72, 1.0, {"r": 0.04, "side": "#3a5a7a", "top": "#4a6a8a"})]),
		_opt("lightbar", 0.1, [_b(0.5, 0.1, 0.28, 1.48, 1.58, {"r": 0.03, "side": "dark", "top": "dark"})]),
	]
	return {"cat": "car", "kind": "car", "roof": 1.48, "L": 5.3, "W": 1.9, "body_h": 1.55, "track": 1.62, "cgf": 1.6, "cgr": 1.65,
		"cgh": 0.7, "wr": 0.38, "belt": 1.0, "roof_w": 0.74, "bottom": 0.3, "vmax_kmh": 165.0, "blocks": bl, "decals": dec,
		"opts": opts, "anchors": {"roof": roof, "hood": [-0.85, -2.5, 0.85, -1.0, 1.0]},
		"engine": {"cyl": 4, "sound": "diesel"}, "stiff_k": 1.3,
		"phys": _ph("diesel", 2100.0, {"drag_coef": 0.7, "tire_mu": 1.18}),
		"lamps": {"head": [[0.72, 1.02, -2.6], [-0.72, 1.02, -2.6]], "tail": [[0.75, 1.02, 2.58], [-0.75, 1.02, 2.58]],
			"size": [0.3, 0.1]},
		"bumpers": {"y": 0.5, "style": "trim", "w": 1.85, "z": [-2.63, 2.63]},
		"mirrors": [[1.03, 1.25, -0.7], [-1.03, 1.25, -0.7]],
		"axles": [_ax(-1.6, 0.38, 0.26, 0.9, 0), _ax(1.65, 0.38, 0.26, 0.9, 1)], "liv": []}


static func _m_ute68() -> Dictionary:
	var bl := []
	bl.append(_b(0.93, -2.6, 2.6, 0.28, 0.4, {"r": 0.1, "side": "trim", "top": ""}))
	bl.append(_b(0.965, -2.6, 0.95, 0.4, 0.78, {"r": 0.12}))
	bl.append(_b(0.9665, -2.5, 0.95, 0.52, 0.6, {"r": 0.12, "side": "white", "top": ""}))
	bl.append(_b(0.3, -1.9, -0.9, 0.78, 0.86, {"r": 0.1, "in": [0.4, 0.1, 0.1]}))
	bl.append(_b(0.84, -0.3, 0.95, 0.78, 1.06, {"r": 0.1, "in": [0.55, 0.1, 0.12], "front": "glass", "back": "glass",
		"win": [[-0.25, 0.9]], "top": ""}))
	bl.append(_b(0.72, 0.25, 0.85, 1.06, 1.12, {"r": 0.08, "side": "paint2", "top": "paint2"}))
	bl.append_array(_tub(-0.965, 0.965, 0.95, 2.6, 0.4, 0.9, 0.12, "paint"))
	bl.append(_b(0.845, 1.07, 2.48, 0.6, 0.68, {"side": "dark", "top": "dark"}))
	var dec := [_dr(-0.2, -1.75, 0.2, -1.05, 0.86, "dark"), _dr(-0.5, -2.58, 0.5, -2.48, 0.78, "chrome"),
		_dr(-0.04, 1.1, 0.04, 2.45, 0.68, "trim"), _dr(-0.3, 1.1, -0.22, 2.45, 0.68, "trim"), _dr(0.22, 1.1, 0.3, 2.45, 0.68, "trim")]
	var lh := []
	for x in [0.8, 0.57, -0.57, -0.8]:
		lh.append([x, 0.8, -2.55])
	return {"cat": "car", "kind": "car", "palette": "ute68", "era": "old", "roof": 1.12, "L": 5.2, "W": 1.93, "body_h": 1.4,
		"track": 1.6, "cgf": 1.45, "cgr": 1.45, "cgh": 0.55, "wr": 0.36, "belt": 0.78, "roof_w": 0.72, "bottom": 0.28,
		"vmax_kmh": 190.0, "blocks": bl, "decals": dec, "opts": [],
		"anchors": {"roof": [-0.72, 0.25, 0.72, 0.85, 1.12], "hood": [-0.9, -2.45, 0.9, -0.95, 0.78]},
		"engine": {"cyl": 8, "sound": "petrol"}, "stiff_k": 1.1,
		"phys": _ph("car", 1650.0, {"tire_mu": 1.12, "peak_torque": 600.0, "peak_rpm": 3400.0, "redline": 5800.0,
			"gears": PackedFloat32Array([2.32, 1.69, 1.29, 1.0]), "idle_rpm": 800.0, "rear_drive": true}),
		"lamps": {"head": lh, "tail": [[0.72, 0.9, 2.56], [0.5, 0.9, 2.56], [-0.5, 0.9, 2.56], [-0.72, 0.9, 2.56]],
			"size": [0.22, 0.08]},
		"bumpers": {"y": 0.46, "style": "chrome", "w": 1.9, "z": [-2.58, 2.58]},
		"mirrors": [[1.03, 0.98, -0.2], [-1.03, 0.98, -0.2]],
		"axles": [_ax(-1.45, 0.36, 0.26, 0.9, 0), _ax(1.45, 0.36, 0.28, 0.9, 1)], "liv": []}


static func _m_van_small() -> Dictionary:
	var bl := []
	bl.append(_b(0.91, -2.2, 2.2, 0.28, 0.85, {"r": 0.2}))
	bl.append(_b(0.88, -1.5, 2.2, 0.85, 1.55, {"r": 0.12, "in": [0.8, 0.0, 0.0], "front": "glass", "win": [[-1.35, -0.6]], "top": ""}))
	bl.append(_b(0.86, -0.7, 2.2, 1.55, 1.62, {"r": 0.1, "lift": 0.12}))
	var dec := [_dr(-0.45, -2.18, 0.45, -2.08, 0.85, "trim"), _dr(0.55, -2.18, 0.8, -2.06, 0.85, "light"),
		_dr(-0.8, -2.18, -0.55, -2.06, 0.85, "light")]
	var win := _b(0.886, -0.5, 2.0, 1.0, 1.4, {"r": 0.05, "side": "glass", "top": ""})
	return {"cat": "van", "kind": "van", "roof": 1.62, "L": 4.4, "W": 1.82, "body_h": 1.8, "track": 1.55, "cgf": 1.3, "cgr": 1.4,
		"cgh": 0.7, "wr": 0.33, "belt": 0.85, "roof_w": 0.86, "bottom": 0.28, "vmax_kmh": 160.0, "palette": "van",
		"blocks": bl, "decals": dec, "opts": [_opt("combi", 0.35, [win])], "liv": ["delivery", "police"],
		"cargo": {"z0": -0.5, "z1": 2.2, "y0": 0.4, "y1": 1.5, "rail": 0.1, "slide": true},
		"anchors": {"roof": [-0.86, -0.7, 0.86, 2.2, 1.62], "hood": [-0.8, -2.1, 0.8, -1.55, 0.85]},
		"engine": {"cyl": 4, "sound": "diesel"}, "stiff_k": 1.2,
		"phys": _ph("van", 1500.0, {"drag_coef": 0.65}),
		"lamps": {"head": [[0.65, 0.87, -2.1], [-0.65, 0.87, -2.1]], "tail": [[0.7, 1.64, 2.1], [-0.7, 1.64, 2.1]],
			"size": [0.34, 0.14]},
		"bumpers": {"y": 0.44, "style": "trim", "w": 1.76, "z": [-2.18, 2.18]},
		"mirrors": [[1.0, 1.15, -1.25], [-1.0, 1.15, -1.25]],
		"axles": [_ax(-1.3, 0.33, 0.22, 0.86, 0), _ax(1.4, 0.33, 0.22, 0.86, 1)]}


static func _m_van() -> Dictionary:
	var bl := []
	bl.append(_b(1.0, -3.0, 3.0, 0.35, 1.0, {"r": 0.22}))
	bl.append(_b(0.97, -2.1, 3.0, 1.0, 2.1, {"r": 0.12, "in": [1.1, 0.0, 0.0], "front": "glass", "win": [[-1.95, -0.9]], "top": ""}))
	bl.append(_b(0.95, -1.0, 3.0, 2.1, 2.18, {"r": 0.1, "lift": 0.12}))
	var dec := [_dr(-0.5, -2.98, 0.5, -2.88, 1.0, "trim"), _dr(0.62, -2.98, 0.9, -2.86, 1.0, "light"),
		_dr(-0.9, -2.98, -0.62, -2.86, 1.0, "light")]
	return {"cat": "van", "kind": "van", "roof": 2.18, "L": 6.0, "W": 2.0, "body_h": 2.3, "track": 1.7, "cgf": 1.9, "cgr": 1.8,
		"cgh": 0.9, "wr": 0.36, "belt": 1.0, "roof_w": 0.95, "bottom": 0.35, "vmax_kmh": 150.0, "palette": "van", "heavy": false,
		"blocks": bl, "decals": dec, "ai_vmax": 25.0, "liv": ["delivery", "ambulance", "police"],
		"cargo": {"z0": -0.75, "z1": 3.0, "y0": 0.5, "y1": 2.05, "rail": 0.12, "slide": true},
		"opts": [_opt("ladder", 0.15, [_bx(-0.8, -0.74, -0.8, 2.8, 2.18, 2.24, {"side": "trim", "top": "trim"}),
			_bx(0.74, 0.8, -0.8, 2.8, 2.18, 2.24, {"side": "trim", "top": "trim"}),
			_b(0.8, -0.5, -0.44, 2.18, 2.22, {"side": "trim", "top": "trim"}), _b(0.8, 0.9, 0.96, 2.18, 2.22, {"side": "trim", "top": "trim"}),
			_b(0.8, 2.3, 2.36, 2.18, 2.22, {"side": "trim", "top": "trim"})])],
		"anchors": {"roof": [-0.95, -1.0, 0.95, 3.0, 2.18], "hood": [-0.92, -2.9, 0.92, -2.15, 1.0]},
		"engine": {"cyl": 4, "sound": "diesel"}, "stiff_k": 1.4, "part_hp_k": 1.2, "crash_k": 0.8, "beam": [9.0, 20.0],
		"phys": _ph("van", 2700.0, {"drag_coef": 0.95}),
		"lamps": {"head": [[0.75, 1.02, -2.88], [-0.75, 1.02, -2.88]], "tail": [[0.8, 2.2, 2.88], [-0.8, 2.2, 2.88]],
			"size": [0.36, 0.14]},
		"bumpers": {"y": 0.5, "style": "trim", "w": 1.94, "z": [-2.98, 2.98]},
		"mirrors": [[1.09, 1.55, -1.7], [-1.09, 1.55, -1.7]],
		"axles": [_ax(-1.9, 0.36, 0.24, 0.9, 0), _ax(1.8, 0.36, 0.2, 0.86, 1, true)]}


static func _m_minibus() -> Dictionary:
	var bl := []
	bl.append(_b(1.0, -3.25, 3.25, 0.35, 0.95, {"r": 0.22}))
	bl.append(_b(0.98, -3.15, 3.25, 0.95, 2.1, {"r": 0.12, "in": [0.9, 0.0, 0.0], "front": "glass",
		"win": [[-2.7, -1.8], [-1.65, -0.7], [-0.55, 0.4], [0.55, 1.5], [1.65, 2.6]], "top": ""}))
	bl.append(_b(0.96, -2.25, 3.25, 2.1, 2.2, {"r": 0.1, "lift": 0.12}))
	bl.append(_b(1.0015, -3.1, 3.2, 0.55, 0.72, {"r": 0.2, "side": "paint2", "top": ""}))
	var dec := [_dr(-0.5, -3.23, 0.5, -3.13, 0.95, "trim"), _dr(0.62, -3.23, 0.9, -3.1, 0.95, "light"),
		_dr(-0.9, -3.23, -0.62, -3.1, 0.95, "light")]
	return {"cat": "van", "kind": "van", "roof": 2.2, "L": 6.5, "W": 2.0, "body_h": 2.3, "track": 1.7, "cgf": 2.1, "cgr": 1.9,
		"cgh": 0.9, "wr": 0.36, "belt": 0.95, "roof_w": 0.96, "bottom": 0.35, "vmax_kmh": 140.0, "palette": "van",
		"paint2": "strong", "blocks": bl, "decals": dec, "ai_vmax": 24.0, "liv": [], "opts": [],
		"anchors": {"roof": [-0.96, -2.25, 0.96, 3.25, 2.2], "hood": [-0.92, -3.1, 0.92, -2.2, 0.95]},
		"engine": {"cyl": 4, "sound": "diesel"}, "stiff_k": 1.4, "part_hp_k": 1.2, "crash_k": 0.7, "beam": [9.0, 20.0],
		"phys": _ph("van", 3200.0, {"drag_coef": 1.0}),
		"lamps": {"head": [[0.75, 0.97, -3.1], [-0.75, 0.97, -3.1]], "tail": [[0.8, 2.22, 3.1], [-0.8, 2.22, 3.1]],
			"size": [0.36, 0.14]},
		"bumpers": {"y": 0.5, "style": "trim", "w": 1.94, "z": [-3.23, 3.23]},
		"mirrors": [[1.09, 1.6, -2.3], [-1.09, 1.6, -2.3]],
		"axles": [_ax(-2.1, 0.36, 0.24, 0.9, 0), _ax(1.9, 0.36, 0.2, 0.86, 1, true)]}


static func _cab(hx: float, z0: float, z1: float, y0: float, yb: float, yt: float, yr: float, fin: float, win: Array) -> Array:
	var gw := hx - 0.08
	return [_b(hx, z0, z1, y0, yb, {"r": 0.18}),
		_b(gw, z0 + 0.3, z1 - 0.05, yb, yt, {"r": 0.1, "in": [fin, 0.0, 0.06], "front": "glass", "win": win, "top": ""}),
		_b(gw - 0.06, z0 + 0.3 + fin, z1 - 0.05, yt, yr, {"r": 0.1, "lift": 0.12})]


static func _truck_common(s: Dictionary, o: Dictionary) -> Dictionary:
	s.merge({"cat": "truck", "kind": "truck", "heavy": true, "palette": "truck", "paint2": "box", "bottom": 0.45,
		"stiff_k": 1.8, "part_hp_k": 1.5, "crash_k": 0.5, "beam": [9.0, 22.0], "engine": {"cyl": 6, "sound": "diesel"},
		"mirrors": [[o["hx"] + 0.12, 1.9, o["mz"]], [-o["hx"] - 0.12, 1.9, o["mz"]]]}, true)
	return s


static func _m_box_truck() -> Dictionary:
	var bl := [_b(0.85, -3.6, 3.6, 0.45, 0.8, {"side": "dark", "top": ""})]
	bl.append_array(_cab(1.05, -3.7, -1.9, 0.75, 1.5, 2.35, 2.45, 0.5, [[-3.0, -2.2]]))
	bl.append(_b(1.15, -1.8, 3.7, 0.85, 3.0, {"r": 0.08, "side": "paint2", "top": "#c8c8c8", "shade": 1.0}))
	var dec := [_dr(-0.5, -3.68, 0.5, -3.58, 1.5, "trim"), _dr(0.62, -3.68, 0.95, -3.55, 1.5, "light"), _dr(-0.95, -3.68, -0.62, -3.55, 1.5, "light")]
	var s := {"L": 7.4, "W": 2.3, "roof": 3.0, "body_h": 3.0, "track": 1.9, "cgf": 2.5, "cgr": 2.4, "cgh": 1.1, "wr": 0.5,
		"belt": 1.5, "roof_w": 0.95, "vmax_kmh": 105.0, "ai_vmax": 22.0, "blocks": bl, "decals": dec, "opts": [], "liv": [],
		"cargo": {"z0": -1.8, "z1": 3.7, "y0": 0.85, "y1": 3.0, "rail": 0.12, "step": 1.38},
		"anchors": {"roof": [-0.95, -3.3, 0.95, -1.95, 2.45], "hood": [-1.0, -3.6, 1.0, -3.3, 1.5]},
		"phys": _ph("truck", 6500.0, {"drag_coef": 1.5}),
		"lamps": {"head": [[0.82, 1.52, -3.62], [-0.82, 1.52, -3.62]], "tail": [[0.9, 3.02, 3.62], [-0.9, 3.02, 3.62]],
			"size": [0.38, 0.16]},
		"bumpers": {"y": 0.55, "style": "trim", "w": 2.1, "z": [-3.68, 3.68]},
		"axles": [_ax(-2.5, 0.48, 0.28, 0.98, 0), _ax(2.4, 0.5, 0.22, 0.95, 1, true)]}
	return _truck_common(s, {"hx": 1.05, "mz": -2.8})


static func _m_tipper() -> Dictionary:
	var bl := [_b(0.85, -3.8, 3.8, 0.45, 0.85, {"side": "dark", "top": ""})]
	bl.append_array(_cab(1.1, -3.9, -2.0, 0.8, 1.6, 2.4, 2.5, 0.5, [[-3.1, -2.3]]))
	bl.append(_b(1.15, -1.85, 3.9, 0.85, 1.6, {"r": 0.05, "side": "dark", "top": "dark"}))
	bl.append_array(_tub(-1.25, 1.25, -1.85, 3.9, 1.0, 2.2, 0.1, "paint2"))
	var sand := _b(1.12, -1.7, 3.75, 1.6, 2.05, {"side": "#b89a6a", "top": "#b89a6a", "shade": 1.0})
	var gravel := _b(1.12, -1.7, 3.75, 1.6, 2.05, {"side": "#8a8a85", "top": "#8a8a85", "shade": 1.0})
	var dec := [_dr(-0.5, -3.88, 0.5, -3.78, 1.6, "trim"), _dr(0.65, -3.88, 1.0, -3.75, 1.6, "light"), _dr(-1.0, -3.88, -0.65, -3.75, 1.6, "light")]
	var s := {"L": 7.8, "W": 2.5, "roof": 2.5, "body_h": 2.5, "track": 2.0, "cgf": 2.6, "cgr": 2.2, "cgh": 1.2, "wr": 0.52,
		"belt": 1.6, "roof_w": 0.96, "vmax_kmh": 90.0, "ai_vmax": 20.0, "blocks": bl, "decals": dec, "liv": [],
		"opts": [_opt("sand", 0.4, [sand]), _opt("gravel", 0.35, [gravel])],
		"anchors": {"roof": [-0.96, -3.5, 0.96, -2.05, 2.5]},
		"phys": _ph("truck", 14000.0, {"drag_coef": 1.7}),
		"lamps": {"head": [[0.85, 1.62, -3.82], [-0.85, 1.62, -3.82]], "tail": [[1.0, 2.22, 3.8], [-1.0, 2.22, 3.8]],
			"size": [0.38, 0.16]},
		"bumpers": {"y": 0.55, "style": "trim", "w": 2.2, "z": [-3.88, 3.88]},
		"axles": [_ax(-2.6, 0.52, 0.3, 1.02, 0), _ax(2.2, 0.52, 0.26, 1.0, 1, true), _ax(3.4, 0.52, 0.26, 1.0, -1, true)]}
	return _truck_common(s, {"hx": 1.1, "mz": -3.0})


static func _m_timber() -> Dictionary:
	var bl := [_b(0.85, -4.9, 4.9, 0.45, 0.85, {"side": "dark", "top": ""})]
	bl.append_array(_cab(1.1, -5.0, -3.3, 0.8, 1.6, 2.4, 2.5, 0.5, [[-4.2, -3.5]]))
	bl.append(_b(1.15, -3.1, 4.9, 0.85, 1.0, {"side": "dark", "top": "dark"}))
	for z in [-2.7, -0.5, 1.7, 3.9]:
		bl.append(_bx(-1.22, -1.14, z, z + 0.1, 1.0, 2.7, {"side": "dark", "top": "dark"}))
		bl.append(_bx(1.14, 1.22, z, z + 0.1, 1.0, 2.7, {"side": "dark", "top": "dark"}))
	bl.append(_b(1.1, -3.0, 4.8, 1.0, 2.55, {"r": 0.25, "in": [0.0, 0.0, 0.1], "side": "#5e4630", "front": "#c9a36b",
		"back": "#c9a36b", "top": "#6b5238", "shade": 1.0}))
	var dec := []
	for x in [-0.8, -0.4, 0.0, 0.4, 0.8]:
		dec.append(_dr(x - 0.03, -2.9, x + 0.03, 4.7, 2.55, "#4a3624"))
	dec.append_array([_dr(-0.5, -4.98, 0.5, -4.88, 1.6, "trim"), _dr(0.65, -4.98, 1.0, -4.85, 1.6, "light"), _dr(-1.0, -4.98, -0.65, -4.85, 1.6, "light")])
	var s := {"L": 10.0, "W": 2.5, "roof": 2.7, "body_h": 2.7, "track": 2.0, "cgf": 3.9, "cgr": 2.5, "cgh": 1.3, "wr": 0.52,
		"belt": 1.6, "roof_w": 0.96, "vmax_kmh": 88.0, "ai_vmax": 19.0, "blocks": bl, "decals": dec, "opts": [], "liv": [],
		"anchors": {"roof": [-0.96, -4.7, 0.96, -3.35, 2.5]},
		"phys": _ph("truck", 22000.0, {"drag_coef": 2.0}),
		"lamps": {"head": [[0.85, 1.62, -4.92], [-0.85, 1.62, -4.92]], "tail": [[1.0, 1.02, 4.88], [-1.0, 1.02, 4.88]],
			"size": [0.38, 0.16]},
		"bumpers": {"y": 0.55, "style": "trim", "w": 2.2, "z": [-4.98, 4.98]},
		"axles": [_ax(-3.9, 0.52, 0.3, 1.02, 0), _ax(1.3, 0.52, 0.26, 1.0, -1, true), _ax(2.5, 0.52, 0.26, 1.0, 1, true),
			_ax(3.7, 0.52, 0.26, 1.0, -1, true)]}
	return _truck_common(s, {"hx": 1.1, "mz": -4.3})


static func _m_curtain() -> Dictionary:
	var bl := [_b(0.85, -4.9, 4.9, 0.45, 0.85, {"side": "dark", "top": ""})]
	bl.append_array(_cab(1.1, -5.0, -3.3, 0.8, 1.6, 2.4, 2.5, 0.5, [[-4.2, -3.5]]))
	bl.append(_b(1.275, -3.2, 5.0, 0.9, 3.5, {"r": 0.08, "side": "paint2", "top": "#d0d0d0", "shade": 1.0}))
	var dec := [_dr(-0.5, -4.98, 0.5, -4.88, 1.6, "trim"), _dr(0.65, -4.98, 1.0, -4.85, 1.6, "light"), _dr(-1.0, -4.98, -0.65, -4.85, 1.6, "light")]
	for z in [-2.0, 0.0, 2.0, 4.0]:
		dec.append(_dr(-1.15, z, 1.15, z + 0.06, 3.5, "#b8b8b8"))
	var s := {"L": 10.0, "W": 2.55, "roof": 3.5, "body_h": 3.5, "track": 2.05, "cgf": 3.6, "cgr": 2.8, "cgh": 1.4, "wr": 0.52,
		"belt": 1.6, "roof_w": 0.96, "vmax_kmh": 95.0, "ai_vmax": 22.0, "blocks": bl, "decals": dec, "opts": [], "liv": [],
		"cargo": {"z0": -3.2, "z1": 5.0, "y0": 0.9, "y1": 3.5, "rail": 0.1, "step": 1.35},
		"anchors": {"roof": [-0.96, -4.7, 0.96, -3.35, 2.5]},
		"phys": _ph("truck", 15000.0, {"drag_coef": 1.8}),
		"lamps": {"head": [[0.85, 1.62, -4.92], [-0.85, 1.62, -4.92]], "tail": [[1.1, 3.52, 4.88], [-1.1, 3.52, 4.88]],
			"size": [0.38, 0.16]},
		"bumpers": {"y": 0.55, "style": "trim", "w": 2.2, "z": [-4.98, 4.98]},
		"axles": [_ax(-3.6, 0.52, 0.3, 1.04, 0), _ax(2.8, 0.52, 0.26, 1.02, 1, true), _ax(4.1, 0.52, 0.26, 1.02, -1, true)]}
	return _truck_common(s, {"hx": 1.1, "mz": -4.3})


static func _m_fire_truck() -> Dictionary:
	var bl := [_b(0.85, -4.0, 4.0, 0.45, 0.85, {"side": "dark", "top": ""})]
	bl.append_array(_cab(1.15, -4.15, -2.2, 0.8, 1.6, 2.4, 2.5, 0.5, [[-3.2, -2.4]]))
	bl.append(_b(1.2, -2.1, 4.15, 0.9, 2.4, {"r": 0.1, "shade": 0.9}))
	bl.append(_b(1.0, -1.6, 3.6, 2.4, 2.5, {"r": 0.05, "side": "paint2", "top": "paint2", "shade": 1.0}))
	var dec := [_dr(-0.5, -4.13, 0.5, -4.03, 1.6, "trim"), _dr(0.7, -4.13, 1.05, -4.0, 1.6, "light"), _dr(-1.05, -4.13, -0.7, -4.0, 1.6, "light")]
	var s := {"L": 8.3, "W": 2.5, "roof": 2.5, "body_h": 2.5, "track": 2.0, "cgf": 2.9, "cgr": 2.2, "cgh": 1.1, "wr": 0.5,
		"belt": 1.6, "roof_w": 1.0, "vmax_kmh": 110.0, "ai_vmax": 23.0, "blocks": bl, "decals": dec, "opts": [], "liv": ["fire"],
		"cargo": {"z0": -2.1, "z1": 4.15, "y0": 0.9, "y1": 2.4, "rail": 0.5, "step": 1.05},
		"anchors": {"roof": [-1.0, -3.8, 1.0, -2.25, 2.5], "rear": [-0.95, -1.5, 0.95, 3.5, 2.5]},
		"phys": _ph("truck", 13000.0, {"drag_coef": 1.7, "tire_mu": 1.05}),
		"lamps": {"head": [[0.9, 1.62, -4.1], [-0.9, 1.62, -4.1]], "tail": [[1.0, 2.42, 4.1], [-1.0, 2.42, 4.1]],
			"size": [0.38, 0.16]},
		"bumpers": {"y": 0.55, "style": "chrome", "w": 2.3, "z": [-4.13, 4.13]},
		"axles": [_ax(-2.9, 0.5, 0.3, 1.0, 0), _ax(2.2, 0.5, 0.26, 1.0, 1, true)]}
	return _truck_common(s, {"hx": 1.15, "mz": -3.0})


static func _m_garbage() -> Dictionary:
	var bl := [_b(0.85, -4.2, 4.2, 0.45, 0.85, {"side": "dark", "top": ""})]
	bl.append_array(_cab(1.1, -4.25, -2.4, 0.8, 1.6, 2.4, 2.5, 0.5, [[-3.3, -2.6]]))
	bl.append(_b(1.2, -2.3, 4.25, 1.0, 2.4, {"r": 0.3, "in": [0.0, 0.3, 0.3], "shade": 0.9}))
	bl.append(_b(0.85, 3.7, 4.25, 1.0, 2.0, {"r": 0.1, "side": "dark", "top": "dark"}))
	var dec := [_dr(-0.5, -4.23, 0.5, -4.13, 1.6, "trim"), _dr(0.65, -4.23, 1.0, -4.1, 1.6, "light"), _dr(-1.0, -4.23, -0.65, -4.1, 1.6, "light")]
	var s := {"L": 8.5, "W": 2.5, "roof": 2.5, "body_h": 2.5, "track": 2.0, "cgf": 3.0, "cgr": 2.3, "cgh": 1.2, "wr": 0.5,
		"belt": 1.6, "roof_w": 0.9, "vmax_kmh": 85.0, "ai_vmax": 14.0, "blocks": bl, "decals": dec, "opts": [], "liv": ["municipal"],
		"anchors": {"roof": [-0.9, -3.9, 0.9, -2.45, 2.5], "rear": [-0.9, -2.0, 0.9, 3.5, 2.4]},
		"phys": _ph("truck", 16000.0, {"drag_coef": 1.6}),
		"lamps": {"head": [[0.85, 1.62, -4.2], [-0.85, 1.62, -4.2]], "tail": [[0.9, 2.02, 4.2], [-0.9, 2.02, 4.2]],
			"size": [0.38, 0.16]},
		"bumpers": {"y": 0.55, "style": "trim", "w": 2.2, "z": [-4.23, 4.23]},
		"axles": [_ax(-3.0, 0.5, 0.3, 1.0, 0), _ax(2.3, 0.5, 0.26, 1.0, 1, true)]}
	return _truck_common(s, {"hx": 1.1, "mz": -3.1})


static func _m_bus() -> Dictionary:
	var win := []
	for k in 9:
		var za := (20.0 + 26.0 * k - 130.0) * 12.0 / 256.0
		win.append([za, za + 22.0 * 12.0 / 256.0])
	var bl := []
	bl.append(_b(1.275, -6.0, 6.0, 0.3, 0.46, {"r": 0.15, "side": "trim", "top": ""}))
	bl.append(_b(1.275, -6.0, 6.0, 0.46, 1.42, {"r": 0.15, "top": ""}))
	bl.append(_b(1.275, -6.0, 6.0, 1.42, 2.9, {"r": 0.15, "front": "glass", "win": win, "top": ""}))
	bl.append(_b(1.275, -6.0, 6.0, 2.9, 3.0, {"r": 0.15, "top": "#e6e6e0", "shade": 0.9}))
	bl.append(_b(0.7, -3.4, -1.9, 3.0, 3.14, {"r": 0.1, "side": "#9a9ca0", "top": "#9a9ca0", "shade": 1.0}))
	bl.append(_b(0.7, 1.4, 2.9, 3.0, 3.14, {"r": 0.1, "side": "#9a9ca0", "top": "#9a9ca0", "shade": 1.0}))
	var dec := [_dr(-0.5, -4.9, 0.5, -4.2, 3.0, "#8c8f94"), _dr(-0.5, 4.2, 0.5, 4.9, 3.0, "#8c8f94")]
	return {"cat": "bus", "kind": "bus", "heavy": true, "roof": 3.0, "L": 12.0, "W": 2.55, "body_h": 3.0, "track": 2.1,
		"cgf": 3.2, "cgr": 2.8, "cgh": 1.25, "wr": 0.5, "belt": 1.42, "roof_w": 1.15, "bottom": 0.3, "vmax_kmh": 80.0,
		"palette": "truck", "ai_vmax": 17.0, "blocks": bl, "decals": dec, "opts": [], "liv": [],
		"anchors": {"roof": [-1.0, -0.5, 1.0, 1.2, 3.0]},
		"engine": {"cyl": 6, "sound": "diesel"}, "stiff_k": 2.0, "part_hp_k": 1.7, "crash_k": 0.45, "beam": [9.0, 22.0],
		"phys": {"vehicle_mass": 11000.0, "tire_mu": 1.05, "yaw_inertia_k": 1.0, "cornering_drag": 0.1,
			"brake_torque_force": 90000.0, "handbrake_force": 30000.0, "steer_max": 0.78, "steer_rate": 1.9, "steer_return": 3.5,
			"drag_coef": 3.0, "final_drive": 5.5, "gears": PackedFloat32Array([4.5, 2.6, 1.6, 1.1]), "reverse_ratio": 4.5,
			"idle_rpm": 600.0, "peak_torque": 1150.0, "peak_rpm": 1500.0, "redline": 2600.0, "shift_time": 0.4,
			"max_hp": 2200.0, "fuel_capacity": 200.0},
		"lamps": {"head": [[0.95, 3.02, -5.88], [-0.95, 3.02, -5.88]], "tail": [[0.95, 3.02, 5.88], [-0.95, 3.02, 5.88]],
			"size": [0.34, 0.14]},
		"bumpers": {"y": 0.5, "style": "trim", "w": 2.5, "z": [-5.98, 5.98]},
		"mirrors": [],
		"axles": [_ax(-3.2, 0.5, 0.3, 1.2, 0), _ax(2.8, 0.5, 0.3, 1.2, 1)]}


static func _m_tractor_old() -> Dictionary:
	var pc := "paint2"
	var bl := []
	bl.append(_b(0.4, -1.5, 1.4, 0.45, 0.7, {"side": "dark", "top": ""}))
	bl.append(_b(0.38, -1.65, -0.1, 0.65, 1.25, {"r": 0.1}))
	bl.append(_bx(0.18, 0.24, -1.0, -0.94, 1.25, 1.75, {"side": "dark", "top": "dark"}))
	bl.append(_b(0.6, -0.15, 1.0, 0.95, 1.1, {"side": pc, "top": pc}))
	bl.append(_b(0.6, -0.15, 1.0, 1.1, 2.05, {"r": 0.04, "side": "glass", "front": "glass", "back": "glass", "top": ""}))
	for sx in [-1.0, 1.0]:
		for z in [-0.15, 0.94]:
			var x0 := 0.57 if sx > 0.0 else -0.63
			bl.append(_bx(x0, x0 + 0.06, z, z + 0.06, 1.1, 2.05, {"side": pc, "top": pc, "shade": 1.0}))
	bl.append(_b(0.66, -0.2, 1.05, 2.05, 2.15, {"r": 0.06, "lift": 0.12}))
	var dec := [_dr(-0.25, -1.63, 0.25, -1.5, 1.25, "trim"), _dr(-0.3, -1.63, -0.2, -1.55, 1.25, "light"), _dr(0.2, -1.63, 0.3, -1.55, 1.25, "light")]
	return {"cat": "tractor", "kind": "tractor", "palette": "tractor", "era": "old", "roof": 2.15, "L": 3.3, "W": 1.9, "body_h": 2.15,
		"track": 1.56, "cgf": 1.2, "cgr": 0.6, "cgh": 0.85, "wr": 0.72, "belt": 1.1, "roof_w": 0.66, "bottom": 0.4,
		"vmax_kmh": 28.0, "ai_vmax": 7.5, "blocks": bl, "decals": dec, "liv": [],
		"opts": [_opt("beacon", 0.5, [], [], "amber")],
		"anchors": {"roof": [-0.66, -0.2, 0.66, 1.05, 2.15]},
		"engine": {"cyl": 3, "sound": "diesel"}, "stiff_k": 1.5, "part_hp_k": 1.4, "crash_k": 0.6,
		"phys": _ph("tractor", 2100.0, {"drag_coef": 0.9}),
		"lamps": {"head": [[0.26, 1.27, -1.58], [-0.26, 1.27, -1.58]], "tail": [[0.78, 1.55, 0.9], [-0.78, 1.55, 0.9]],
			"size": [0.22, 0.1]},
		"bumpers": {"style": "none"}, "mirrors": [],
		"axles": [_ax(-1.2, 0.38, 0.18, 0.62, 0), _ax(0.6, 0.72, 0.36, 0.78, 1)]}


static func _m_tractor_big() -> Dictionary:
	var pc := "paint2"
	var bl := []
	bl.append(_b(0.5, -2.35, 1.6, 0.55, 0.9, {"side": "dark", "top": ""}))
	bl.append(_b(0.55, -2.45, -0.2, 0.9, 1.75, {"r": 0.15, "in": [0.3, 0.0, 0.08]}))
	bl.append(_b(0.6, -2.45, -2.1, 0.8, 1.4, {"r": 0.05, "side": "#444444", "top": "#444444", "shade": 1.0}))
	bl.append(_b(0.85, -0.4, 1.6, 1.05, 1.15, {"side": pc, "top": pc}))
	bl.append(_b(0.85, -0.4, 1.6, 1.15, 2.75, {"r": 0.05, "side": "glass", "front": "glass", "back": "glass", "top": ""}))
	for sx in [-1.0, 1.0]:
		for z in [-0.4, 1.54]:
			var x0 := 0.8 if sx > 0.0 else -0.9
			bl.append(_bx(x0, x0 + 0.1, z, z + 0.06, 1.15, 2.75, {"side": pc, "top": pc, "shade": 1.0}))
	bl.append(_b(0.92, -0.5, 1.7, 2.75, 2.85, {"r": 0.08, "lift": 0.12}))
	var dec := [_dr(-0.35, -2.43, 0.35, -2.33, 1.75, "trim")]
	return {"cat": "tractor", "kind": "tractor", "palette": "tractor", "heavy": true, "roof": 2.85, "L": 4.9, "W": 2.5,
		"body_h": 2.85, "track": 2.0, "cgf": 1.7, "cgr": 1.0, "cgh": 1.1, "wr": 0.88, "belt": 1.15, "roof_w": 0.92,
		"bottom": 0.5, "vmax_kmh": 42.0, "ai_vmax": 11.0, "blocks": bl, "decals": dec, "liv": [], "opts": [], "bar": "amber",
		"anchors": {"roof": [-0.92, -0.5, 0.92, 1.7, 2.85]},
		"engine": {"cyl": 6, "sound": "diesel"}, "stiff_k": 2.0, "part_hp_k": 1.6, "crash_k": 0.5, "beam": [9.0, 20.0],
		"phys": _ph("tractor", 7500.0, {"drag_coef": 1.6}),
		"lamps": {"head": [[0.45, 1.77, -2.3], [-0.45, 1.77, -2.3]], "tail": [[1.1, 1.9, 1.8], [-1.1, 1.9, 1.8]],
			"size": [0.28, 0.12]},
		"bumpers": {"style": "none"}, "mirrors": [],
		"axles": [_ax(-1.7, 0.62, 0.42, 0.98, 0), _ax(1.0, 0.88, 0.55, 1.0, 1)]}


static func _m_moto_sport() -> Dictionary:
	var bl := [
		_b(0.137, 0.105, 0.43, 0.74, 0.8, {"side": "dark", "top": "dark", "r": 0.035}),
		_b(0.126, -0.834, -0.65, 0.78, 0.86, {"side": "trim", "top": "trim", "front": "light"}),
		_b(0.086, 0.79, 0.94, 0.815, 0.87, {"side": "red", "top": "red", "back": "#b72222"}),
	]
	return {"cat": "moto", "kind": "moto", "two_wheel": true, "palette": "moto", "roof": 1.08, "L": 2.05, "W": 0.72,
		"body_h": 1.1, "track": 0.8, "cgf": 0.72, "cgr": 0.68, "cgh": 0.5, "wr": 0.31, "belt": 0.88, "roof_w": 0.15,
		"bottom": 0.0, "vmax_kmh": 260.0, "blocks": bl, "decals": [],
		"opts": [], "liv": [], "anchors": {},
		"engine": {"cyl": 4, "sound": "petrol"}, "stiff_k": 0.5, "part_hp_k": 0.6, "crash_k": 1.5, "beam": [5.0, 15.0],
		"phys": _ph("moto", 270.0, {"drag_coef": 0.22}),
		"lamps": {"head": [[0.0, 0.86, -0.76]], "tail": [[0.0, 0.87, 0.895]], "size": [0.15, 0.075]},
		"bumpers": {"style": "none"}, "mirrors": [[0.26, 0.98, -0.4], [-0.26, 0.98, -0.4]],
		"eject_dv": 6.0,
		"ride": {"kind": "moto", "stem": -0.43, "seat": [0.8, 0.21], "bars": [0.96, -0.263, 0.27], "feet": [0.31, 0.24, 0.2], "lean": 0.79},
		"axles": [_ax(-0.72, 0.30, 0.12, 0.0, 0), _ax(0.68, 0.31, 0.18, 0.0, 1)]}


static func _m_moto_old() -> Dictionary:
	var bl := [
		_b(0.144, 0.015, 0.73, 0.697, 0.78, {"side": "dark", "top": "dark", "r": 0.035}),
		_b(0.092, -0.715, -0.53, 0.76, 0.9, {"side": "trim", "top": "trim", "front": "light"}),
		_b(0.085, 0.76, 0.88, 0.68, 0.74, {"side": "red", "top": "red", "back": "#b72222"}),
	]
	return {"cat": "moto", "kind": "moto", "two_wheel": true, "era": "old", "palette": "moto", "roof": 1.0, "L": 2.0, "W": 0.78,
		"body_h": 1.05, "track": 0.8, "cgf": 0.7, "cgr": 0.68, "cgh": 0.5, "wr": 0.31, "belt": 0.86, "roof_w": 0.15,
		"bottom": 0.0, "vmax_kmh": 95.0, "ai_vmax": 22.0, "blocks": bl, "decals": [], "opts": [], "liv": [], "anchors": {},
		"engine": {"cyl": 1, "sound": "two_stroke"}, "stiff_k": 0.5, "part_hp_k": 0.6, "crash_k": 1.5, "beam": [5.0, 14.0],
		"phys": _ph("moto", 210.0, {"drag_coef": 0.25, "gears": PackedFloat32Array([2.8, 1.9, 1.4, 1.0]), "redline": 6500.0, "peak_rpm": 4500.0, "max_hp": 200.0}),
		"lamps": {"head": [[0.0, 0.9, -0.665]], "tail": [[0.0, 0.74, 0.835]], "size": [0.15, 0.075]},
		"bumpers": {"style": "none"}, "mirrors": [[0.3, 1.09, -0.43], [-0.3, 1.09, -0.43]],
		"eject_dv": 5.0,
		"ride": {"kind": "moto", "stem": -0.49, "seat": [0.78, 0.16], "bars": [1.01, -0.23, 0.289], "feet": [0.3, 0.035, 0.2], "lean": 0.5},
		"axles": [_ax(-0.7, 0.31, 0.1, 0.0, 0), _ax(0.68, 0.31, 0.12, 0.0, 1)]}


static func _m_scooter() -> Dictionary:
	var bl := [
		_b(0.159, 0.06, 0.705, 0.64, 0.72, {"side": "dark", "top": "dark", "r": 0.035}),
		_b(0.11, -0.63, -0.47, 0.895, 0.99, {"side": "trim", "top": "trim", "front": "light"}),
		_b(0.103, 0.735, 0.86, 0.54, 0.615, {"side": "red", "top": "red", "back": "#b72222"}),
	]
	var opts := [_opt("box", 0.5, [_b(0.225, 0.455, 0.82, 0.72, 1.02, {"r": 0.05, "side": "paint2", "top": "paint2", "shade": 1.0})])]
	return {"cat": "moto", "kind": "moto", "two_wheel": true, "palette": "moto", "paint2": "scooter_box", "roof": 1.0, "L": 1.85,
		"W": 0.68, "body_h": 1.05, "track": 0.8, "cgf": 0.65, "cgr": 0.65, "cgh": 0.45, "wr": 0.275, "belt": 0.62, "roof_w": 0.15,
		"bottom": 0.0, "vmax_kmh": 47.0, "ai_vmax": 12.0, "blocks": bl, "decals": [], "opts": opts, "liv": [], "anchors": {},
		"engine": {"cyl": 1, "sound": "two_stroke"}, "stiff_k": 0.5, "part_hp_k": 0.6, "crash_k": 1.5, "beam": [4.0, 12.0],
		"phys": _ph("moto", 165.0, {"drag_coef": 0.22, "gears": PackedFloat32Array([2.2, 1.5, 1.0]), "redline": 7500.0, "peak_rpm": 5000.0, "max_hp": 150.0, "fuel_capacity": 7.0, "tire_mu": 1.4, "steer_rate": 4.4, "steer_return": 4.0}),
		"lamps": {"head": [[0.0, 0.99, -0.58]], "tail": [[0.0, 0.615, 0.815]], "size": [0.15, 0.075]},
		"bumpers": {"style": "none"}, "mirrors": [],
		"eject_dv": 4.6,
		"ride": {"kind": "scooter", "stem": -0.48, "seat": [0.72, 0.2], "bars": [0.96, -0.184, 0.256], "feet": [0.235, -0.135, 0.145], "lean": 0.38},
		"axles": [_ax(-0.65, 0.275, 0.09, 0.0, 0), _ax(0.65, 0.275, 0.1, 0.0, 1)]}


static func _m_bicycle() -> Dictionary:
	var bl := [
		_b(0.084, 0.175, 0.365, 0.865, 0.91, {"side": "dark", "top": "dark", "r": 0.035}),
		_b(0.047, -0.565, -0.425, 0.749, 0.814, {"side": "trim", "top": "trim", "front": "light"}),
		_b(0.045, 0.31, 0.405, 0.793, 0.843, {"side": "red", "top": "red", "back": "#b72222"}),
	]
	var opts := [
		_opt("basket", 0.35, [_b(0.145, -0.72, -0.445, 0.85, 1.0, {"side": "#876746", "top": "#49382b", "r": 0.035})]),
		_opt("rack", 0.4, [_b(0.078, 0.41, 0.82, 0.725, 0.745, {"side": "trim", "top": "trim"})]),
		_opt("step_through", 0.5),
	]
	return {"cat": "bike", "kind": "bike", "two_wheel": true, "palette": "bike", "roof": 1.0, "L": 1.78, "W": 0.6, "body_h": 1.1,
		"track": 0.8, "cgf": 0.55, "cgr": 0.55, "cgh": 0.55, "wr": 0.34, "belt": 0.67, "roof_w": 0.1, "bottom": 0.0,
		"vmax_kmh": 36.0, "ai_vmax": 5.5, "blocks": bl, "decals": [], "opts": opts, "liv": [], "anchors": {},
		"engine": {"cyl": 1, "sound": "none"}, "uses_fuel": false, "stiff_k": 0.4, "part_hp_k": 0.5, "crash_k": 1.8,
		"beam": [3.0, 8.0],
		"phys": _ph("bike", 92.0, {"drag_coef": 0.3, "tire_mu": 1.28, "steer_rate": 4.3, "steer_return": 4.0}),
		"lamps": {"head": [[0.0, 0.814, -0.515]], "tail": [[0.0, 0.843, 0.36]], "size": [0.078, 0.052]},
		"bumpers": {"style": "none"}, "mirrors": [],
		"eject_dv": 3.8,
		"ride": {"kind": "pedal", "stem": -0.38, "seat": [0.91, 0.235], "bars": [1.045, -0.266, 0.234], "feet": [0.295, 0.115, 0.123], "lean": 0.67, "crank": 0.17},
		"axles": [_ax(-0.55, 0.34, 0.04, 0.0, 0), _ax(0.55, 0.34, 0.04, 0.0, 1)]}


static func lift_k(id: String, cat: String) -> float:
	if LIFT_ID.has(id):
		return LIFT_ID[id]
	return LIFT_CAT.get(cat, 1.0)


static func lift_y(sp: Dictionary, y: float) -> float:
	var fl: float = sp.get("lift_floor", 0.0)
	return fl + (y - fl) * float(sp.get("lift_k", 1.0))


static func _lift_blocks(sp: Dictionary, blocks: Array, keep_height := false) -> void:
	for b: Dictionary in blocks:
		var yr: Array = b["y"]
		var y0 := lift_y(sp, float(yr[0]))
		var y1 := y0 + float(yr[1]) - float(yr[0]) if keep_height else lift_y(sp, float(yr[1]))
		b["y"] = [y0, y1]


static func _lift_decals(sp: Dictionary, decals: Array) -> void:
	for dc: Dictionary in decals:
		if dc.has("y"):
			dc["y"] = lift_y(sp, float(dc["y"]))


static func _scale_values(values: Array, k: float) -> void:
	for i in values.size():
		values[i] = float(values[i]) * k


static func _size_road_body(sp: Dictionary, k: float) -> void:
	for key in ["W", "L", "track", "cgf", "cgr", "roof_w"]:
		sp[key] *= k
	for group: Dictionary in [sp] + sp["opts"]:
		for b: Dictionary in group.get("blocks", []):
			for key in ["x", "z", "in"]:
				if b.has(key):
					_scale_values(b[key], k)
			if b.has("r"):
				b["r"] *= k
			for pane: Array in b.get("win", []):
				_scale_values(pane, k)
		for decal: Dictionary in group.get("decals", []):
			if decal.has("plane"):
				decal["off"] *= k
				for point: Array in decal["pts"]:
					point[0] *= k
			else:
				_scale_values(decal["rect"] if decal.has("rect") else decal["circle"], k)
			if decal.has("r"):
				decal["r"] *= k
	for point: Array in sp["lamps"]["head"] + sp["lamps"]["tail"] + sp["mirrors"]:
		point[0] *= k
		point[2] *= k
	sp["lamps"]["size"][0] *= k
	for axle: Dictionary in sp["axles"]:
		axle["x"] *= k
		axle["z"] *= k
		axle["w"] *= k
	for anchor: Array in sp["anchors"].values():
		for i in 4:
			anchor[i] *= k
	sp["bumpers"]["w"] *= k
	_scale_values(sp["bumpers"]["z"], k)
	if sp.has("cargo"):
		for key in ["z0", "z1"]:
			sp["cargo"][key] *= k
	_scale_steering(sp, k)


static func _size_two_wheeler(sp: Dictionary) -> void:
	var ride: Dictionary = sp["ride"]
	var pedal: bool = ride["kind"] == "pedal"
	var k := CharLook.VIS
	sp["visual_scale"] = k
	ride["stem"] = float(ride["stem"]) * k
	for key in ["L", "W", "body_h", "roof", "track", "cgf", "cgr", "cgh", "wr", "belt", "roof_w"]:
		sp[key] = float(sp[key]) * k
	var blocks: Array = sp["blocks"]
	var all_blocks := blocks.duplicate()
	for opt: Dictionary in sp["opts"]:
		all_blocks.append_array(opt["blocks"])
	for block: Dictionary in all_blocks:
		for key in ["x", "y", "z", "in"]:
			if block.has(key):
				_scale_values(block[key], k)
		if block.has("r"):
			block["r"] = float(block["r"]) * k
	for decal: Dictionary in sp["decals"]:
		_scale_values(decal["rect"], k)
		decal["y"] = float(decal["y"]) * k
	for axle: Dictionary in sp["axles"]:
		for key in ["z", "r", "w"]:
			axle[key] = float(axle[key]) * k
	var lamps: Dictionary = sp["lamps"]
	_scale_values(lamps["size"], k)
	for point: Array in lamps["head"] + lamps["tail"] + sp["mirrors"]:
		_scale_values(point, k)
	for point: Array in lamps["head"] + lamps["tail"]:
		var top := surface_top(blocks, float(point[0]), float(point[2]), float(point[1]))
		if top > -INF:
			point[1] = top + LAMP_LIFT
	for key in ["seat", "bars", "feet"]:
		_scale_values(ride[key], k)
	if pedal:
		ride["crank"] = float(ride["crank"]) * k
	_scale_steering(sp, k)


static func _scale_steering(sp: Dictionary, k: float) -> void:
	var phys: Dictionary = sp["phys"]
	var original := float(phys.get("steer_max", 0.62))
	var limit := atan(tan(original) * k)
	for key in ["steer_rate", "steer_return"]:
		phys[key] = float(phys.get(key, 3.2 if key == "steer_rate" else 5.0)) * limit / original
	phys["steer_max"] = limit


static func _lift(sp: Dictionary) -> void:
	if sp["two_wheel"]:
		_size_two_wheeler(sp)
		return
	var k := lift_k(String(sp["id"]), String(sp["cat"]))
	if sp["cat"] == "car":
		k *= 1.09
	elif sp["cat"] == "van":
		k *= 1.04
	if is_equal_approx(k, 1.0):
		return
	var fl := INF
	for b: Dictionary in sp["blocks"]:
		fl = minf(fl, float(b["y"][0]))
	sp["lift_floor"] = fl
	sp["lift_k"] = k
	_lift_blocks(sp, sp["blocks"])
	_lift_decals(sp, sp["decals"])
	for o: Dictionary in sp["opts"]:
		_lift_blocks(sp, o.get("blocks", []), true)
		_lift_decals(sp, o.get("decals", []))
	sp["roof"] = lift_y(sp, float(sp["roof"]))
	sp["belt"] = lift_y(sp, float(sp["belt"]))
	sp["body_h"] = lift_y(sp, float(sp["body_h"]))
	var anchors: Dictionary = sp["anchors"]
	for key in anchors:
		var a: Array = anchors[key]
		a[4] = lift_y(sp, float(a[4]))
	for key in ["head", "tail"]:
		for lp: Array in sp["lamps"][key]:
			lp[1] = lift_y(sp, float(lp[1]))
	for mp: Array in sp["mirrors"]:
		mp[1] = lift_y(sp, float(mp[1]))
	if sp["bumpers"].has("y"):
		sp["bumpers"]["y"] = lift_y(sp, float(sp["bumpers"]["y"]))
	if sp.has("cargo"):
		var c: Dictionary = sp["cargo"]
		c["y0"] = lift_y(sp, float(c["y0"]))
		c["y1"] = lift_y(sp, float(c["y1"]))
	var kw := 1.0 + (k - 1.0) * 0.5
	for ax: Dictionary in sp["axles"]:
		ax["r"] = float(ax["r"]) * kw


const LAMP_LIFT := 0.012


static func surface_top(blocks: Array, x: float, z: float, y: float) -> float:
	var best := -INF
	var gap := INF
	for b: Dictionary in blocks:
		var zr: Array = b["z"]
		var xr: Array = b["x"]
		if z < float(zr[0]) or z > float(zr[1]) or x < float(xr[0]) - 0.001 or x > float(xr[1]) + 0.001:
			continue
		var top: float = b["y"][1]
		if absf(top - y) < gap:
			gap = absf(top - y)
			best = top
	return best


static func surface_half(sp: Dictionary, z: float, y: float) -> float:
	return _surf_x(sp["blocks"], z, y - LAMP_LIFT)


static func _surf_x(blocks: Array, z: float, y: float) -> float:
	var best := 0.0
	for b: Dictionary in blocks:
		var zr: Array = b["z"]
		var yr: Array = b["y"]
		if z < float(zr[0]) or z > float(zr[1]) or y < float(yr[0]) - 0.001 or y > float(yr[1]) + 0.001:
			continue
		var xr: Array = b["x"]
		var x := maxf(absf(float(xr[0])), absf(float(xr[1])))
		var h := float(yr[1]) - float(yr[0])
		var inset: Array = b.get("in", [0.0, 0.0, 0.0])
		if h > 0.001:
			x -= float(inset[2]) * (y - float(yr[0])) / h
		best = maxf(best, x)
	return best


static func _face(blocks: Array, front: bool, x: float, y: float) -> Dictionary:
	var best := INF if front else -INF
	var lim := 0.0
	for b: Dictionary in blocks:
		var yr: Array = b["y"]
		var xr: Array = b["x"]
		var zr: Array = b["z"]
		if y < float(yr[0]) or y > float(yr[1]):
			continue
		var hx := minf(absf(float(xr[0])), absf(float(xr[1]))) if float(xr[0]) * float(xr[1]) > 0.0 else maxf(absf(float(xr[0])), absf(float(xr[1])))
		if hx < absf(x) + 0.08:
			continue
		var zf := float(zr[0]) if front else float(zr[1])
		if (front and zf < best) or (not front and zf > best):
			best = zf
			lim = hx - minf(float(b.get("r", 0.0)), hx) - 0.012
	if is_inf(best):
		return {}
	return {"z": best, "lim": lim}


static func _pd(plane: String, off: float, pts: Array, role: String, both := true) -> Dictionary:
	return {"plane": plane, "off": off, "pts": pts, "role": role, "both": both, "y": 0.0}


static func _prect(u0: float, v0: float, u1: float, v1: float) -> Array:
	return [[u0, v0], [u1, v0], [u1, v1], [u0, v1]]


static func _details(sp: Dictionary) -> Array:
	var out := []
	if sp["two_wheel"]:
		return out
	var blocks: Array = sp["blocks"]
	var kind: String = sp["kind"]
	var layout := VehicleBody._door_layout(sp)
	var cabin: Dictionary = {}
	for b: Dictionary in blocks:
		if not (b.get("win", []) as Array).is_empty() or b.get("front") == "glass":
			cabin = b
			break
	for ax: Dictionary in sp["axles"]:
		var wx: float = ax["x"]
		if wx == 0.0:
			continue
		var r: float = ax["r"]
		var wz: float = ax["z"]
		var xs := 0.0
		for ys in [r * 0.9, r * 1.7]:
			xs = maxf(xs, _surf_x(blocks, wz, ys))
		var ylo := INF
		var yhi := 0.0
		var zlo := INF
		var zhi := -INF
		for b: Dictionary in blocks:
			var zr: Array = b["z"]
			var yr: Array = b["y"]
			if wz < float(zr[0]) or wz > float(zr[1]) or float(yr[0]) > r * 1.7 or float(yr[1]) < r * 0.9:
				continue
			if maxf(absf(float(b["x"][0])), absf(float(b["x"][1]))) < xs - 0.001:
				continue
			ylo = minf(ylo, float(yr[0]))
			yhi = maxf(yhi, float(yr[1]))
			zlo = minf(zlo, float(zr[0]))
			zhi = maxf(zhi, float(zr[1]))
		if is_inf(ylo):
			continue
		var ww: float = float(ax["w"]) * (2.2 if ax["dual"] else 1.0)
		if xs < wx - ww * 0.5 + 0.005 or xs <= 0.0:
			continue
		var ra := r * 1.14
		var pts := []
		for k in 9:
			var a := deg_to_rad(-30.0 + 30.0 * float(k))
			pts.append([clampf(wz + ra * cos(a), zlo + 0.01, zhi - 0.01), clampf(r + ra * sin(a), ylo, yhi)])
		out.append(_pd("x", xs + 0.006, pts, "dark", true))
	if kind == "car" or kind == "van" or kind == "truck" or kind == "bus":
		_door_lines(sp, blocks, cabin, layout, out)
	if sp.has("cargo"):
		_cargo_lines(sp["cargo"], blocks, out)
	_face_lights(sp, blocks, out)
	return out


static func _cargo_lines(c: Dictionary, blocks: Array, out: Array) -> void:
	var z0: float = c["z0"]
	var z1: float = c["z1"]
	var y0: float = c["y0"]
	var y1: float = c["y1"]
	var zm := (z0 + z1) * 0.5
	var sx := _surf_x(blocks, zm, (y0 + y1) * 0.5)
	if sx <= 0.0:
		return
	var o := sx + 0.006
	var ry := lerpf(y0, y1, float(c.get("rail", 0.3)))
	out.append(_pd("x", o, _prect(z0 + 0.1, ry, z1 - 0.3, ry + 0.035), "trim"))
	var step: float = c.get("step", 0.0)
	if step > 0.0:
		var z := z0 + step
		while z < z1 - 0.4:
			out.append(_pd("x", o, _prect(z - 0.008, y0 + 0.08, z + 0.008, y1 - 0.08), "dark"))
			z += step
	if c.get("slide", false):
		for zz: float in [z0 + 0.2, z0 + 1.25]:
			out.append(_pd("x", o, _prect(zz - 0.008, y0 + 0.1, zz + 0.008, y1 - 0.1), "dark", false))
		out.append(_pd("x", o, _prect(z0 + 0.2, y1 - 0.108, z0 + 1.25, y1 - 0.092), "dark", false))
	var fz := z1 + 0.006
	var rx := _surf_x(blocks, z1 - 0.05, (y0 + y1) * 0.5)
	out.append(_pd("z", fz, _prect(-0.01, y0 + 0.1, 0.01, y1 - 0.1), "dark", false))
	out.append(_pd("z", fz, _prect(-rx + 0.12, ry, rx - 0.12, ry + 0.03), "trim", false))


static func _door_lines(sp: Dictionary, blocks: Array, cabin: Dictionary, layout: Dictionary, out: Array) -> void:
	var kind: String = sp["kind"]
	if sp["id"] == "bus":
		var side_x := 1.28
		var spans := [[-5.3, -4.05], [0.8, 2.05]]
		for sp2: Array in spans:
			var mid := (float(sp2[0]) + float(sp2[1])) * 0.5
			for z: float in [sp2[0], mid, sp2[1]]:
				out.append(_pd("x", side_x + 0.006, _prect(z - 0.012, lift_y(sp, 0.5), z + 0.012, lift_y(sp, 2.88)), "dark", false))
		out.append(_pd("x", side_x + 0.006, _prect(-5.6, lift_y(sp, 0.95), 5.6, lift_y(sp, 0.95) + 0.04), "trim"))
		out.append(_pd("x", side_x + 0.006, _prect(-5.6, lift_y(sp, 1.3), 5.6, lift_y(sp, 1.3) + 0.04), "paint2"))
		return
	if cabin.is_empty():
		return
	var wins: Array = cabin.get("win", [])
	var cy: Array = cabin["y"]
	var low := 0.0
	var found := false
	for b: Dictionary in blocks:
		var by: Array = b["y"]
		var bz: Array = b["z"]
		if is_equal_approx(float(by[1]), float(cy[0])) and float(bz[0]) < float(cabin["z"][0]) + 0.5 and float(bz[1]) > float(cabin["z"][1]) - 0.5:
			low = float(by[0])
			found = true
			break
	if not found or wins.is_empty():
		return
	var belt: float = cy[0]
	var zs := [float(wins[0][0]) - 0.1]
	for i in range(1, wins.size()):
		zs.append((float(wins[i - 1][1]) + float(wins[i][0])) * 0.5)
	zs.append(float(wins[wins.size() - 1][1]) + 0.1)
	var skip_l := not layout.is_empty()
	var df: float = layout.get("front", 0.0)
	var dr: float = layout.get("rear", 0.0)
	for i in zs.size():
		var z: float = zs[i]
		var edge := i == 0 or i == zs.size() - 1
		var ytop := belt - 0.02 if edge else float(cy[1]) - 0.02
		var sx := _surf_x(blocks, z, belt - 0.05)
		if sx <= 0.0:
			continue
		var line := _prect(z - 0.007, low + 0.03, z + 0.007, ytop)
		out.append(_pd("x", sx + 0.006, line, "dark"))
		if skip_l and (absf(z - df) < 0.12 or absf(z - dr) < 0.12):
			out[out.size() - 1]["both"] = false
		if i > 0 and (kind == "car" or i == 1):
			var hz := z - 0.1
			var hl := _prect(hz - 0.16, belt - 0.1, hz, belt - 0.075)
			out.append(_pd("x", sx + 0.006, hl, "trim"))
			if skip_l and hz > df and hz < dr:
				out[out.size() - 1]["both"] = false
	if kind == "car":
		var hlen: float = float(sp["L"]) * 0.5 - 0.3
		var zf := maxf(float(zs[0]) - 0.35, -hlen)
		var zr2 := minf(float(zs[zs.size() - 1]) + 0.35, hlen)
		var sxb := _surf_x(blocks, (zf + zr2) * 0.5, belt - 0.12)
		var role := "chrome" if sp.get("era", "") == "old" and sp["bumpers"]["style"] == "chrome" else "trim"
		var strip := _prect(zf, belt - 0.14, zr2, belt - 0.125)
		if sxb > 0.0:
			if skip_l:
				out.append(_pd("x", sxb + 0.006, strip, role, false))
				out.append(_pd("x", -(sxb + 0.006), _prect(zf, belt - 0.14, df - 0.02, belt - 0.125), role, false))
				out.append(_pd("x", -(sxb + 0.006), _prect(dr + 0.02, belt - 0.14, zr2, belt - 0.125), role, false))
			else:
				out.append(_pd("x", sxb + 0.006, strip, role))


static func _face_lights(sp: Dictionary, blocks: Array, out: Array) -> void:
	var lamps: Dictionary = sp["lamps"]
	if sp["cat"] in ["truck","van","bus"] or sp["id"] == "pickup":
		var heavy: bool = sp["cat"] == "truck"
		var height := 1.07 if heavy else 0.83
		var rear := _face(blocks, false, 0.0, height)
		if not rear.is_empty() and float(rear["lim"]) > 0.42 and absf(float(rear["z"])-float(sp["L"])*0.5) < 0.09:
			var z := float(rear["z"])
			out.append(_pd("z",z+0.009,_prect(-0.31,height-0.09,0.31,height+0.09),"trim",false))
			out.append(_pd("z",z+0.013,_prect(-0.29,height-0.073,0.29,height+0.073),"white",false))
			out.append(_pd("z",z+0.017,_prect(-0.289,height-0.071,-0.239,height+0.071),"#285698",false))
			for s: float in [-1.0,1.0]:
				var x := s * minf(float(rear["lim"])-0.115,float(sp["W"])*0.39)
				out.append(_pd("z",z+0.009,_prect(x-0.094,height-0.126,x+0.094,height+0.21),"trim",false))
				out.append(_pd("z",z+0.013,_prect(x-0.075,height-0.104,x+0.075,height+0.097),"#ac2e38",false))
				out.append(_pd("z",z+0.013,_prect(x-0.075,height+0.11,x+0.075,height+0.19),"amber",false))
	for front in [true, false]:
		var list: Array = lamps["head"] if front else lamps["tail"]
		for lp: Array in list:
			var lx: float = lp[0]
			var ly: float = lp[1]
			var ylo := ly - 0.12
			var f := _face(blocks, front, lx, ylo)
			if f.is_empty():
				continue
			var hw := 0.13 if front else 0.12
			var x1 := minf(absf(lx) + hw, float(f["lim"]))
			var x0 := minf(absf(lx) - hw, x1 - 0.04)
			if x1 - x0 < 0.05:
				continue
			var z: float = f["z"]
			var off := z - 0.006 if front else z + 0.006
			var u0 := x0 if lx >= 0.0 else -x1
			var u1 := x1 if lx >= 0.0 else -x0
			var y1 := ly - 0.03
			var y0 := y1 - (0.1 if front else 0.15)
			out.append(_pd("z", off, _prect(u0, y0, u1, y1), "light" if front else "red", false))
			if not front:
				out.append(_pd("z", off, _prect(u0 + 0.02, y0 + 0.02, u1 - 0.02, y0 + 0.05), "amber", false))
	if sp["kind"] == "van" or sp["kind"] == "truck":
		var hl: Array = lamps["head"]
		if hl.size() >= 2:
			var lx: float = absf(float(hl[0][0]))
			var ly: float = hl[0][1]
			var f := _face(blocks, true, lx - 0.1, ly - 0.3)
			if not f.is_empty():
				var off2: float = float(f["z"]) - 0.006
				var gx := minf(lx - 0.2, float(f["lim"]))
				out.append(_pd("z", off2, _prect(-gx, ly - 0.42, gx, ly - 0.12), "dark", false))
				out.append(_pd("z", off2 - 0.002, _prect(-gx + 0.05, ly - 0.3, gx - 0.05, ly - 0.27), "chrome", false))


static func _livery_parts(id: String, a: Dictionary) -> Dictionary:
	var blocks := []
	var decals := []
	var roof: Array = a.get("roof", [])
	var hood: Array = a.get("hood", [])
	var rear: Array = a.get("rear", [])
	var sh: Array = a.get("shoulder", [])
	var has_roof := roof.size() == 5
	var cx := 0.0
	var cz := 0.0
	var ry := 0.0
	var rw := 0.0
	if has_roof:
		cx = (float(roof[0]) + float(roof[2])) * 0.5
		cz = (float(roof[1]) + float(roof[3])) * 0.5
		ry = roof[4]
		rw = (float(roof[2]) - float(roof[0])) * 0.5
	match id:
		"taxi_mint":
			blocks.append(_b(0.38, cz - 0.14, cz + 0.14, ry, ry + 0.18,
				{"in": [0.06, 0.06, 0.13], "side": "#174d48", "top": "white"}))
		"patrol", "works", "courier", "gas":
			var n := 3 if id == "gas" else 2
			for i in n:
				var x := (i - (n - 1) * 0.5) * 0.29
				decals.append(_dr(x - 0.09, roof[1] + 0.12, x + 0.09, roof[3] - 0.12, ry, "paint2"))
			decals.append(_dr(hood[0] + 0.1, hood[1] + 0.06, hood[2] - 0.1, hood[3] - 0.05, hood[4], "paint2"))
		"taxi_w", "taxi_y", "taxi_k":
			if has_roof:
				var hx := minf(0.26, rw * 0.5)
				var col := "#161616" if id == "taxi_y" else "#e8b800"
				blocks.append(_bx(cx - hx, cx + hx, cz - 0.1, cz + 0.1, ry, ry + 0.13, {"r": 0.04, "side": col, "top": col, "shade": 1.0}))
				if id == "taxi_y":
					decals.append(_dr(cx - hx + 0.05, cz - 0.05, cx + hx - 0.05, cz + 0.05, ry + 0.13, "white"))
		"police":
			if hood.size() == 5:
				decals.append(_dr(hood[0], float(hood[1]) + 0.3, hood[2], float(hood[1]) + 0.5, hood[4], "paint2"))
			if rear.size() == 5:
				decals.append(_dr(rear[0], float(rear[3]) - 0.55, rear[2], float(rear[3]) - 0.35, rear[4], "paint2"))
			if sh.size() == 5:
				decals.append(_dr(sh[0], sh[1], sh[2], sh[3], sh[4], "paint2"))
				decals.append(_dr(-float(sh[2]), sh[1], -float(sh[0]), sh[3], sh[4], "paint2"))
		"ambulance":
			if has_roof:
				decals.append(_dr(roof[0] + 0.03, float(roof[1]) + 0.03, roof[2] - 0.03, float(roof[3]) - 0.03, ry, "white"))
				decals.append(_dr(cx - 0.12, float(roof[1]) + 0.2, cx + 0.12, float(roof[3]) - 0.2, ry, "paint2", {"lift": 0.0}))
			if hood.size() == 5:
				decals.append(_dr(hood[0], float(hood[1]) + 0.3, hood[2], float(hood[1]) + 0.5, hood[4], "paint2"))
		"fire":
			if rear.size() == 5:
				var z0: float = rear[1]
				var z1: float = rear[3]
				var ry2: float = rear[4]
				blocks.append(_bx(-0.55, -0.48, z0 + 0.2, z1 - 0.2, ry2, ry2 + 0.06, {"side": "white", "top": "white"}))
				blocks.append(_bx(0.48, 0.55, z0 + 0.2, z1 - 0.2, ry2, ry2 + 0.06, {"side": "white", "top": "white"}))
				var n := 8
				for i in n:
					var z := lerpf(z0 + 0.3, z1 - 0.3, float(i) / (n - 1))
					blocks.append(_b(0.5, z - 0.025, z + 0.025, ry2, ry2 + 0.04, {"side": "white", "top": "white"}))
			if has_roof:
				decals.append(_dr(roof[0] + 0.05, float(roof[1]) + 0.2, roof[2] - 0.05, float(roof[1]) + 0.35, ry, "paint2"))
		"school":
			if has_roof:
				var hz := minf(0.22, (float(roof[3]) - float(roof[1])) * 0.3)
				var hx2 := minf(0.35, rw * 0.6)
				blocks.append(_bx(cx - hx2, cx + hx2, cz - hz, cz + hz, ry, ry + 0.26,
					{"in": [hz - 0.025, hz - 0.025, 0.02], "side": "#264db3", "top": "white"}))
		"municipal":
			if has_roof:
				decals.append(_dr(cx - 0.15, float(roof[1]) + 0.05, cx + 0.15, float(roof[3]) - 0.05, ry, "paint2", {"lift": 0.0}))
			if hood.size() == 5:
				decals.append(_dr(hood[0], float(hood[1]) + 0.3, hood[2], float(hood[1]) + 0.5, hood[4], "paint2"))
		"delivery":
			if has_roof:
				decals.append(_dr(roof[0] + 0.05, float(roof[1]) + 0.08, roof[2] - 0.05, float(roof[1]) + 0.4, ry, "paint2"))
			if hood.size() == 5:
				decals.append(_dr(hood[0], float(hood[1]) + 0.25, hood[2], float(hood[1]) + 0.45, hood[4], "paint2"))
	return {"blocks": blocks, "decals": decals}
