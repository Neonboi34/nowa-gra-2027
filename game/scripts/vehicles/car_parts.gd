class_name CarParts
extends Node3D

enum { WHEEL, MIRROR, BUMPER, HEAD, TAIL }

const PART_HP := {WHEEL: 11.0, MIRROR: 3.0, BUMPER: 6.0, HEAD: 4.0, TAIL: 4.0}
const REACH := 1.6

static var _rubber: StandardMaterial3D
static var _trim: StandardMaterial3D
static var _chrome: StandardMaterial3D
static var _glass: StandardMaterial3D
static var _red_glass: StandardMaterial3D
static var _shard_mesh: BoxMesh
static var _cache: Dictionary = {}

var vehicle: Vehicle
var parts: Array = []
var missing_wheels := PackedInt32Array([0, 0, 0, 0])
var heads_left := 2
var bend := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _paint: StandardMaterial3D
var _sparks: Array = []
var extras: Array = []


func setup(v: Vehicle) -> void:
	vehicle = v
	_shared()
	var sp := VehicleModels.spec(v.model)
	var pk := "paint_" + v.body_color.to_html()
	if not _cache.has(pk):
		var pm := StandardMaterial3D.new()
		pm.albedo_color = v.body_color
		pm.roughness = 0.45
		_cache[pk] = pm
	_paint = _cache[pk]
	var hpk := v.part_hp_k
	for ax in sp["axles"]:
		var r: float = ax["r"]
		var hx: float = ax["x"]
		var pair: int = ax["pair"]
		var wk := "wheel_%.2f_%.2f" % [r, float(ax["w"]) * (2.2 if ax["dual"] else 1.0)]
		if not _cache.has(wk):
			var wm := CylinderMesh.new()
			wm.top_radius = r
			wm.bottom_radius = r
			wm.height = float(ax["w"]) * (2.2 if ax["dual"] else 1.0)
			wm.radial_segments = 10
			wm.rings = 1
			_cache[wk] = wm
		var wheel: Mesh = _cache[wk]
		var sides: Array = [0.0] if hx == 0.0 else [-1.0, 1.0]
		for si in sides.size():
			var sx: float = sides[si]
			var mi := _mesh(wheel, _rubber, Vector3(sx * hx, r, ax["z"]))
			mi.rotation = Vector3(0, 0, PI * 0.5)
			if pair < 0:
				extras.append(mi)
				continue
			parts.append({"kind": WHEEL, "node": mi, "pos": mi.position, "hp": PART_HP[WHEEL] * hpk, "index": pair * 2 + si, "lie": r * 0.35, "single": hx == 0.0})
	var bs: Dictionary = sp["bumpers"]
	if bs["style"] != "none":
		var bk := "bumper_%.2f" % float(bs["w"])
		if not _cache.has(bk):
			var bm := BoxMesh.new()
			bm.size = Vector3(float(bs["w"]), 0.2, 0.2)
			_cache[bk] = bm
		var bumper: Mesh = _cache[bk]
		for bz in bs["z"]:
			var mi := _mesh(bumper, _chrome if bs["style"] == "chrome" else _trim, Vector3(0, bs["y"], bz))
			parts.append({"kind": BUMPER, "node": mi, "pos": mi.position, "hp": PART_HP[BUMPER] * hpk, "lie": 0.1})
	if not sp["mirrors"].is_empty():
		if not _cache.has("mirror"):
			var mm := BoxMesh.new()
			mm.size = Vector3(0.16, 0.09, 0.13)
			_cache["mirror"] = mm
		var mirror: Mesh = _cache["mirror"]
		for mp in sp["mirrors"]:
			var mi := _mesh(mirror, _paint, Vector3(mp[0], mp[1], mp[2]))
			parts.append({"kind": MIRROR, "node": mi, "pos": mi.position, "hp": PART_HP[MIRROR] * hpk, "lie": 0.05})
	for h in v.lamp_heads():
		parts.append({"kind": HEAD, "node": h, "pos": h.position, "hp": PART_HP[HEAD] * hpk, "lie": 0.03})
	for t in v.lamp_tails():
		parts.append({"kind": TAIL, "node": t, "pos": t.position, "hp": PART_HP[TAIL] * hpk, "lie": 0.03})
	heads_left = v.lamp_heads().size()


static func _shared() -> void:
	if _rubber:
		return
	_rubber = StandardMaterial3D.new()
	_rubber.albedo_color = Color(0.07, 0.07, 0.08)
	_rubber.roughness = 0.9
	_trim = StandardMaterial3D.new()
	_trim.albedo_color = Color(0.17, 0.17, 0.18)
	_trim.roughness = 0.7
	_chrome = StandardMaterial3D.new()
	_chrome.albedo_color = Color(0.75, 0.75, 0.78)
	_chrome.metallic = 0.6
	_chrome.roughness = 0.3
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.85, 0.9, 0.95)
	_glass.roughness = 0.1
	_red_glass = StandardMaterial3D.new()
	_red_glass.albedo_color = Color(0.7, 0.08, 0.06)
	_red_glass.roughness = 0.2
	_shard_mesh = BoxMesh.new()
	_shard_mesh.size = Vector3(0.09, 0.015, 0.07)


func _mesh(m: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func steer_wheels(angle: float) -> void:
	for p in parts:
		if p["kind"] == WHEEL and int(p["index"]) < 2 and p.has("node"):
			var n := p["node"] as Node3D
			n.rotation = Vector3(0, -angle + bend[int(p["index"])], n.rotation.z)


func bend_wheel(i: int, amount: float) -> void:
	if missing_wheels[i] == 1:
		return
	bend[i] = clampf(bend[i] + amount, -0.4, 0.4)
	for p in parts:
		if p["kind"] == WHEEL and int(p["index"]) == i and p.has("node"):
			var n := p["node"] as Node3D
			n.rotation = Vector3(0, n.rotation.y if i < 2 else bend[i], PI * 0.5 + absf(bend[i]) * 0.6 * (-1.0 if i % 2 == 0 else 1.0))


func axle_toe(front: bool) -> float:
	var a := 0 if front else 2
	return (bend[a] + bend[a + 1]) * 0.5


func axle_bend(front: bool) -> float:
	var a := 0 if front else 2
	return absf(bend[a]) + absf(bend[a + 1])


func detach(p: Dictionary, dv: float) -> void:
	if p.has("node"):
		_detach(p, dv)


func rebuild() -> void:
	for p in parts:
		if p.has("node") and p["kind"] != HEAD and p["kind"] != TAIL:
			(p["node"] as Node).queue_free()
	for fx in _sparks:
		(fx as Node).queue_free()
	_sparks.clear()
	for e in extras:
		(e as Node).queue_free()
	extras.clear()
	parts.clear()
	missing_wheels.fill(0)
	bend.fill(0.0)
	setup(vehicle)


func hit(local: Vector3, dv: float, keep_wheels := false) -> void:
	if dv < 1.2:
		return
	var lost := []
	for p in parts:
		if not p.has("node") or (keep_wheels and p["kind"] == WHEEL):
			continue
		var pp: Vector3 = p["pos"]
		var d := Vector2(pp.x - local.x, pp.z - local.z).length()
		if d > REACH:
			continue
		p["hp"] = float(p["hp"]) - dv * (1.0 - d / REACH)
		if float(p["hp"]) <= 0.0:
			lost.append(p)
	for p in lost:
		_detach(p, dv)


func hit_from(world_from: Vector3, amount: float) -> void:
	var local := vehicle.to_local(world_from)
	local.y = 0.0
	if local.length() < 0.01:
		return
	var k := minf((vehicle.width * 0.5) / maxf(absf(local.x), 0.01), (vehicle.length * 0.5) / maxf(absf(local.z), 0.01))
	hit(local * k, amount)


func blow_off() -> void:
	var lost := []
	for p in parts:
		if p.has("node") and (p["kind"] != WHEEL or randf() < 0.3):
			lost.append(p)
	for p in lost:
		_detach(p, 9.0)


func _detach(p: Dictionary, dv: float) -> void:
	var node: Node3D = p["node"]
	p.erase("node")
	var kind: int = p["kind"]
	var world := vehicle.get_tree().current_scene if vehicle.is_inside_tree() else null
	var out := Vector3(p["pos"].x, 0, p["pos"].z).normalized()
	var push := vehicle.global_transform.basis * out * randf_range(1.5, 3.0 + dv * 0.3)
	var v0 := vehicle.linear_velocity * 0.7 + push + Vector3(0, randf_range(1.5, 3.5), 0)
	match kind:
		HEAD, TAIL:
			var mat := _glass if kind == HEAD else _red_glass
			for i in 4:
				var jitter := Vector3(randf_range(-1, 1), randf_range(0, 1.5), randf_range(-1, 1))
				Debris.spawn(world, _shard_mesh, mat, node.global_transform.orthonormalized(), v0 * 0.6 + jitter, 0.03)
			vehicle.lamp_broken(node as MeshInstance3D, kind == HEAD)
			if kind == HEAD:
				heads_left -= 1
		_:
			var mi := node as MeshInstance3D
			Debris.spawn(world, mi.mesh, mi.material_override, node.global_transform, v0, float(p["lie"]))
			node.queue_free()
			if kind == WHEEL:
				var wi := int(p["index"])
				missing_wheels[wi] = 1
				bend[wi] = 0.0
				if p.get("single", false):
					missing_wheels[wi + 1] = 1
					bend[wi + 1] = 0.0
				_add_sparks(p["pos"])
	vehicle.impact.emit(1.2)


func _add_sparks(pos: Vector3) -> void:
	var fx := CPUParticles3D.new()
	fx.amount = 10
	fx.lifetime = 0.22
	fx.explosiveness = 0.15
	fx.local_coords = false
	fx.direction = Vector3(0, 0.25, 1)
	fx.spread = 28.0
	fx.flatness = 0.6
	fx.initial_velocity_min = 3.0
	fx.initial_velocity_max = 6.5
	fx.gravity = Vector3(0, -14.0, 0)
	fx.scale_amount_min = 0.03
	fx.scale_amount_max = 0.06
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 0.85, 1.0))
	ramp.set_color(1, Color(1.0, 0.7, 0.25, 0.0))
	fx.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(1.0, 1.0, 1.0)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	fx.mesh = q
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.position = Vector3(pos.x, 0.08, pos.z)
	fx.emitting = false
	add_child(fx)
	_sparks.append(fx)


func update_sparks(speed: float) -> void:
	for fx in _sparks:
		(fx as CPUParticles3D).emitting = speed > 3.0


func axle_missing(front: bool) -> int:
	return missing_wheels[0] + missing_wheels[1] if front else missing_wheels[2] + missing_wheels[3]
