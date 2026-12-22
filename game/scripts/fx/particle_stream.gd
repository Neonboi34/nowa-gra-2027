class_name ParticleStream
extends Node3D

const MAX_PER_STEP := 40
const JUMP := 8.0

var preset := ""
var emitting := false
var color := Color(0, 0, 0, 0)
var strength := 1.0
var size_scale := 1.0
var speed_scale := 1.0
var direction := Vector3.UP
var extent := Vector3.ZERO

var _last := Vector3.ZERO
var _has_last := false
var _debt: Dictionary = {}
var _light: OmniLight3D


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not emitting or not is_inside_tree() or not is_visible_in_tree():
		_has_last = false
		if _light:
			_light.visible = false
		return
	var kit := ParticleKit.kit()
	if kit == null or preset.is_empty():
		return
	var at := global_position
	var moved := at - _last if _has_last else Vector3.ZERO
	if moved.length() > JUMP:
		moved = Vector3.ZERO
	_last = at
	_has_last = true
	var def: Dictionary = ParticleKit.PRESETS[preset]
	if not kit.in_range(at, float(def.get("cull", ParticleKit.CULL))):
		if _light:
			_light.visible = false
		return
	if def.get("light", false):
		_flicker()
	_emit(kit, preset, at, moved, delta, 1.0, color)
	for extra: String in def.get("with", {}):
		_emit(kit, extra, at, moved, delta, float(def["with"][extra]), Color(0, 0, 0, 0))


func _emit(kit: ParticleKit, name_of: String, at: Vector3, moved: Vector3, delta: float, ratio: float, tint: Color) -> void:
	var def: Dictionary = ParticleKit.PRESETS[name_of]
	var pace := 1.0
	if def.has("by_speed"):
		pace = clampf((moved.length() / maxf(delta, 0.001) - 5.0) / 23.0, 0.0, 1.0)
	var rate := moved.length() * float(def.get("per_m", 0.0)) + delta * float(def.get("per_s", 0.0))
	rate *= pace
	rate *= ratio * lerpf(0.55, 1.0, clampf(strength, 0.0, 1.0))
	var before := float(_debt.get(name_of, 0.0))
	var owed := before + rate
	var n := mini(int(owed), MAX_PER_STEP)
	_debt[name_of] = owed - int(owed)
	if n <= 0:
		return
	var basis := global_basis.orthonormalized()
	var dir := basis * direction
	var carry := moved / maxf(delta, 0.001) * float(def.get("inherit", 0.0))
	var drop := clampf(at.y - InteriorState.ground(at.x, at.z), 0.0, 30.0)
	var piece := def.has("kind")
	for i in n:
		var f := clampf((i + 1.0 - before) / maxf(rate, 0.001), 0.0, 1.0)
		var jitter := basis * Vector3(randf_range(-extent.x, extent.x), randf_range(-extent.y, extent.y), randf_range(-extent.z, extent.z))
		var col := kit.color_of(name_of, tint)
		if not piece:
			col.a *= clampf(strength, 0.0, 1.0) * lerpf(0.35, 1.0, pace)
		jitter.y += float(def.get("raise", 0.0))
		kit.spawn(name_of, at - moved * (1.0 - f) + jitter, kit.velocity(name_of, dir, speed_scale) + carry, size_scale * lerpf(0.55, 1.0, pace),
				col, delta * (1.0 - f), maxf(0.0, drop + jitter.y))


func _flicker() -> void:
	if _light == null:
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.56, 0.2)
		_light.omni_range = 7.0
		_light.position = Vector3(0, 0.6, 0)
		add_child(_light)
	_light.visible = true
	_light.light_energy = (0.6 + 2.2 * Atmosphere.night) * randf_range(0.75, 1.15)
