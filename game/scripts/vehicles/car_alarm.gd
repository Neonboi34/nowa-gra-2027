class_name CarAlarm
extends Node

const DURATION := 15.0
const RANGE := 110.0
const MAX_AUDIBLE := 2

static var _active: Array[CarAlarm] = []

var vehicle: Vehicle
var entry_chance := 0.4
var untouched := true
var spent := false
var _t := 0.0
var _hp := 0.0
var _blink := -1
var _snd: AudioStreamPlayer
var _dist := 0.0


func setup(v: Vehicle) -> void:
	vehicle = v
	name = "Alarm"
	_hp = v.hp
	v.impact.connect(_on_impact)
	v.add_child(self)


func active() -> bool:
	return _t > 0.0


func _on_impact(dv: float) -> void:
	if dv > 0.9 and vehicle.driver == null:
		trigger()


func on_entry() -> bool:
	if untouched and not spent and _t <= 0.0 and randf() < entry_chance:
		trigger()
		return true
	return false


func trigger() -> void:
	if vehicle == null or vehicle.wrecked or not untouched or spent or _t > 0.0:
		return
	if _snd == null:
		_snd = AudioStreamPlayer.new()
		_snd.stream = Sfx.stream("alarm")
		add_child(_snd)
	_snd.volume_db = -80.0
	_snd.play()
	_t = DURATION
	_active.append(self)


func stop() -> void:
	if _t > 0.0:
		spent = true
	_t = 0.0
	_active.erase(self)
	if _snd:
		_snd.stop()
	_set_lamps(false)
	_blink = -1
	vehicle.refresh_lamps()


func _exit_tree() -> void:
	_active.erase(self)


func _audible() -> bool:
	var closer := 0
	for a in _active:
		if a != self and is_instance_valid(a) and a._dist < _dist:
			closer += 1
	return closer < MAX_AUDIBLE


func _process(delta: float) -> void:
	if vehicle.driver != null:
		untouched = false
		if _t > 0.0 and vehicle.driver is Player:
			_t = minf(_t, 4.0)
	if vehicle.hp < _hp - 0.5 and vehicle.driver == null:
		trigger()
	_hp = vehicle.hp
	if _t <= 0.0:
		return
	_t -= delta
	if _t <= 0.0 or vehicle.wrecked:
		stop()
		return
	_dist = 0.0
	if Sfx.inst and Sfx.inst.listener and is_instance_valid(Sfx.inst.listener):
		var lp := Sfx.inst.listener.global_position
		var vp := vehicle.global_position
		_dist = Vector2(vp.x - lp.x, vp.z - lp.z).length()
	if _snd:
		_snd.volume_db = -80.0 if _dist > RANGE or not _audible() else -9.0 - _dist * 0.3
	var b := int(_t * 2.6) % 2
	if b != _blink:
		_blink = b
		_set_lamps(b == 0)


func _set_lamps(on: bool) -> void:
	for l in vehicle.lamp_heads() + vehicle.lamp_tails():
		if vehicle.lamp_is_broken(l):
			continue
		l.set_instance_shader_parameter("power", 1.0 if on else 0.0)
	for t in vehicle.lamp_tails():
		if not vehicle.lamp_is_broken(t):
			t.set_instance_shader_parameter("lamp_col", Vector3(1.0, 0.55, 0.08) if on else Vector3(0.65, 0.04, 0.03))
