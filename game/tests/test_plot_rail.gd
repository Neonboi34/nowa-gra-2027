extends SceneTree

const REGION := "res://data/worlds/test/testbed/"
const FENCE_CLEAR := 9.5

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _line_distance(line: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	for i in line.size() - 1:
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p))
	return best


func _run() -> void:
	var region: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "region.json"))
	var line := PackedVector2Array()
	for p: Array in region["rail"]["lines"][0]["points"]:
		line.append(Vector2(p[0], p[2]))
	var fences := 0
	var worst := INF
	var angled := 0
	var buildings := 0
	var building_worst := INF
	for x in 6:
		for z in 6:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(
				REGION + "chunks/c_%d_%d.json.gz" % [x, z]).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			var org := Vector2(x, z) * 256.0
			for p: Array in data["props"]:
				var kind := int(p[3])
				if kind != 12 and kind != 11:
					continue
				var pos := org + Vector2(p[0], p[1])
				if pos.y < 400.0 and _line_distance(line, pos) < 60.0:
					fences += 1
					worst = minf(worst, _line_distance(line, pos))
					var yaw := float(p[2])
					if kind == 12 and absf(sin(yaw * 2.0)) > 0.05:
						angled += 1
			for b: Dictionary in data["buildings"]:
				if b["k"] != "house":
					continue
				var ring: Array = b["r"]
				var c := org + Vector2((float(ring[0]) + float(ring[4])) * 0.5, (float(ring[1]) + float(ring[5])) * 0.5)
				if _line_distance(line, c) < 80.0:
					buildings += 1
					building_worst = minf(building_worst, _line_distance(line, c))
	_check(fences > 10, "plots near the railway have fences (%d)" % fences)
	_check(worst >= FENCE_CLEAR, "no plot fence enters the railway corridor, closest %.1f m" % worst)
	_check(angled >= 2, "a clipped plot is fenced along an angled edge (%d sections)" % angled)
	_check(buildings >= 1 and building_worst > 18.0, "houses stay clear of the track and platforms, closest %.1f m" % building_worst)
	print("PASS plot rail" if _fails == 0 else "FAIL plot rail (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
