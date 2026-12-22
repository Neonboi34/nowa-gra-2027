extends SceneTree

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _ring(x: float, z: float, w: float, d: float) -> Array:
	return [x, z, x + w, z, x + w, z + d, x, z + d]


func _building(x: float, z: float, w: float, d: float, kind: String, style: String) -> Dictionary:
	var r := _ring(x, z, w, d)
	var b := {"r": r, "t": [r[0], r[1], r[2], r[3], r[4], r[5], r[0], r[1], r[4], r[5], r[6], r[7]], "h": 7.0, "k": kind}
	if style != "":
		b["st"] = style
	return b


func _data(buildings: Array, props: Array) -> Dictionary:
	return {"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": buildings, "props": props, "trees": []}


func _instances(props: Dictionary, id: int) -> int:
	var arr: PackedFloat32Array = props.get(id, PackedFloat32Array())
	return arr.size() / 16


func _tint(props: Dictionary, id: int, n: int) -> Color:
	var arr: PackedFloat32Array = props[id]
	return Color(arr[n * 16 + 12], arr[n * 16 + 13], arr[n * 16 + 14])


func _colors(built: Dictionary, part: String) -> PackedColorArray:
	var arrays: Array = built[part]
	if arrays.is_empty():
		return PackedColorArray()
	return arrays[Mesh.ARRAY_COLOR]


func _init() -> void:
	var pickets := [
		[10.0, 20.0, 0.0, 37, 0], [12.5, 20.0, 0.0, 37, 0], [15.0, 20.0, 0.0, 37, 0],
		[40.0, 20.0, 0.0, 37, 1], [60.0, 20.0, 0.0, 37, 2], [80.0, 20.0, 0.0, 37, 3],
	]
	var others := [
		[100.0, 30.0, 1.0, 38, 0], [120.0, 30.0, 1.0, 38, 1], [140.0, 30.0, 1.0, 18],
	]
	var base := ChunkBuilder.build(_data([], []))
	var built := ChunkBuilder.build(_data([], pickets + others))
	var props: Dictionary = built["props"]
	_check(_instances(props, PropMeshes.VERGE_PICKET) == pickets.size(), "picket sections become instances")
	_check(_instances(props, PropMeshes.CROSS_LATIN) == 1, "latin cross instance")
	_check(_instances(props, PropMeshes.CROSS_ORTHO) == 1, "orthodox cross instance")
	var shrines := _instances(props, PropMeshes.SHRINE_PILLAR) + _instances(props, PropMeshes.SHRINE_WOOD) + _instances(props, PropMeshes.SHRINE_IRON)
	_check(shrines == 1, "shrine instance")
	_check(PropMeshes.mesh(PropMeshes.VERGE_PICKET).get_surface_count() == 1, "picket mesh builds")
	_check(PropMeshes.mesh(PropMeshes.CROSS_LATIN).get_surface_count() == 1, "latin cross mesh builds")
	_check(PropMeshes.mesh(PropMeshes.CROSS_ORTHO).get_surface_count() == 1, "orthodox cross mesh builds")
	_check(PropMeshes.mesh(PropMeshes.CROSS_ORTHO).get_faces().size() > PropMeshes.mesh(PropMeshes.CROSS_LATIN).get_faces().size(), "orthodox cross has more parts")
	var picket_h := PropMeshes.mesh(PropMeshes.VERGE_PICKET).get_aabb()
	var base_height := picket_h.size.y / float(PropMeshes.FENCE_LIFT[PropMeshes.VERGE_PICKET])
	_check(base_height > 0.95 and base_height < 1.15, "picket height before fence scaling")
	var brown := _tint(props, PropMeshes.VERGE_PICKET, 0)
	var brown2 := _tint(props, PropMeshes.VERGE_PICKET, 1)
	var red4 := _tint(props, PropMeshes.VERGE_PICKET, 3)
	var green := _tint(props, PropMeshes.VERGE_PICKET, 4)
	var blue := _tint(props, PropMeshes.VERGE_PICKET, 5)
	_check(brown.is_equal_approx(brown2), "sections of one plot share a colour")
	_check(red4.r > red4.g * 2.0 and red4.r > red4.b * 2.0, "colour 1 is red")
	_check(green.g > green.r and green.g > green.b, "colour 2 is green")
	_check(blue.b > blue.r * 1.5 and blue.b > blue.g, "colour 3 is blue")
	_check(brown.r > brown.g and brown.g > brown.b and brown.r < 0.5, "colour 0 is brown")
	var faces: PackedVector3Array = built["faces"].duplicate()
	for entry: Dictionary in built["props"].get("breakables", []):
		faces.append_array(entry["faces"])
	var base_faces: PackedVector3Array = base["faces"]
	_check(faces.size() - base_faces.size() == 30 * 6, "breakable picket sections give one collision box each")
	var cols: PackedVector3Array = built["trees"]["cols"]
	_check(cols.size() == 3, "crosses and shrine have circular colliders")

	var vil := ChunkBuilder.build(_data([_building(20.0, 20.0, 9.0, 11.0, "house", "vil"), _building(50.0, 20.0, 8.0, 14.0, "barn", "vil")], []))
	var town := ChunkBuilder.build(_data([_building(20.0, 20.0, 9.0, 11.0, "house", ""), _building(50.0, 20.0, 8.0, 14.0, "barn", "")], []))
	var vw := _colors(vil, "walls")
	var tw := _colors(town, "walls")
	_check(vw.size() > 0 and vw.size() == tw.size(), "village buildings have the same wall geometry as town ones")
	var differs := false
	for i in vw.size():
		if not vw[i].is_equal_approx(tw[i]):
			differs = true
			break
	_check(differs, "village wall palette differs from the town palette")
	var vr := _colors(vil, "roofs")
	var tr := _colors(town, "roofs")
	var rdiff := false
	for i in mini(vr.size(), tr.size()):
		if not vr[i].is_equal_approx(tr[i]):
			rdiff = true
			break
	_check(vr.size() > 0 and rdiff, "village roofs use the village palette")
	var town2 := ChunkBuilder.build(_data([_building(20.0, 20.0, 9.0, 11.0, "house", "")], []))
	var tw2 := _colors(town2, "walls")
	var same := tw2.size() > 0
	for i in tw2.size():
		if not tw2[i].is_equal_approx(tw[i]):
			same = false
			break
	_check(same, "town buildings keep their look")
	print("ALL OK" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
