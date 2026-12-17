extends SceneTree

const REGION := "res://data/worlds/test/testbed/"

var _fails := 0
var _boxes: Array[Rect2] = []
var _edges: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _load() -> void:
	for x in 6:
		for z in 6:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(
				REGION + "chunks/c_%d_%d.json.gz" % [x, z]).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			var org := Vector2(x, z) * 256.0
			for b: Dictionary in data["buildings"]:
				var ring: Array = b["r"]
				var lo := Vector2(INF, INF)
				var hi := Vector2(-INF, -INF)
				for i in range(0, ring.size(), 2):
					var p := org + Vector2(ring[i], ring[i + 1])
					lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
					hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
				_boxes.append(Rect2(lo, hi - lo))
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "roads.json"))
	_edges = roads["edges"]


func _loaded(_p: Vector3) -> bool:
	return true


func _road_at(pos: Vector3, reach: float) -> Dictionary:
	var p := Vector2(pos.x, pos.z)
	var best := {}
	var best_d := reach
	for e: Dictionary in _edges:
		var pts: Array = e["pts"]
		for j in pts.size() - 1:
			var a := Vector2(pts[j][0], pts[j][1])
			var b := Vector2(pts[j + 1][0], pts[j + 1][1])
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if q.distance_to(p) < best_d:
				best_d = q.distance_to(p)
				best = {"edge": e, "point": q, "dir": (b - a).normalized(), "dist": best_d}
	return best


func _homes(p: Vector2, radius: float) -> int:
	var n := 0
	for r in _boxes:
		if r.grow(radius).has_point(p):
			n += 1
	return n


func _picks(pp: Vector2, view: Rect2, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var out := []
	for i in count:
		var spot := WindProps.pick_spot(pp, view, rng, _loaded, _road_at, _homes)
		if not spot.is_empty():
			out.append(spot["pos"])
	return out


func _run() -> void:
	_load()
	var empty_pp := Vector2(700.0, 1465.0)
	var empty := _picks(empty_pp, Rect2(empty_pp - Vector2(30.0, 17.0), Vector2(60.0, 34.0)), 4000)
	_check(empty.is_empty(), "no loose prop spawns on an empty rural roadside (%d)" % empty.size())

	var town_pp := Vector2(400.0, 280.0)
	var view := Rect2(town_pp - Vector2(15.0, 6.0), Vector2(30.0, 12.0))
	var picks := _picks(town_pp, view, 4000)
	var inside := 0
	var homeless := 0
	for q: Vector2 in picks:
		if view.grow(WindProps.VIEW_MARGIN).has_point(q):
			inside += 1
		if _homes(q, WindProps.HOME_RADIUS) <= 0:
			homeless += 1
	_check(picks.size() > 20, "built-up street still gets loose props (%d picks)" % picks.size())
	_check(inside == 0, "loose props never spawn inside the camera ground rect plus margin (%d)" % inside)
	_check(homeless == 0, "loose props only spawn near buildings (%d)" % homeless)

	var wide := _picks(town_pp, Rect2(town_pp - Vector2(300.0, 300.0), Vector2(600.0, 600.0)), 2000)
	_check(wide.is_empty(), "nothing spawns when the camera rect covers every candidate (%d)" % wide.size())
	print("PASS wind props" if _fails == 0 else "FAIL wind props (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
