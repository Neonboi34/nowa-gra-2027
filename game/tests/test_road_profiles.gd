extends SceneTree

var failures := 0


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _share(table: Dictionary, keys: Array) -> float:
	var total := 0.0
	var part := 0.0
	for key: String in table:
		total += float(table[key])
		if keys.has(key):
			part += float(table[key])
	return part / total


func _initialize() -> void:
	var farm := ["tractor_old", "tractor_big", "tarpan", "puszcza", "odra", "step"]
	var dear: Array = TrafficMix.GROUPS["premium"].keys()
	var relic: Array = TrafficMix.GROUPS["relic"].keys()
	for tables: Dictionary in [TrafficMix.TABLES, TrafficMix.PARKED]:
		_check(tables.size() == 5, "five zone tables")
		_check(_share(tables[TrafficMix.WILD], dear) < 0.002, "valuable cars nearly never in the wild")
		_check(_share(tables[TrafficMix.CITY], farm) < 0.005, "farm vehicles nearly never in the city")
		_check(_share(tables[TrafficMix.CITY], dear) > 0.08, "valuable cars are a city sight")
		_check(_share(tables[TrafficMix.WILD], farm) > 0.2 and _share(tables[TrafficMix.WILD], relic) > 0.25,
				"old and farm vehicles rule the back roads")

	var city := RoadProfile.of("CITY")
	var village := RoadProfile.of("VILLAGE")
	var rural := RoadProfile.of("RURAL")
	var wild := RoadProfile.of("wild")
	_check(city.density > RoadProfile.of("TOWN").density and RoadProfile.of("TOWN").density > village.density
			and rural.density > wild.density * 2.0, "density falls with remoteness")
	_check(is_equal_approx(city.limit_for("primary"), 13.9) and is_equal_approx(village.limit_for("secondary"), 13.9),
			"50 km/h in built-up areas")
	_check(is_equal_approx(rural.limit_for("primary"), 25.0) and rural.limit_for("secondary_link") > 20.0, "90 on rural main roads")
	_check(village.driver_limit("tertiary", 0.0) * 3.6 > 55.0 and village.driver_limit("tertiary", 1.0) * 3.6 > 65.0,
			"village drivers ignore the 50")
	_check(wild.driver_limit("unclassified", 0.5) < wild.limit_for("unclassified"), "back road drivers stay under the limit")
	_check(city.spacing < village.spacing and wild.spacing > 60.0 and wild.group > 0.5 and rural.overtake > city.overtake,
			"gaps, pairs and overtaking differ")

	var mix := TrafficMix.new()
	mix.setup({"centers": [{"name": "A", "kind": "city", "pos": [0, 0], "core": 300.0}],
		"places": [{"type": "village", "pos": [3000, 0]}, {"type": "village", "pos": [3200, 0]}]})
	var far := Vector2(9000, 9000)
	_check(RoadProfile.resolve(mix, [], Vector2.ZERO, "primary").name == "CITY", "city resolves")
	_check(RoadProfile.resolve(mix, [], Vector2(3000, 10), "residential").name == "VILLAGE", "village resolves")
	_check(RoadProfile.resolve(mix, [], far, "primary").name == "RURAL", "main road far away is rural")
	_check(RoadProfile.resolve(mix, [], far, "unclassified").name == "WILD", "remote back road is wild")
	var zones := [{"profile": "WILD", "rect": [-50, -50, 50, 50]},
		{"profile": "VILLAGE", "polygon": [8900, 8900, 9100, 8900, 9100, 9100, 8900, 9100]}]
	_check(RoadProfile.resolve(mix, zones, Vector2.ZERO, "primary").name == "WILD", "rect zone overrides")
	_check(RoadProfile.resolve(mix, zones, far, "primary").name == "VILLAGE", "polygon zone overrides")

	var reach := 300.0 * 1.6
	var inside := RoadProfile.blended_density(mix, [], Vector2(reach - 200.0, 0), "primary", 0.0)
	var edge := RoadProfile.blended_density(mix, [], Vector2(reach, 0), "primary", 0.0)
	var outside := RoadProfile.blended_density(mix, [], Vector2(reach + 200.0, 0), "primary", 0.0)
	_check(inside > edge and edge > outside, "density blends across the border %.2f %.2f %.2f" % [inside, edge, outside])
	_check(RoadProfile.blended_density(mix, [], Vector2.ZERO, "primary", 1.0) < city.density, "quieter at night")
	print("road_profiles failures=%d" % failures)
	quit(1 if failures else 0)
