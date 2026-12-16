extends SceneTree

const DIR := "res://data/worlds/normal/podlasie_south/"

var fails: Array[String] = []


func _read(name: String) -> Dictionary:
	var f := FileAccess.open(DIR + name, FileAccess.READ)
	return JSON.parse_string(f.get_as_text())


func _check(ok: bool, msg: String) -> void:
	if not ok:
		fails.append(msg)
		print("FAIL ", msg)


func _initialize() -> void:
	var seen := {}
	for tables: Dictionary in [TrafficMix.TABLES, TrafficMix.PARKED]:
		for area: int in tables:
			for key: String in tables[area]:
				if not key.begins_with("@"):
					_check(VehicleModels.ids().has(key) and tables[area][key] > 0.0, "invalid weight " + key)
					seen[key] = true
	for id in VehicleModels.ids():
		_check(seen.has(id) or id in ["bus", "ute68"], "missing from traffic " + id)
	var region := _read("region.json")
	var roads := _read("roads.json")
	var mix := TrafficMix.new()
	mix.setup(region)
	print("R_v=%.1f" % mix.r_village)
	var centres := {}
	for c in region["centers"]:
		centres[c["name"]] = Vector2(c["pos"][0], c["pos"][1])
	var village := Vector2.ZERO
	for pl in region["places"]:
		if pl["type"] == "village":
			village = Vector2(pl["pos"][0], pl["pos"][1])
			break
	var probes := {"Bialystok": centres["Białystok"], "Hajnowka": centres["Hajnówka"], "village": village, "far": Vector2(40000, 40000)}
	var names := ["CITY", "TOWN", "VILLAGE", "RURAL"]
	var got := {}
	for k in probes:
		var a := mix.area_at(probes[k])
		got[k] = a
		print("area_at %s %s -> %s town=%s" % [k, probes[k], names[a], mix.town_at(probes[k])])
	_check(got["Bialystok"] == TrafficMix.CITY, "Bialystok not CITY")
	_check(got["Hajnowka"] == TrafficMix.TOWN, "Hajnowka not TOWN")
	_check(got["village"] == TrafficMix.VILLAGE, "village not VILLAGE")
	_check(got["far"] == TrafficMix.RURAL, "far not RURAL")

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for area in 4:
		for cls in ["secondary", "residential", "trunk"]:
			for night in [0.0, 1.0]:
				var lane_w := 3.0 if cls == "residential" else 3.6
				var cats := {}
				var specials := {}
				for i in 3000:
					var pk := mix.pick(area, cls, lane_w, night, true, rng, "Hajnówka")
					var role: String = pk["role"]
					var model: String = pk["model"] if pk["model"] != "" else "sedan"
					var sp := VehicleModels.spec(model)
					var cat: String = sp["cat"]
					cats[cat] = int(cats.get(cat, 0)) + 1
					if pk["livery"] != "":
						var key: String = String(pk["livery"]) if role == "traffic" else role
						specials[key] = int(specials.get(key, 0)) + 1
					if cls == "trunk":
						_check(model != "bicycle" and model != "scooter" and cat != "tractor", "slow vehicle on trunk: " + model)
					if cls == "residential":
						_check(float(sp["L"]) < 9.0, "long vehicle on residential: " + model)
					_check(pk["livery"] == "" or role != "traffic" or sp["liv"].has(pk["livery"]) or pk["livery"] in ["municipal", "fire", "ambulance", "delivery"], "livery not allowed %s %s" % [model, pk["livery"]])
				var line := ""
				for c in cats:
					line += " %s=%.1f%%" % [c, 100.0 * cats[c] / 3000.0]
				var sline := ""
				for c in specials:
					sline += " %s=%.1f%%" % [c, 100.0 * specials[c] / 3000.0]
				print("%s %s night=%.0f |%s | special:%s" % [names[area], cls, night, line, sline])
	for i in 400:
		var no_riders := mix.pick(TrafficMix.CITY, "secondary", 3.6, 0.0, false, rng)
		_check(not VehicleModels.spec(no_riders["model"] if no_riders["model"] != "" else "sedan")["two_wheel"], "two-wheeler without riders")
	var narrow_bad := 0
	for i in 1500:
		var pk := mix.pick(TrafficMix.RURAL, "secondary", 2.6, 0.0, true, rng)
		var m: String = pk["model"] if pk["model"] != "" else "sedan"
		if float(VehicleModels.spec(m)["L"]) >= 7.5:
			narrow_bad += 1
	_check(narrow_bad == 0, "long vehicle on narrow lane")

	for area in 4:
		for i in 500:
			var h := float(i) / 500.0
			var a := mix.parked_pick(area, h, fposmod(h * 13.7, 1.0))
			var b := mix.parked_pick(area, h, fposmod(h * 13.7, 1.0))
			_check(a == b, "parked pick not deterministic")
			var m: String = a["model"]
			_check(float(VehicleModels.spec(m)["L"]) <= 6.1, "parked too long: " + m)
			_check(a["livery"] == "" or VehicleModels.spec(m)["liv"].has(a["livery"]), "parked livery %s %s" % [m, a["livery"]])

	var entry: Dictionary = SpecialVehicles.ENTRIES[0]
	var r := SpecialVehicles.resolve(region, roads, entry)
	_check(not r.is_empty(), "special not resolved")
	if not r.is_empty():
		var pos: Vector2 = r["pos"]
		var h: Vector2 = r["heading"]
		var hc: Vector2 = centres["Hajnówka"]
		var away := (pos - hc).normalized()
		print("special pos=%s heading=%s dist_to_expected=%.1f dot=%.2f edges=%s" % [pos, h, pos.distance_to(hc + Vector2(7, -273)), h.dot(away), r["edges"]])
		_check(pos.distance_to(hc + Vector2(7, -273)) < 60.0, "special too far from expected")
		_check(h.dot(away) > 0.5, "special heading not outbound")

	print("RESULT ", "PASS" if fails.is_empty() else "FAIL %d" % fails.size())
	quit(0 if fails.is_empty() else 1)
