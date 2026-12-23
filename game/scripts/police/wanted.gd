class_name Wanted
extends Node

signal busted

static var inst: Wanted

var level := 0.0
var bust_contact := false
var busted_t := 0.0
var unseen := 0.0
var search_c := Vector3.ZERO
var seen := false

var player: Player
var combat: Combat
var traffic: TrafficManager
var streamer: WorldStreamer
var pedestrians: PedestrianManager
var camera: TopDownCamera
var director := DifficultyDirector.new()
var helicopter: PoliceHelicopter
var heavy_vehicle: Vehicle

var _seen_t := 0.0
var _cop_cd := 0.0
var _car_cd := 0.0
var _block_cd := 0.0
var _clean_t := 0.0
var _foot_chk := 0.0
var _foot_t := 0.0
var _primed := false
var _heli_cd := 0.0
var _heavy_wreck_t := 0.0
var _rng := RandomNumberGenerator.new()


func _enter_tree() -> void:
	inst = self


func _exit_tree() -> void:
	if inst == self:
		inst = null


func setup(p: Player, c: Combat, t: TrafficManager, s: WorldStreamer, pm: PedestrianManager, cam: TopDownCamera) -> void:
	player = p
	combat = c
	traffic = t
	streamer = s
	pedestrians = pm
	camera = cam
	p.downed.connect(_on_player_downed)
	_rng.randomize()


func _on_player_downed(was_busted: bool) -> void:
	director.on_fail(not was_busted)
	_clear_escalation()


static func crime_at(sev: float, pos: Vector3) -> void:
	if inst:
		inst.crime(sev, pos)


func stars() -> int:
	return clampi(ceili(level - 0.0001), 0, 5)


func crime(sev: float, pos: Vector3) -> void:
	if sev <= 0.0 or player == null or player.dead:
		return
	sev *= Growth.mod("crime")
	if cop_sees_player():
		level = clampf(maxf(level + sev * 0.7, 1.0 if sev >= 0.3 else level), 0.0, 5.0)
		seen = true
		unseen = 0.0
		search_c = player.target_position()
		return
	if sev >= 0.3 and pedestrians:
		pedestrians.call_witnesses(Vector2(pos.x, pos.z), 18.0, maxf(sev, 0.4))


func report(sev: float, pos: Vector3) -> void:
	if player == null or player.dead:
		return
	var before := stars()
	level = clampf(maxf(level, 1.0) + sev * 0.3, 0.0, 5.0)
	if before == 0 or unseen > 5.0:
		search_c = pos
		unseen = 5.0
	if stars() > before and Hud.inst:
		Hud.inst.toast("A witness called the police.")


func cop_sees_player() -> bool:
	if player == null or combat == null:
		return false
	if stars() == 5 and is_instance_valid(helicopter) and helicopter.visible_target:
		return true
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f.alive and f.team == "police" and not f.body.is_down() and f._los:
			return true
	for n in get_tree().get_nodes_in_group("police_cars"):
		var v := n as Vehicle
		if v.wrecked or v == player.vehicle:
			continue
		var drv := v.driver as PoliceDriver
		if drv == null:
			continue
		if drv.vision.seen:
			return true
	return false


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _cancel_reports() -> void:
	if is_instance_valid(pedestrians):
		pedestrians.cancel_calls()
	for v in Vehicle.all:
		var drv := v.driver as TrafficDriver
		if drv != null:
			drv.response.hush()


func clear() -> void:
	_clear_escalation()
	_cancel_reports()
	level = 0.0
	busted_t = 0.0
	unseen = 0.0
	seen = false
	if combat:
		combat.clear_police()
	for n in get_tree().get_nodes_in_group("police_cars"):
		if player and (n == player.vehicle or n == player.riding):
			continue
		n.queue_free()
	if Sfx.inst:
		Sfx.inst.set_siren(INF)


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_wanted_step(delta)
	Prof.add(&"wanted", t0)


func _wanted_step(delta: float) -> void:
	if player == null:
		return
	if player.dead:
		bust_contact = false
		if Sfx.inst:
			Sfx.inst.set_siren(INF)
		return
	director.tick(delta, player.hp / maxf(player.max_hp, 1.0), player.armor)
	level = clampf(level, 0.0, 5.0)
	if level > 0.0 and not _primed:
		_primed = true
		LookPool.prime(LookPool.Mode.UNIFORM, Color(0.12, 0.17, 0.32), Color(0.06, 0.08, 0.16))
		LookPool.prime(LookPool.Mode.UNIFORM, Color(0.1, 0.1, 0.12), Color(0.2, 0.2, 0.22))
	_seen_t -= delta
	if _seen_t <= 0.0:
		_seen_t = 0.25
		seen = level > 0.0 and cop_sees_player()
	if seen:
		unseen = 0.0
		search_c = player.target_position()
	else:
		unseen += delta
	var st := stars()
	var search_r := 25.0 + st * 13.0
	if unseen > 5.0 and level > 0.0:
		var pp := player.target_position()
		var rate := 3.0 if Vector2(pp.x - search_c.x, pp.z - search_c.z).length() > search_r else 7.0
		level = maxf(level - delta / rate, 0.0)
		if level < 0.001:
			level = 0.0
			_calm_down()
			if Hud.inst:
				Hud.inst.toast("You lost the police.")
	st = stars()
	_update_escalation(st, delta)
	var can_bust := level > 0.0 and st <= 2 and player.vehicle == null and player.riding == null and player.velocity.length() < 4.5
	if bust_contact and can_bust:
		busted_t += delta
	else:
		busted_t = maxf(busted_t - delta * 1.5, 0.0)
	bust_contact = false
	if busted_t > 2.0:
		busted_t = 0.0
		busted.emit()
		return
	_clean_t -= delta
	if _clean_t <= 0.0:
		_clean_t = 1.0
		_cleanup_fighters()
	_cop_cd -= delta
	_car_cd -= delta
	_block_cd -= delta
	_update_siren()
	if st < 1:
		return
	_spawn_foot(st, delta)
	_spawn_cars(st)
	if st >= 4 and _block_cd <= 0.0 and streamer:
		_block_cd = 40.0 / director.spawn_rate()
		_roadblock()


func _clear_escalation() -> void:
	if is_instance_valid(helicopter):
		helicopter.queue_free()
	helicopter = null
	_remove_heavy()
	_heli_cd = 0.0


func _remove_heavy() -> void:
	if is_instance_valid(heavy_vehicle):
		var drv := PoliceDriver.on_car(heavy_vehicle)
		if drv:
			drv.release()
		if heavy_vehicle != player.vehicle and heavy_vehicle != player.riding:
			heavy_vehicle.queue_free()
	heavy_vehicle = null
	_heavy_wreck_t = 0.0


func _update_escalation(st: int, delta: float) -> void:
	if st < 5:
		_clear_escalation()
		return
	var pp := player.target_position()
	if is_instance_valid(heavy_vehicle):
		if heavy_vehicle.wrecked or heavy_vehicle.flooded:
			_heavy_wreck_t += delta
		if _heavy_wreck_t > 12.0 or _flat(heavy_vehicle.global_position, pp) > 220.0:
			_remove_heavy()
	else:
		_heavy_wreck_t = 0.0
	_heli_cd = maxf(0.0, _heli_cd - delta)
	if is_instance_valid(helicopter):
		if helicopter.global_position.distance_squared_to(pp) <= 100.0 * 100.0:
			return
		helicopter.queue_free()
		helicopter = null
	if _heli_cd > 0.0 or combat == null:
		return
	_heli_cd = 20.0 / director.spawn_rate()
	helicopter = PoliceHelicopter.new()
	add_child(helicopter)
	helicopter.launch(player, combat, _rng.randf_range(0.0, TAU))
	if Hud.inst:
		Hud.inst.toast("Police helicopter inbound!")


func _calm_down() -> void:
	for n in get_tree().get_nodes_in_group("police_cars"):
		var v := n as Vehicle
		if not (v.driver is PoliceDriver):
			v.siren = false


func _cleanup_fighters() -> void:
	var pp := player.global_position
	var vh := _view_half() + 6.0
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f.is_in_group("mission"):
			continue
		var d := f.global_position.distance_to(pp)
		var gone := d > 150.0
		if not gone and d > vh:
			gone = (not f.alive and f.down_t > 40.0) or (f.alive and (not f.hostile() or f.abandoned) and not f._investigation.is_finite())
		if gone:
			f.queue_free()
	var homes := _crewed_cars()
	var far := maxf(vh + 4.0, 45.0)
	for n in get_tree().get_nodes_in_group("police_cars"):
		var v := n as Vehicle
		if v.driver != null or v == player.vehicle or v == player.riding or homes.has(v.get_instance_id()):
			continue
		var drv := PoliceDriver.on_car(v)
		if drv != null and drv.deployed and v.global_position.distance_to(pp) > far:
			drv.release()
			v.queue_free()


func _update_siren() -> void:
	if Sfx.inst == null:
		return
	var best := INF
	var pp := player.global_position
	for n in get_tree().get_nodes_in_group("police_cars"):
		var v := n as Vehicle
		if v.siren and not v.wrecked:
			best = minf(best, v.global_position.distance_to(pp))
	Sfx.inst.set_siren(best)


func _cop_loadout(st: int) -> Array:
	if st >= 5:
		return [WeaponDefs.RIFLE, 110.0, 40.0]
	if st >= 4:
		return [WeaponDefs.RIFLE if _rng.randf() < 0.5 else WeaponDefs.SMG, 100.0, 40.0]
	if st >= 3:
		return [WeaponDefs.SMG if _rng.randf() < 0.5 else WeaponDefs.PISTOL, 80.0, 0.0]
	return [WeaponDefs.PISTOL, 70.0, 0.0]


func _spawn_foot(st: int, delta: float) -> void:
	if streamer == null or combat == null:
		return
	_foot_chk -= delta
	if _foot_chk > 0.0:
		return
	_foot_chk = 0.5
	if player.vehicle != null or player.riding != null:
		_foot_t = 0.0
		return
	var pp := player.target_position()
	var count := 0
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f.alive and f.team == "police" and f.global_position.distance_to(pp) < 90.0:
			count += 1
	var active_cars := 0
	var deployed_cars := 0
	for n in get_tree().get_nodes_in_group("police_cars"):
		var v := n as Vehicle
		var drv := PoliceDriver.on_car(v)
		if v.wrecked or drv == null or v.global_position.distance_to(pp) > 220.0:
			continue
		if drv.deployed:
			deployed_cars += 1
		elif drv.active():
			active_cars += 1
	_foot_t = 0.0 if count > 0 or active_cars + deployed_cars > 0 else _foot_t + 0.5
	var surge := st >= 4 and deployed_cars > 0
	if _cop_cd > 0.0 or player.current_speed() > 9.0 or not (_foot_t > 10.0 or surge):
		return
	if count >= mini(st + 1, 6):
		return
	_cop_cd = 2.5 / director.spawn_rate()
	var spot := _find_spot(pp, 30.0, 48.0)
	if spot.x == INF:
		return
	var lo := _cop_loadout(st)
	var cop := combat.spawn_fighter("police", spot, int(lo[0]), float(lo[1]), float(lo[2]))
	cop.say("Police! Drop it!" if st >= 3 else "Police! Stop!", 1.6)


func _spawn_cars(st: int) -> void:
	if _car_cd > 0.0 or traffic == null:
		return
	var pp := player.target_position()
	var count := 0
	var crewed := _crewed_cars()
	for n in get_tree().get_nodes_in_group("police_cars"):
		var v := n as Vehicle
		if v.is_queued_for_deletion():
			continue
		var driving := v.driver is PoliceDriver and (v.driver as PoliceDriver).active()
		if v.wrecked or not (driving or (v.driver == null and crewed.has(v.get_instance_id()))):
			continue
		if _flat(v.global_position, pp) < 220.0:
			count += 1
	if count >= mini(st, 5):
		_car_cd = 0.25
		return
	_car_cd = 2.2 / director.spawn_rate()
	if st == 5 and not is_instance_valid(heavy_vehicle):
		heavy_vehicle = traffic.spawn_police(player, true)
		if heavy_vehicle:
			return
	traffic.spawn_police(player)


func _crewed_cars() -> Dictionary:
	var out := {}
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f.alive and f.team == "police" and is_instance_valid(f.home_car):
			out[f.home_car.get_instance_id()] = true
	return out


func deploy(v: Vehicle) -> void:
	var n := 4 if stars() >= 4 else 2
	var driver_set := false
	var f := -v.global_transform.basis.z
	var s := v.global_transform.basis.x
	var pp := player.global_position
	var far := 1.0 if (v.global_position + s * 2.0).distance_to(pp) > (v.global_position - s * 2.0).distance_to(pp) else -1.0
	for k in n:
		var side := far if k < 2 else -far
		var spot := v.global_position + s * side * (v.width * 0.5 + 0.9) + f * (float(k % 2) * 2.4 - 1.2)
		if not combat.free_spot(spot):
			continue
		var lo := _cop_loadout(stars())
		var cop := combat.spawn_fighter("police", spot, int(lo[0]), float(lo[1]), float(lo[2]))
		cop.home_car = v
		cop.home_driver = not driver_set
		driver_set = true
		if k == 0:
			cop.say(Fighter.ARREST_LINES[_rng.randi() % Fighter.ARREST_LINES.size()], 1.6)
	v.driver = null


func _view_half() -> float:
	var h := 40.0
	if camera:
		h = TopDownCamera.view_height_of(camera)
	return h * 0.75


func _find_spot(center: Vector3, r0: float, r1: float) -> Vector3:
	var vh := _view_half()
	for i in 10:
		var a := _rng.randf() * TAU
		var r := maxf(_rng.randf_range(r0, r1), vh + 4.0)
		var p := center + Vector3(cos(a), 0, sin(a)) * r
		if not streamer.is_area_loaded(p):
			continue
		var rd := streamer.nearest_road(p, 22.0)
		if rd.is_empty():
			continue
		var q: Vector2 = rd["point"]
		var dir: Vector2 = rd["dir"]
		var side := Vector2(-dir.y, dir.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var w: float = float(rd["edge"]["w"]) * 0.5 + 1.1
		var cand := Terrain.at2(Vector2(q.x + side.x * w, q.y + side.y * w))
		if combat.free_spot(cand):
			return cand
		cand = Terrain.at2(q)
		if combat.free_spot(cand):
			return cand
	return Vector3(INF, 0, INF)


func _roadblock() -> void:
	var pp := player.target_position()
	var vel := Vector3.ZERO
	if player.vehicle:
		vel = player.vehicle.linear_velocity
	var dir := Vector2(vel.x, vel.z)
	if dir.length() < 3.0:
		return
	dir = dir.normalized()
	var ahead := Vector3(pp.x + dir.x * 80.0, 0, pp.z + dir.y * 80.0)
	if not streamer.is_area_loaded(ahead):
		return
	var rd := streamer.nearest_road(ahead, 30.0)
	if rd.is_empty():
		return
	var q: Vector2 = rd["point"]
	var rdir: Vector2 = rd["dir"]
	var w: float = rd["edge"]["w"]
	var perp := Vector2(-rdir.y, rdir.x)
	var toward := 1.0 if (Vector2(pp.x, pp.z) - q).dot(rdir) > 0.0 else -1.0
	var lanes := maxi(1, int(round(w / 4.0)))
	for k in lanes:
		var off := (float(k) - float(lanes - 1) * 0.5) * 4.2
		var c := q + perp * off
		var yaw := atan2(-perp.x, -perp.y)
		traffic.spawn_parked_police(Vector3(c.x, 0, c.y), yaw + (0.25 if k % 2 == 0 else -0.25))
	for k in 2:
		var cp := q + rdir * toward * 3.2 + perp * (float(k) * 2.0 - 1.0) * (w * 0.5 + 1.2)
		var spot := Terrain.at2(cp)
		if combat.free_spot(spot):
			combat.spawn_fighter("police", spot, WeaponDefs.RIFLE, 100.0, 40.0)
	if Hud.inst:
		Hud.inst.toast("Police roadblock ahead!")
