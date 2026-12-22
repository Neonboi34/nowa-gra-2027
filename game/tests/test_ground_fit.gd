extends SceneTree

const REGION := "res://data/worlds/test/testbed/"
const CHUNKS := ["c_4_0", "c_5_0", "c_4_1", "c_5_1"]
const ZONE := Rect2(1240.0, 100.0, 220.0, 400.0)
const FENCE_H := {12: [1.8], 13: [1.8, 1.95], 26: [1.4]}

var failures := 0
var _chunk_data: Dictionary = {}
var _chunk_built: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _plane(slope_x: float) -> void:
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0
	Terrain.w = 100
	Terrain.h = 100
	Terrain.data = PackedFloat32Array()
	Terrain.data.resize(10000)
	for z in 100:
		for x in 100:
			Terrain.data[z * 100 + x] = slope_x * float(x) * 4.0


func _load_chunk(name: String) -> Dictionary:
	var raw := FileAccess.get_file_as_bytes(REGION + "chunks/" + name + ".json.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	return JSON.parse_string(raw.get_string_from_utf8())


func _unit() -> void:
	_plane(0.1)
	var sq := PackedVector2Array([Vector2(8, 8), Vector2(18, 8), Vector2(18, 18), Vector2(8, 18)])
	var st := GroundFit.footprint(sq, 0.0, 0.0)
	_check(absf(float(st["drop"]) - 1.0) < 0.01 and absf(float(st["lo"]) - 0.8) < 0.01 and absf(float(st["hi"]) - 1.8) < 0.01, "footprint lo/hi/drop on a 10% plane")
	var down: Vector2 = st["down"]
	_check(down.x < -0.95 and absf(down.y) < 0.1, "downhill points to -x")
	_check(absf(GroundFit.floor_level(st, 0.25) - 2.05) < 0.01, "floor sits plinth above the highest ground")
	_plane(0.5)
	var steep := GroundFit.footprint(sq, 0.0, 0.0)
	_check(float(steep["drop"]) > 3.0 and absf(GroundFit.floor_level(steep, 0.25) - (float(steep["lo"]) + 3.25)) < 0.01, "floor is capped at lo + 3 + plinth on a big drop")
	_check(GroundFit.sink(0.5, 0.2) > 0.14 and GroundFit.sink(0.5, 0.2) < 0.16 and GroundFit.sink(0.5, 0.0) == 0.0, "sink grows with radius and slope, zero on flat")
	_plane(0.1)
	var rg := GroundFit.rect_range(20.0, 20.0, 0.0, 2.0, 1.0, 0.0, 0.0)
	_check(absf(rg.x - 1.8) < 0.01 and absf(rg.y - 2.2) < 0.01, "rect range spans the footprint")
	_check(GroundFit.plinth_for("barn", 100.0) == GroundFit.PLINTH_SMALL and GroundFit.plinth_for("kamienica", 300.0) == GroundFit.PLINTH_TALL
			and GroundFit.plinth_for("house", 120.0) == GroundFit.PLINTH_BUILDING and GroundFit.plinth_for("house", 20.0) == GroundFit.PLINTH_SMALL, "plinth by kind and size")
	var runs := ChunkBuilder.BoxRuns.new([0.0, 0.0])
	for k in 5:
		runs.add(12, 20.0 + 2.5 * float(k), 20.0, 0.0, 1.25, 0.2, 1.3)
	runs.flush()
	var tops: Array[float] = []
	for i in range(0, runs.faces.size(), 3):
		var a := runs.faces[i]
		var b := runs.faces[i + 1]
		var c := runs.faces[i + 2]
		if (b - a).cross(c - a).normalized().y > 0.5:
			tops.append_array([a.y, b.y, c.y])
	var hi := 0.0
	var lo := 100.0
	for t in tops:
		hi = maxf(hi, t)
		lo = minf(lo, t)
	_check(absf(hi - (Terrain.height(31.25, 20.0) + 1.3)) < 0.05 and absf(lo - (Terrain.height(18.75, 20.0) + 1.3)) < 0.05, "box run top follows a slope instead of one flat box")


func _top_y(faces: PackedVector3Array, p: Vector2) -> float:
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var n := (b - a).cross(c - a)
		if n.normalized().y < 0.5:
			continue
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])):
			return a.y - (n.x * (p.x - a.x) + n.z * (p.y - a.z)) / n.y
	return NAN


func _fences(name: String, origin: Vector2) -> void:
	var data: Dictionary = _chunk_data[name]
	var runs := ChunkBuilder.BoxRuns.new([origin.x, origin.y])
	var segs: Array = []
	for pr: Array in data["props"]:
		var kind := int(pr[3])
		if not FENCE_H.has(kind):
			continue
		var x := float(pr[0])
		var z := float(pr[1])
		var yaw := float(pr[2])
		ChunkBuilder._fence_run(runs, kind, x, z, yaw, Vector2(x, z))
		segs.append([kind, x, z, yaw])
	runs.flush()
	var checked := 0
	var worst := 0.0
	for s: Array in segs:
		var kind: int = s[0]
		var half := 1.0 if kind == 26 else 1.25
		var dir := Vector2(cos(float(s[3])), -sin(float(s[3])))
		var t := -half + 0.5
		while t <= half - 0.5:
			var p := Vector2(float(s[1]), float(s[2])) + dir * t
			var g := Terrain.height(p.x + origin.x, p.y + origin.y)
			var top := _top_y(runs.faces, p)
			if not is_nan(top):
				var best := 99.0
				for h: float in FENCE_H[kind]:
					best = minf(best, absf(top - (g + h)))
				worst = maxf(worst, best)
				checked += 1
			t += 1.0
	if segs.is_empty():
		return
	_check(checked > 0, "%s: %d fence samples have a collider" % [name, checked])
	_check(worst <= 0.5, "%s: fence colliders stay within 0.5 m of ground + height (worst %.2f)" % [name, worst])


func _buildings(name: String, origin: Vector2) -> void:
	var data: Dictionary = _chunk_data[name]
	for b: Dictionary in data["buildings"]:
		var ring: Array = b["r"]
		var pts := PackedVector2Array()
		for i in range(0, ring.size(), 2):
			pts.append(Vector2(ring[i], ring[i + 1]))
		var c := origin + pts[0]
		if not ZONE.has_point(c):
			continue
		var st := GroundFit.footprint(pts, origin.x, origin.y)
		var kind: String = b["k"]
		var area := absf(ChunkBuilder._area2(pts)) * 0.5
		var fl := GroundFit.floor_level(st, GroundFit.plinth_for(kind, area))
		var acc := ChunkBuilder.BldAcc.new()
		acc.origin = origin
		ChunkBuilder._add_building(acc, pts, b["t"], float(b["h"]), kind, int(b["hs"]), fl, fl, 1.0, b, float(st["lo"]))
		var capped := float(st["drop"]) > GroundFit.MAX_DROP
		var covers: bool = fl >= float(st["hi"]) + 0.01 if not capped else absf(fl - (float(st["lo"]) + GroundFit.MAX_DROP + GroundFit.plinth_for(kind, area))) < 0.01
		_check(covers, "%s %s: floor %.2f over ground %.2f..%.2f%s" % [name, kind, fl, st["lo"], st["hi"], " (capped)" if capped else ""])
		var min_y := INF
		for v in acc.wv:
			min_y = minf(min_y, v.y)
		_check(min_y <= float(st["lo"]) - 0.5, "%s %s: walls reach below the lowest ground (%.2f vs %.2f)" % [name, kind, min_y, st["lo"]])
		var built := ChunkBuilder._building_arrays([b], [origin.x, origin.y])
		var verts: PackedVector3Array = (built[0] as Array)[Mesh.ARRAY_VERTEX]
		var pipe_min := INF
		for v in verts:
			pipe_min = minf(pipe_min, v.y)
		_check(absf(pipe_min - min_y) < 0.01, "%s %s: builder pipeline matches the fitted base" % [name, kind])
		_check(absf(acc.lo - fl) < 0.001, "%s %s: windows and doors are measured from the floor" % [name, kind])
		if b.has("door"):
			_steps(b, acc, origin, fl, name)


func _steps(b: Dictionary, acc: ChunkBuilder.BldAcc, origin: Vector2, fl: float, name: String) -> void:
	var ring: Array = b["r"]
	var door := Vector2(b["door"][0], b["door"][1])
	var out := Vector2(0.0, -1.0) if is_equal_approx(door.y, float(ring[1])) else Vector2(0.0, 1.0)
	var front := Terrain.height(door.x + out.x * 0.5 + origin.x, door.y + out.y * 0.5 + origin.y)
	var need := fl - front > GroundFit.STEP_MIN
	var found := 0
	var lowest := INF
	var lowest_gap := 0.0
	for i in range(0, acc.faces.size(), 3):
		var a := acc.faces[i]
		var f2 := acc.faces[i + 1]
		var f3 := acc.faces[i + 2]
		if absf(a.y - f2.y) > 0.0001 or absf(a.y - f3.y) > 0.0001:
			continue
		var cen := Vector2((a.x + f2.x + f3.x) / 3.0, (a.z + f2.z + f3.z) / 3.0)
		if cen.distance_to(door) > 4.0 or a.y > fl + 0.001 or a.y < fl - 4.0:
			continue
		if (f2 - a).cross(f3 - a).y == 0.0:
			continue
		found += 1
		if a.y < lowest:
			lowest = a.y
			lowest_gap = a.y - Terrain.height(cen.x + origin.x, cen.y + origin.y)
	if need:
		var floor_to_ground := fl - front
		_check(found >= 4 and lowest_gap <= GroundFit.STEP_RISE + 0.1, "%s: steps lead from the door down to the ground (%.2f m, %d faces, last gap %.2f)" % [name, floor_to_ground, found, lowest_gap])
	else:
		_check(found == 0, "%s: no steps on level ground" % name)


func _props(name: String, origin: Vector2) -> void:
	var data: Dictionary = _chunk_data[name]
	var built: Dictionary = _chunk_built[name]
	var props: Dictionary = built["props"]
	var blocks: PackedFloat32Array = props.get(PropMeshes.BLOCK, PackedFloat32Array())
	for pr: Array in data["props"]:
		var kind := int(pr[3])
		var id := -1
		var half := Vector2.ZERO
		if kind == 0:
			id = PropMeshes.BENCH
			half = ChunkBuilder.FOOT_HALF[0]
		elif kind == 44:
			id = PropMeshes.GARDEN_TABLE
			half = ChunkBuilder.FOOT_HALF[44]
		elif kind == 50:
			id = PropMeshes.GARAGE_BRICK
			half = ChunkBuilder.YARD_HALF_SIZES[50]
		elif kind == 1:
			id = PropMeshes.STREET_LAMP
		elif kind == 24 or kind == 5:
			id = -2
		if id == -1:
			continue
		var arr: PackedFloat32Array = props.get(id, PackedFloat32Array())
		var x := float(pr[0])
		var z := float(pr[1])
		var y := NAN
		for i in range(0, arr.size(), 16):
			if absf(arr[i + 3] - x) < 0.02 and absf(arr[i + 11] - z) < 0.02:
				y = arr[i + 7]
		if id == -2:
			continue
		if is_nan(y):
			_check(false, "%s: prop %d at %.1f, %.1f has an instance" % [name, kind, x, z])
			continue
		var g := Terrain.height(x + origin.x, z + origin.y)
		if half == Vector2.ZERO:
			_check(y <= g + 0.0001 and y >= g - 0.6, "%s: post %d base %.2f vs ground %.2f" % [name, kind, y, g])
			continue
		var rg := GroundFit.rect_range(x, z, float(pr[2]), half.x, half.y, origin.x, origin.y)
		var drop := rg.y - rg.x
		var has_block := false
		for i in range(0, blocks.size(), 16):
			if absf(blocks[i + 3] - x) < 0.02 and absf(blocks[i + 11] - z) < 0.02:
				has_block = true
				_check(blocks[i + 7] <= rg.x + 0.001 and blocks[i + 7] + blocks[i + 5] >= y - 0.001, "%s: plinth block %d reaches the lowest ground" % [name, kind])
		var limit := 0.05 if (kind != 50 and drop <= ChunkBuilder.BLOCK_DROP) else drop + 0.05
		_check(y - rg.x <= limit and y >= rg.x - 0.5, "%s: prop %d base %.2f over lowest %.2f (drop %.2f)" % [name, kind, y, rg.x, drop])
		if drop > ChunkBuilder.BLOCK_DROP or (kind == 50 and drop > 0.15):
			_check(has_block, "%s: prop %d on a %.2f m drop gets a plinth block" % [name, kind, drop])


func _trees(name: String, origin: Vector2) -> void:
	var data: Dictionary = _chunk_data[name]
	var tree_data: Dictionary = _chunk_built[name]["trees"]
	var deeper := 0
	var seen := 0
	var worst := 0.0
	for t: Array in data["trees"]:
		var kind := int(t[3])
		if not TreeMeshes.is_species(kind):
			continue
		var x := float(t[0])
		var z := float(t[1])
		var g := Terrain.height(x + origin.x, z + origin.y)
		for key: Variant in tree_data:
			if not key is int:
				continue
			var arr: PackedFloat32Array = tree_data[key]
			for i in range(0, arr.size(), 16):
				if absf(arr[i + 3] - x) < 0.02 and absf(arr[i + 11] - z) < 0.02:
					seen += 1
					var y := arr[i + 7]
					worst = maxf(worst, y - (g - 0.15))
					if y < g - 0.16:
						deeper += 1
					_check(y >= g - 0.15 - 0.6, "%s: tree trunk at %.1f, %.1f is not buried deeper than 0.6 m" % [name, x, z])
	_check(worst <= 0.0001, "%s: trunks never float above the centre ground (%d trees)" % [name, seen])
	if name == "c_4_1" or name == "c_5_1":
		_check(deeper > 0, "%s: trunks on the steep knoll are sunk by slope" % name)


func _run() -> void:
	_unit()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "region.json"))
	_check(float(info["terrain"]["cell"]) == 2.0, "test terrain uses 2 m cells")
	_check(Terrain.load_region(REGION, info["terrain"]), "test terrain loads")
	var hills := [Terrain.height(1348.0, 230.0), Terrain.height(1345.0, 435.0), Terrain.height(800.0, 1000.0), Terrain.height(220.0, 1170.0)]
	_check(hills[0] > 12.0 and hills[1] > 9.0 and hills[2] == 0.0 and hills[3] == 0.0, "hills rise while the airstrip and the test pad stay flat")
	for name: String in CHUNKS:
		_chunk_data[name] = _load_chunk(name)
		_chunk_built[name] = ChunkBuilder.build(_chunk_data[name])
	for name: String in CHUNKS:
		var data: Dictionary = _chunk_data[name]
		var origin := Vector2(float(data["origin"][0]), float(data["origin"][1]))
		_buildings(name, origin)
		_fences(name, origin)
		_props(name, origin)
		_trees(name, origin)
	print("failures: %d" % failures)
	quit(0 if failures == 0 else 1)
