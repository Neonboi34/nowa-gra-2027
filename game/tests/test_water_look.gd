extends SceneTree

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _tris(r: Rect2) -> Array:
	var a := r.position
	var b := Vector2(r.end.x, r.position.y)
	var c := r.end
	var d := Vector2(r.position.x, r.end.y)
	return [a.x, a.y, b.x, b.y, c.x, c.y, a.x, a.y, c.x, c.y, d.x, d.y]


func _setup() -> void:
	Terrain.w = 70
	Terrain.h = 70
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0
	Terrain.data = PackedFloat32Array()
	Terrain.water = PackedFloat32Array()
	Terrain.data.resize(70 * 70)
	Terrain.water.resize(70 * 70)
	Terrain.water.fill(Terrain.NO_WATER)
	for iz in 70:
		for ix in 70:
			var x := ix * 4.0
			var z := iz * 4.0
			var inside := x >= 60.0 and x <= 120.0 and z >= 60.0 and z <= 120.0
			Terrain.data[iz * 70 + ix] = -1.0 if inside else 0.0
			if inside:
				Terrain.water[iz * 70 + ix] = -0.3
			var deck := x >= 84.0 and x <= 96.0 and z >= 60.0 and z <= 120.0
			if deck:
				Terrain.data[iz * 70 + ix] = 0.0


func _init() -> void:
	var saved_data := Terrain.data
	var saved_water := Terrain.water
	var saved := [Terrain.w, Terrain.h, Terrain.ox, Terrain.oz, Terrain.cell]
	_setup()
	var water := _tris(Rect2(62, 62, 56, 56))
	var data := {"size": 256.0, "origin": [0.0, 0.0], "layers": {"water": water, "plaza": _tris(Rect2(70, 70, 8, 8)) + _tris(Rect2(10, 10, 8, 8))}}

	var built := WaterBuilder.build(data, [0.0, 0.0])
	var mats := []
	var shore: Dictionary = {}
	for m: Dictionary in built["meshes"]:
		mats.append(m["mat"])
		if m["mat"] == "water_shore":
			shore = m
	_check(mats.has("water"), "water surface mesh built")
	_check(not shore.is_empty(), "shore ribbon built from the water outline")
	var verts: PackedVector3Array = shore["arrays"][Mesh.ARRAY_VERTEX]
	var uv2: PackedVector2Array = shore["arrays"][Mesh.ARRAY_TEX_UV2]
	var finite := true
	var inside_count := 0
	for v in verts:
		finite = finite and is_finite(v.x) and is_finite(v.y) and is_finite(v.z)
		if v.x > 66.0 and v.x < 114.0 and v.z > 66.0 and v.z < 114.0:
			inside_count += 1
	_check(finite, "shore vertices are finite")
	_check(verts.size() > 200 and verts.size() % 3 == 0, "shore ribbon has triangles (%d verts)" % verts.size())
	_check(uv2.size() == verts.size(), "shore fade attribute per vertex")
	_check(inside_count < verts.size() / 4, "ribbon hugs the outline instead of filling the pond")

	var clipped := {"size": 256.0, "origin": [0.0, 0.0], "layers": {"water": _tris(Rect2(0, 0, 256, 40))}}
	var edge_built := WaterBuilder.build(clipped, [0.0, 0.0])
	var edge_shore := false
	for m: Dictionary in edge_built["meshes"]:
		if m["mat"] == "water_shore":
			var ev: PackedVector3Array = m["arrays"][Mesh.ARRAY_VERTEX]
			edge_shore = true
			var on_border := 0
			for v in ev:
				if v.z < 20.0:
					on_border += 1
			_check(on_border == 0, "no ribbon along the chunk border cut (%d)" % on_border)
	_check(edge_shore, "clipped water still gets a ribbon on its open side")

	var plaza: Array = data["layers"]["plaza"]
	var lifted := ChunkBuilder._ground_arrays(plaza, 0.15, 0.5, [0.0, 0.0], 0.0, 4.0, {}, "plaza", ChunkBuilder._water_index(water))
	var arr_v: PackedVector3Array = lifted[Mesh.ARRAY_VERTEX]
	var wet_low := 0
	var dry_high := 0
	for v in arr_v:
		if v.x > 66.0 and v.x < 120.0:
			if v.y < -0.5:
				wet_low += 1
		elif v.x < 30.0 and v.y > 0.1:
			dry_high += 1
	_check(wet_low > 0, "paving over the pond sinks under the terrain")
	_check(dry_high > 0, "paving on dry land keeps its lift")

	var bridge := [[90.0, 64.0, 90.0, 116.0, 6.0, 1, 1]]
	var cut_data := {"size": 256.0, "origin": [0.0, 0.0], "layers": {"water": water}, "bridges": bridge}
	var tarr := ChunkBuilder._terrain_arrays([0.0, 0.0], 256.0, bridge, ChunkBuilder._water_index(water))
	var tv: PackedVector3Array = tarr[Mesh.ARRAY_VERTEX]
	var row := 65
	var under := tv[20 * row + 22]
	var land := tv[20 * row + 5]
	_check(under.y < -0.5, "terrain under a flagged bridge is lowered for rendering (%.2f)" % under.y)
	_check(is_equal_approx(land.y, 0.0), "dry terrain stays untouched")
	_check(is_equal_approx(Terrain.height(90.0, 90.0), 0.0), "gameplay height under the deck is unchanged")
	var plain := ChunkBuilder._terrain_arrays([0.0, 0.0], 256.0, [[90.0, 64.0, 90.0, 116.0, 6.0, 1]], ChunkBuilder._water_index(water))
	var pv: PackedVector3Array = plain[Mesh.ARRAY_VERTEX]
	_check(is_equal_approx(pv[20 * row + 22].y, 0.0), "unflagged bridges keep their terrain")

	var deck_built := WaterBuilder.build(cut_data, [0.0, 0.0])
	var has_deck := false
	var has_struct := false
	for m: Dictionary in deck_built["meshes"]:
		if m["mat"] == "water_bridge":
			if m["shadow"]:
				has_struct = true
			else:
				has_deck = true
	_check(has_struct, "bridge structure mesh built")
	_check(has_deck, "footbridge deck top lives in its own unshadowed mesh")

	Terrain.data = saved_data
	Terrain.water = saved_water
	Terrain.w = saved[0]
	Terrain.h = saved[1]
	Terrain.ox = saved[2]
	Terrain.oz = saved[3]
	Terrain.cell = saved[4]
	print("ALL OK" if _fails == 0 else "failures: %d" % _fails)
	quit(1 if _fails > 0 else 0)
