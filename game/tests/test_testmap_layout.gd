extends SceneTree

const REGION := "res://data/worlds/test/testbed/"
const PROP_HALF_SIZES := {
	0: Vector2(1.15, 0.6), 1: Vector2(1.2, 1.2), 5: Vector2(0.55, 0.55),
	11: Vector2(1.7, 0.25), 12: Vector2(1.25, 0.25),
	54: Vector2(0.55, 0.55), 55: Vector2(0.55, 0.55), 56: Vector2(0.55, 0.6),
	57: Vector2(0.6, 0.65), 58: Vector2(0.9, 0.8), 59: Vector2(6.1, 0.95),
	60: Vector2(0.85, 0.5), 61: Vector2(1.25, 0.25), 62: Vector2(0.85, 0.85),
	63: Vector2(1.15, 0.45), 64: Vector2(1.2, 0.5), 65: Vector2(0.65, 0.45),
	66: Vector2(0.65, 0.45), 67: Vector2(0.65, 0.45), 68: Vector2(0.65, 0.45),
	69: Vector2(1.25, 0.35),
}

var failures := 0
var panels := 0
var solar_ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _triangles(flat: Array, origin: Vector2) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for i in range(0, flat.size(), 6):
		var tri := PackedVector2Array()
		for k in range(i, i + 6, 2):
			tri.append(origin + Vector2(flat[k], flat[k + 1]))
		result.append(tri)
	return result


func _covered(p: Vector2, tris: Array[PackedVector2Array]) -> bool:
	for tri: PackedVector2Array in tris:
		if Geometry2D.is_point_in_polygon(p, tri):
			return true
	return false


func _bounds(poly: PackedVector2Array) -> Rect2:
	var bounds := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		bounds = bounds.expand(p)
	return bounds


func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var area := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		area += absf(ChunkBuilder._area2(poly)) * 0.5
	return area


func _run() -> void:
	var trees: Array = []
	var props: Array = []
	var doors: Array[Vector2] = []
	var paths: Array[PackedVector2Array] = []
	var marks: Array[PackedVector2Array] = []
	var mesh_overlap := 0.0
	var houses := 0
	for x in 6:
		for z in 6:
			var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(
				REGION + "chunks/c_%d_%d.json.gz" % [x, z]).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
			var origin := Vector2(x, z) * 256.0
			var layers: Dictionary = data["layers"]
			var road := _triangles(layers["road"], origin)
			var sidewalks := _triangles(layers["sidewalk"], origin)
			sidewalks.append_array(_triangles(layers["curb"], origin))
			for tri: PackedVector2Array in sidewalks:
				var bounds := _bounds(tri)
				for t: PackedVector2Array in road:
					if bounds.intersects(_bounds(t)):
						mesh_overlap += _overlap(tri, t)
			var ribbons := PathBuilder.build(PathBuilder.parse(data.get("paths", [])), [origin.x, origin.y], {})
			if ribbons.has("block"):
				paths.append_array(_triangles(Array(ribbons["block"]), origin))
			marks.append_array(_triangles(layers["marks"], origin))
			for p: Array in data["props"]:
				props.append([origin + Vector2(p[0], p[1]), float(p[2]), int(p[3])])
			for t: Array in data["trees"]:
				trees.append([origin + Vector2(t[0], t[1]), float(t[2]), int(t[3])])
			for b: Dictionary in data["buildings"]:
				if b["k"] == "house":
					houses += 1
					if b.has("door"):
						var r: Array = b["r"]
						var door := Vector2(b["door"][0], b["door"][1])
						if door.x > float(r[0]) and door.x < float(r[2]) and (door.y == float(r[1]) or door.y == float(r[5])):
							doors.append(origin + door)
					var acc := ChunkBuilder.BldAcc.new()
					var ring: Array = b["r"]
					var pts := PackedVector2Array()
					for i in range(0, ring.size(), 2):
						pts.append(Vector2(ring[i], ring[i + 1]))
					ChunkBuilder._add_building(acc, pts, b["t"], float(b["h"]), "house", int(b["hs"]), 0, 0, 1, b)
					_check_panel_normals(acc)
	_check(mesh_overlap < 0.002, "sidewalk and kerb stay outside carriageway (%.5f m² triangulation overlap)" % mesh_overlap)
	_check(_clear_trees(trees, props), "street prop and tree footprints are clear across chunk boundaries")
	_check(doors.size() == houses and _door_paths(doors, props, paths), "all %d house doors connect to their gates by path ribbons" % houses)
	_test_zebras(marks)
	_test_gates(props)
	_test_street_clearance(props, doors)
	_test_ped_heads()
	_test_solar_fixtures()
	_check(solar_ok and panels > 0, "%d panel faces point within 45 degrees of south" % panels)
	quit(0 if failures == 0 else 1)


func _clear_trees(trees: Array, props: Array) -> bool:
	for t: Array in trees:
		var center: Vector2 = t[0]
		var radius := float(t[1]) * (1.6 if int(t[2]) >= 2 else 1.15)
		for p: Array in props:
			if not PROP_HALF_SIZES.has(p[2]):
				continue
			var half: Vector2 = PROP_HALF_SIZES[p[2]]
			var delta: Vector2 = center - p[0]
			var local := delta.rotated(float(p[1])).abs()
			if (local - half).max(Vector2.ZERO).length() < radius:
				return false
	return true


func _fence_ends(props: Array) -> Array[Vector2]:
	var ends: Array[Vector2] = []
	for p: Array in props:
		if int(p[2]) != 12:
			continue
		var pos: Vector2 = p[0]
		var yaw := float(p[1])
		var along := Vector2(cos(yaw), -sin(yaw)) * 1.25
		ends.append(pos + along)
		ends.append(pos - along)
	return ends


func _test_gates(props: Array) -> void:
	var ends := _fence_ends(props)
	var gates := 0
	var loose := 0
	var inside := 0
	for g: Array in props:
		if int(g[2]) != 11:
			continue
		gates += 1
		var gp: Vector2 = g[0]
		for sx in [-1.0, 1.0]:
			var post := gp + Vector2(1.6 * sx, 0.0)
			var best := INF
			for e in ends:
				best = minf(best, e.distance_to(post))
			if best >= 0.05:
				loose += 1
		for p: Array in props:
			if int(p[2]) != 12:
				continue
			var pos: Vector2 = p[0]
			if absf(pos.y - gp.y) < 0.3 and absf(sin(float(p[1]))) < 0.01 and absf(pos.x - gp.x) < 6.0:
				var lo := pos.x - 1.25
				var hi := pos.x + 1.25
				if hi > gp.x - 1.55 and lo < gp.x + 1.55:
					inside += 1
	_check(gates > 0 and loose == 0, "%d gates: every gate post meets a fence end (gap < 0.05 m), %d loose" % [gates, loose])
	_check(inside == 0, "no fence section reaches into a gate opening (%d)" % inside)


func _rect_distance(p: Array, point: Vector2) -> float:
	var half: Vector2 = PROP_HALF_SIZES[p[2]] if PROP_HALF_SIZES.has(p[2]) else Vector2(0.6, 0.6)
	var local := (point - (p[0] as Vector2)).rotated(float(p[1])).abs()
	return (local - half).max(Vector2.ZERO).length()


func _test_street_clearance(props: Array, doors: Array[Vector2]) -> void:
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "roads.json"))
	var entrances: Array[Vector2] = doors.duplicate()
	var street: Array = []
	var banners_on_fence := true
	var ends := _fence_ends(props)
	for p: Array in props:
		var kind := int(p[2])
		if kind == 11:
			entrances.append(p[0])
		if kind in [0, 1, 2, 5, 24, 33] or (kind >= 54 and kind <= 69):
			street.append(p)
		if kind == 61:
			var host := false
			for q: Array in props:
				if int(q[2]) == 12 and (q[0] as Vector2).distance_to(p[0]) < 0.05 and absf(float(q[1]) - float(p[1])) < 0.01:
					host = true
			banners_on_fence = banners_on_fence and host
	var blocked := 0
	var corridor := 0
	var crowded := 0
	for p: Array in street:
		var need := 6.0 if int(p[2]) == 59 else 3.0
		for e in entrances:
			if _rect_distance(p, e) < need - 0.001:
				blocked += 1
				break
	for gate in entrances:
		var nearest := Vector2.INF
		for edge: Dictionary in roads["edges"]:
			var pts: Array = edge["pts"]
			for i in pts.size() - 1:
				var a := Vector2(pts[i][0], pts[i][1])
				var b := Vector2(pts[i + 1][0], pts[i + 1][1])
				var c := Geometry2D.get_closest_point_to_segment(gate, a, b)
				if c.distance_to(gate) < nearest.distance_to(gate):
					nearest = c
		if gate.distance_to(nearest) > 25.0:
			continue
		for p: Array in street:
			for k in 21:
				if _rect_distance(p, gate.lerp(nearest, float(k) / 20.0)) < 1.0:
					corridor += 1
					break
	for i in street.size():
		var a: Array = street[i]
		for j in range(i + 1, street.size()):
			var b: Array = street[j]
			if (a[0] as Vector2).distance_to(b[0]) > 8.0:
				continue
			var half_a: Vector2 = PROP_HALF_SIZES.get(a[2], Vector2(0.6, 0.6))
			var half_b: Vector2 = PROP_HALF_SIZES.get(b[2], Vector2(0.6, 0.6))
			if _overlap(_rect(a, half_a), _rect(b, half_b)) > 0.01:
				crowded += 1
	_check(blocked == 0, "no street prop within 3 m (billboards 6 m) of a gate or door (%d)" % blocked)
	_check(corridor == 0, "no street prop on a gate-to-road corridor (%d)" % corridor)
	_check(crowded == 0, "street props do not overlap each other (%d)" % crowded)
	_check(banners_on_fence and ends.size() > 0, "fence banners sit on a fence section")
	var billboards := 0
	for p: Array in street:
		if int(p[2]) == 59:
			billboards += 1
	_check(billboards >= 1, "billboard present")


func _rect(p: Array, half: Vector2) -> PackedVector2Array:
	var c := cos(float(p[1]))
	var s := sin(float(p[1]))
	var pos: Vector2 = p[0]
	var out := PackedVector2Array()
	for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var a: float = k.x * half.x
		var b: float = k.y * half.y
		out.append(pos + Vector2(c * a + s * b, -s * a + c * b))
	return out


func _test_ped_heads() -> void:
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "roads.json"))
	var walk: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(REGION + "walks.json.gz")
		.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var net := RoadNetwork.new()
	net.setup(roads)
	var heads := 0
	var crossings := 0
	var good := true
	for si in net.signals.size():
		var node := -1
		for n in net.signals[si]["members"]:
			node = int(n)
		for lane in net.signals[si]["phase"]:
			var pts := net.lane_points(lane)
			var end := pts[pts.size() - 1]
			var dir := net.lane_end_dir(lane)
			var edge: Dictionary = net.edges[lane >> 1]
			var sites := SignalMeshes.ped_sites(end, dir, float(edge["w"]), net.lane_offset(lane))
			var right := Vector2(-dir.y, dir.x)
			var span := (sites[0] - sites[1]).dot(right)
			good = good and span > float(edge["w"]) and absf((sites[0] - sites[1]).dot(dir)) < 0.01
			for row: Array in walk["edges"]:
				if int(row[2]) == 2 and int(row[5]) == lane >> 1 and int(row[6]) == node:
					crossings += 1
					var xy: Array = row[4]
					var ends := [Vector2(xy[0], xy[1]), Vector2(xy[2], xy[3])]
					var matched := 0
					for site in sites:
						for e: Vector2 in ends:
							if site.distance_to(e) < 2.5:
								matched += 1
								break
					heads += matched
					good = good and matched == 2
	_check(good and crossings == 4 and heads == 8, "%d signalised crossings carry %d pedestrian heads on opposite kerbs" % [crossings, heads])


func _door_paths(doors: Array[Vector2], props: Array, paths: Array[PackedVector2Array]) -> bool:
	var isolated := 0
	for door: Vector2 in doors:
		var gate := Vector2.INF
		for p: Array in props:
			var pos: Vector2 = p[0]
			if p[2] == 11 and is_equal_approx(door.x, pos.x) and door.distance_to(pos) < door.distance_to(gate):
				gate = pos
		if not gate.is_finite():
			gate = Vector2(door.x, 1468.0 if door.y > 650.0 else 67.0)
		if door.y < 150.0 or door.y > 650.0:
			isolated += 1
		for k in range(1, 20):
			if not _covered(door.lerp(gate, float(k) / 20.0), paths):
				return false
	return isolated >= 3


func _test_zebras(marks: Array[PackedVector2Array]) -> void:
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "roads.json"))
	var walk: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(REGION + "walks.json.gz")
		.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var expected := {}
	var boxes: Array[PackedVector2Array] = []
	var clear := true
	for row: Array in walk["edges"]:
		if int(row[2]) != 2:
			continue
		var n := int(row[6])
		var ei := int(row[5])
		var edge: Dictionary = roads["edges"][ei]
		var p: Array = roads["nodes"][n]
		var junction := Vector2(p[0], p[1])
		var points: Array = edge["pts"]
		var next: Array = points[1] if int(edge["a"]) == n else points[points.size() - 2]
		var along := (Vector2(next[0], next[1]) - junction).normalized()
		var across := Vector2(-along.y, along.x)
		var xy: Array = row[4]
		var left := Vector2(xy[0], xy[1])
		var right := Vector2(xy[2], xy[3])
		var mid := (left + right) * 0.5
		var count := int((float(edge["w"]) - 0.6) / 0.85)
		clear = clear and (mid - junction).dot(along) - 1.3 > float(roads["jr"][n])
		clear = clear and absf((left - right).normalized().dot(along)) < 0.01
		var key := Vector2i(n, ei)
		clear = clear and not expected.has(key)
		expected[key] = true
		for i in count:
			var c := mid + across * ((float(i) - float(count - 1) * 0.5) * 0.85)
			var a := along * 1.3
			var b := across * 0.26
			var stripe := PackedVector2Array([c - a - b, c + a - b, c + a + b, c - a + b])
			var bounds := _bounds(stripe)
			var area := 0.0
			for mark: PackedVector2Array in marks:
				if bounds.intersects(_bounds(mark)):
					area += _overlap(stripe, mark)
			var gap := _covered(c + across * 0.425, marks)
			if absf(area - 2.6 * 0.52) >= 0.04 or gap:
				print("  zebra at %s arm %d stripe %d area %.4f gap painted %s" % [junction, ei, i, area, gap])
				clear = false
			for other: PackedVector2Array in boxes:
				if bounds.intersects(_bounds(other)):
					clear = clear and _overlap(stripe, other) < 0.001
			boxes.append(stripe)
		clear = clear and not _covered(mid + along * 1.65 + across * 1.0, marks)
	var arms := 0
	for ei in (roads["edges"] as Array).size():
		var edge: Dictionary = roads["edges"][ei]
		if not bool(edge["sidewalk"]):
			continue
		for n: int in [int(edge["a"]), int(edge["b"])]:
			if float(roads["jr"][n]) > 0.0:
				arms += 1
				clear = clear and expected.has(Vector2i(n, ei))
	_check(clear and arms == expected.size() and arms > 0, "%d junction arms have separate longitudinal zebras and clear approaches" % arms)


func _check_panel_normals(acc: ChunkBuilder.BldAcc) -> void:
	for i in range(0, acc.rn.size(), 3):
		if acc.rc[i].is_equal_approx(ChunkBuilder.SOLAR_COL):
			var n := acc.rn[i]
			solar_ok = solar_ok and n.y > 0.0 and Vector2(n.x, n.z).normalized().y >= sqrt(0.5) - 0.000001
			panels += 1


func _test_solar_fixtures() -> void:
	var acc := ChunkBuilder.BldAcc.new()
	var cx := ChunkBuilder.BldCtx.new()
	var a := Vector2(-5, -4)
	var b := Vector2(5, -4)
	var c := Vector2(5, 4)
	var d := Vector2(-5, 4)
	acc.r_flat_quad(a, b, c, d, 4.0, Color.WHITE)
	var before := panels
	ChunkBuilder._solar_on_roof(acc, cx, 0, 6, true)
	_check_panel_normals(acc)
	_check(panels > before, "flat roof emits tilted south-facing panels")
	acc = ChunkBuilder.BldAcc.new()
	acc.r_pitch_tri(Vector3(-5, 4, -4), Vector3(5, 4, -4), Vector3(5, 7, 4), Color.WHITE, Vector2.RIGHT, Vector2.DOWN)
	ChunkBuilder._solar_on_roof(acc, ChunkBuilder.BldCtx.new(), 0, 3, false)
	_check(acc.rv.size() == 3, "north-facing shed roof skips solar")
