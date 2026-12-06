class_name WorldChunk
extends Node3D

var key: Vector2i
var splat_image: Image
var size := 256.0
var _tree_body := RID()
var _water_reg := false
var _sight_reg := false
var applied := false
static var _trunk_shapes: Dictionary = {}


static func prepare(built: Dictionary) -> void:
	if built.has("splat"):
		built["splat_tex"] = ImageTexture.create_from_image(built["splat"])
	if built.has("terrain"):
		var tm := ArrayMesh.new()
		tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built["terrain"])
		built["terrain"] = tm
	var meshes := {}
	var ground: Dictionary = built["ground"]
	for layer in ground:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ground[layer])
		meshes[layer] = mesh
	built["ground"] = meshes
	for em: Dictionary in built.get("extra", []):
		var xm := ArrayMesh.new()
		xm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, em["arrays"])
		em["mesh"] = xm
		em.erase("arrays")
	var walls: Array = built["walls"]
	if not walls.is_empty():
		var bm := ArrayMesh.new()
		bm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, walls)
		var roofs: Array = built["roofs"]
		if not roofs.is_empty():
			bm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, roofs)
		built["building_mesh"] = bm
	built.erase("walls")
	built.erase("roofs")
	var sidx: Dictionary = built.get("sight", {})
	if not sidx.is_empty() and sidx.has("shadow"):
		var shm := ArrayMesh.new()
		shm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sidx["shadow"])
		sidx["shadow_mesh"] = shm
		sidx.erase("shadow")
	for group in ["trees", "props"]:
		var src: Dictionary = built.get(group, {})
		var mms := {}
		for kind in src:
			if kind is String:
				mms[kind] = src[kind]
				continue
			var buf: PackedFloat32Array = src[kind]
			if buf.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.instance_count = buf.size() / 16
			mm.buffer = buf
			mms[kind] = mm
		built[group] = mms


const STAGES := 5


func apply(built: Dictionary) -> void:
	for st in STAGES:
		apply_stage(built, st)


func apply_stage(built: Dictionary, stage: int) -> void:
	match stage:
		0:
			if built.has("water_index"):
				Terrain.register_water(key, get_instance_id(), Vector2(position.x, position.z), built["water_index"])
				_water_reg = true
			var sidx: Dictionary = built.get("sight", {})
			if not sidx.is_empty():
				Sight.register(key, get_instance_id(), sidx)
				_sight_reg = true
			_apply_visuals(built)
		1:
			_apply_faces(built)
		2:
			var trees: Dictionary = built["trees"]
			if trees.has("cols"):
				_add_trunk_collision(trees["cols"])
		3:
			_apply_trees(built)
		_:
			_apply_props(built)
			applied = true


func _apply_visuals(built: Dictionary) -> void:
	if built.has("splat_tex"):
		splat_image = built["splat"]
	if built.has("terrain") or built.has("splat_tex"):
		var gmi := MeshInstance3D.new()
		if built.has("terrain"):
			gmi.mesh = built["terrain"]
		else:
			var pm := PlaneMesh.new()
			pm.size = Vector2(size, size)
			gmi.mesh = pm
			gmi.position = Vector3(size * 0.5, 0.0, size * 0.5)
		gmi.material_override = Mats.ground_splat(built["splat_tex"]) if built.has("splat_tex") else Mats.ground_terrain()
		gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gmi)
	var ground: Dictionary = built["ground"]
	for layer in ground:
		var mi := MeshInstance3D.new()
		mi.mesh = ground[layer]
		mi.material_override = Mats.ground(layer)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	for em: Dictionary in built.get("extra", []):
		var xmi := MeshInstance3D.new()
		xmi.mesh = em["mesh"]
		xmi.material_override = _extra_mat(str(em["mat"]))
		if not em.get("shadow", false):
			xmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(xmi)
	if built.has("building_mesh"):
		var bm: ArrayMesh = built["building_mesh"]
		bm.surface_set_material(0, Mats.walls())
		if bm.get_surface_count() > 1:
			bm.surface_set_material(1, Mats.roofs())
		var bmi := MeshInstance3D.new()
		bmi.mesh = bm
		add_child(bmi)


static func _extra_mat(key: String) -> Material:
	if key.begins_with("water"):
		return WaterBuilder.material(key)
	if key.begins_with("crop"):
		return CropBuilder.material(key)
	return Mats.ground("road")


func _apply_faces(built: Dictionary) -> void:
	var faces: PackedVector3Array = built["faces"]
	if faces.size() > 0:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)


func _apply_trees(built: Dictionary) -> void:
	var trees: Dictionary = built["trees"]
	for kind in trees:
		if kind is String:
			continue
		var mmi := _multi(trees[kind], TreeMeshes.mesh(kind), TreeMeshes.material(kind))
		if kind == TreeMeshes.TRUNK:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _apply_props(built: Dictionary) -> void:
	var props: Dictionary = built.get("props", {})
	for kind in props:
		if kind is String:
			if kind == "gates":
				_apply_gates(props[kind])
			continue
		var mmi := _multi(props[kind], PropMeshes.mesh(kind), PropMeshes.material(kind))
		if kind in PropMeshes.SMALL or kind in [PropMeshes.POOL, PropMeshes.LAMP_HEAD, PropMeshes.PARK_HEAD, PropMeshes.LITTER, PropMeshes.TUFT,
				PropMeshes.WILD_HEADS, PropMeshes.FLOWER_HEADS, PropMeshes.FLOWER_BED]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == PropMeshes.POOL:
			mmi.add_to_group("light_pools")
			mmi.visible = Atmosphere.lights_on


func _apply_gates(buf: PackedFloat32Array) -> void:
	for i in range(0, buf.size() - 8, 9):
		var gate := WorldGate.new()
		gate.setup(Vector3(buf[i], buf[i + 1], buf[i + 2]), buf[i + 3], buf[i + 4], buf[i + 5] > 0.5, Color(buf[i + 6], buf[i + 7], buf[i + 8]))
		add_child(gate)


func _multi(mm: MultiMesh, mesh: Mesh, mat: Material) -> MultiMeshInstance3D:
	mm.mesh = mesh
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi


func _add_trunk_collision(cols: PackedVector3Array) -> void:
	if cols.is_empty():
		return
	_tree_body = PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(_tree_body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_collision_layer(_tree_body, 1)
	PhysicsServer3D.body_set_collision_mask(_tree_body, 0)
	PhysicsServer3D.body_set_state(_tree_body, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
	for c in cols:
		var r := snappedf(clampf(c.z * 0.9, 0.15, 0.65), 0.05)
		if not _trunk_shapes.has(r):
			var sh := PhysicsServer3D.cylinder_shape_create()
			PhysicsServer3D.shape_set_data(sh, {"radius": r, "height": 3.0})
			_trunk_shapes[r] = sh
		var gy := Terrain.height(c.x + position.x, c.y + position.z)
		PhysicsServer3D.body_add_shape(_tree_body, _trunk_shapes[r], Transform3D(Basis(), Vector3(c.x, gy + 1.5, c.y)))
	PhysicsServer3D.body_set_space(_tree_body, get_world_3d().space)


static func free_shared() -> void:
	for sh in _trunk_shapes.values():
		PhysicsServer3D.free_rid(sh)
	_trunk_shapes.clear()


func _exit_tree() -> void:
	if _water_reg:
		Terrain.unregister_water(key, get_instance_id())
		_water_reg = false
	if _sight_reg:
		Sight.unregister(key, get_instance_id())
		_sight_reg = false
	if _tree_body.is_valid():
		PhysicsServer3D.free_rid(_tree_body)
		_tree_body = RID()


func surface_at_local(x: float, z: float) -> Color:
	if splat_image == null:
		return Color(0, 0, 0)
	var px := clampi(int(x), 0, splat_image.get_width() - 1)
	var pz := clampi(int(z), 0, splat_image.get_height() - 1)
	return splat_image.get_pixel(px, pz)
