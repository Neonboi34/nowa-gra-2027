class_name WorldChunk
extends Node3D

var key: Vector2i
var splat_image: Image
var size := 256.0
const WINDOW_POOL_SHADER := preload("res://shaders/window_pool.gdshader")

static var _window_pool_material: ShaderMaterial
static var _ground_chunks: Dictionary[float, Dictionary] = {}
var _ground_vertices := PackedVector2Array()
var _ground_offsets := PackedFloat64Array()
var _ground_cells: Array[PackedInt32Array] = []
var _tree_body := RID()
var _water_reg := false
var _sight_reg := false
var _crowns_reg := false
var _grass_reg := false
var _paved := PackedByteArray()
var applied := false
var benches := PackedFloat64Array()
var _break_state: Dictionary = {}
var _break_started := false
static var _trunk_shapes: Dictionary = {}
static var _trunk_users := 0


class SurfaceCache:
	var _point := Vector2.INF
	var _remaining := 0.0
	var _target_offset := 0.0
	var _offset := NAN

	func height(x: float, z: float, delta: float) -> float:
		var point := Vector2(x, z)
		_remaining -= delta
		if delta == 0.0 or _remaining <= 1e-8 or point.distance_squared_to(_point) > 0.15 * 0.15:
			_point = point
			_remaining = 0.2
			_target_offset = WorldChunk._ground_offset(x, z)
		if delta == 0.0 or is_nan(_offset) or absf(_target_offset - _offset) > 0.5:
			_offset = _target_offset
		else:
			_offset = lerpf(_offset, _target_offset, 1.0 - exp(-15.0 * delta))
		return Terrain.height(x, z) + _offset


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
		var arrays: Array = ground[layer]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		meshes[layer] = mesh
	built["ground"] = meshes
	if built.has("paths"):
		var pm := ArrayMesh.new()
		pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built["paths"])
		built["path_mesh"] = pm
		built.erase("paths")
	for em: Dictionary in built.get("extra", []):
		var xm := ArrayMesh.new()
		xm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, em["arrays"])
		em["mesh"] = xm
		em.erase("arrays")
	var pools: Array = built.get("window_pools", [])
	if not pools.is_empty():
		var pm := ArrayMesh.new()
		pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pools)
		built["window_pool_mesh"] = pm
	built.erase("window_pools")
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
	for group in ["trees", "props", "power_instances"]:
		var src: Dictionary = built.get(group, {})
		var mms := {}
		for kind in src:
			if kind is String:
				mms[kind] = src[kind]
				continue
			var buf: PackedFloat32Array = src[kind]
			if buf.is_empty() or (group == "props" and kind == PropMeshes.GRASS and built.has("greenery")):
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.instance_count = buf.size() / 16
			mm.buffer = buf
			mms[kind] = mm
		built[group] = mms
	if built.has("greenery"):
		var groups: Array = []
		for gi in GreeneryBuilder.TILES * GreeneryBuilder.TILES:
			groups.append([])
		for tile: Dictionary in built["greenery"]["tiles"]:
			var gm := MultiMesh.new()
			gm.transform_format = MultiMesh.TRANSFORM_3D
			gm.use_colors = true
			gm.use_custom_data = true
			var gbuf: PackedFloat32Array = tile["buf"]
			gm.instance_count = gbuf.size() / 20
			gm.buffer = gbuf
			tile["mm"] = gm
			tile.erase("buf")
			groups[int(tile["tz"]) * GreeneryBuilder.TILES + int(tile["tx"])].append(tile)
		built["greenery"]["groups"] = groups
	Breakables.precompute(built)


const STAGES := 6 + GreeneryBuilder.TILES * GreeneryBuilder.TILES


func apply(built: Dictionary) -> void:
	for st in STAGES:
		while apply_stage(built, st, 0):
			pass


func apply_stage(built: Dictionary, stage: int, budget_us := 0) -> bool:
	match stage:
		0:
			size = float(built.get("size", size))
			benches = built.get("benches", benches)
			_paved = built.get("paved", _paved)
			if built.has("ground_contact"):
				var contact: Array = built["ground_contact"]
				_ground_vertices = contact[0]
				_ground_offsets = contact[1]
				_ground_cells = contact[2]
				if not _ground_cells.is_empty():
					if not _ground_chunks.has(size):
						_ground_chunks[size] = {}
					_ground_chunks[size][key] = self
			if built.has("water_index"):
				Terrain.register_water(key, get_instance_id(), Vector2(position.x, position.z), built["water_index"])
				_water_reg = true
			var sidx: Dictionary = built.get("sight", {})
			if not sidx.is_empty():
				Sight.register(key, get_instance_id(), sidx)
				_sight_reg = true
			_apply_visuals(built)
			if built.has("greenery") and built["greenery"].has("grass"):
				GrassField.register(key, get_instance_id(), built["greenery"]["grass"])
				_grass_reg = true
		1:
			_apply_faces(built)
			if built.has("commercial_sites"):
				SiteBuilder.apply(self, built["commercial_sites"])
		2:
			var trees: Dictionary = built["trees"]
			if trees.has("cols"):
				_add_trunk_collision(trees["cols"])
			if trees.has("crowns"):
				TreeCrowns.register(get_instance_id(), Vector2(position.x, position.z), trees["crowns"])
				_crowns_reg = true
		3:
			_apply_trees(built)
		4:
			_apply_props(built)
			var power_instances: Dictionary = built.get("power_instances", {})
			for kind: int in power_instances:
				_multi(power_instances[kind], PowerMeshes.mesh(kind), PowerMeshes.material())
			var power_cables: ArrayMesh = built.get("power_cables")
			if power_cables != null:
				var cables := MeshInstance3D.new()
				cables.mesh = power_cables
				cables.material_override = PowerMeshes.material()
				cables.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(cables)
		5:
			if not _break_started:
				_break_started = true
				_break_state = Breakables.begin_attach(self, built)
			if not _break_state.is_empty():
				if not Breakables.step_attach(_break_state, budget_us):
					return true
				_break_state = {}
		_:
			_apply_greenery(built, stage - 6)
			if stage == STAGES - 1:
				applied = true
	return false


func _apply_visuals(built: Dictionary) -> void:
	var rows: PackedFloat32Array = built.get("crop_rows", PackedFloat32Array())
	if not rows.is_empty():
		var mmi := _multi(CropBuilder.multimesh(rows), CropBuilder.plant_mesh(), CropBuilder.plant_material())
		mmi.extra_cull_margin = 0.5
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	if built.has("path_mesh"):
		var pmi := MeshInstance3D.new()
		pmi.mesh = built["path_mesh"]
		pmi.material_override = Mats.path()
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pmi)
	RoadDetail.apply(self, built.get("road_detail", {}))
	if built.has("contact_shade"):
		var csm := MeshInstance3D.new()
		csm.mesh = built["contact_shade"]
		csm.material_override = ContactShade.material()
		csm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(csm)
	for em: Dictionary in built.get("extra", []):
		var xmi := MeshInstance3D.new()
		xmi.mesh = em["mesh"]
		xmi.material_override = _extra_mat(str(em["mat"]))
		if not em.get("shadow", false):
			xmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(xmi)
	if built.has("window_pool_mesh"):
		if _window_pool_material == null:
			_window_pool_material = ShaderMaterial.new()
			_window_pool_material.shader = WINDOW_POOL_SHADER
		var pools := MeshInstance3D.new()
		pools.mesh = built["window_pool_mesh"]
		pools.material_override = _window_pool_material
		pools.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pools.add_to_group("window_light_pools")
		pools.visible = Atmosphere.night > 0.15
		add_child(pools)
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
	_add_faces(built["faces"], false)
	_add_faces(built.get("rail_faces", PackedVector3Array()), true)


func _add_faces(faces: PackedVector3Array, rail: bool) -> void:
	if faces.size() > 0:
		var body := StaticBody3D.new()
		if rail:
			body.add_to_group(&"thin_rails")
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
	for batch in trees:
		if batch is String:
			continue
		var kind: int = batch % TreeMeshes.COUNT
		var variant: int = batch / TreeMeshes.COUNT
		var mmi := _multi(trees[batch], TreeMeshes.mesh(kind, variant), TreeMeshes.material(kind))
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
		if kind == PropMeshes.BUSH or kind in PropMeshes.LOW_PLANTS:
			mmi.extra_cull_margin = 0.5
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind in PropMeshes.SMALL or kind in [PropMeshes.POOL, PropMeshes.LAMP_HEAD, PropMeshes.PARK_HEAD, PropMeshes.LITTER, PropMeshes.TUFT,
				PropMeshes.WILD_HEADS, PropMeshes.FLOWER_HEADS, PropMeshes.FLOWER_BED]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == PropMeshes.POOL:
			mmi.add_to_group("light_pools")
			mmi.visible = Atmosphere.lights_on


func _apply_greenery(built: Dictionary, group: int) -> void:
	if not built.has("greenery"):
		return
	var groups: Array = built["greenery"]["groups"]
	for tile: Dictionary in groups[group]:
		var variant := int(tile["variant"])
		var gmesh: Mesh = GreenMeshes.mesh(int(tile["type"])) if variant < 0 else GreenMeshes.variant_mesh(int(tile["type"]), variant)
		var mmi := _multi(tile["mm"], gmesh, GreenMeshes.material())
		mmi.extra_cull_margin = 0.5
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = GreeneryBuilder.VIS_END
		mmi.add_to_group(&"green_mm")
		GreeneryBuilder.apply_frac(mmi.multimesh)
		mmi.visibility_range_end_margin = GreeneryBuilder.VIS_FADE
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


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
	_trunk_users += 1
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
	var chunks: Dictionary = _ground_chunks.get(size, {})
	if chunks.get(key) == self:
		chunks.erase(key)
		if chunks.is_empty():
			_ground_chunks.erase(size)
	if not _break_state.is_empty():
		var pending_body: Variant = _break_state.get("body")
		if is_instance_valid(pending_body) and not (pending_body as Node).is_inside_tree():
			(pending_body as Node).free()
		_break_state = {}
	if _water_reg:
		Terrain.unregister_water(key, get_instance_id())
		_water_reg = false
	if _sight_reg:
		Sight.unregister(key, get_instance_id())
		_sight_reg = false
	if _grass_reg:
		GrassField.unregister(key, get_instance_id())
		_grass_reg = false
	if _crowns_reg:
		TreeCrowns.unregister(get_instance_id())
		_crowns_reg = false
	if _tree_body.is_valid():
		PhysicsServer3D.free_rid(_tree_body)
		_tree_body = RID()
		_trunk_users -= 1
		if _trunk_users == 0:
			free_shared()


func surface_at_local(x: float, z: float) -> Color:
	if splat_image == null:
		return Color(0, 0, 0)
	var px := clampi(int(x), 0, splat_image.get_width() - 1)
	var pz := clampi(int(z), 0, splat_image.get_height() - 1)
	return splat_image.get_pixel(px, pz)


func paved_at(x: float, z: float) -> int:
	var side := int(size)
	if _paved.size() != side * side:
		return PavedMask.OPEN
	var col := clampi(int(x - position.x), 0, side - 1)
	return _paved[clampi(int(z - position.z), 0, side - 1) * side + col]


static func ground_height(x: float, z: float) -> float:
	if InteriorState.active:
		return InteriorState.floor_y
	return Terrain.height(x, z) + _ground_offset(x, z)


static func _ground_offset(x: float, z: float) -> float:
	var offset := 0.0
	for chunk_size: float in _ground_chunks:
		var chunks: Dictionary = _ground_chunks[chunk_size]
		var chunk: WorldChunk = chunks.get(Vector2i(floori(x / chunk_size), floori(z / chunk_size)))
		if chunk != null:
			offset = maxf(offset, chunk._surface_offset(x, z))
	return maxf(offset, RailNetwork.surface_offset(x, z))


func _surface_offset(x: float, z: float) -> float:
	var p := Vector2(x - position.x, z - position.z)
	var divisions := ChunkBuilder.GROUND_GRID_DIVISIONS
	var cells_per_metre := divisions / size
	var col := floori(p.x * cells_per_metre)
	var row := floori(p.y * cells_per_metre)
	if col < 0 or col >= divisions or row < 0 or row >= divisions:
		return 0.0
	var bucket := _ground_cells[row * divisions + col]
	var offset := 0.0
	for triangle: int in bucket:
		var candidate := _ground_offsets[triangle]
		if candidate <= offset:
			continue
		var i := triangle * 3
		var a := _ground_vertices[i]
		var ab := _ground_vertices[i + 1] - a
		var ac := _ground_vertices[i + 2] - a
		var ap := p - a
		var area := ab.cross(ac)
		if absf(area) < 1e-12:
			continue
		var u := ap.cross(ac) / area
		var v := ab.cross(ap) / area
		if u >= -1e-8 and v >= -1e-8 and u + v <= 1.0 + 1e-8:
			offset = candidate
	return offset
