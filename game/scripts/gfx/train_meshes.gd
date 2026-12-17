class_name TrainMeshes
extends RefCounted

const GAUGE := 1.435
const RAIL_HEAD := 0.075
const WHEEL_X := (GAUGE + RAIL_HEAD) * 0.5
const CONTACT_HEIGHT := 6.25
const FLOOR := 1.15
const EAVES := 4.39
const DOOR_WIDTH := 1.64
const DOOR_HEIGHT := 3.04
const HALF_WIDTH := 1.66
const FRAME := Color("#222b34")
const STEEL := Color("#819099")
const RUBBER := Color("#151b21")
const GLASS := Color(0.13, 0.24, 0.30, 0.2)
const IVORY := Color("#deddd0")
const PALETTES := {
	"lagoon": [Color("#17666d"), Color("#e1e4d7"), Color("#ffb446")],
	"orchard": [Color("#762f50"), Color("#e7d9bb"), Color("#b7cd59")],
	"baltic": [Color("#304875"), Color("#bed4de"), Color("#f07751")],
	"oxide": [Color("#954d39"), Color("#d7b579"), Color("#f1ce7b")]
}
const LENGTHS := {"emu": 20.0, "railbus": 17.6, "coach": 23.6, "locomotive": 16.8,
	"boxcar": 14.2, "coal_wagon": 12.8, "tank_wagon": 13.6}


class Builder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
		VehicleBody._tri(vertices, normals, colors, a, b, c, color, outward)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
		tri(a, b, c, color, outward)
		tri(a, c, d, color, outward)

	func box(center: Vector3, size: Vector3, color: Color, axes: Basis = Basis.IDENTITY) -> void:
		var x := axes.x * size.x * 0.5
		var y := axes.y * size.y * 0.5
		var z := axes.z * size.z * 0.5
		for s: float in [-1.0, 1.0]:
			var p := center + s * x
			quad(p-y-z, p+y-z, p+y+z, p-y+z, color, s*x)
			p = center + s * y
			quad(p-x-z, p+x-z, p+x+z, p-x+z, color, s*y)
			p = center + s * z
			quad(p-x-y, p+x-y, p+x+y, p-x+y, color, s*z)

	func beam(a: Vector3, b: Vector3, width: float, color: Color, height: float = 0.0) -> void:
		var axis := a.direction_to(b)
		var up := Vector3.RIGHT if absf(axis.y) > 0.999 else Vector3.UP
		var size := Vector3(width, height if height > 0.0 else width, a.distance_to(b))
		box((a+b)*0.5, size, color, Basis.looking_at(axis, up))

	func cylinder(a: Vector3, b: Vector3, radius: float, color: Color, sides: int = 12, end_radius: float = -1.0) -> void:
		var axis := a.direction_to(b)
		var u := axis.cross(Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP).normalized()
		var v := axis.cross(u)
		var r := radius if end_radius < 0.0 else end_radius
		var prev := u
		for i in range(1, sides + 1):
			var angle := TAU * i / sides
			var next := u * cos(angle) + v * sin(angle)
			quad(a + prev*radius, a + next*radius, b + next*r, b + prev*r, color, prev + next)
			tri(a, a + prev*radius, a + next*radius, color, -axis)
			tri(b, b + prev*r, b + next*r, color, axis)
			prev = next

	func finish(material: Material = null) -> ArrayMesh:
		var mesh := VehicleBody._surface(vertices, normals, colors)
		if mesh.get_surface_count() > 0:
			mesh.surface_set_material(0, material if material != null else VehicleBody.material())
		return mesh

	func add_lights(mesh: ArrayMesh, color: Color) -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.8
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


static func _palette(livery: String, variant: int) -> Array:
	var paint: Array = PALETTES.get(livery, PALETTES["lagoon"])
	return [paint[0].lightened(posmod(variant, 4) * 0.045), paint[1], paint[2]]


static func car_spec(kind: String) -> Dictionary:
	if kind == "emu_car":
		kind = "emu"
	if not LENGTHS.has(kind):
		return {}
	var length: float = LENGTHS[kind]
	var half := length * 0.5
	var spacing := half - (2.55 if length > 16.0 else 2.0)
	var height: float = {"boxcar": 4.35, "coal_wagon": 3.45, "tank_wagon": 4.31,
		"locomotive": CONTACT_HEIGHT}.get(kind, 5.02)
	var doors := {"left": PackedVector3Array(), "right": PackedVector3Array()}
	var seats: Array[Dictionary] = []
	var walkable: Array[AABB] = []
	var spec := {
		"kind": kind, "length": length, "width": HALF_WIDTH * 2.0, "height": height,
		"floor_height": FLOOR, "doors": doors, "seats": seats, "walkable_boxes": walkable,
		"bogies": PackedVector3Array([Vector3(0, 0.46, -spacing), Vector3(0, 0.46, spacing)]),
		"couplers": PackedVector3Array([Vector3(0, 0.86, -half), Vector3(0, 0.86, half)]),
		"interior_box": AABB(), "door_width": 0.0, "door_height": 0.0
	}
	if kind not in ["emu", "railbus", "coach"]:
		return spec
	var entry := half - (2.05 if kind == "coach" else 3.35)
	var inside := half - (0.62 if kind == "coach" else 2.0)
	var clear_height := EAVES - FLOOR - 0.12
	spec["door_width"] = DOOR_WIDTH
	spec["door_height"] = DOOR_HEIGHT
	spec["door_outset"] = 0.1
	spec["leaf_travel"] = DOOR_WIDTH*0.5+0.02
	if kind == "emu":
		spec["raised_height"] = CONTACT_HEIGHT
	spec["interior_box"] = AABB(Vector3(-1.5, FLOOR, -inside), Vector3(3.0, clear_height, 2.0*inside))
	walkable.append(AABB(Vector3(-0.5, FLOOR, -inside), Vector3(1, clear_height, inside*2.0)))
	for z: float in [-entry, entry]:
		doors["left"].append(Vector3(-HALF_WIDTH, FLOOR, z))
		doors["right"].append(Vector3(HALF_WIDTH, FLOOR, z))
		walkable.append(AABB(Vector3(-HALF_WIDTH, FLOOR, z-DOOR_WIDTH*0.5),
			Vector3(HALF_WIDTH*2.0, DOOR_HEIGHT, DOOR_WIDTH)))
	var rows := floori((entry - 1.18) / 1.12) * 2
	var pitch := (entry - 1.18) * 2.0 / rows
	for i in rows:
		var z := (i - (rows - 1)*0.5) * pitch
		var facing := Vector3.BACK if i % 4 in [0, 1] else Vector3.FORWARD
		for x: float in [-1.25, -0.75, 0.75, 1.25]:
			seats.append({"position": Vector3(x, FLOOR+0.68, z), "facing": facing})
	return spec


static func _underframe(b: Builder, spec: Dictionary) -> void:
	var length: float = spec["length"]
	b.box(Vector3(0, 0.99, 0), Vector3(3.22, 0.2, length-0.8), FRAME)
	b.box(Vector3(0, 0.61, 0), Vector3(2.42, 0.58, length-9.2), RUBBER)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var span := (length-9.2)/3.0
			b.box(Vector3(1.24*side, 0.63, (i-1)*span), Vector3(0.13, 0.46, span-0.09), FRAME.lightened(0.09))
	for bogie: Vector3 in spec["bogies"]:
		b.box(bogie + Vector3.UP*0.2, Vector3(2.14, 0.31, 2.78), FRAME)
		for dz: float in [-0.92, 0.92]:
			var axle := bogie + Vector3.BACK*dz
			b.cylinder(axle-Vector3.RIGHT, axle+Vector3.RIGHT, 0.115, STEEL, 8)
			for s: float in [-1.0, 1.0]:
				var out := Vector3.RIGHT*s
				var wheel := axle + out*WHEEL_X
				b.cylinder(wheel-out*0.078, wheel+out*0.078, 0.46, RUBBER, 16)
				b.cylinder(wheel+out*0.078, wheel+out*0.094, 0.35, STEEL)
				b.cylinder(axle+out*1.01, axle+out*1.22, 0.175, FRAME, 8)
				b.cylinder(axle+out*1.22, axle+out*1.24, 0.095, STEEL, 8)
	for socket: Vector3 in spec["couplers"]:
		var inward := Vector3.FORWARD*signf(socket.z)
		b.box(socket + inward*0.26, Vector3(0.24, 0.23, 0.52), RUBBER)
		for x: float in [-0.99, 0.99]:
			var p := socket + Vector3(x, 0, 0) + inward*0.04
			b.cylinder(p, p+inward*0.43, 0.11, FRAME, 8)
			b.box(p, Vector3(0.44, 0.31, 0.07), STEEL.darkened(0.45))


static func _wall(b: Builder, side: float, start: float, end: float, paint: Array, variant: int) -> void:
	var length := end-start
	var center := (start+end)*0.5
	var x := (HALF_WIDTH-0.06)*side
	b.box(Vector3(x, 1.61, center), Vector3(0.12, 1.14, length), paint[0])
	b.box(Vector3(x, 2.31, center), Vector3(0.12, 0.26, length), paint[1])
	b.box(Vector3(x, 3.16, center), Vector3(0.12, 1.44, length), FRAME)
	b.box(Vector3(x, 4.135, center), Vector3(0.12, 0.51, length), paint[1])
	b.box(Vector3(side*1.668, 2.13, center), Vector3(0.016, 0.1, length), paint[2])
	if length > 4.0:
		for end_sign: float in [-1.0, 1.0]:
			var corner := Vector3(side*1.678, 2.18, center+end_sign*length*0.5)
			var slope := Vector3(0, -0.75, -end_sign*1.38)
			var hem := Vector3.BACK*end_sign*0.33
			b.quad(corner-hem, corner+slope, corner+slope+hem, corner, paint[2], Vector3.RIGHT*side)
			var foot := corner+slope+hem-Vector3.UP*0.08
			b.quad(foot, foot-hem, foot-hem-Vector3.UP*0.13, foot-Vector3.UP*0.13, paint[1], Vector3.RIGHT*side)
	var count := maxi(1, roundi(length / (1.63 if variant % 2 == 0 else 1.88)))
	var pitch := length/count
	for i in count:
		var z := start + (i+0.5)*pitch
		b.box(Vector3(side*1.661, 3.16, z), Vector3(0.024, 1.24, pitch-0.2), GLASS)
		b.box(Vector3(side*1.679, 3.56, z), Vector3(0.014, 0.046, pitch-0.2), FRAME)
		b.box(Vector3(side*1.537, 3.16, z), Vector3(0.018, 1.21, pitch-0.23), GLASS)


static func _cab(b: Builder, end: float, paint: Array) -> void:
	var s := signf(end)
	var f := Vector3.BACK*s
	var z := end - 0.27*s
	b.box(Vector3(0, 1.66, z), Vector3(3.3, 1.24, 0.54), paint[0])
	b.box(Vector3(0, 2.31, z), Vector3(3.3, 0.12, 0.55), paint[2])
	b.box(Vector3(0, 4.19, z-s*0.12), Vector3(3.3, 0.4, 0.3), paint[1])
	var rake := Basis(Vector3.RIGHT, -s*atan(0.24/1.62))
	b.box(Vector3(0, 3.18, end-s*0.255), Vector3(3.29, 1.65, 0.32), FRAME, rake)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(1.48*side, 3.18, end-s*0.41), Vector3(0.33, 1.64, 0.33), FRAME)
		var windscreen := Vector3(side*0.748, 3.2, end-s*0.088)
		b.box(windscreen, Vector3(1.39, 1.36, 0.032), GLASS, rake)
		b.beam(windscreen + Vector3(0.37*side, -0.62, 0.14*s), windscreen + Vector3(-0.26*side, 0.06, 0.03*s), 0.037, RUBBER)
		var p := Vector3(side*1.17, 1.77, end)
		b.cylinder(p, p+f*0.065, 0.226, FRAME)
		b.cylinder(p+f*0.065, p+f*0.08, 0.164, Color("#ffe4aa"))
		b.cylinder(p-Vector3.RIGHT*side*0.4, p-Vector3.RIGHT*side*0.4+f*0.04, 0.095, Color("#d44032"))
	b.box(Vector3(0, 4.175, end-s*0.23), Vector3(1.72, 0.32, 0.06), RUBBER)
	b.box(Vector3(0, 4.175, end-s*0.19), Vector3(1.26, 0.08, 0.025), paint[2])
	b.box(Vector3(0, 1.18, end), Vector3(2.63, 0.25, 0.11), FRAME)


static func _passenger(kind: String, livery: String, variant: int, is_cab: bool) -> ArrayMesh:
	var spec := car_spec(kind)
	var b := Builder.new()
	var paint := _palette(livery, variant)
	_underframe(b, spec)
	var half := float(spec["length"])*0.5 - 0.42
	for side: float in [-1.0, 1.0]:
		var start := -half
		for door: Vector3 in spec["doors"]["right"]:
			_wall(b, side, start, door.z-DOOR_WIDTH*0.5, paint, variant)
			start = door.z+DOOR_WIDTH*0.5
			b.box(Vector3(side*1.6, 4.29, door.z), Vector3(0.12, 0.2, DOOR_WIDTH), paint[1])
			b.box(Vector3(side*1.53, 1.085, door.z), Vector3(0.43, 0.13, DOOR_WIDTH), STEEL)
			b.box(Vector3(side*1.675, 4.28, door.z), Vector3(0.03, 0.075, 0.52), paint[2])
		_wall(b, side, start, half, paint, variant)
		var end := side*half
		if kind == "railbus" or (is_cab and side < 0.0):
			_cab(b, end, paint)
		else:
			b.box(Vector3(0, 2.715, end-side*0.06), Vector3(3.08, 3.35, 0.12), paint[1])
			b.box(Vector3(0, 2.63, end+side*0.12), Vector3(1.72, 3.18, 0.25), RUBBER)
			b.box(Vector3(0, 2.62, end+side*0.26), Vector3(1.34, 2.88, 0.05), STEEL)
			b.box(Vector3(0, 3.1, end+side*0.29), Vector3(0.98, 1.18, 0.025), GLASS)
	return b.finish()


static func emu_car(livery: String = "lagoon", variant: int = 0, is_cab: bool = true) -> ArrayMesh:
	return _passenger("emu", livery, variant, is_cab)


static func railbus(livery: String = "orchard", variant: int = 0) -> ArrayMesh:
	return _passenger("railbus", livery, variant, true)


static func coach(livery: String = "baltic", variant: int = 0) -> ArrayMesh:
	return _passenger("coach", livery, variant, false)


static func door_leaf(livery: String = "lagoon", variant: int = 0, direction: int = 1) -> ArrayMesh:
	var b := Builder.new()
	var paint := _palette(livery, variant)
	var z := DOOR_WIDTH*0.25*signi(direction)
	b.box(Vector3(0, DOOR_HEIGHT*0.5, z), Vector3(0.072, DOOR_HEIGHT, DOOR_WIDTH*0.5), paint[2])
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side*0.04, 1.97, z), Vector3(0.012, 1.5, 0.65), FRAME)
		b.box(Vector3(side*0.05, 1.97, z), Vector3(0.012, 1.35, 0.52), GLASS)
		b.box(Vector3(side*0.045, 1, z), Vector3(0.022, 0.1, 0.32), STEEL)
	b.box(Vector3(0, DOOR_HEIGHT*0.5, signi(direction)*0.02), Vector3(0.08, DOOR_HEIGHT, 0.04), RUBBER)
	return b.finish()


static func _arched_roof(b: Builder, base: float, half: float, color: Color) -> void:
	var prev := Vector3(-HALF_WIDTH, base, 0)
	var dz := Vector3.BACK*half
	var center := Vector3.UP*base
	for i in range(1, 13):
		var angle := PI*i/12.0
		var next := Vector3(-HALF_WIDTH*cos(angle), base+0.33*sin(angle), 0)
		b.quad(prev-dz, prev+dz, next+dz, next-dz, color, Vector3.UP)
		for s: float in [-1.0, 1.0]:
			b.tri(center+s*dz, prev+s*dz, next+s*dz, color, s*dz)
		prev = next
	var dx := Vector3.RIGHT*HALF_WIDTH
	b.quad(center-dx-dz, center+dx-dz, center+dx+dz, center-dx+dz, IVORY, Vector3.DOWN)


static func _pantograph(b: Builder, z: float) -> void:
	var copper := Color("#af5136")
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			var foot := Vector3(0.52*s, 4.65, z+0.78*t)
			b.cylinder(foot, foot+Vector3.UP*0.32, 0.095, FRAME, 8)
		b.box(Vector3(s*0.52, 4.97, z), Vector3(0.105, 0.08, 1.9), STEEL)
		var knee := Vector3(0.26*s, 5.56, z+0.95)
		b.beam(Vector3(0.52*s, 5, z-0.7), knee, 0.09, copper)
		b.beam(knee, Vector3(0.43*s, CONTACT_HEIGHT-0.1, z-0.35), 0.066, copper)
		b.beam(Vector3(s*0.85, CONTACT_HEIGHT-0.05, z-0.35), Vector3(s*1.17, CONTACT_HEIGHT-0.23, z-0.35), 0.052, FRAME)
	b.box(Vector3(0, CONTACT_HEIGHT-0.05, z-0.35), Vector3(1.75, 0.1, 0.19), FRAME)


static func _roof(b: Builder, half: float, kind: String, variant: int, pantograph: bool) -> void:
	_arched_roof(b, EAVES, half, STEEL.lightened(0.18))
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s*1.46, 4.55, 0), Vector3(0.065, 0.085, half*1.97), STEEL)
		var z := s*half*0.28
		b.box(Vector3(0, 4.8, z), Vector3(1.85, 0.34, 2.48), STEEL)
		for i in 7:
			b.box(Vector3(0, 4.995, z+0.28*(i-3)), Vector3(1.45, 0.05, 0.13), FRAME)
	if kind == "railbus":
		b.cylinder(Vector3(0, 4.68, 0), Vector3(0, 4.94, 0), 0.55, FRAME, 16)
		for i in 4:
			b.box(Vector3(0, 4.96, 0), Vector3(1.04, 0.04, 0.065), STEEL, Basis(Vector3.UP, PI*i/4.0))
	elif kind in ["emu", "emu_car", "locomotive"] and pantograph:
		_pantograph(b, half*0.67 * (1 if variant % 2 == 0 else -1))
	else:
		for s: float in [-1.0, 1.0]:
			b.cylinder(Vector3(0, 4.7, half*s*0.73), Vector3(0, 4.86, half*s*0.73), 0.34, STEEL, 10)


static func car_roof(kind: String, variant: int = 0, pantograph: bool = true) -> ArrayMesh:
	var b := Builder.new()
	var length: float = LENGTHS["emu" if kind == "emu_car" else kind]
	_roof(b, length*0.5-0.42, kind, variant, pantograph)
	return b.finish()


static func car_interior(kind: String, variant: int = 0) -> ArrayMesh:
	var spec := car_spec(kind)
	var b := Builder.new()
	var lights := Builder.new()
	var half := float(spec["length"])*0.5 - 0.42
	var inside: AABB = spec["interior_box"]
	var entry: float = spec["doors"]["right"][1].z
	var fabric: Color = [Color("#356885"), Color("#87505a"), Color("#29766a")][posmod(variant, 3)]
	var rail := Color("#e6b24e")
	b.box(Vector3(0, FLOOR-0.03, 0), Vector3(3.08, 0.06, 2.0*half), Color("#808987"))
	b.box(Vector3(0, FLOOR+0.004, 0), Vector3(0.98, 0.008, entry*2.0), Color("#546467"))
	for s: float in [-1.0, 1.0]:
		var start := -half
		for end: float in [-entry-DOOR_WIDTH*0.5, entry-DOOR_WIDTH*0.5, half]:
			var mid := (end+start)*0.5
			b.box(Vector3(s*1.515, 1.79, mid), Vector3(0.05, 1.28, end-start), IVORY)
			b.box(Vector3(s*1.515, 4.11, mid), Vector3(0.05, 0.54, end-start), IVORY)
			start = end+DOOR_WIDTH
		var z := entry*s
		b.box(Vector3(0, FLOOR+0.011, z), Vector3(3.07, 0.014, DOOR_WIDTH), Color("#998e76"))
		for side: float in [-1.0, 1.0]:
			var x := 1.32*side
			for dz: float in [-0.95, 0.95]:
				b.cylinder(Vector3(x, FLOOR, z+dz), Vector3(x, EAVES, z+dz), 0.042, rail, 8)
			b.box(Vector3(1.08*side, 2.16, z-s*1.09), Vector3(0.84, 2.02, 0.069), IVORY)
			b.box(Vector3(1.08*side, 3.13, z-s*1.09), Vector3(0.85, 0.08, 0.08), rail)
		if kind != "coach":
			var partition := (inside.end.z+0.12)*s
			b.box(Vector3(0, 2.755, partition), Vector3(3.07, 3.21, 0.1), IVORY)
			b.box(Vector3(0, 2.59, partition-s*0.06), Vector3(1.16, 2.88, 0.045), STEEL)
			b.box(Vector3(0, 3.12, partition-s*0.09), Vector3(0.86, 1.27, 0.04), GLASS)
		var rack_length := (entry-1.08)*2.0
		b.box(Vector3(s*1.23, 3.75, 0), Vector3(0.54, 0.065, rack_length), STEEL)
		b.box(Vector3(s*0.98, 3.84, 0), Vector3(0.056, 0.15, rack_length), FRAME)
		for i in 5:
			b.box(Vector3(s*0.98, 4.12, rack_length*(i-2)*0.245), Vector3(0.04, 0.54, 0.05), STEEL)
		for i in 6:
			var span := 2.0*inside.end.z/6.0
			lights.box(Vector3(s*0.73, EAVES-0.045, span*(i-2.5)), Vector3(0.115, 0.08, span-0.22), Color("#fff4d5"))
	for seat: Dictionary in spec["seats"]:
		var p: Vector3 = seat["position"]
		var f: Vector3 = seat["facing"]
		b.box(p-Vector3.UP*0.36, Vector3(0.32, 0.64, 0.34), FRAME)
		b.box(p-Vector3.UP*0.09, Vector3(0.475, 0.18, 0.62), fabric)
		var back := p-f*0.3
		b.box(back+Vector3.UP*0.45, Vector3(0.47, 1.03, 0.125), fabric.darkened(0.13))
		b.box(back+Vector3.UP*0.93, Vector3(0.42, 0.2, 0.15), fabric.lightened(0.38))
		if absf(p.x) < 1.0:
			b.box(p+Vector3(-signf(p.x)*0.205, 0.29, 0), Vector3(0.073, 0.077, 0.59), FRAME)
	var mesh := b.finish()
	lights.add_lights(mesh, Color("#fff1cc"))
	return mesh


static func locomotive(livery: String = "orchard", variant: int = 0) -> ArrayMesh:
	var spec := car_spec("locomotive")
	var paint := _palette(livery, variant)
	var b := Builder.new()
	var half := float(spec["length"])*0.5-0.42
	_underframe(b, spec)
	b.box(Vector3(0, 2.715, 0), Vector3(3.3, 3.35, 2.0*half-1.08), paint[0])
	for s: float in [-1.0, 1.0]:
		_cab(b, s*half, paint)
		b.box(Vector3(1.655*s, 2.31, 0), Vector3(0.02, 0.12, 2.0*half-1.08), paint[2])
		b.box(Vector3(1.655*s, 4.19, 0), Vector3(0.02, 0.4, 2.0*half-1.08), paint[1])
		for end: float in [-1.0, 1.0]:
			b.box(Vector3(1.658*s, 3.2, end*(half-1.42)), Vector3(0.032, 1.39, 1.48), GLASS)
			b.box(Vector3(1.663*s, 2.54, end*(half-2.77)), Vector3(0.04, 2.87, 0.93), paint[1])
			b.box(Vector3(1.69*s, 3.23, end*(half-2.77)), Vector3(0.021, 1.12, 0.68), GLASS)
		for i in 4:
			var z := (i-1.5)*2.21
			b.box(Vector3(1.66*s, 3.25, z), Vector3(0.05, 1.22, 1.92), RUBBER)
			for j in 6:
				b.box(Vector3(1.7*s, 2.78+0.185*j, z), Vector3(0.053, 0.083, 1.86), STEEL)
	_roof(b, half, "locomotive", variant, true)
	return b.finish()


static func boxcar(livery: String = "oxide", variant: int = 0) -> ArrayMesh:
	var b := Builder.new()
	var spec := car_spec("boxcar")
	_underframe(b, spec)
	var paint := _palette(livery, variant)
	var half := float(spec["length"])*0.5-0.42
	b.box(Vector3(0, 2.55, 0), Vector3(3.1, 2.94, 2.0*half), paint[0])
	_arched_roof(b, 4.02, half, STEEL)
	for s: float in [-1.0, 1.0]:
		for i in 11:
			var z := (i-5)*(half-0.09)/5.0
			b.box(Vector3(s*1.57, 2.55, z), Vector3(0.09, 2.94, 0.1), FRAME)
		b.box(Vector3(s*1.62, 2.52, 0), Vector3(0.08, 2.76, 3.21), paint[0].lightened(0.12))
		for y: float in [1.18, 3.9]:
			b.box(Vector3(s*1.67, y, 0), Vector3(0.055, 0.08, 6.6), STEEL)
		b.beam(Vector3(s*1.67, 1.24, -1.54), Vector3(s*1.67, 3.81, 1.54), 0.07, FRAME)
		b.box(Vector3(s*1.56, 1.76, -4.5), Vector3(0.04, 0.38, 0.7), IVORY)
	return b.finish()


static func coal_wagon(livery: String = "baltic", variant: int = 0) -> ArrayMesh:
	var spec := car_spec("coal_wagon")
	var b := Builder.new()
	_underframe(b, spec)
	var paint := _palette(livery, variant)
	var half := float(spec["length"])*0.5-0.42
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(1.53*s, 2.24, 0), Vector3(0.11, 2.32, half*2.0), paint[0])
		b.box(Vector3(0, 2.24, (half-0.06)*s), Vector3(2.97, 2.32, 0.12), paint[0])
		b.box(Vector3(1.55*s, 3.39, 0), Vector3(0.21, 0.12, half*2.0), FRAME)
		for i in 10:
			b.box(Vector3(1.61*s, 2.24, (i-4.5)*(half-0.08)/4.5), Vector3(0.1, 2.32, 0.12), paint[0].darkened(0.29))
	if variant % 2 == 0:
		b.box(Vector3(0, 1.91, 0), Vector3(2.96, 1.67, half*2.0-0.2), RUBBER)
		for i in 8:
			var z := (i-3.5)*(half-0.12)/4.0
			b.cylinder(Vector3(0, 2.71, z), Vector3(0, 3.17+0.13*sin(i*7.0), z), 1.38, FRAME, 7, 0.42)
	return b.finish()


static func tank_wagon(livery: String = "lagoon", variant: int = 0) -> ArrayMesh:
	var spec := car_spec("tank_wagon")
	var b := Builder.new()
	_underframe(b, spec)
	var paint := _palette(livery, variant)
	var center := Vector3(0, 2.55, 0)
	var dz := Vector3.BACK*5.42
	b.cylinder(center-dz, center+dz, 1.44, paint[1], 20)
	for s: float in [-1.0, 1.0]:
		var end := center+s*dz
		b.cylinder(end, end+Vector3.BACK*s*0.56, 1.44, paint[1], 20, 1.09)
		b.cylinder(end+Vector3.BACK*s*0.56, end+Vector3.BACK*s*0.79, 1.09, paint[1], 20, 0.5)
		for z: float in [1.7, 4.6]:
			var p := center + Vector3.BACK*s*z
			b.cylinder(p, p+Vector3.BACK*s*0.18, 1.465, paint[0], 20)
		b.box(Vector3(0, 1.29, s*3.48), Vector3(2.82, 0.5, 0.78), FRAME)
		b.box(Vector3(1.53, 2.62, 0.36*s), Vector3(0.06, 3.04, 0.06), FRAME)
	for i in 9:
		b.box(Vector3(1.54, 1.38+i*0.32, 0), Vector3(0.066, 0.055, 0.75), FRAME)
	b.box(Vector3(0.73, 4.06, 0), Vector3(1.66, 0.12, 1.14), STEEL)
	b.cylinder(Vector3.UP*3.95, Vector3.UP*4.31, 0.46, paint[0])
	return b.finish()
