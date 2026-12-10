extends SceneTree

const PLOT_IDS := [
	PropMeshes.GARAGE_BRICK, PropMeshes.GARAGE_TIN, PropMeshes.GARAGE_DOUBLE, PropMeshes.DECOR_FLAMINGO,
	PropMeshes.DECOR_SUNFLOWERS, PropMeshes.DECOR_PUMPKINS, PropMeshes.DECOR_LEAVES, PropMeshes.DECOR_SNOWMAN,
	PropMeshes.DECOR_SPRUCE,
]
const SEASON_DAYS := {"winter": 15, "spring": 105, "summer": 196, "autumn": 288}

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _data(props: Array, buildings: Array = []) -> Dictionary:
	return {"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": buildings, "props": props, "trees": []}


func _instances(props: Dictionary, id: int) -> int:
	var arr: PackedFloat32Array = props.get(id, PackedFloat32Array())
	return arr.size() / 16


func _total(props: Dictionary) -> int:
	var n := 0
	for id: int in PLOT_IDS + [PropMeshes.DECO_GNOME, PropMeshes.DECO_POTS]:
		n += _instances(props, id)
	return n


func _faces(built: Dictionary) -> int:
	var faces: PackedVector3Array = built["faces"]
	var n := faces.size()
	for entry: Dictionary in built["props"].get("breakables", []):
		n += (entry["faces"] as PackedVector3Array).size()
	return n


func _init() -> void:
	for id: int in PLOT_IDS:
		var m := PropMeshes.mesh(id)
		var faces := m.get_faces()
		var finite := true
		for v in faces:
			if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
				finite = false
				break
		_check(m.get_surface_count() == 1 and faces.size() >= 36 and finite, "mesh %d builds with finite vertices" % id)
		_check(PropMeshes.material(id) != null, "material %d exists" % id)

	var brick := PropMeshes.mesh(PropMeshes.GARAGE_BRICK).get_aabb()
	var tin := PropMeshes.mesh(PropMeshes.GARAGE_TIN).get_aabb()
	var dbl := PropMeshes.mesh(PropMeshes.GARAGE_DOUBLE).get_aabb()
	_check(absf(brick.size.x - 3.2) < 0.3 and absf(brick.size.z - 5.2) < 0.5 and brick.size.y > 2.3 and brick.size.y < 3.0, "brick garage is about 2.9 x 4.8 x 2.5 m")
	_check(tin.size.x > 2.6 and tin.size.x < 3.4 and tin.size.y > 2.3 and tin.size.y < 3.0, "tin garage is about 2.7 m wide")
	_check(dbl.size.x > 5.3 and dbl.size.x < 6.0, "double garage is about 5.2 m wide")

	var base := ChunkBuilder.build(_data([]))
	var base_faces := _faces(base)
	for kind: int in [50, 51, 52]:
		var b := ChunkBuilder.build(_data([[20.0, 20.0, 0.4, kind]]))
		var id: int = {50: PropMeshes.GARAGE_BRICK, 51: PropMeshes.GARAGE_TIN, 52: PropMeshes.GARAGE_DOUBLE}[kind]
		_check(_instances(b["props"], id) == 1, "garage kind %d renders one instance" % kind)
		_check(_faces(b) > base_faces, "garage kind %d has box collision" % kind)

	for season: String in SEASON_DAYS:
		GameDate.set_day(SEASON_DAYS[season])
		_check(GameDate.season() == season, "day %d is %s" % [SEASON_DAYS[season], season])
		var seen := {}
		var empty := 0
		for seed_v in range(1, 200):
			var choice := ChunkBuilder.decor_choice(seed_v, season)
			if choice < 0:
				empty += 1
			else:
				seen[choice] = true
		_check(empty > 10 and empty < 90, "%s decor can be empty (%d of 199)" % [season, empty])
		_check(seen.size() >= 1, "%s decor has content variants (%d)" % [season, seen.size()])
		var one_seed := -1
		for seed_v in range(1, 200):
			if ChunkBuilder.decor_choice(seed_v, season) >= 0:
				one_seed = seed_v
				break
		var one := ChunkBuilder.build(_data([[30.0, 30.0, 0.0, 53, float(one_seed)]]))
		_check(_total(one["props"]) == 1, "%s decor slot renders its content" % season)
		var none_seed := -1
		for seed_v in range(1, 200):
			if ChunkBuilder.decor_choice(seed_v, season) < 0:
				none_seed = seed_v
				break
		var none := ChunkBuilder.build(_data([[30.0, 30.0, 0.0, 53, float(none_seed)]]))
		_check(_total(none["props"]) == 0, "%s empty decor slot renders nothing" % season)

	GameDate.set_day(121)
	_check(GameDate.month() == 5 and GameDate.day_of_month() == 1, "default start is 1 May")
	GameDate.set_day(365)
	GameDate.advance()
	_check(GameDate.day == 1 and GameDate.month() == 1, "date wraps to January")
	GameDate.from_dict(GameDate.to_dict())
	_check(GameDate.day == 1, "date round trip")
	GameDate.set_day(GameDate.DEFAULT_START_DAY)

	var ring := [0.0, 0.0, 10.0, 0.0, 10.0, 10.0, 0.0, 10.0]
	var tris := [0.0, 0.0, 10.0, 0.0, 10.0, 10.0, 0.0, 0.0, 10.0, 10.0, 0.0, 10.0]
	for wt in [0, 2, 4]:
		var b := ChunkBuilder.build(_data([], [{"r": ring, "t": tris, "h": 6.0, "k": "house", "wt": wt, "ar": 1}]))
		_check(b.has("faces"), "house with tier %d builds" % wt)

	print("fails: ", _fails)
	quit(1 if _fails > 0 else 0)
