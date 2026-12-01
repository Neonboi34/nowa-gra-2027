class_name GateManager
extends Node

const STEP := 0.1
const FAR := 30.0

var _acc := 0.0
var _find := 0.0
var _player: Player


func _process(delta: float) -> void:
	if WorldGate.all.is_empty():
		return
	_acc += delta
	if _acc < STEP:
		return
	var dt := _acc
	_acc = 0.0
	if not is_instance_valid(_player):
		_find -= dt
		if _find <= 0.0:
			_find = 1.0
			_player = get_tree().root.find_child("Player", true, false) as Player
		if not is_instance_valid(_player):
			return
	var pos := Vector2(_player.global_position.x, _player.global_position.z)
	var vel := Vector2(_player.velocity.x, _player.velocity.z)
	var reach := 0.0
	if _player.vehicle:
		var lv := _player.vehicle.linear_velocity
		vel = Vector2(lv.x, lv.z)
		reach = 2.2
	elif _player.riding:
		var rv := _player.riding.linear_velocity
		vel = Vector2(rv.x, rv.z)
		reach = 1.2
	var speed := vel.length()
	var dir := vel / speed if speed > 0.4 else Vector2.ZERO
	var probe := pos + dir * (reach + minf(speed * 0.5, 6.0) if reach > 0.0 else 0.0)
	for g in WorldGate.all:
		var dc := g.gpos.distance_to(pos)
		if dc > FAR:
			if g.target > 0.5 or g.open > 0.0:
				g.snap_closed()
			continue
		var dp := g.gpos.distance_to(probe)
		var toward := dir != Vector2.ZERO and (g.gpos - pos).dot(dir) > 0.0
		if dp < 2.0 and (toward or dp < 1.4):
			var bz := g.global_transform.basis.z
			var side := 1.0 if (pos - g.gpos).dot(Vector2(bz.x, bz.z)) > 0.0 else -1.0
			g.request(side)
		elif minf(dc, dp) < 3.0:
			g.hold()
		else:
			g.relax(dt)
