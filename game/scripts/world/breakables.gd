class_name Breakables
extends Node3D

enum MaterialClass { SOFT, MEDIUM, HARD }

const HARD := Vector3(MaterialClass.HARD, INF, 0.0)
const PROFILES := {
	0: Vector3(MaterialClass.SOFT, 6000, 0.15),
	1: Vector3(MaterialClass.MEDIUM, 40000, 0.65),
	2: Vector3(MaterialClass.MEDIUM, 40000, 0.65),
	3: Vector3(MaterialClass.SOFT, 700, 0.08),
	5: Vector3(MaterialClass.SOFT, 1800, 0.10),
	12: Vector3(MaterialClass.SOFT, 4500, 0.20),
	15: Vector3(MaterialClass.SOFT, 500, 0.08),
	16: Vector3(MaterialClass.MEDIUM, 24000, 0.50),
	17: Vector3(MaterialClass.MEDIUM, 33000, 0.55),
	19: Vector3(MaterialClass.SOFT, 4500, 0.18),
	20: Vector3(MaterialClass.SOFT, 5500, 0.20),
	21: Vector3(MaterialClass.SOFT, 3600, 0.18),
	22: Vector3(MaterialClass.SOFT, 4200, 0.20),
	23: Vector3(MaterialClass.MEDIUM, 55000, 0.70),
	24: Vector3(MaterialClass.SOFT, 9000, 0.30),
	25: Vector3(MaterialClass.SOFT, 2800, 0.15),
	26: Vector3(MaterialClass.SOFT, 1800, 0.12),
	29: Vector3(MaterialClass.SOFT, 2400, 0.15),
	31: Vector3(MaterialClass.MEDIUM, 14000, 0.40),
	33: Vector3(MaterialClass.MEDIUM, 40000, 0.65),
	34: Vector3(MaterialClass.SOFT, 3800, 0.18),
	36: Vector3(MaterialClass.MEDIUM, 16000, 0.40),
	37: Vector3(MaterialClass.SOFT, 3500, 0.18),
	41: Vector3(MaterialClass.SOFT, 5500, 0.20),
	42: Vector3(MaterialClass.SOFT, 2000, 0.10),
	43: Vector3(MaterialClass.SOFT, 3200, 0.15),
	44: Vector3(MaterialClass.SOFT, 3200, 0.15),
	45: Vector3(MaterialClass.SOFT, 2700, 0.15),
	46: Vector3(MaterialClass.SOFT, 3500, 0.18),
	47: Vector3(MaterialClass.SOFT, 5500, 0.20),
	48: Vector3(MaterialClass.SOFT, 1400, 0.10),
	53: Vector3(MaterialClass.SOFT, 1400, 0.10),
	54: Vector3(MaterialClass.SOFT, 1800, 0.10),
	55: Vector3(MaterialClass.SOFT, 1800, 0.10),
	56: Vector3(MaterialClass.SOFT, 1800, 0.10),
	57: Vector3(MaterialClass.SOFT, 2200, 0.10),
	58: Vector3(MaterialClass.MEDIUM, 24000, 0.50),
	64: Vector3(MaterialClass.SOFT, 9000, 0.30),
	65: Vector3(MaterialClass.SOFT, 9000, 0.30),
	66: Vector3(MaterialClass.SOFT, 9000, 0.30),
	67: Vector3(MaterialClass.SOFT, 9000, 0.30),
	68: Vector3(MaterialClass.SOFT, 9000, 0.30),
	"light_fence": Vector3(MaterialClass.MEDIUM, 10000, 0.35),
	"small_tree": Vector3(MaterialClass.MEDIUM, 32000, 0.55),
	"cone": Vector3(MaterialClass.SOFT, 250, 0.04),
	"bus_stop": Vector3(MaterialClass.MEDIUM, 20000, 0.45),
	"power_wood": Vector3(MaterialClass.MEDIUM, 55000, 0.70),
}
const DECOR_ONLY := [4, 6, 8, 9, 14, 40, 61]
const BIN_KINDS := [5, 16, 54, 55, 56, 57, 58]
const LEAF_KINDS := [3, 26, "small_tree"]
const METAL_KINDS := [1, 2, 16, 17, 31, 33, 36, "light_fence", "bus_stop"]
const STREET_BOXES := {
	54: [Vector4(0, 0.26, 0.52, 0.76)],
	55: [Vector4(0, 0.26, 0.52, 0.98)],
	56: [Vector4(0, 0.25, 0.54, 0.91)],
	57: [Vector4(0, 0.31, 0.69, 0.99)],
	58: [Vector4(0, 0.66, 1.02, 1.23)],
	59: [Vector4(-StreetPropMeshes.BILLBOARD_LEG_X, 0.18, 0.39, 3.60), Vector4(StreetPropMeshes.BILLBOARD_LEG_X, 0.18, 0.39, 3.60)],
	60: [Vector4(0, 0.64, 0.23, 2.30)],
	62: [Vector4(0, 0.67, 1.34, 2.75)],
	63: [Vector4(-0.71, 0.047, 0.10, 2.0), Vector4(0.71, 0.047, 0.10, 2.0)],
	64: [Vector4(0, 0.045, 0.10, 2.60)],
	65: [Vector4(0, 0.045, 0.10, 2.35)],
	66: [Vector4(0, 0.045, 0.10, 2.35)],
	67: [Vector4(0, 0.045, 0.10, 2.35)],
	68: [Vector4(0, 0.045, 0.10, 2.35)],
	69: [Vector4(0, StreetPropMeshes.RAIL_SPAN * 0.5 - 0.05, 0.12, 1.055)],
	70: [Vector4(0, StreetPropMeshes.MAST_COMPOUND_HALF, StreetPropMeshes.MAST_COMPOUND_HALF * 2.0, 2.0), Vector4(0, 1.4, 2.8, 9.0)],
}
const FALLBACK_RADIUS := {0: 0.62, 3: 0.54, 15: 0.29, 19: 0.41, 20: 0.52, 22: 0.58, 25: 0.52, 48: 0.29}
const COLLIDER_HEIGHT := {0: 0.85, 3: 0.7, 5: 0.95, 15: 0.55, 16: 1.35, 17: 0.65, 21: 1.2, 22: 0.85, 25: 0.75, 29: 0.8, 31: 0.9, 43: 0.8, 44: 0.8, 45: 0.9, 46: 0.9, 48: 0.65, 53: 0.7}
const BODY_SHAPES := 250
const MAX_DEBRIS := 12
const DEBRIS_LIFETIME := 2.4

class Prop:
	var profile: Vector3
	var body: StaticBody3D
	var shapes: PackedInt32Array
	var visuals: Array
	var kind: Variant
	var position: Vector3
	var broken := false
	var saved: Array = []

static var bins: Array[Prop] = []
static var spill_sink := Callable()

var _debris: Array[RigidBody3D] = []
var _remaining: Array[float] = []
var _mesh: BoxMesh


static func profile(kind: Variant) -> Vector3:
	if kind in DECOR_ONLY:
		return Vector3(MaterialClass.SOFT, INF, 0.0)
	return PROFILES.get(kind, HARD)


static func impact_energy(mass_kg: float, closing_speed: float) -> float:
	return 0.5 * mass_kg * closing_speed * closing_speed


static func build_props(records: Array, origin: Array, hashes: Dictionary, build: Callable) -> Dictionary:
	var intact: Array = []
	var candidates: Array = []
	for row: Array in records:
		if PROFILES.has(int(row[3])):
			candidates.append(row)
		else:
			intact.append(row)
	var result: Dictionary = build.call(intact, origin, hashes)
	var entries: Array = []
	for row: Array in candidates:
		var kind: Variant = int(row[3])
		var part: Dictionary = build.call([row], origin, hashes)
		if kind == 23 and part.has(PropMeshes.POLE_CONCRETE):
			_merge_buffers(result, part)
			continue
		if kind == 12 and part.has(PropMeshes.FENCE_METAL):
			kind = "light_fence"
		var pos := Vector3(float(row[0]), 0.0, float(row[1]))
		var visuals := _merge_buffers(result, part, true)
		var cols: PackedVector3Array = part["cols"]
		if cols.is_empty() and FALLBACK_RADIUS.has(kind):
			cols.append(Vector3(pos.x, pos.z, FALLBACK_RADIUS[kind]))
		entries.append({"kind": kind, "position": pos, "cols": cols, "faces": part["box_faces"], "visuals": visuals})
	result["breakables"] = entries
	return result


static func build_trees(records: Array, origin: Array, hashes: Dictionary, build: Callable) -> Dictionary:
	var result: Dictionary = build.call(records, origin, hashes)
	var cols: PackedVector3Array = result["cols"]
	var hard_cols := PackedVector3Array()
	var entries: Array = []
	var indices := {}
	for i: int in cols.size():
		var c := cols[i]
		var kind: int = records[i][3]
		var trunk_idx := -1
		if TreeMeshes.is_species(kind):
			kind = TreeMeshes.batch_key(kind, records[i][0], records[i][1], origin, not hashes.is_empty())
		else:
			var conifer := is_equal_approx(c.z, 0.09 + float(records[i][2]) * 0.04)
			kind = TreeMeshes.CONIFER if conifer else TreeMeshes.BLOB
			trunk_idx = int(indices.get(TreeMeshes.TRUNK, 0))
			indices[TreeMeshes.TRUNK] = trunk_idx + 1
		var idx: int = indices.get(kind, 0)
		indices[kind] = idx + 1
		if c.z >= 0.18:
			hard_cols.append(c)
			continue
		var visuals := [[kind, idx, 1]]
		if trunk_idx >= 0:
			visuals.push_front([TreeMeshes.TRUNK, trunk_idx, 1])
		entries.append({"kind": "small_tree", "position": Vector3(c.x, 0.0, c.y),
			"cols": PackedVector3Array([c]), "faces": PackedVector3Array(),
			"visuals": visuals})
	result["cols"] = hard_cols
	result["breakables"] = entries
	return result


static func _merge_buffers(result: Dictionary, part: Dictionary, separate_collision := false) -> Array:
	var visuals: Array = []
	for key: Variant in part:
		if key is String and separate_collision:
			continue
		if not result.has(key):
			result[key] = part[key]
			if key is int and not part[key].is_empty():
				visuals.append([key, 0, part[key].size() / 16])
			continue
		if part[key].is_empty():
			continue
		var buffer: Variant = result[key]
		result.erase(key)
		if key is int:
			visuals.append([key, buffer.size() / 16, part[key].size() / 16])
		buffer.append_array(part[key])
		result[key] = buffer
	return visuals


static func precompute(built: Dictionary) -> void:
	if not built.has("origin"):
		return
	var offset := Vector3(float(built["origin"][0]), 0.0, float(built["origin"][1]))
	for group_key: String in ["props", "trees"]:
		var group: Dictionary = built.get(group_key, {})
		for entry: Dictionary in group.get("breakables", []):
			var kind: Variant = entry["kind"]
			var pos: Vector3 = entry["position"]
			pos.y = Terrain.height(offset.x + pos.x, offset.z + pos.z)
			var cols: Array = []
			for c: Vector3 in entry["cols"]:
				var dims := Vector2(snappedf(clampf(c.z * 0.9, 0.15, 0.65), 0.05), COLLIDER_HEIGHT.get(kind, 3.0))
				var ground := Terrain.height(offset.x + c.x, offset.z + c.y)
				cols.append([dims, Transform3D(Basis.IDENTITY, Vector3(c.x, ground + dims.y * 0.5, c.y))])
			entry["pre_cols"] = cols
			var faces: PackedVector3Array = entry["faces"]
			if not faces.is_empty():
				var points := PackedVector3Array()
				for point: Vector3 in faces:
					points.append(point - pos)
				var box := ConvexPolygonShape3D.new()
				box.points = points
				entry["pre_hull"] = box


static func attach(chunk: Node3D, built: Dictionary) -> void:
	var state := begin_attach(chunk, built)
	while not state.is_empty() and not step_attach(state, 0):
		pass


static func begin_attach(chunk: Node3D, built: Dictionary) -> Dictionary:
	var props: Dictionary = built.get("props", {})
	var trees: Dictionary = built.get("trees", {})
	var prop_entries: Array = props.get("breakables", [])
	var tree_entries: Array = trees.get("breakables", [])
	if prop_entries.is_empty() and tree_entries.is_empty():
		return {}
	var manager := Breakables.new()
	manager.name = "Breakables"
	chunk.add_child(manager)
	manager.set_physics_process(false)
	var body := _new_body()
	var work: Array = []
	var rails: Array = []
	for group: Dictionary in [props, trees]:
		for entry: Dictionary in group.get("breakables", []):
			if entry["kind"] in [12, "light_fence", 36, 37]:
				rails.append([group, entry])
			else:
				work.append([group, entry])
	var rail_start := work.size()
	work.append_array(rails)
	return {"manager": manager, "body": body, "rail_start": rail_start, "work": work, "next": 0, "cylinders": {}}


static func _new_body() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	return body


static func step_attach(state: Dictionary, budget_us: int) -> bool:
	var manager: Breakables = state["manager"]
	var body: StaticBody3D = state["body"]
	if not is_instance_valid(manager) or not is_instance_valid(body) or not manager.is_inside_tree():
		return true
	var work: Array = state["work"]
	var cylinders: Dictionary = state["cylinders"]
	var offset := manager.global_position
	var t_end := Time.get_ticks_usec() + budget_us
	var i: int = state["next"]
	while i < work.size():
		if i >= int(state["rail_start"]) and not body.is_in_group(&"thin_rails"):
			if not body.get_shape_owners().is_empty():
				manager.add_child(body)
				body = _new_body()
				state["body"] = body
			body.add_to_group(&"thin_rails")
		var group: Dictionary = work[i][0]
		var entry: Dictionary = work[i][1]
		i += 1
		var kind: Variant = entry["kind"]
		var shapes := PackedInt32Array()
		var pos: Vector3 = entry["position"]
		pos.y = Terrain.height(offset.x + pos.x, offset.z + pos.z) - offset.y
		if entry.has("pre_cols"):
			for pc: Array in entry["pre_cols"]:
				var dims: Vector2 = pc[0]
				if not cylinders.has(dims):
					var cylinder := CylinderShape3D.new()
					cylinder.radius = dims.x
					cylinder.height = dims.y
					cylinders[dims] = cylinder
				var owner := body.create_shape_owner(manager)
				body.shape_owner_set_transform(owner, pc[1])
				body.shape_owner_add_shape(owner, cylinders[dims])
				shapes.append(body.shape_owner_get_shape_index(owner, 0))
		else:
			for c: Vector3 in entry["cols"]:
				var dims := Vector2(snappedf(clampf(c.z * 0.9, 0.15, 0.65), 0.05), COLLIDER_HEIGHT.get(kind, 3.0))
				if not cylinders.has(dims):
					var cylinder := CylinderShape3D.new()
					cylinder.radius = dims.x
					cylinder.height = dims.y
					cylinders[dims] = cylinder
				var ground := Terrain.height(offset.x + c.x, offset.z + c.y) - offset.y
				var owner := body.create_shape_owner(manager)
				body.shape_owner_set_transform(owner, Transform3D(Basis.IDENTITY, Vector3(c.x, ground + dims.y * 0.5, c.y)))
				body.shape_owner_add_shape(owner, cylinders[dims])
				shapes.append(body.shape_owner_get_shape_index(owner, 0))
		var faces: PackedVector3Array = entry["faces"]
		if not faces.is_empty():
			var shape_owner := body.create_shape_owner(manager)
			var box: ConvexPolygonShape3D = entry.get("pre_hull")
			if box == null:
				var points := PackedVector3Array()
				for point: Vector3 in faces:
					points.append(point - pos)
				box = ConvexPolygonShape3D.new()
				box.points = points
			body.shape_owner_set_transform(shape_owner, Transform3D(Basis.IDENTITY, pos))
			body.shape_owner_add_shape(shape_owner, box)
			shapes.append(body.shape_owner_get_shape_index(shape_owner, 0))
		var visuals: Array = []
		for span: Array in entry["visuals"]:
			var mesh: MultiMesh = group.get(span[0])
			if mesh:
				for index: int in range(span[1], span[1] + span[2]):
					visuals.append([mesh, index])
		manager.register(body, shapes, kind, visuals, manager.to_global(pos))
		if body.get_shape_owners().size() >= BODY_SHAPES and i < work.size():
			manager.add_child(body)
			body = _new_body()
			state["body"] = body
		if budget_us > 0 and Time.get_ticks_usec() >= t_end:
			break
	state["next"] = i
	if i >= work.size():
		manager.add_child(body)
		return true
	return false


func register(body: StaticBody3D, shapes: PackedInt32Array, kind: Variant, visuals: Array, world_pos: Vector3) -> Prop:
	var prop := Prop.new()
	prop.profile = profile(kind)
	prop.body = body
	prop.shapes = shapes
	prop.visuals = visuals
	prop.kind = kind
	prop.position = world_pos
	var mapped: Dictionary = body.get_meta(&"breakable_shapes", {})
	for shape: int in shapes:
		mapped[shape] = prop
	body.set_meta(&"breakable_shapes", mapped)
	body.set_meta(&"breakables_manager", self)
	if kind in BIN_KINDS:
		bins.append(prop)
	return prop


static func lookup(body: Object, shape: int) -> Prop:
	if not is_instance_valid(body) or not body.has_meta(&"breakable_shapes"):
		return null
	var mapped: Dictionary = body.get_meta(&"breakable_shapes")
	return mapped.get(shape)


static func strike(prop: Prop, energy: float, incoming: Vector3) -> bool:
	if prop.broken:
		return true
	if not is_finite(prop.profile.y) or energy < prop.profile.y:
		return false
	prop.broken = true
	var manager := prop.body.get_meta(&"breakables_manager") as Breakables
	manager._finish_break.call_deferred(prop, incoming)
	return true


func _finish_break(prop: Prop, incoming: Vector3) -> void:
	if not is_instance_valid(prop.body):
		return
	for shape: int in prop.shapes:
		PhysicsServer3D.body_set_shape_disabled(prop.body.get_rid(), shape, true)
	prop.saved.clear()
	for visual: Array in prop.visuals:
		var mm: MultiMesh = visual[0]
		var xf := mm.get_instance_transform(visual[1])
		prop.saved.append(xf)
		xf.basis = Basis.from_scale(Vector3.ZERO)
		mm.set_instance_transform(visual[1], xf)
	_break_fx(prop, incoming)
	if prop.kind in BIN_KINDS and spill_sink.is_valid():
		spill_sink.call(prop, incoming)
		Sfx.play_at("crash", prop.position, -16.0, 1.5)
		return
	for i: int in 3:
		_spawn_piece(prop, incoming, i)
	Sfx.play_at("crash", prop.position, -14.0 if prop.profile.x == MaterialClass.SOFT else -8.0, 1.15)


static func _break_fx(prop: Prop, incoming: Vector3) -> void:
	var preset := "wood_splinters"
	if prop.kind in LEAF_KINDS:
		preset = "leaves"
	elif prop.kind in METAL_KINDS:
		preset = "metal_sparks"
	var at := prop.position + Vector3(0, 0.6, 0)
	var dir := incoming.normalized() + Vector3.UP
	ParticleKit.burst(preset, at, dir)
	ParticleKit.burst("crash_dust", at, Vector3.UP, 0.5)


static func restore(prop: Prop) -> void:
	if not prop.broken or not is_instance_valid(prop.body):
		return
	for shape: int in prop.shapes:
		PhysicsServer3D.body_set_shape_disabled(prop.body.get_rid(), shape, false)
	for i in prop.saved.size():
		var visual: Array = prop.visuals[i]
		(visual[0] as MultiMesh).set_instance_transform(visual[1], prop.saved[i])
	prop.saved.clear()
	prop.broken = false


static func live_bins() -> Array[Prop]:
	for i in range(bins.size() - 1, -1, -1):
		if not is_instance_valid(bins[i].body):
			bins.remove_at(i)
	return bins


func _spawn_piece(prop: Prop, incoming: Vector3, index: int) -> void:
	var slot := _remaining.find(0.0)
	if slot < 0:
		if _debris.size() == MAX_DEBRIS:
			return
		slot = _debris.size()
		var piece := RigidBody3D.new()
		piece.collision_layer = 0
		piece.collision_mask = 0
		piece.mass = 2.0
		var visual := MeshInstance3D.new()
		if _mesh == null:
			_mesh = BoxMesh.new()
			_mesh.size = Vector3(0.13, 0.46, 0.14)
		visual.mesh = _mesh
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.add_child(visual)
		add_child(piece)
		WindField.register(piece, 0.08)
		_debris.append(piece)
		_remaining.append(0.0)
	var piece := _debris[slot]
	piece.global_transform = Transform3D(Basis.IDENTITY, prop.position + Vector3(0.0, 0.35 + index * 0.18, 0.0))
	piece.freeze = false
	piece.visible = true
	piece.linear_velocity = incoming.limit_length(12.0) * 0.38 + Vector3(index - 1.0, 2.0 + index * 0.4, 1.0 - index)
	piece.angular_velocity = Vector3(5.0, index * 2.0, 2.0)
	_remaining[slot] = DEBRIS_LIFETIME
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	var active := false
	for i: int in _debris.size():
		if _remaining[i] <= 0.0:
			continue
		_remaining[i] = maxf(0.0, _remaining[i] - delta)
		var piece := _debris[i]
		if _remaining[i] == 0.0:
			piece.freeze = true
			piece.visible = false
			continue
		active = true
		var pos := piece.global_position
		var ground := Terrain.height(pos.x, pos.z) + 0.08
		if pos.y < ground:
			piece.global_position.y = ground
			var velocity := piece.linear_velocity
			velocity.y = absf(velocity.y) * 0.25
			piece.linear_velocity = velocity * 0.55
	set_physics_process(active)
