extends SceneTree

const SLICES := 48
const BASE_MEAN := 11605.078947
const MIN_RMS := 0.06
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		print("FAIL ", message)

func _count(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D and node.mesh:
		total += node.mesh.get_faces().size() / 3
	for child in node.get_children():
		total += _count(child)
	return total

func _profile(id: String, mesh: Mesh, length: float, bike: bool) -> PackedVector3Array:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var shape := PackedVector3Array()
	shape.resize(SLICES)
	var seat_points := 0
	var dash_points := 0
	var seat: Array = VehicleModels.spec(id)["ride"]["seat"] if bike else []
	var invalid := 0
	for i in vertices.size():
		var a := vertices[i]
		var b := vertices[i-2 if i%3 == 2 else i+1]
		var c := colors[i]
		if not normals[i].is_finite() or absf(normals[i].length() - 1.0) > 0.001 or not a.is_finite():
			invalid += 1
		if i % 3 == 0:
			var face := (vertices[i+2]-a).cross(b-a)
			if face.length_squared() < 1e-10 or face.dot(normals[i]) <= 0.0:
				invalid += 1
		if bike:
			if Vector2(a.y-seat[0], a.z-seat[1]).length() < 0.31:
				seat_points += 1
		elif c.a > 0.95:
			if c.is_equal_approx(Color("#505967")) or c.is_equal_approx(Color("#736967")):
				seat_points += 1
			if c.is_equal_approx(Color("#47748b")):
				dash_points += 1
		if a.z == b.z:
			continue
		if a.z > b.z:
			var tmp := a
			a = b
			b = tmp
		var first := maxi(0,ceili((a.z/length+0.5)*SLICES-0.5))
		var last := mini(SLICES-1,floori((b.z/length+0.5)*SLICES-0.5))
		for j in range(first,last+1):
			var z := ((j+0.5)/SLICES-0.5)*length
			var p := a.lerp(b,(z-a.z)/(b.z-a.z))
			shape[j] = shape[j].max(Vector3(absf(p.x),p.y,length*0.25))
	_check(invalid == 0,id+" normals or vertices")
	_check(seat_points >= 6 and (bike or dash_points >= 6),id+" missing seating or dashboard")
	return shape

func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var profiles := {}
	var nearest := INF
	var pair := ""
	var total := 0
	var peak := 0
	var samples := 0
	for id in VehicleModels.ids():
		var v := VehicleFactory.make(id,rng,"",Color.TRANSPARENT,0)
		v.freeze = true
		root.add_child(v)
		var count := _count(v)
		total += count
		peak = maxi(peak,count)
		samples += 1
		_check(count <= BASE_MEAN*1.5,"%s %d triangles" % [id,count])
		var shape := _profile(id,v._body.mesh,v.length,v.two_wheel)
		if v._spec["cat"] in ["car","van"]:
			var arch: Vector4 = v.body_node().get_instance_shader_parameter("visual_arch")
			_check(absf(arch.z-float(v._spec["axles"][0]["r"])) < 0.001,id+" wrong arch radius")
		if not v.two_wheel:
			var door := v._door.mesh.surface_get_arrays(0)
			for normal: Vector3 in door[Mesh.ARRAY_NORMAL]:
				if not normal.is_finite() or absf(normal.length()-1.0) > 0.001:
					_check(false,id+" door normals")
					break
		v.free()
		var spec := VehicleModels.spec(id)
		var liveries: Array = [""]
		liveries.append_array(spec["liv"])
		for liv: String in liveries:
			for option in spec["opts"].size()+1:
				if (liv == "" and option == 0) or VehicleModels.compatible_variant(spec,liv,option) != option:
					continue
				var variant := VehicleFactory.make(id,rng,liv,Color.TRANSPARENT,option)
				variant.freeze = true
				root.add_child(variant)
				var triangles := _count(variant)
				variant.free()
				samples += 1
				peak = maxi(peak,triangles)
				_check(triangles <= BASE_MEAN*1.5,"%s/%s/%d %d triangles" % [id,liv,option,triangles])
		for other: String in profiles:
			var distance := 0.0
			var prior: PackedVector3Array = profiles[other]
			for i in SLICES:
				distance += shape[i].distance_squared_to(prior[i])
			distance = sqrt(distance/SLICES)
			if distance < nearest:
				nearest = distance
				pair = other+"/"+id
			_check(distance >= MIN_RMS,"%s/%s RMS %.4f" % [other,id,distance])
		profiles[id] = shape
	_check(profiles.size() >= 76,"incomplete fleet")
	print("Models %d samples %d mean %.2f peak %d nearest %s %.4f" % [profiles.size(),samples,float(total)/maxi(1,profiles.size()),peak,pair,nearest])
	quit(1 if failed else 0)
