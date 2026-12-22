class_name FieldWork
extends Node

const REACH := 2.5
const STILL := 0.5

var player: Player
var interiors: InteriorManager
var hud: Hud
var prompt_text := ""

var _car: Vehicle
var _part := -1
var _lock := {}
var _t := 0.0
var _hp := 0.0
var _gesture := CharBody.Gesture.NONE
var _job_car: Vehicle
var _job_part := -1
var _job_lock := {}
var _armed := true


static func target() -> float:
	var full := Growth.skill("mechanics") >= int(Growth.value("work", "full_repair_skill"))
	return 1.0 if full else Growth.value("work", "repair_to")


static func part_item(part: int) -> String:
	if Growth.inst == null:
		return ""
	for id in Growth.inst.abilities:
		var row := Growth.info("abilities", id)
		for p: Variant in row.get("parts", []):
			if int(p) == part:
				return String(row.get("item", ""))
	return ""


static func worst_part(v: Vehicle) -> int:
	if Growth.inst == null or v.systems == null or v.wrecked or v.flooded:
		return -1
	var best := -1
	var low := target() - 0.001
	for id in Growth.inst.abilities:
		for p: Variant in Growth.info("abilities", id).get("parts", []):
			var i := int(p)
			if v.systems.hp[i] < low:
				low = v.systems.hp[i]
				best = i
	return best


func repair(v: Vehicle, part: int) -> void:
	if v.systems == null:
		return
	var before := v.systems.hp[part]
	v.repair_part(part, target())
	var restored := v.systems.hp[part] - before
	if restored <= 0.0:
		return
	var counts: Dictionary = v.get_meta("repairs", {})
	var n := int(counts.get(part, 0))
	Growth.gain("mechanics", Growth.value("gains", "repair_full_part") * restored * Growth.freshness_k(n))
	counts[part] = n + 1
	v.set_meta("repairs", counts)


func _scan() -> void:
	_car = null
	_part = -1
	_lock = {}
	prompt_text = ""
	if player == null or Growth.inst == null or not player.can_interact() or InteriorState.active:
		return
	if player.interact != null and player.interact.holding():
		return
	if interiors != null and not interiors.lock_target.is_empty():
		_lock = interiors.lock_target
		return
	var best := REACH
	for node in get_tree().get_nodes_in_group("vehicles"):
		var v := node as Vehicle
		if v == null or v.driver != null or v.linear_velocity.length() > STILL or absf(v.global_position.y - player.global_position.y) > 2.0:
			continue
		var d := player._dist_to_vehicle(v)
		if d > best:
			continue
		var part := worst_part(v)
		if part < 0:
			continue
		best = d
		_car = v
		_part = part
	if _car == null:
		return
	var item := part_item(_part)
	if not item.is_empty() and player.inventory.count_of(item) == 0:
		prompt_text = "%s needed" % ItemDefs.def(item)["name"]
		_car = null
		_part = -1
		return
	prompt_text = "[K] Repair %s" % String(CarSystems.NAMES[_part]).to_lower()


func _start() -> void:
	_job_car = _car
	_job_part = _part
	_job_lock = _lock
	_hp = player.hp
	_t = 0.0
	_gesture = CharBody.Gesture.GRAB_CARRY if _car == null else CharBody.Gesture.PICKUP
	if _car != null:
		var to := _car.global_position - player.global_position
		player.rotation.y = atan2(-to.x, -to.z)
	player.body.hold(_gesture)


func _stop() -> void:
	if _gesture != CharBody.Gesture.NONE and player != null:
		player.body.stop_gesture(_gesture)
	_gesture = CharBody.Gesture.NONE
	_job_car = null
	_job_part = -1
	_job_lock = {}
	_t = 0.0
	if hud != null:
		hud.work = -1.0


func _same_job() -> bool:
	if not _job_lock.is_empty():
		return not _lock.is_empty() and _lock["rec"]["hs"] == _job_lock["rec"]["hs"]
	return is_instance_valid(_job_car) and _car == _job_car and _part == _job_part


func _finish() -> void:
	var car := _job_car
	var part := _job_part
	var lock := _job_lock
	_stop()
	_armed = false
	if lock.is_empty():
		repair(car, part)
		return
	var door: Dictionary = lock["door"]
	Wanted.crime_at(Growth.value("work", "lock_crime"), Terrain.at2(door["pos"]))
	if interiors.enter(lock["rec"], door):
		var k := Growth.inst.freshness("burglary", "lock:%d" % int(lock["rec"]["hs"]))
		Growth.gain("burglary", Growth.value("gains", "lock") * k)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_scan()
	var held := Input.is_action_pressed("work")
	if not held:
		_armed = true
	var moving := Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.2 or (player.velocity - WindField.walk_push(player.global_position)).length() > 0.3
	if _gesture == CharBody.Gesture.NONE:
		if held and _armed and not moving and (_car != null or not _lock.is_empty()):
			_start()
		return
	if not held or moving or player.hp < _hp or player.hurt_t > 0.0 or not _same_job():
		_stop()
		_armed = not held
		return
	_t += delta
	var need := Growth.value("work", "repair_time" if _job_lock.is_empty() else "lock_time")
	if hud != null:
		hud.work = _t / need
	if _t >= need:
		_finish()
