class_name Player
extends CharacterBody3D

signal vehicle_changed(v: Vehicle)
signal downed(was_busted: bool)

@export var walk_speed := 4.2
@export var run_speed := 7.5
@export var roll_speed := 11.0
@export var enter_range := 4.0

var vehicle: Vehicle = null
var riding: Vehicle = null
var camera: Camera3D
var max_hp := 100.0
var hp := 100.0
var armor := 0.0
var stamina := 100.0
var money := 0
var inventory := Inventory.new()
var dead := false
var invuln := 0.0
var hurt_t := 0.0
var calm_t := 0.0
var aim_point := Vector3.ZERO
var aiming := false
var target: CharBody

var body: CharBody
var _last_push := Vector3.ZERO
var _gun: MeshInstance3D
var _audio: EngineAudio
var _busy := false
var _shape: CollisionShape3D
var _facing := Vector2(0, -1)
var _aim_dir := Vector2(0, -1)
var _aim_hold := 0.0
var _marks: Dictionary = {}
var _target_hold := 0.0
var _roll_t := 0.0
var _roll_cd := 0.0
var _roll_dir := Vector2.ZERO
var _exhausted := false
var _knock := Vector3.ZERO
var _tumble_t := 0.0
var _horn: AudioStreamPlayer
var _horn_tick := 0.0
var water_state := WaterState.DRY
var _splash_t := 0.0
var _bob_t := 0.0


func _ready() -> void:
	add_to_group("traffic_obstacles")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 4
	collision_mask = 1 | 2
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	_shape.shape = cap
	_shape.position = Vector3(0, 0.9, 0)
	add_child(_shape)
	body = CharBody.new()
	body.setup(CharLook.hero())
	add_child(body)
	CharMesh.set_outline(body.skel, 1.0)
	body.settled.connect(_on_body_settled)
	_gun = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 0.6)
	_gun.mesh = bm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.08, 0.08, 0.09)
	_gun.material_override = gm
	_gun.rotation_degrees = Vector3(90, 0, 0)
	_gun.scale = Vector3.ONE * CharLook.VIS
	body.hand_r().add_child(_gun)
	inventory.changed.connect(_refresh_gun)
	_refresh_gun()


func _refresh_gun() -> void:
	var w := inventory.current
	_gun.visible = (WeaponDefs.kind_of(w) == WeaponDefs.Kind.GUN or w == WeaponDefs.BAT) and water_state != WaterState.SWIM
	var bm := _gun.mesh as BoxMesh
	match w:
		WeaponDefs.PISTOL:
			bm.size = Vector3(0.09, 0.09, 0.5)
		WeaponDefs.BAT:
			bm.size = Vector3(0.1, 0.1, 0.95)
		_:
			bm.size = Vector3(0.1, 0.1, 0.85)
	_gun.position = Vector3(0, -bm.size.z * 0.32, -0.02) * CharLook.VIS


func _update_body() -> void:
	var on_foot := vehicle == null and riding == null
	var gun := WeaponDefs.kind_of(inventory.current) == WeaponDefs.Kind.GUN
	body.set_aim(aiming and gun and on_foot and _tumble_t <= 0.0, inventory.current != WeaponDefs.PISTOL)
	if aiming and on_foot:
		body.look_at_point(aim_point, 0.25)


func _muzzle_vis() -> Vector3:
	var bm := _gun.mesh as BoxMesh
	return body.hand_r().global_position + Vector3(_aim_dir.x, 0, _aim_dir.y) * bm.size.z * 0.6 * CharLook.VIS


func _on_body_settled() -> void:
	if not dead:
		return
	global_position = Terrain.at(body.ground_pos())
	add_child(Combat.make_puddle())


func _knockdown(push: Vector3, lift: float, ignore: PhysicsBody3D) -> void:
	_roll_t = 0.0
	_knock = Vector3.ZERO
	velocity = Vector3.ZERO
	_tumble_t = 99.0
	body.ragdoll(push, 0.6, lift, false, 0.8, ignore)


func target_position() -> Vector3:
	if vehicle:
		return vehicle.global_position
	if riding:
		return riding.global_position
	return global_position


func rolling() -> bool:
	return _roll_t > 0.0


func _unhandled_input(event: InputEvent) -> void:
	if dead:
		return
	if event.is_action_pressed("board_bus") and not _busy and vehicle == null:
		if riding:
			_alight()
		else:
			_try_board()
		return
	if event.is_action_pressed("enter_vehicle") and not _busy and riding == null:
		if vehicle:
			_exit_vehicle()
		else:
			_try_enter()
		return
	if event.is_action_pressed("weapon_next"):
		inventory.cycle(1)
	elif event.is_action_pressed("weapon_prev"):
		inventory.cycle(-1)
	elif event.is_action_pressed("reload"):
		inventory.start_reload()
	else:
		for i in WeaponDefs.COUNT:
			if event.is_action_pressed("weapon_%d" % (i + 1)):
				inventory.select(i)


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_player_step(delta)
	Prof.add(&"player", t0)


func _player_step(delta: float) -> void:
	if dead:
		return
	invuln = maxf(0.0, invuln - delta)
	hurt_t = maxf(0.0, hurt_t - delta)
	calm_t += delta
	inventory.tick(delta)
	if calm_t > 5.0 and hp < max_hp * 0.25:
		hp = minf(hp + 4.0 * delta, max_hp * 0.25)
	if _busy:
		return
	_update_aim(delta)
	_update_target(delta)
	_update_body()
	if riding:
		if not is_instance_valid(riding):
			riding = null
			visible = true
			_set_collisions(true)
			return
		global_position = riding.global_position
		_vehicle_fire()
		return
	if vehicle:
		if not is_instance_valid(vehicle):
			vehicle = null
			visible = true
			_set_collisions(true)
			return
		global_position = vehicle.global_position
		var t := Input.get_action_strength("move_up")
		var b := Input.get_action_strength("move_down")
		var s := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		vehicle.set_controls(t, b, s, Input.is_action_pressed("handbrake"))
		_update_horn(delta, Input.is_action_pressed("horn"))
		_vehicle_fire()
		return
	_update_horn(delta, false)
	_move_on_foot(delta)
	_attack_on_foot()


func _update_aim(delta: float) -> void:
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	var origin := target_position()
	if stick.length() > 0.3:
		_aim_dir = stick.normalized()
		aim_point = origin + Vector3(_aim_dir.x, 0, _aim_dir.y) * 12.0
		_aim_hold = 0.3
	elif camera:
		var mp := get_viewport().get_mouse_position()
		var ro := camera.project_ray_origin(mp)
		var rn := camera.project_ray_normal(mp)
		if absf(rn.y) > 0.001:
			var t := (origin.y + 1.0 - ro.y) / rn.y
			aim_point = ro + rn * t
			var d := Vector2(aim_point.x - origin.x, aim_point.z - origin.z)
			if d.length() > 0.2:
				_aim_dir = d.normalized()
	_aim_hold = maxf(0.0, _aim_hold - delta)
	aiming = (Input.is_action_pressed("aim") or Input.is_action_pressed("fire") or _aim_hold > 0.0) and water_state != WaterState.SWIM


func _update_target(delta: float) -> void:
	var prev := target
	target = null
	var keep := is_instance_valid(prev) and not prev.dead and prev.is_visible_in_tree()
	if aiming:
		_target_hold = 0.3
	else:
		_target_hold = maxf(0.0, _target_hold - delta)
		if keep and _target_hold > 0.0:
			target = prev
	if aiming:
		if keep:
			target = prev
		var best := 1.1
		for o in CharBody.all:
			var b := o as CharBody
			if b == null or b == body or b.dead or b.is_riding() or not b.is_visible_in_tree():
				continue
			var p := b.global_position
			var dd := Vector2(p.x - aim_point.x, p.z - aim_point.z).length()
			if dd < best:
				best = dd
				target = b
	if target and not _marks.has(target):
		_marks[target] = 0.0
	for k in _marks.keys():
		if not is_instance_valid(k):
			_marks.erase(k)
			continue
		var b := k as CharBody
		var a: float = _marks[k]
		var goal := 1.0 if b == target else 0.0
		a = move_toward(a, goal, delta / (0.15 if goal > a else 0.3))
		if a <= 0.0 and goal <= 0.0:
			_marks.erase(k)
			CharMesh.set_outline(b.skel, 0.0)
			continue
		_marks[k] = a
		CharMesh.set_outline(b.skel, ease(a, 0.4))


func _snap_ground() -> void:
	global_position.y = Terrain.height(global_position.x, global_position.z)


func is_swimming() -> bool:
	return water_state == WaterState.SWIM


func _update_water(delta: float) -> void:
	var p := global_position
	var ns := WaterState.char_state(WaterState.depth_at(p.x, p.z), water_state)
	if ns != water_state:
		var was_swim := water_state == WaterState.SWIM
		water_state = ns
		if was_swim or ns == WaterState.SWIM:
			_refresh_gun()
		if ns != WaterState.DRY:
			Splash.burst(p.x, p.z, Splash.Kind.BIG if ns == WaterState.SWIM else Splash.Kind.SPLASH, 0.6)
	if water_state == WaterState.DRY:
		_splash_t = 0.0
		return
	if water_state == WaterState.SWIM:
		_bob_t += delta
		var lv := Terrain.water_level(p.x, p.z)
		global_position.y = WaterState.swim_y(lv) + sin(_bob_t * 3.0) * 0.04
	if velocity.length() < 0.3:
		return
	_splash_t -= delta
	if _splash_t <= 0.0:
		var swim := water_state == WaterState.SWIM
		_splash_t = 0.55 if swim else 0.28
		Splash.burst(p.x, p.z, Splash.Kind.RIPPLE if swim else Splash.Kind.SPLASH, 0.5)


func water_eject(v: Vehicle, spot: Vector3) -> void:
	if vehicle == v:
		v.clear_controls()
		v.horn = false
		v.driver = null
		vehicle = null
		_update_horn(0.0, false)
		if _audio:
			_audio.queue_free()
			_audio = null
	elif riding == v:
		riding = null
	else:
		return
	_tumble_t = 0.0
	velocity = Vector3.ZERO
	global_position = Terrain.at(spot)
	visible = true
	_set_collisions(true)
	vehicle_changed.emit(null)


func _move_on_foot(delta: float) -> void:
	_roll_cd = maxf(0.0, _roll_cd - delta)
	if _tumble_t > 0.0:
		velocity = Vector3.ZERO
		if body.is_ragdoll():
			global_position = Terrain.at(body.ground_pos())
		elif not body.is_down():
			_tumble_t = 0.0
			_knock = Vector3.ZERO
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if _roll_t > 0.0:
		_roll_t -= delta
		velocity = Vector3(_roll_dir.x, 0, _roll_dir.y) * roll_speed
		move_and_slide()
		_snap_ground()
		return
	if Input.is_action_just_pressed("dodge") and _roll_cd <= 0.0 and stamina >= 25.0 and dir.length() > 0.2 and water_state == WaterState.DRY:
		_roll_t = 0.35
		_roll_cd = 0.7
		_roll_dir = dir.normalized()
		stamina -= 25.0
		rotation.y = atan2(-_roll_dir.x, -_roll_dir.y)
		body.play(CharBody.Gesture.ROLL, 0.35)
		Sfx.play_at("throw", global_position, -10.0)
		return
	var running := Input.is_action_pressed("run") and dir.length() > 0.1 and not _exhausted and water_state == WaterState.DRY
	if running:
		stamina = maxf(0.0, stamina - 12.0 * delta)
		if stamina <= 0.0:
			_exhausted = true
	else:
		stamina = minf(100.0, stamina + 18.0 * delta)
		if stamina > 25.0:
			_exhausted = false
	var spd := run_speed if running else walk_speed
	if aiming:
		spd = minf(spd, walk_speed * 0.95)
	spd *= WaterState.speed_k(water_state, spd)
	velocity = Vector3(dir.x, 0, dir.y) * spd + _knock
	_knock = _knock.move_toward(Vector3.ZERO, 18.0 * delta)
	move_and_slide()
	_snap_ground()
	if Terrain.has_water():
		_update_water(delta)
	if aiming:
		rotation.y = atan2(-_aim_dir.x, -_aim_dir.y)
	elif dir.length() > 0.1:
		_facing = dir.normalized()
		rotation.y = atan2(-_facing.x, -_facing.y)


func _attack_on_foot() -> void:
	if _tumble_t > 0.0 or water_state == WaterState.SWIM:
		return
	var w := inventory.current
	var def := WeaponDefs.get_def(w)
	var want := Input.is_action_pressed("fire") if def["auto"] else Input.is_action_just_pressed("fire")
	if not want or Combat.inst == null:
		return
	rotation.y = atan2(-_aim_dir.x, -_aim_dir.y)
	_aim_hold = 0.5
	var k := WeaponDefs.kind_of(w)
	if k == WeaponDefs.Kind.MELEE:
		if inventory.try_use():
			body.play(CharBody.Gesture.PUNCH if w == WeaponDefs.FISTS else CharBody.Gesture.SWING)
			Combat.inst.melee(self, w, "player")
		return
	if not inventory.try_use():
		if Input.is_action_just_pressed("fire") and inventory.reload_t <= 0.0:
			Sfx.play_at("click", global_position, -4.0)
		return
	var muzzle := global_position + Vector3(0, 1.3, 0) + Vector3(_aim_dir.x, 0, _aim_dir.y) * 0.6
	if k == WeaponDefs.Kind.THROW:
		body.play(CharBody.Gesture.THROW)
		Combat.inst.throw_grenade(self, muzzle + Vector3(0, 0.3, 0), aim_point)
	else:
		body.recoil(0.15 + float(def["knock"]) * 0.06)
		Combat.inst.fire(self, muzzle, _aim_dir, w, 1.0, "player", _muzzle_vis())


func _vehicle_fire() -> void:
	var w := inventory.current
	if w != WeaponDefs.PISTOL and w != WeaponDefs.SMG:
		return
	var def := WeaponDefs.get_def(w)
	var want := Input.is_action_pressed("fire") if def["auto"] else Input.is_action_just_pressed("fire")
	if not want or Combat.inst == null:
		return
	if not inventory.try_use():
		return
	var car: Vehicle = vehicle if vehicle else riding
	var origin := car.global_position + Vector3(0, 1.3, 0) + Vector3(_aim_dir.x, 0, _aim_dir.y) * (car.width * 0.5 + 0.4)
	Combat.inst.fire(self, origin, _aim_dir, w, 0.8, "player")


func take_damage(amount: float, info: Dictionary) -> void:
	if dead or invuln > 0.0:
		return
	if (vehicle or riding) and String(info.get("kind", "")) != "explosion":
		return
	calm_t = 0.0
	var d := amount
	if armor > 0.0:
		var a := minf(d, armor)
		armor -= a
		d -= a * 0.85
	hp -= d
	hurt_t = 0.35
	var push: Vector3 = info.get("push", Vector3.ZERO)
	var kind := String(info.get("kind", ""))
	_last_push = push
	if kind != "bullet":
		_knock = push
	body.flinch(info.get("from", global_position), clampf(d / 30.0, 0.2, 1.0))
	if Combat.inst and Combat.inst.camera:
		Combat.inst.camera.add_shake(clampf(d / 60.0, 0.05, 0.6))
	if hp <= 0.0:
		hp = 0.0
		die()
		return
	var on_foot := vehicle == null and riding == null
	if on_foot and (kind == "vehicle" or kind == "explosion") and push.length() > 6.0 and _tumble_t <= 0.0:
		_knockdown(push, 4.0 if kind == "explosion" else 1.6, info.get("vehicle") as PhysicsBody3D)


func kill_in_vehicle() -> void:
	if dead:
		return
	hp = 0.0
	die()


func die() -> void:
	if dead:
		return
	_leave_vehicle_now()
	dead = true
	_roll_t = 0.0
	velocity = Vector3.ZERO
	_set_collisions(false)
	visible = true
	_gun.visible = false
	body.ragdoll(_last_push * 1.2, 1.0, 0.4, true)
	Sfx.play_at("fail", global_position, -2.0)
	downed.emit(false)


func get_busted() -> void:
	if dead:
		return
	_leave_vehicle_now()
	dead = true
	velocity = Vector3.ZERO
	_gun.visible = false
	body.set_aim(false)
	body.hold(CharBody.Gesture.HANDS_UP)
	Sfx.play_at("fail", global_position, -2.0)
	downed.emit(true)


func respawn(pos: Vector3, was_busted: bool) -> int:
	var fee := int(money * (0.12 if was_busted else 0.08))
	money -= fee
	hp = max_hp
	if was_busted:
		inventory.halve_ammo()
	else:
		armor = 0.0
	stamina = 100.0
	dead = false
	invuln = 2.0
	_knock = Vector3.ZERO
	_tumble_t = 0.0
	_last_push = Vector3.ZERO
	for c in get_children():
		if c is MeshInstance3D and c != _gun and (c as MeshInstance3D).mesh is QuadMesh:
			c.queue_free()
	body.reset()
	global_position = Terrain.at(pos)
	visible = true
	_set_collisions(true)
	_refresh_gun()
	return fee


func place_at(pos: Vector3) -> void:
	_leave_vehicle_now()
	_roll_t = 0.0
	_knock = Vector3.ZERO
	velocity = Vector3.ZERO
	if body.is_down() and not dead:
		body.reset()
	global_position = Terrain.at(pos)
	visible = true
	_set_collisions(true)


func _leave_vehicle_now() -> void:
	_tumble_t = 0.0
	if vehicle:
		var v := vehicle
		v.horn = false
		_update_horn(0.0, false)
		v.clear_controls()
		v.handbrake = true
		v.driver = null
		vehicle = null
		if _audio:
			_audio.queue_free()
			_audio = null
		var spot := v.exit_point(-1)
		global_position = Terrain.at(spot)
		vehicle_changed.emit(null)
	if riding:
		var spot2 := riding.exit_point(1)
		riding = null
		global_position = Terrain.at(spot2)
		vehicle_changed.emit(null)


func _try_enter() -> void:
	if water_state == WaterState.SWIM:
		return
	var best: Vehicle = null
	var best_d := enter_range
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.wrecked or veh.flooded:
			continue
		var d := _dist_to_vehicle(veh)
		if d < best_d:
			best_d = d
			best = veh
	if best == null:
		return
	if best.police:
		best.siren = false
		Wanted.crime_at(0.6, best.global_position)
	var alarm := best.get_node_or_null("Alarm") as CarAlarm
	if alarm and best.driver == null and alarm.on_entry():
		Wanted.crime_at(0.35, best.global_position)
	if best.driver and not (best.driver is Player):
		if best.kind == "bus" and best.driver is RouteDriver:
			best.driver.call("release")
		elif Combat.inst:
			Combat.inst.eject_driver(best, self)
		elif best.driver.has_method("release"):
			best.driver.call("release")
	best.driver = self
	best.auto_reverse = true
	best.freeze = false
	best.handbrake = false
	vehicle = best
	visible = false
	_set_collisions(false)
	_audio = EngineAudio.new()
	_audio.vehicle = best
	if best.kind == "bus":
		_audio.cylinders = 6
	best.add_child(_audio)
	vehicle_changed.emit(vehicle)


func boardable_bus() -> Vehicle:
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.kind != "bus" or not (veh.driver is RouteDriver) or veh.wrecked or veh.flooded:
			continue
		if absf(veh.speed()) < 1.2 and _dist_to_vehicle(veh) < 5.0:
			return veh
	return null


func _try_board() -> void:
	if water_state == WaterState.SWIM:
		return
	var bus := boardable_bus()
	if bus == null:
		return
	riding = bus
	visible = false
	_set_collisions(false)
	vehicle_changed.emit(null)


func can_alight() -> bool:
	return riding != null and absf(riding.speed()) < 1.0


func _alight() -> void:
	if not can_alight():
		return
	var spot := riding.exit_point(1)
	if _blocked(spot):
		spot = riding.exit_point(-1)
		if _blocked(spot):
			return
	riding = null
	global_position = Terrain.at(spot)
	visible = true
	_busy = true
	await get_tree().physics_frame
	_set_collisions(true)
	_busy = false


func _set_collisions(on: bool) -> void:
	_shape.disabled = not on
	collision_layer = 4 if on else 0
	collision_mask = (1 | 2) if on else 0


func _dist_to_vehicle(v: Vehicle) -> float:
	var local := v.global_transform.affine_inverse() * global_position
	var dx := maxf(absf(local.x) - v.width * 0.5, 0.0)
	var dz := maxf(absf(local.z) - v.length * 0.5, 0.0)
	return Vector2(dx, dz).length()


func _update_horn(delta: float, on: bool) -> void:
	if vehicle:
		vehicle.horn = on
	if on and _horn == null:
		_horn = AudioStreamPlayer.new()
		_horn.stream = Sfx.stream("horn")
		_horn.volume_db = -10.0
		add_child(_horn)
	if _horn == null:
		return
	if on and not _horn.playing:
		_horn.play()
	elif not on and _horn.playing:
		_horn.stop()
	if not on or vehicle == null:
		return
	_horn_tick -= delta
	if _horn_tick > 0.0:
		return
	_horn_tick = 0.3
	CharEvents.emit(vehicle.global_position, 20.0, CharEvents.Kind.HORN, 0.8)
	var vp := Vector2(vehicle.global_position.x, vehicle.global_position.z)
	var f3 := vehicle.forward()
	var fwd := Vector2(f3.x, f3.z).normalized()
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == null:
			continue
		var rel := ped.pos2() - vp
		var ahead := rel.dot(fwd)
		if ahead < -2.0 or ahead > 18.0 or absf(rel.cross(fwd)) > 5.0:
			continue
		var away := Vector2(-fwd.y, fwd.x) * (1.0 if rel.cross(fwd) < 0.0 else -1.0)
		ped.dodge(away, 1.2)


func _bail_out() -> void:
	var v := vehicle
	var spot := v.exit_point(-1)
	if _blocked(spot):
		spot = v.exit_point(1)
		if _blocked(spot):
			return
	_busy = true
	var vel := v.linear_velocity
	v.clear_controls()
	v.handbrake = false
	v.horn = false
	v.driver = null
	vehicle = null
	_update_horn(0.0, false)
	if _audio:
		_audio.queue_free()
		_audio = null
	global_position = Terrain.at(spot)
	visible = true
	vehicle_changed.emit(null)
	var side := spot - v.global_position
	side.y = 0.0
	var push := Vector3(vel.x, 0, vel.z) * 0.45 + side.normalized() * 3.0
	_knockdown(push, 1.0, v)
	Sfx.play_at("punch", global_position, -2.0, 0.7)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_set_collisions(true)
	_busy = false
	take_damage(clampf((vel.length() - 6.0) * 1.6, 2.0, 35.0), {"kind": "fall", "push": push})


func knock_off(push: Vector3, dmg: float) -> void:
	if vehicle == null or dead:
		return
	var v := vehicle
	v.clear_controls()
	v.handbrake = true
	v.horn = false
	v.driver = null
	vehicle = null
	_update_horn(0.0, false)
	if _audio:
		_audio.queue_free()
		_audio = null
	_busy = true
	velocity = Vector3.ZERO
	global_position = Terrain.at(v.global_position)
	visible = true
	vehicle_changed.emit(null)
	_knockdown(push, 2.0, v)
	Sfx.play_at("punch", global_position, -2.0, 0.7)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_set_collisions(true)
	_busy = false
	take_damage(dmg, {"kind": "fall", "push": push})


func _exit_vehicle() -> void:
	if absf(vehicle.speed()) > 6.0:
		_bail_out()
		return
	var spot := vehicle.exit_point(-1)
	if _blocked(spot):
		spot = vehicle.exit_point(1)
		if _blocked(spot):
			return
	_busy = true
	var v := vehicle
	v.clear_controls()
	v.handbrake = true
	v.horn = false
	v.driver = null
	vehicle = null
	_update_horn(0.0, false)
	if _audio:
		_audio.queue_free()
		_audio = null
	velocity = Vector3.ZERO
	global_position = Terrain.at(spot)
	visible = true
	vehicle_changed.emit(null)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_set_collisions(true)
	v.handbrake = false
	_busy = false


func _blocked(p: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.4
	q.shape = sph
	q.transform = Transform3D(Basis(), Terrain.at(p, 0.9))
	q.collision_mask = 1 | 2
	return not space.intersect_shape(q, 1).is_empty()


func current_speed() -> float:
	if vehicle:
		return vehicle.speed()
	if riding:
		return riding.speed()
	return velocity.length()


func to_dict() -> Dictionary:
	var p := target_position()
	return {"pos": [p.x, p.z], "hp": hp, "armor": armor, "money": money, "inventory": inventory.to_dict()}


func from_dict(d: Dictionary) -> void:
	hp = clampf(float(d.get("hp", max_hp)), 1.0, max_hp)
	armor = clampf(float(d.get("armor", 0.0)), 0.0, 100.0)
	money = int(d.get("money", 0))
	inventory.from_dict(d.get("inventory", {}))
