class_name TrainCar
extends AnimatableBody3D

const FLOOR := TrainMeshes.FLOOR
const HALF_WIDTH := TrainMeshes.HALF_WIDTH
const DOOR_WIDTH := TrainMeshes.DOOR_WIDTH
const LEAF_X := TrainMeshes.HALF_WIDTH + 0.035
const WALL_X := 1.39
const WALL_T := 0.6

static var _meshes: Dictionary = {}
static var _lamp_white: StandardMaterial3D
static var _lamp_red: StandardMaterial3D

var kind := "emu"
var livery := "lagoon"
var variant := 0
var flip := false
var index := 0
var spec: Dictionary = {}
var half := 10.0
var roof: MeshInstance3D
var interior: MeshInstance3D
var leaves: Array[Dictionary] = []
var blockers: Array[Dictionary] = []
var lamps: Array[Dictionary] = []
var interior_light: OmniLight3D
var folk: Dictionary = {}
var door_state := [0.0, 0.0]


static func _mesh(key: String, maker: Callable) -> Mesh:
	if not _meshes.has(key):
		_meshes[key] = maker.call()
	return _meshes[key]


static func _lamp_material(white: bool) -> StandardMaterial3D:
	if white:
		if _lamp_white == null:
			_lamp_white = StandardMaterial3D.new()
			_lamp_white.albedo_color = Color("#fff6d8")
			_lamp_white.emission_enabled = true
			_lamp_white.emission = Color("#fff0c0")
			_lamp_white.emission_energy_multiplier = 3.0
		return _lamp_white
	if _lamp_red == null:
		_lamp_red = StandardMaterial3D.new()
		_lamp_red.albedo_color = Color("#ff2418")
		_lamp_red.emission_enabled = true
		_lamp_red.emission = Color("#ff2010")
		_lamp_red.emission_energy_multiplier = 2.5
	return _lamp_red


const FREIGHT := ["locomotive", "boxcar", "coal_wagon", "tank_wagon"]


static func _make_body(k: String, l: String, v: int, cab: bool) -> Mesh:
	if k == "locomotive":
		return TrainMeshes.locomotive("orchard", v)
	if k == "boxcar":
		return TrainMeshes.boxcar("oxide", v)
	if k == "coal_wagon":
		return TrainMeshes.coal_wagon("baltic", v)
	if k == "tank_wagon":
		return TrainMeshes.tank_wagon("lagoon", v)
	if k == "railbus":
		return TrainMeshes.railbus(l, v)
	if k == "coach":
		return TrainMeshes.coach(l, v)
	return TrainMeshes.emu_car(l, v, cab)


func setup(car_kind: String, car_livery: String, car_variant: int, is_flipped: bool, is_cab: bool, pantograph: bool, car_index: int) -> void:
	kind = car_kind
	livery = car_livery
	variant = car_variant
	flip = is_flipped
	index = car_index
	spec = TrainMeshes.car_spec(kind)
	half = float(spec["length"]) * 0.5
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = true
	var key := "%s_%s_%d" % [kind, livery, variant]
	var body_mesh: Mesh = _mesh("body_" + key + str(is_cab), func() -> Mesh: return _make_body(kind, livery, variant, is_cab))
	var body := MeshInstance3D.new()
	body.mesh = body_mesh
	add_child(body)
	roof = MeshInstance3D.new()
	interior = MeshInstance3D.new()
	if kind not in FREIGHT:
		roof.mesh = _mesh("roof_" + key + str(pantograph), func() -> Mesh: return TrainMeshes.car_roof(kind, variant, pantograph))
		interior.mesh = _mesh("int_" + key, func() -> Mesh: return TrainMeshes.car_interior(kind, variant))
	add_child(roof)
	add_child(interior)
	_build_doors()
	_build_colliders()
	_build_lamps(is_cab)
	interior_light = OmniLight3D.new()
	interior_light.position = Vector3(0.0, 3.6, 0.0)
	interior_light.omni_range = 11.0
	interior_light.light_energy = 0.0
	interior_light.light_color = Color(1.0, 0.95, 0.8)
	interior_light.shadow_enabled = false
	interior_light.visible = false
	add_child(interior_light)


func _build_doors() -> void:
	var travel: float = spec.get("leaf_travel", 0.84)
	for side_name in ["right", "left"]:
		var sgn := 1.0 if side_name == "right" else -1.0
		var list: PackedVector3Array = spec["doors"][side_name]
		for d in list:
			for dir in [1, -1]:
				var mi := MeshInstance3D.new()
				mi.mesh = _mesh("leaf_%s_%d_%d" % [livery, variant, dir], func() -> Mesh: return TrainMeshes.door_leaf(livery, variant, dir))
				mi.position = Vector3(sgn * LEAF_X, FLOOR, d.z)
				add_child(mi)
				leaves.append({"node": mi, "side": sgn, "z": d.z, "dir": float(dir), "travel": travel})


func _box(center: Vector3, size: Vector3, enabled := true) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = center
	cs.disabled = not enabled
	add_child(cs)
	return cs


func _build_colliders() -> void:
	var length: float = spec["length"]
	_box(Vector3(0.0, 0.62, 0.0), Vector3(3.1, 0.86, length - 0.9))
	_box(Vector3(0.0, 4.5, 0.0), Vector3(3.1, 0.3, length - 0.9))
	var walls_top := 4.3
	var wall_h := walls_top - (FLOOR - 0.1)
	var wall_y := (walls_top + FLOOR - 0.1) * 0.5
	for side_name in ["right", "left"]:
		var sgn := 1.0 if side_name == "right" else -1.0
		var list: PackedVector3Array = spec["doors"][side_name]
		var start := -half + 0.4
		for d in list:
			var end: float = d.z - DOOR_WIDTH * 0.5 - 0.1
			if end > start:
				_box(Vector3(sgn * WALL_X, wall_y, (start + end) * 0.5), Vector3(WALL_T, wall_h, end - start))
			start = d.z + DOOR_WIDTH * 0.5 + 0.1
			var blocker := _box(Vector3(sgn * WALL_X, wall_y, d.z), Vector3(WALL_T, wall_h, DOOR_WIDTH + 0.2))
			blockers.append({"shape": blocker, "side": sgn})
		if half - 0.4 > start:
			_box(Vector3(sgn * WALL_X, wall_y, (start + half - 0.4) * 0.5), Vector3(WALL_T, wall_h, half - 0.4 - start))
	for e in [-1.0, 1.0]:
		_box(Vector3(0.0, wall_y, e * (half - 0.65)), Vector3(3.1, wall_h, 0.7))


func _build_lamps(is_cab: bool) -> void:
	var ends: Array[float] = []
	if kind == "railbus" or kind == "locomotive":
		ends = [-1.0, 1.0]
	elif kind == "emu" and is_cab:
		ends = [-1.0]
	for e in ends:
		var white := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.34, 0.2, 0.06)
		white.mesh = box
		white.material_override = _lamp_material(true)
		white.visible = false
		var red := MeshInstance3D.new()
		red.mesh = box
		red.material_override = _lamp_material(false)
		red.visible = false
		var z := e * (half - 0.1)
		var spot := SpotLight3D.new()
		spot.position = Vector3(0.0, 1.6, e * (half + 0.2))
		spot.rotation = Vector3(0.0, 0.0 if e < 0.0 else PI, 0.0)
		spot.spot_range = 70.0
		spot.spot_angle = 26.0
		spot.light_energy = 4.0
		spot.shadow_enabled = false
		spot.visible = false
		add_child(spot)
		for x in [-0.9, 0.9]:
			var w := white.duplicate() as MeshInstance3D
			w.position = Vector3(x, 1.05, e * (half - 0.4))
			add_child(w)
			var r := red.duplicate() as MeshInstance3D
			r.position = Vector3(x, 1.05, e * (half - 0.4))
			add_child(r)
			lamps.append({"end": e, "white": w, "red": r, "spot": spot, "first": x < 0.0})
		white.free()
		red.free()


func set_lamps(front_sign: float, night: bool) -> void:
	for l: Dictionary in lamps:
		var leading: bool = is_equal_approx(float(l["end"]), front_sign)
		(l["white"] as MeshInstance3D).visible = leading and night
		(l["red"] as MeshInstance3D).visible = (not leading) and night
		var spot: SpotLight3D = l["spot"]
		spot.visible = leading and night


func set_doors(open_by_side: Array) -> void:
	door_state = open_by_side
	for l: Dictionary in leaves:
		var k := 0 if float(l["side"]) > 0.0 else 1
		var amount := smoothstep(0.0, 1.0, float(open_by_side[k]))
		(l["node"] as MeshInstance3D).position.z = float(l["z"]) + float(l["dir"]) * float(l["travel"]) * amount
	for b: Dictionary in blockers:
		var k := 0 if float(b["side"]) > 0.0 else 1
		(b["shape"] as CollisionShape3D).disabled = float(open_by_side[k]) > 0.55


func door_open_side(sgn: float) -> float:
	return float(door_state[0 if sgn > 0.0 else 1])


func set_roof_visible(on: bool) -> void:
	roof.visible = on


func set_cabin_light(on: bool) -> void:
	interior_light.visible = on
	interior_light.light_energy = 1.1 if on else 0.0


func door_zones() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for side_name in ["right", "left"]:
		var sgn := 1.0 if side_name == "right" else -1.0
		for d in (spec["doors"][side_name] as PackedVector3Array):
			out.append({"side": sgn, "z": d.z})
	return out


func seat_world(i: int) -> Vector3:
	var seat: Dictionary = (spec["seats"] as Array)[i]
	return global_transform * (seat["position"] as Vector3)
