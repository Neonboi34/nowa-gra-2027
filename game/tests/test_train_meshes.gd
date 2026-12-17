extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _valid(mesh: ArrayMesh) -> bool:
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i) == null or mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			return false
		var arrays := mesh.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		if vertices.is_empty() or vertices.size()%3 != 0 or normals.size() != vertices.size() or colors.size() != vertices.size():
			return false
		for j in range(0, vertices.size(), 3):
			var a := vertices[j]
			var n := (vertices[j+2]-a).cross(vertices[j+1]-a).normalized()
			for k in range(j, j+3):
				if not vertices[k].is_finite() or not normals[k].is_finite():
					return false
				if absf(normals[k].length()-1.0) > 0.001 or n.dot(normals[k]) < 0.999:
					return false
	return true


func _same(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a.get_surface_count() != b.get_surface_count():
		return false
	for i in a.get_surface_count():
		if a.surface_get_arrays(i) != b.surface_get_arrays(i):
			return false
	return true


func _mesh(label: String, factory: Callable) -> ArrayMesh:
	var mesh: ArrayMesh = factory.call()
	_check(_valid(mesh) and _same(mesh, factory.call()), label + " geometry and determinism")
	return mesh


func _emissive(mesh: ArrayMesh) -> bool:
	var mat := mesh.surface_get_material(mesh.get_surface_count()-1) as StandardMaterial3D
	return mat != null and mat.emission_enabled and mat.emission_energy_multiplier > 0.0


func _clear(mesh: ArrayMesh, box: AABB) -> bool:
	for i in mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for j in range(0, vertices.size(), 3):
			var bounds := AABB(vertices[j], Vector3.ZERO).expand(vertices[j+1]).expand(vertices[j+2])
			if box.intersects(bounds.grow(0.0001)):
				return false
	return true


func _passenger(kind: String, factory: Callable) -> void:
	var body := _mesh(kind, factory)
	var roof := _mesh(kind+" roof", TrainMeshes.car_roof.bind(kind, 1, false))
	var interior := _mesh(kind+" interior", TrainMeshes.car_interior.bind(kind, 1))
	var spec := TrainMeshes.car_spec(kind)
	var inside: AABB = spec["interior_box"]
	var half := float(spec["length"])*0.5
	var clear := true
	var aligned := true
	var leaves_clear := true
	var leaves: Array[AABB] = [TrainMeshes.door_leaf("lagoon", 0, -1).get_aabb(),
		TrainMeshes.door_leaf("lagoon", 0, 1).get_aabb()]
	var seats_ok := true
	var facing := {}
	var rows := {}
	for seat: Dictionary in spec["seats"]:
		var p: Vector3 = seat["position"]
		var f: Vector3 = seat["facing"]
		seats_ok = seats_ok and inside.has_point(p) and absf(f.z) == 1.0 and f.is_normalized()
		rows[p.z] = int(rows.get(p.z, 0))+1
		facing[f] = true
	for count: int in rows.values():
		seats_ok = seats_ok and count == 4
	_check(seats_ok and rows.size() >= 4 and facing.size() == 2, kind+" seats inside cabin, four per row, both directions")
	for side: String in ["left", "right"]:
		var doors: PackedVector3Array = spec["doors"][side]
		aligned = aligned and doors.size() == 2
		for p in doors:
			aligned = aligned and absf(p.z)+spec["door_width"]*0.5 < half and p.y == spec["floor_height"]
			aligned = aligned and is_equal_approx(p.x, spec["width"]*(-0.5 if side == "left" else 0.5))
			var opening := AABB(p-Vector3(0.24, -0.035, 0.8), Vector3(0.48, 2.98, 1.6))
			clear = clear and _clear(body, opening) and _clear(interior, opening)
			for leaf in leaves:
				var offset := Vector3(signf(p.x)*spec["door_outset"], 0, signf(leaf.get_center().z)*spec["leaf_travel"])
				var opened := AABB(p+offset+leaf.position, leaf.size)
				leaves_clear = leaves_clear and not opened.intersects(opening) and _clear(body, opened.grow(-0.002))
	_check(aligned and spec["door_height"] >= 2.9 and spec["door_width"] >= 1.2, kind+" door anchors")
	_check(leaves_clear, kind+" open leaves clear doorway and body")
	var boxes: Array[AABB] = spec["walkable_boxes"]
	clear = clear and boxes.size() == 3 and boxes[0].size.x > 0.7
	for box in boxes:
		var corridor := box.grow(-0.035)
		clear = clear and boxes[0].intersects(box) and _clear(interior, corridor) and _clear(body, corridor)
	_check(clear, kind+" clear doors, vestibules and aisle")
	_check(_emissive(interior) and is_equal_approx(body.get_aabb().end.y, roof.get_aabb().position.y)
		and is_equal_approx(roof.get_aabb().end.y, spec["height"]), kind+" emissive strips and detachable roof")


func _trains() -> void:
	_passenger("emu", TrainMeshes.emu_car.bind("lagoon", 0, true))
	_passenger("railbus", TrainMeshes.railbus.bind("orchard", 1))
	_passenger("coach", TrainMeshes.coach.bind("baltic", 2))
	_mesh("intermediate EMU", TrainMeshes.emu_car.bind("lagoon", 1, false))
	var loco := _mesh("locomotive", TrainMeshes.locomotive.bind("orchard", 1))
	_check(is_equal_approx(loco.get_aabb().end.y, TrainMeshes.car_spec("locomotive")["height"]), "locomotive height includes pantograph")
	_mesh("boxcar", TrainMeshes.boxcar.bind("oxide", 0))
	_mesh("loaded coal wagon", TrainMeshes.coal_wagon.bind("baltic", 0))
	_mesh("empty coal wagon", TrainMeshes.coal_wagon.bind("baltic", 1))
	_mesh("tank wagon", TrainMeshes.tank_wagon.bind("lagoon", 2))
	var powered := _mesh("powered EMU roof", TrainMeshes.car_roof.bind("emu", 0, true))
	_check(is_equal_approx(powered.get_aabb().end.y, TrainMeshes.CONTACT_HEIGHT)
		and is_equal_approx(powered.get_aabb().end.y, TrainMeshes.car_spec("emu")["raised_height"]), "pantograph reaches contact wire")
	var first := _mesh("front leaf", TrainMeshes.door_leaf.bind("orchard", 0, -1))
	var second := _mesh("rear leaf", TrainMeshes.door_leaf.bind("orchard", 0, 1))
	_check(is_equal_approx(first.get_aabb().end.z, second.get_aabb().position.z)
		and is_equal_approx(first.get_aabb().merge(second.get_aabb()).size.z, TrainMeshes.DOOR_WIDTH)
		and is_equal_approx(first.get_aabb().size.y, TrainMeshes.DOOR_HEIGHT), "paired sliding leaves fit opening")
	_check(not _same(TrainMeshes.emu_car("lagoon"), TrainMeshes.emu_car("orchard")), "liveries change vertex colors")
	var anchors_ok := true
	for kind: String in TrainMeshes.LENGTHS:
		var spec := TrainMeshes.car_spec(kind)
		var bogies: PackedVector3Array = spec["bogies"]
		var couplers: PackedVector3Array = spec["couplers"]
		anchors_ok = anchors_ok and spec == TrainMeshes.car_spec(kind) and bogies.size() == 2 and couplers.size() == 2
		anchors_ok = anchors_ok and is_equal_approx(couplers[0].distance_to(couplers[1]), spec["length"])
		anchors_ok = anchors_ok and couplers[0].z < bogies[0].z and bogies[0].z < 0 and bogies[1].z == -bogies[0].z
	_check(anchors_ok, "repeatable specs, bogies and couplers")


func _rail() -> void:
	var points := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3(0, 0, -10), Vector3(3, 0.8, -24)])
	_mesh("graded polyline", RailMeshes.track_segment.bind(points))
	var curve := Curve3D.new()
	curve.add_point(Vector3.ZERO, Vector3.ZERO, Vector3(0, 0, -9))
	curve.add_point(Vector3(9, 0.5, -18), Vector3(-6, 0, 0))
	_mesh("curved track", RailMeshes.track_curve.bind(curve))
	var track := RailMeshes.track_segment(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD*9]))
	var vertices: PackedVector3Array = track.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var left := -INF
	var right := INF
	for p in vertices:
		if absf(p.y) < 0.0001:
			if p.x > 0.0:
				right = minf(right, p.x)
			else:
				left = maxf(left, p.x)
	_check(is_equal_approx(right-left, 1.435) and right < TrainMeshes.WHEEL_X and right+RailMeshes.HEAD > TrainMeshes.WHEEL_X,
		"1.435 m between rail heads, wheels on running surfaces")
	_mesh("right turnout", RailMeshes.turnout.bind(true))
	_mesh("left turnout", RailMeshes.turnout.bind(false))
	_mesh("buffer stop", RailMeshes.buffer_stop)
	_mesh("platform and ramp", RailMeshes.platform)
	_mesh("station shelter", RailMeshes.station_shelter)
	_mesh("station building", RailMeshes.station_building)
	_mesh("station sign", RailMeshes.station_sign)
	_mesh("level crossing", RailMeshes.level_crossing)
	_mesh("barrier arm", RailMeshes.barrier_arm)
	var flash := _mesh("crossing lights", RailMeshes.crossing_light.bind(1))
	_mesh("two aspect signal", RailMeshes.railway_signal.bind(2))
	_mesh("three aspect signal", RailMeshes.railway_signal.bind(3))
	var lamp := _mesh("signal lamp", RailMeshes.signal_lamp.bind(2, Color.RED))
	_check(_emissive(flash) and _emissive(lamp), "independent emissive lamps")
	_mesh("catenary mast", RailMeshes.catenary_mast)
	var wire := _mesh("catenary wire", RailMeshes.catenary_wire)
	_check(absf(wire.get_aabb().position.y-TrainMeshes.CONTACT_HEIGHT) < 0.025, "contact wire height")


func _run() -> void:
	_trains()
	_rail()
	print("%d checks, %d failures" % [checks, failures])
	quit(failures)
