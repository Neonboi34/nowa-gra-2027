class_name CarAlarm
extends Node

const DURATION := 24.0
const RANGE := 110.0

var vehicle: Vehicle
var entry_chance := 0.4
var untouched := true
var _t := 0.0
var _hp := 0.0
var _blink := -1
var _snd: AudioStreamPlayer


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


func on_entry() -> void:
	if untouched and randf() < entry_chance:
		trigger()


func trigger() -> void:
	if vehicle == null or vehicle.wrecked or not untouched:
		return
	if _t <= 0.0:
		if _snd == null:
			_snd = AudioStreamPlayer.new()
			_snd.stream = Sfx.stream("alarm")
			add_child(_snd)
		_snd.volume_db = -80.0
		_snd.play()
	_t = DURATION


func stop() -> void:
	_t = 0.0
	if _snd:
		_snd.stop()
	_set_lamps(false)
	_blink = -1
	vehicle.refresh_lamps()


func _process(delta: float) -> void:
	if vehicle.driver != null:
		untouched = false
	if vehicle.hp < _hp - 0.5 and vehicle.driver == null:
		trigger()
	_hp = vehicle.hp
	if _t <= 0.0:
		return
	_t -= delta
	if _t <= 0.0 or vehicle.wrecked:
		stop()
		return
	var d := 0.0
	if Sfx.inst and Sfx.inst.listener and is_instance_valid(Sfx.inst.listener):
		var lp := Sfx.inst.listener.global_position
		var vp := vehicle.global_position
		d = Vector2(vp.x - lp.x, vp.z - lp.z).length()
	if _snd:
		_snd.volume_db = -80.0 if d > RANGE else -7.0 - d * 0.3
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
