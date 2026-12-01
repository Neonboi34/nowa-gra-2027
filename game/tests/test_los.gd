extends SceneTree

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _square(cx: float, cz: float, half: float) -> Dictionary:
	return {"r": [cx - half, cz - half, cx + half, cz - half, cx + half, cz + half, cx - half, cz + half]}


func _init() -> void:
	var origin := [256.0, 256.0]
	var key := Vector2i(1, 1)
	var eye := Vector2(300.0, 300.0)

	var one := Sight.build_index([_square(64.0, 44.0, 5.0)], origin)
	Sight.register(key, 1, one)
	Sight.compute(eye, 60.0)
	_check(not Sight.is_visible(Vector3(340.0, 0.0, 300.0)), "point behind the square is hidden")
	_check(Sight.is_visible(Vector3(300.0, 0.0, 320.0)), "point beside the square is visible")
	_check(Sight.is_visible(Vector3(310.0, 0.0, 300.0)), "point in front of the square is visible")
	_check(not Sight.is_visible(Vector3(370.0, 0.0, 300.0)), "point beyond the radius is hidden")
	_check(Sight.seen.size() == 1, "the square counts as seen")
	_check(not Sight.eye_inside, "eye outside the square")
	Sight.unregister(key, 1)

	var inside := Sight.build_index([_square(44.0, 44.0, 10.0)], origin)
	Sight.register(key, 2, inside)
	Sight.compute(Vector2(300.0, 300.0), 60.0)
	_check(Sight.eye_inside, "eye inside a square is detected")
	_check(Sight.is_visible(Vector3(340.0, 0.0, 300.0)), "everything within the radius is visible from inside")
	Sight.unregister(key, 2)
	_check(Sight.chunks.is_empty(), "unregister clears the registry")

	var rch := Sight.build_index([_square(64.0, 44.0, 5.0)], origin)
	Sight.register(key, 4, rch)
	Sight.compute(eye, 30.0, 90.0)
	_check(not Sight.is_visible(Vector3(360.0, 0.0, 300.0)), "ray blocked by the square stays hidden beyond the fan radius")
	_check(Sight.is_visible(Vector3(300.0, 0.0, 360.0)), "open ray is visible beyond the fan radius up to reach")
	_check(not Sight.is_visible(Vector3(300.0, 0.0, 395.0)), "beyond reach is hidden")
	Sight.unregister(key, 4)

	var shp := Sight.build_index([_square(64.0, 44.0, 5.0)], origin)
	var sh: Array = shp["shadow"]
	var sv: PackedVector2Array = sh[Mesh.ARRAY_VERTEX]
	var su: PackedVector2Array = sh[Mesh.ARRAY_TEX_UV]
	var sc: PackedColorArray = sh[Mesh.ARRAY_COLOR]
	var si: PackedInt32Array = sh[Mesh.ARRAY_INDEX]
	_check(sv.size() == 16 and su.size() == 16 and sc.size() == 16, "shadow arrays hold 16 vertices")
	_check(si.size() == 24, "shadow arrays hold 24 indices")
	var outward := true
	for i in sv.size():
		if su[i].dot(sv[i] - Vector2(64.0, 44.0)) <= 0.0:
			outward = false
	_check(outward, "shadow normals point outward")
	var layout := true
	for q in 4:
		var cr := [sc[q * 4].r, sc[q * 4 + 1].r, sc[q * 4 + 2].r, sc[q * 4 + 3].r]
		if cr != [0.0, 0.0, 1.0, 1.0] or sv[q * 4 + 2] != sv[q * 4 + 1] or sv[q * 4 + 3] != sv[q * 4]:
			layout = false
	_check(layout, "shadow quads have near and extruded vertices")

	var dense: Array = []
	for i in 9:
		dense.append([])
	var cnt := 0
	var e2 := Vector2(384.0, 384.0)
	for gz in range(0, 129):
		for gx in range(0, 129):
			var cx := 3.0 + gx * 6.0
			var cz := 3.0 + gz * 6.0
			var off := Vector2(cx, cz) - e2
			if off.length() > 150.0 or (absf(off.x) < 6.0 and absf(off.y) < 6.0):
				continue
			var ci := clampi(floori(cx / 256.0), 0, 2)
			var cj := clampi(floori(cz / 256.0), 0, 2)
			var sq := _square(cx - 256.0 * ci, cz - 256.0 * cj, 1.6)
			(dense[cj * 3 + ci] as Array).append(sq)
			cnt += 1
	for cj in 3:
		for ci in 3:
			Sight.register(Vector2i(ci, cj), 10 + cj * 3 + ci, Sight.build_index(dense[cj * 3 + ci], [256.0 * ci, 256.0 * cj]))
	print("dense: ", cnt, " footprints")
	var offs := [Vector2.ZERO, Vector2(1.3, 0.7), Vector2(-2.1, 1.9), Vector2(0.4, -2.6), Vector2(2.9, 2.2)]
	var same := true
	for o: Vector2 in offs:
		Sight.cull_cells = false
		Sight.compute(e2 + o, 150.0)
		var ref := Sight.fan.duplicate()
		var ref_seen := Sight.seen.size()
		Sight.cull_cells = true
		Sight.compute(e2 + o, 150.0)
		var worst := 0.0
		for i in Sight.RAYS:
			worst = maxf(worst, absf(Sight.fan[i] - ref[i]))
		if worst >= 0.001 or Sight.seen.size() != ref_seen:
			same = false
	_check(same, "cell culling keeps the fan identical")
	var ms := {}
	for r in [60.0, 150.0]:
		for cull in [true, false]:
			Sight.cull_cells = cull
			Sight.compute(e2, r)
			var t0 := Time.get_ticks_usec()
			for i in 30:
				Sight.compute(e2 + Vector2(i * 0.01, 0.0), r)
			ms[[r, cull]] = float(Time.get_ticks_usec() - t0) / 1000.0 / 30.0
	print("dense compute ms: r60 culled ", snappedf(ms[[60.0, true]], 0.001), ", r60 plain ", snappedf(ms[[60.0, false]], 0.001), ", r150 culled ", snappedf(ms[[150.0, true]], 0.001), ", r150 plain ", snappedf(ms[[150.0, false]], 0.001))
	_check(ms[[60.0, true]] < 3.0, "culled radius 60 under 3 ms")
	_check(ms[[150.0, true]] < 6.0, "culled radius 150 under 6 ms")
	for cj in 3:
		for ci in 3:
			Sight.unregister(Vector2i(ci, cj), 10 + cj * 3 + ci)
	Sight.cull_cells = true

	print("PASS" if _fails == 0 else "FAIL")
	quit(_fails)
