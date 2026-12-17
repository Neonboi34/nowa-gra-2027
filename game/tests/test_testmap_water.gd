extends SceneTree

const REGION := "res://data/worlds/test/testbed/"

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _chunk(cx: int, cz: int) -> Dictionary:
	var raw := FileAccess.get_file_as_bytes(REGION + "chunks/c_%d_%d.json.gz" % [cx, cz]).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	return JSON.parse_string(raw.get_string_from_utf8())


func _wet(x: float, z: float, indexes: Dictionary) -> bool:
	var key := Vector2i(floori(x / 256.0), floori(z / 256.0))
	if not indexes.has(key):
		return false
	var ix: Dictionary = indexes[key]
	return Terrain.point_in_index({"grid": ix["grid"], "tris": ix["tris"]}, x - key.x * 256.0, z - key.y * 256.0)


func _init() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "region.json"))
	_check(Terrain.load_region(REGION, info["terrain"]), "test terrain loads")
	var indexes := {}
	var bridges: Array = []
	var tri_count := 0
	for cx in 6:
		for cz in 6:
			var data := _chunk(cx, cz)
			var flat: Array = data["layers"].get("water", [])
			if flat.is_empty():
				continue
			tri_count += flat.size() / 6
			var ix := ChunkBuilder._water_index(flat)
			indexes[Vector2i(cx, cz)] = ix
			for b: Array in data.get("bridges", []):
				bridges.append([Vector2(b[0] + cx * 256.0, b[1] + cz * 256.0), Vector2(b[2] + cx * 256.0, b[3] + cz * 256.0), float(b[4]) * 0.5])
	_check(tri_count > 200, "water triangles exist (%d)" % tri_count)
	_check(is_equal_approx(Terrain.cell, 2.0), "test terrain uses a 2 m grid")

	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var inside := 0
	var dry := 0
	for key: Vector2i in indexes:
		var ix: Dictionary = indexes[key]
		var tris: PackedFloat32Array = ix["tris"]
		for t in tris.size() / 6:
			var a := Vector2(tris[t * 6], tris[t * 6 + 1])
			var b := Vector2(tris[t * 6 + 2], tris[t * 6 + 3])
			var c := Vector2(tris[t * 6 + 4], tris[t * 6 + 5])
			for k in 3:
				var u := rng.randf()
				var v := rng.randf()
				if u + v > 1.0:
					u = 1.0 - u
					v = 1.0 - v
				var p := a + (b - a) * u + (c - a) * v + Vector2(key.x * 256.0, key.y * 256.0)
				var near_deck := false
				for br: Array in bridges:
					var s: Vector2 = br[0]
					var e: Vector2 = br[1]
					var l2 := s.distance_squared_to(e)
					var f := clampf((p - s).dot(e - s) / l2, 0.0, 1.0)
					if p.distance_to(s + (e - s) * f) < float(br[2]) + 2.5:
						near_deck = true
						break
				if near_deck:
					continue
				var lv := Terrain.water_level(p.x, p.y)
				if lv < Terrain.NO_WATER * 0.5:
					continue
				inside += 1
				if Terrain.height(p.x, p.y) > lv + 0.2:
					dry += 1
	_check(inside > 500 and dry == 0, "no walkable ground above the water inside the water polygon (%d of %d)" % [dry, inside])

	var gaps := 0
	var probes := 0
	var zs: Array = []
	for z in range(1075, 1150, 1):
		zs.append(float(z))
	for z in range(1175, 1290, 1):
		zs.append(float(z))
	for z: float in zs:
		var found := false
		var x := 1380.0
		while x <= 1430.0:
			if _wet(x, z, indexes):
				found = true
			x += 0.5
		probes += 1
		if not found:
			gaps += 1
	_check(gaps == 0, "the stream has no dry gap along its straight reach (%d of %d rows)" % [gaps, probes])

	var prev_left := NAN
	var changes := 0
	for z in range(1075, 1150, 5):
		var left := NAN
		var x := 1385.0
		while x <= 1425.0:
			if _wet(x, float(z), indexes):
				left = x
				break
			x += 0.25
		if not is_nan(prev_left) and not is_nan(left):
			if absf(left - prev_left) > 0.05:
				changes += 1
		prev_left = left
	_check(changes >= 8, "the west bank is irregular, not a straight line (%d of 14 steps move)" % changes)

	var in_water := 0
	var gravel_end := 0.0
	for cx in 6:
		for cz in 6:
			var data := _chunk(cx, cz)
			for p: Array in data.get("props", []):
				if int(p[3]) == 35 or int(p[3]) == 36:
					continue
				if Terrain.water_depth(float(p[0]) + cx * 256.0, float(p[1]) + cz * 256.0) > 0.05:
					in_water += 1
			for t: Array in data.get("trees", []):
				if Terrain.water_depth(float(t[0]) + cx * 256.0, float(t[1]) + cz * 256.0) > 0.05:
					in_water += 1
			var gravel: Array = data["layers"].get("gravel", [])
			for i in range(0, gravel.size(), 2):
				var gz := float(gravel[i + 1]) + cz * 256.0
				if absf(gz - 1163.0) < 3.0:
					gravel_end = maxf(gravel_end, float(gravel[i]) + cx * 256.0)
	_check(in_water == 0, "no static prop or tree stands in water (%d)" % in_water)
	_check(gravel_end > 1466.0, "the footpath reaches the ring road (ends at x=%.1f)" % gravel_end)

	var lake_gap := 0
	for pt: Vector2 in [Vector2(1236, 868), Vector2(1240, 872), Vector2(1244, 876), Vector2(1250, 882), Vector2(1258, 888), Vector2(1226, 856), Vector2(1218, 854)]:
		if not _wet(pt.x, pt.y, indexes):
			lake_gap += 1
	_check(lake_gap == 0, "the stream and the inlet overlap the pond (%d dry probes)" % lake_gap)

	var lo := INF
	var hi := -INF
	var fa := Vector2(1398.0, 1166.0)
	var fb := Vector2(1412.0, 1152.0)
	for i in 31:
		var q := fa.lerp(fb, float(i) / 30.0)
		var h := Terrain.height(q.x, q.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	_check(hi - lo < 0.05, "the footbridge deck is level (%.3f m spread)" % (hi - lo))
	var ua := (fb - fa).normalized()
	var ea := fa - ua * 2.0
	var eb := fb + ua * 2.0
	_check(absf(Terrain.height(ea.x, ea.y) - Terrain.height(eb.x, eb.y)) < 0.05, "the footbridge meets the bank height")

	var canal_gap := 0
	for x in [470.0, 474.0, 475.4, 480.0, 484.6, 486.0, 490.0]:
		if not _wet(x, 720.0, indexes):
			canal_gap += 1
	_check(canal_gap == 0, "the canal runs under the road bridge (%d dry probes)" % canal_gap)

	print("ALL OK" if _fails == 0 else "failures: %d" % _fails)
	quit(1 if _fails > 0 else 0)
