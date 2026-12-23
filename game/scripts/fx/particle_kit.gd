class_name ParticleKit
extends Node3D

enum { SPRITE, CHIP, SHARD, ROCK, SPLINTER }

const SPRITE_CAP := 2000
const PIECE_CAP := 192
const CULL := 75.0
const BURST_MAX := 64
const TILE := 64

const PRESETS := {
	"tyre_smoke": {"tile": [0, 4], "size": [0.6, 2.4], "life": 1.3, "lift": 0.5, "drag": 1.8, "wind": 0.7, "col": Color(0.86, 0.87, 0.9, 0.62), "speed": [0.3, 1.1], "spread": 75.0, "spin": 0.6, "fade_in": 0.08, "inherit": 0.18, "per_m": 3.0, "per_s": 22.0, "count": 8},
	"dry_dust": {"tile": [4, 2], "size": [0.55, 2.3], "life": 1.1, "lift": -0.2, "drag": 2.0, "wind": 0.8, "col": Color(0.7, 0.59, 0.4, 0.68), "speed": [0.5, 2.0], "spread": 55.0, "spin": 0.5, "fade_in": 0.06, "inherit": 0.22, "per_m": 2.4, "per_s": 6.0, "count": 10, "raise": 0.35},
	"gravel": {"kind": ROCK, "size": [0.045], "life": 2.2, "lift": -9.8, "bounce": 0.3, "col": Color(0.46, 0.41, 0.34, 1.0), "speed": [1.5, 4.0], "spread": 40.0, "spin": 14.0, "inherit": 0.25, "per_m": 0.9, "per_s": 6.0, "count": 10},
	"mud_clods": {"kind": ROCK, "size": [0.25], "life": 2.6, "lift": -9.8, "bounce": 0.12, "col": Color(0.46, 0.33, 0.19, 1.0), "speed": [2.0, 4.5], "spread": 35.0, "spin": 9.0, "inherit": 0.2, "per_m": 0.9, "per_s": 8.0, "count": 10, "with": {"grass_blades": 1.0, "turf_puff": 1.0}},
	"grass_blades": {"kind": SPLINTER, "size": [0.36], "life": 2.0, "lift": -7.0, "bounce": 0.0, "col": Color(0.36, 0.5, 0.18, 1.0), "speed": [1.8, 4.5], "spread": 45.0, "spin": 11.0, "inherit": 0.2, "per_m": 1.2, "per_s": 8.0, "count": 8},
	"turf_puff": {"tile": [4, 2], "size": [0.9, 2.8], "life": 1.0, "lift": 0.25, "drag": 2.2, "wind": 0.6, "col": Color(0.55, 0.39, 0.2, 0.95), "speed": [0.6, 2.0], "spread": 55.0, "spin": 0.5, "fade_in": 0.08, "inherit": 0.18, "per_m": 2.6, "per_s": 5.0, "count": 8, "raise": 0.65},
	"wet_spray": {"tile": [7, 1], "size": [0.19, 0.24], "life": 0.75, "lift": -7.0, "drag": 0.8, "wind": 0.3, "stretch": 0.055, "col": Color(0.86, 0.92, 1.0, 0.45), "speed": [2.5, 5.5], "spread": 28.0, "inherit": 0.3, "per_m": 4.5, "per_s": 10.0, "count": 14, "with": {"road_mist": 1.0}},
	"spray_mist": {"tile": [4, 2], "size": [0.3, 1.4], "life": 0.75, "lift": -0.3, "drag": 2.4, "wind": 0.6, "col": Color(0.76, 0.82, 0.9, 0.3), "speed": [0.4, 1.6], "spread": 50.0, "spin": 0.7, "fade_in": 0.1, "inherit": 0.22, "per_m": 1.9, "per_s": 6.0, "count": 8},
	"road_mist": {"tile": [4, 2], "size": [1.1, 3.1], "life": 1.15, "lift": 0.45, "drag": 1.6, "wind": 0.6, "col": Color(0.74, 0.79, 0.86, 0.44), "speed": [0.4, 1.4], "spread": 55.0, "spin": 0.5, "fade_in": 0.12, "inherit": 0.16, "per_m": 1.5, "count": 8, "by_speed": true, "raise": 0.4},
	"exhaust": {"tile": [0, 4], "size": [0.12, 0.75], "life": 0.95, "lift": 0.6, "drag": 2.0, "wind": 0.9, "col": Color(0.74, 0.74, 0.77, 0.34), "speed": [0.7, 1.5], "spread": 16.0, "spin": 0.8, "fade_in": 0.08, "inherit": 0.35, "per_m": 0.7, "per_s": 16.0, "count": 6},
	"engine_smoke": {"tile": [0, 4], "size": [0.7, 2.8], "life": 2.1, "lift": 1.3, "drag": 0.9, "wind": 0.8, "col": Color(0.55, 0.55, 0.55, 0.5), "speed": [0.8, 1.8], "spread": 24.0, "spin": 0.45, "fade_in": 0.1, "inherit": 0.3, "per_m": 0.8, "per_s": 18.0, "count": 8},
	"fire": {"tile": [8, 2], "size": [0.85, 0.3], "life": 0.6, "lift": 2.6, "drag": 1.6, "wind": 0.35, "col": Color(1.0, 0.78, 0.28, 0.95), "end": Color(0.85, 0.18, 0.04, 1.0), "emit": 0.9, "speed": [0.4, 1.6], "spread": 30.0, "inherit": 0.5, "per_m": 0.8, "per_s": 34.0, "count": 12, "light": true, "with": {"embers": 0.25, "fire_smoke": 0.25}},
	"embers": {"tile": [10, 1], "size": [0.025, 0.015], "life": 0.9, "lift": 1.5, "drag": 1.0, "wind": 0.8, "stretch": 0.04, "col": Color(1.0, 0.72, 0.25, 1.0), "emit": 1.0, "speed": [1.0, 2.8], "spread": 40.0, "inherit": 0.3, "per_s": 8.0, "count": 8},
	"fire_smoke": {"tile": [0, 4], "size": [0.6, 2.6], "life": 2.4, "lift": 1.6, "drag": 0.9, "wind": 0.9, "col": Color(0.13, 0.12, 0.11, 0.55), "speed": [1.2, 2.2], "spread": 20.0, "spin": 0.4, "fade_in": 0.2, "inherit": 0.3, "per_s": 9.0, "count": 8},
	"explosion": {"parts": {"flash": 1.0, "fireball": 1.0, "black_smoke": 1.0, "blast_sparks": 1.0, "debris": 1.0, "crash_dust": 0.5}},
	"flash": {"tile": [11, 1], "size": [3.2, 6.5], "life": 0.13, "col": Color(1.0, 0.92, 0.65, 0.95), "emit": 1.0, "speed": [0.0, 0.0], "spread": 0.0, "count": 2, "cull": 120.0},
	"fireball": {"tile": [8, 2], "size": [1.2, 3.0], "life": 0.75, "lift": 2.0, "drag": 4.0, "col": Color(1.0, 0.82, 0.35, 1.0), "end": Color(0.42, 0.1, 0.04, 1.0), "emit": 0.85, "speed": [2.0, 9.0], "spread": 180.0, "spin": 0.8, "count": 26, "cull": 120.0},
	"black_smoke": {"tile": [0, 4], "size": [1.0, 4.2], "life": 3.0, "lift": 1.5, "drag": 1.4, "wind": 0.9, "col": Color(0.035, 0.032, 0.03, 0.9), "end": Color(0.27, 0.26, 0.26, 1.0), "speed": [1.0, 4.5], "spread": 75.0, "spin": 0.35, "fade_in": 0.12, "count": 20, "cull": 120.0},
	"blast_sparks": {"tile": [10, 1], "size": [0.06, 0.03], "life": 0.8, "lift": -10.0, "drag": 1.0, "stretch": 0.06, "col": Color(1.0, 0.82, 0.4, 1.0), "emit": 1.0, "speed": [6.0, 15.0], "spread": 85.0, "count": 34, "cull": 120.0},
	"debris": {"kind": ROCK, "size": [0.11], "life": 4.5, "lift": -9.8, "bounce": 0.3, "col": Color(0.1, 0.09, 0.08, 1.0), "speed": [4.0, 10.0], "spread": 70.0, "spin": 12.0, "count": 22},
	"metal_sparks": {"tile": [10, 1], "size": [0.07, 0.04], "life": 0.55, "lift": -11.0, "drag": 1.5, "stretch": 0.07, "col": Color(1.0, 0.84, 0.45, 1.0), "emit": 1.0, "speed": [3.0, 9.0], "spread": 55.0, "count": 22},
	"drag_sparks": {"tile": [10, 1], "size": [0.035, 0.02], "life": 0.3, "lift": -12.0, "drag": 1.0, "stretch": 0.05, "col": Color(1.0, 0.86, 0.5, 1.0), "emit": 1.0, "speed": [3.0, 6.5], "spread": 28.0, "inherit": 0.1, "per_m": 1.5, "per_s": 26.0, "count": 8},
	"glass_shards": {"kind": SHARD, "size": [0.17], "life": 9.0, "lift": -9.8, "bounce": 0.28, "col": Color(0.72, 0.88, 0.95, 1.0), "emit": 0.8, "speed": [2.0, 6.0], "spread": 65.0, "spin": 13.0, "count": 22},
	"paint_chips": {"kind": CHIP, "size": [0.22], "life": 9.0, "lift": -8.0, "bounce": 0.2, "col": Color(0.5, 0.5, 0.52, 1.0), "speed": [2.0, 6.0], "spread": 65.0, "spin": 11.0, "count": 16},
	"crash_bits": {"kind": CHIP, "size": [0.27], "life": 9.0, "lift": -9.8, "bounce": 0.25, "col": Color(0.09, 0.09, 0.1, 1.0), "speed": [2.0, 6.5], "spread": 75.0, "spin": 10.0, "count": 12},
	"wood_splinters": {"kind": SPLINTER, "size": [0.46], "life": 4.0, "lift": -9.8, "bounce": 0.25, "col": Color(0.55, 0.39, 0.21, 1.0), "speed": [2.0, 5.5], "spread": 60.0, "spin": 10.0, "count": 18},
	"masonry": {"tile": [4, 2], "size": [0.25, 1.2], "life": 0.95, "lift": -0.7, "drag": 2.8, "wind": 0.5, "col": Color(0.78, 0.74, 0.66, 0.75), "speed": [1.0, 4.0], "spread": 50.0, "spin": 0.5, "count": 9, "with": {"masonry_bits": 0.7}},
	"masonry_bits": {"kind": ROCK, "size": [0.04], "life": 2.4, "lift": -9.8, "bounce": 0.3, "col": Color(0.66, 0.62, 0.56, 1.0), "speed": [1.5, 4.5], "spread": 55.0, "spin": 14.0, "count": 8},
	"crash_dust": {"tile": [4, 2], "size": [0.7, 2.8], "life": 1.8, "lift": 0.1, "drag": 2.6, "wind": 0.6, "col": Color(0.66, 0.6, 0.5, 0.8), "speed": [1.0, 3.5], "spread": 85.0, "spin": 0.4, "count": 14},
	"crash_cloud": {"tile": [4, 2], "size": [1.3, 3.8], "life": 2.3, "lift": 0.5, "drag": 2.0, "wind": 0.6, "col": Color(0.66, 0.6, 0.5, 0.78), "speed": [1.5, 6.0], "spread": 95.0, "spin": 0.35, "fade_in": 0.05, "count": 14},
	"gun_smoke": {"tile": [0, 4], "size": [0.25, 1.15], "life": 1.4, "lift": 0.45, "drag": 4.0, "wind": 0.6, "col": Color(0.74, 0.72, 0.69, 0.45), "speed": [1.0, 7.0], "spread": 18.0, "spin": 0.5, "count": 12},
	"barrel_smoke": {"tile": [0, 4], "size": [0.07, 0.34], "life": 0.9, "lift": 0.8, "drag": 2.0, "wind": 0.5, "col": Color(0.77, 0.77, 0.76, 0.32), "speed": [0.3, 0.7], "spread": 14.0, "spin": 0.8, "per_s": 18.0, "count": 4},
	"blood": {"tile": [12, 1], "size": [0.2, 0.15], "life": 0.55, "lift": -9.0, "drag": 0.6, "col": Color(0.55, 0.04, 0.03, 0.95), "speed": [0.8, 2.8], "spread": 70.0, "spin": 1.0, "count": 14, "with": {"blood_mist": 0.35}},
	"blood_mist": {"tile": [6, 1], "size": [0.4, 1.0], "life": 0.45, "drag": 3.0, "col": Color(0.5, 0.04, 0.03, 0.75), "speed": [0.3, 1.0], "spread": 80.0, "count": 3},
	"leaves": {"kind": CHIP, "size": [0.24], "life": 4.0, "lift": -2.4, "bounce": 0.0, "col": Color(0.33, 0.46, 0.16, 1.0), "speed": [1.0, 3.5], "spread": 80.0, "spin": 6.0, "count": 24},
	"water": {"tile": [7, 1], "size": [0.06, 0.08], "life": 0.8, "lift": -9.0, "drag": 0.5, "stretch": 0.05, "col": Color(0.84, 0.91, 1.0, 0.7), "speed": [1.8, 4.5], "spread": 40.0, "count": 16, "with": {"spray_mist": 0.4}},
}

static var _inst: ParticleKit
static var _ids: Dictionary = {}
static var _list: Array[Dictionary] = []
static var _atlas: ImageTexture

var spawned := 0
var last_positions := PackedVector3Array()
var record := false

var _mm: Array[MultiMesh] = []
var _mmi: Array[MultiMeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _next := PackedInt32Array()
var _until: Array[PackedFloat32Array] = []
var _last_until := PackedFloat32Array()
var _now := 1.0
var _rng := RandomNumberGenerator.new()


static func kit() -> ParticleKit:
	if is_instance_valid(_inst):
		return _inst
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_inst = ParticleKit.new()
	_inst.name = "ParticleKit"
	_inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_inst._build()
	if tree.root.is_node_ready():
		tree.root.add_child(_inst)
	else:
		tree.root.add_child.call_deferred(_inst)
	return _inst


static func has_preset(preset: String) -> bool:
	return PRESETS.has(preset)


static func burst(preset: String, pos: Vector3, dir := Vector3.UP, strength := 1.0, tint := Color(0, 0, 0, 0), inherit := Vector3.ZERO) -> int:
	var k := kit()
	if k == null or not PRESETS.has(preset) or not k.in_range(pos, float(PRESETS[preset].get("cull", CULL))):
		return 0
	return k._burst(preset, pos, dir, strength, tint, inherit)


static func stream(preset: String, parent: Node) -> ParticleStream:
	var s := ParticleStream.new()
	s.preset = preset
	parent.add_child(s)
	return s


static func warm_up() -> void:
	var k := kit()
	if k == null:
		return
	var at := Vehicle.focus
	for preset: String in ["gun_smoke", "paint_chips", "glass_shards", "gravel", "wood_splinters"]:
		k.spawn(preset, at, Vector3.UP, 0.01, Color(0.5, 0.5, 0.5, 0.01), 0.0, 1.0)


func in_range(pos: Vector3, limit: float) -> bool:
	var f := Vehicle.focus
	return Vector2(pos.x - f.x, pos.z - f.z).length_squared() <= limit * limit


func capacity() -> int:
	var n := 0
	for mm in _mm:
		n += mm.instance_count
	return n


func alive() -> int:
	var n := 0
	for group in _until:
		for t in group:
			if t > _now:
				n += 1
	return n


func clear() -> void:
	for g in _mm.size():
		for i in _mm[g].instance_count:
			_mm[g].set_instance_custom_data(i, Color(0, 0, 0, -10000.0))
		_until[g].fill(0.0)
		_last_until[g] = 0.0
		_next[g] = 0
	spawned = 0
	last_positions.clear()


func spawn(preset: String, pos: Vector3, vel: Vector3, size: float, col: Color, age := 0.0, drop := -1.0) -> void:
	var p: Dictionary = PRESETS[preset]
	var g := int(p.get("kind", SPRITE))
	var i := _next[g]
	_next[g] = (i + 1) % _mm[g].instance_count
	if drop < 0.0:
		drop = clampf(pos.y - InteriorState.ground(pos.x, pos.z), 0.0, 30.0)
	var basis := Basis.from_scale(Vector3(float(_ids[preset]) + 1.0, maxf(size, 0.01), drop + 1.0))
	var mm := _mm[g]
	mm.set_instance_transform(i, Transform3D(basis, pos))
	mm.set_instance_color(i, col)
	mm.set_instance_custom_data(i, Color(vel.x, vel.y, vel.z, _now - age))
	var until := _now - age + float(p["life"]) * 1.25
	_until[g][i] = until
	_last_until[g] = maxf(_last_until[g], until)
	_mmi[g].visible = true
	spawned += 1
	if record:
		last_positions.append(pos)


func velocity(preset: String, dir: Vector3, speed_scale: float) -> Vector3:
	var p: Dictionary = PRESETS[preset]
	var d := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
	var cone := deg_to_rad(float(p.get("spread", 30.0)))
	var z := lerpf(1.0, cos(cone), _rng.randf())
	var around := _rng.randf() * TAU
	var side := d.cross(Vector3.RIGHT if absf(d.x) < 0.9 else Vector3.BACK).normalized()
	var other := d.cross(side)
	var r := sqrt(maxf(0.0, 1.0 - z * z))
	var out := d * z + side * cos(around) * r + other * sin(around) * r
	var speed: Array = p.get("speed", [0.0, 0.0])
	return out * _rng.randf_range(speed[0], speed[1]) * speed_scale


func color_of(preset: String, tint: Color) -> Color:
	var base: Color = PRESETS[preset]["col"]
	if tint.a > 0.0:
		base = Color(tint.r, tint.g, tint.b, base.a * tint.a)
	var shade := _rng.randf_range(0.86, 1.1)
	return Color(base.r * shade, base.g * shade, base.b * shade, base.a)


func _burst(preset: String, pos: Vector3, dir: Vector3, strength: float, tint: Color, inherit: Vector3) -> int:
	var p: Dictionary = PRESETS[preset]
	if p.has("parts"):
		var total := 0
		for part: String in p["parts"]:
			total += _burst(part, pos, dir, strength * float(p["parts"][part]), tint if part == "paint_chips" else Color(0, 0, 0, 0), inherit)
		return total
	var k := clampf(strength, 0.2, 2.5)
	var n := clampi(roundi(float(p.get("count", 8)) * k), 1, BURST_MAX)
	var scale := sqrt(k)
	var drop := clampf(pos.y - InteriorState.ground(pos.x, pos.z), 0.0, 30.0)
	for j in n:
		var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.08 * scale
		spawn(preset, pos + jitter, velocity(preset, dir, scale) + inherit, scale, color_of(preset, tint), 0.0, drop + jitter.y if drop + jitter.y > 0.0 else 0.0)
	for extra: String in p.get("with", {}):
		n += _burst(extra, pos, dir, strength * float(p["with"][extra]), Color(0, 0, 0, 0), inherit)
	return n


func _build() -> void:
	if _list.is_empty():
		for key: String in PRESETS:
			_ids[key] = _list.size()
			_list.append(PRESETS[key])
	_rng.randomize()
	var motion := PackedVector4Array()
	var shape := PackedVector4Array()
	var look := PackedVector4Array()
	var end := PackedVector4Array()
	for p in _list:
		var size: Array = p.get("size", [0.1])
		var tile: Array = p.get("tile", [0, 1])
		var piece := p.has("kind")
		motion.append(Vector4(p.get("lift", 0.0), p.get("drag", 0.1), p.get("wind", 0.0), p.get("bounce", 0.0) if piece else p.get("stretch", 0.0)))
		shape.append(Vector4(size[0], size[size.size() - 1], tile[0], tile[1]))
		look.append(Vector4(p.get("emit", 0.0), p.get("fade_in", 0.0), p.get("spin", 0.0), p.get("life", 1.0)))
		var c: Color = p.get("end", Color(0, 0, 0, 0))
		end.append(Vector4(c.r, c.g, c.b, c.a))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var meshes: Array[Mesh] = [quad, _chip_mesh(), _shard_mesh(), _rock_mesh(), _splinter_mesh()]
	for g in meshes.size():
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/fx_sprite.gdshader" if g == SPRITE else "res://shaders/fx_piece.gdshader")
		mat.set_shader_parameter("motion", motion)
		mat.set_shader_parameter("shape", shape)
		mat.set_shader_parameter("look", look)
		if g == SPRITE:
			mat.set_shader_parameter("end_col", end)
			mat.set_shader_parameter("atlas", atlas())
			mat.render_priority = 1
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = meshes[g]
		mm.instance_count = SPRITE_CAP if g == SPRITE else PIECE_CAP
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-1.0e5, -500.0, -1.0e5), Vector3(2.0e5, 2000.0, 2.0e5))
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visible = false
		add_child(mmi)
		_mm.append(mm)
		_mmi.append(mmi)
		_mats.append(mat)
		var until := PackedFloat32Array()
		until.resize(mm.instance_count)
		_until.append(until)
		_next.append(0)
		_last_until.append(0.0)
	clear()


func _process(delta: float) -> void:
	_now += delta
	var w := WindField.dir() * WindField.speed()
	var light := 1.0 - 0.7 * Atmosphere.night
	for g in _mats.size():
		if not _mmi[g].visible:
			continue
		_mats[g].set_shader_parameter("now", _now)
		if g == SPRITE:
			_mats[g].set_shader_parameter("wind", Vector3(w.x, 0.0, w.y) * 0.5)
			_mats[g].set_shader_parameter("ambient", Vector3(0.42, 0.45, 0.52) * light)
		if _now > _last_until[g]:
			_mmi[g].visible = false


static func atlas() -> Texture2D:
	if _atlas:
		return _atlas
	var img := Image.create_empty(TILE * 4, TILE * 4, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.075
	noise.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for tile in 16:
		var blobs: Array[Vector3] = []
		if tile < 6:
			for i in 7:
				var r := rng.randf_range(0.2, 0.42)
				var at := Vector2.from_angle(TAU * i / 6.0 + rng.randf()) * rng.randf_range(0.2, 0.5) * (0.0 if i == 6 else 1.0)
				blobs.append(Vector3(at.x, at.y, r + (0.14 if i == 6 else 0.0)))
		elif tile == 6:
			for i in 46:
				var at := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 0.82
				blobs.append(Vector3(at.x, at.y, rng.randf_range(0.04, 0.13)))
		elif tile == 12:
			blobs.append(Vector3(0, 0, 0.46))
			for i in 6:
				var at := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.5, 0.75)
				blobs.append(Vector3(at.x, at.y, rng.randf_range(0.07, 0.16)))
		var ox := (tile % 4) * TILE
		var oy := (tile / 4) * TILE
		for y in TILE:
			for x in TILE:
				var q := Vector2((x + 0.5) / TILE * 2.0 - 1.0, (y + 0.5) / TILE * 2.0 - 1.0)
				var n := noise.get_noise_2d(x + tile * 131.0, y + tile * 57.0)
				img.set_pixel(ox + x, oy + y, _texel(tile, q, n, blobs))
	img.generate_mipmaps()
	_atlas = ImageTexture.create_from_image(img)
	return _atlas


static func _texel(tile: int, q: Vector2, n: float, blobs: Array[Vector3]) -> Color:
	var a := 0.0
	var tone := clampf(0.5 - q.y * 0.45 + n * 0.55, 0.0, 1.0)
	var ink := 0.0
	var r := q.length()
	if tile < 6:
		var d := -1.0
		for b in blobs:
			d = maxf(d, b.z - q.distance_to(Vector2(b.x, b.y)))
		d += n * 0.16
		a = smoothstep(0.0, 0.17, d)
		ink = (1.0 - smoothstep(0.03, 0.14, d)) * a
		a *= 0.82 + 0.3 * n
		if tile >= 4:
			a *= clampf(0.75 + n * 1.3, 0.1, 1.0)
	elif tile == 6 or tile == 12:
		var d := -1.0
		for b in blobs:
			d = maxf(d, b.z - q.distance_to(Vector2(b.x, b.y)))
		a = smoothstep(-0.02, 0.05, d + n * 0.05)
		if tile == 6:
			a = maxf(a * 0.9, clampf(1.0 - r, 0.0, 1.0) * clampf(0.45 + n, 0.0, 1.0) * 0.6)
	elif tile == 7:
		var w := 0.55 * clampf((1.0 - q.y) * 0.5, 0.05, 1.0) if q.y < 0.55 else 0.55 * sqrt(maxf(0.0, 1.0 - pow((q.y - 0.55) / 0.4, 2.0))) * 0.45
		a = (1.0 - smoothstep(w * 0.45, w + 0.05, absf(q.x))) * (1.0 - smoothstep(0.8, 0.97, absf(q.y))) * smoothstep(-0.95, 0.1, q.y)
		tone = 0.75
	elif tile == 8 or tile == 9:
		var lift := clampf((q.y + 0.9) / 1.5, 0.0, 1.0)
		var w := 0.72 * pow(lift, 0.8) if q.y < 0.35 else 0.62 * sqrt(maxf(0.0, 1.0 - pow((q.y - 0.35) / 0.55, 2.0)))
		var bend := sin(q.y * 4.0 + tile) * 0.14 * (1.0 - lift)
		var d := w - absf(q.x - bend) + n * 0.3 * (1.3 - lift)
		a = smoothstep(0.0, 0.14, d)
		tone = clampf(q.y * 0.7 + 0.55 + d * 0.5, 0.0, 1.0)
	elif tile == 10:
		a = (1.0 - smoothstep(0.1, 0.34, absf(q.x))) * (1.0 - smoothstep(0.35, 0.95, absf(q.y)))
		tone = 1.0
	elif tile == 11:
		var ang := atan2(q.y, q.x)
		var reach := 0.42 + 0.5 * pow(absf(cos(ang * 3.5 + 0.4)), 6.0) + n * 0.12
		a = maxf(1.0 - smoothstep(reach * 0.6, reach, r), (1.0 - smoothstep(0.1, 0.5, r)))
		tone = 1.0
	elif tile == 13:
		a = pow(clampf(1.0 - r, 0.0, 1.0), 1.6)
	elif tile == 14:
		a = 1.0 - smoothstep(0.0, 0.08, absf(q.x) * 1.8 + q.y * q.y - 0.75)
	else:
		a = 1.0 - smoothstep(0.5, 0.62, r + n * 0.5)
	return Color(tone, ink, 0.0, clampf(a, 0.0, 1.0))


static func _solid(points: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, points.size(), 3):
		var n := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		for j in 3:
			st.set_normal(n)
			st.add_vertex(points[i + j])
	return st.commit()


static func _chip_mesh() -> ArrayMesh:
	var ring: Array[Vector3] = [Vector3(-0.5, 0, -0.18), Vector3(-0.08, 0, -0.45), Vector3(0.48, 0, -0.14), Vector3(0.27, 0, 0.38), Vector3(-0.3, 0, 0.3)]
	var points := PackedVector3Array()
	for i in ring.size():
		points.append_array([Vector3(0, 0.07, 0), ring[(i + 1) % ring.size()], ring[i]])
	return _solid(points)


static func _shard_mesh() -> ArrayMesh:
	return _solid(PackedVector3Array([Vector3(-0.55, 0, -0.08), Vector3(0.5, 0, -0.26), Vector3(-0.12, 0.02, 0.42)]))


static func _rock_mesh() -> ArrayMesh:
	var v: Array[Vector3] = [Vector3(0.55, 0, 0.05), Vector3(-0.45, 0.05, -0.05), Vector3(0.05, 0.4, 0), Vector3(-0.05, -0.35, 0.05), Vector3(0.02, 0.04, 0.46), Vector3(0, -0.02, -0.5)]
	var points := PackedVector3Array()
	for f: Array in [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]]:
		points.append_array([v[f[0]], v[f[1]], v[f[2]]])
	return _solid(points)


static func _splinter_mesh() -> ArrayMesh:
	var a := Vector3(-0.55, 0, 0)
	var b := Vector3(0.55, 0.02, 0.01)
	var c := Vector3(-0.1, 0.02, 0.09)
	var d := Vector3(0.05, 0.02, -0.07)
	var e := Vector3(0, 0.1, 0.01)
	return _solid(PackedVector3Array([a, e, c, c, e, b, b, e, d, d, e, a, a, c, b, a, b, d]))
