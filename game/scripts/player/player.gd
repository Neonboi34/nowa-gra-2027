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
var rider: TrainRider
var camera: Camera3D
var max_hp := 100.0
var hp := 100.0
var armor := 0.0
var stamina := 100.0
const START_MONEY := 1000
var money := START_MONEY
var inventory := Inventory.new()
var bag := preload("res://scripts/player/shoulder_bag.gd").new()
var bag_ui := preload("res://scripts/ui/bag_grid.gd").new()
var browsing := false
var rifle := preload("res://scripts/player/rifle_carry.gd").new()
var gun_draw := 0.0
var gun_aim := 0.0
var bloom := 0.0
var _cycle := -1.0

const DRAW_TIME := 0.65
const DRAW_AIM_TIME := 0.5
const AIM_FROM := 0.5
const HOLSTER_TIME := 0.75
const SETTLE_TIME := 0.35
const AIM_PACE := 0.35
const READY_PACE := 0.85
const CARRY_PACE := 0.94
const CARRY_TURN := 0.86
const CARRY_ROLL := 0.82
const CARRY_VAULT := 1.15
const SHOT_PUSH := 3.6
const LEVER_OPEN_AT := 0.17
const LEVER_CLOSE_AT := 0.52
const LEVER_DONE_AT := 0.72
const QUICK_CUT := 0.11
const CLICK_BUFFER := 0.15
const SHOT_ON_TARGET := 0.06
const SHOT_WAIT := 0.25
const SHOT_GIVE_UP := 1.0
const SHAKE_ACCURACY := 0.3
const STUNT_FALL_CAP := 10.0
const BLOCK_TIME := 0.2
const BLOCK_ENTER := 0.08
const BLOCK_LEAVE := 0.25
const LOW_HULL := 2.0
const FOCUS_TIME := 1.0
const FOCUS_DECAY := 6.0
const FOCUS_MOVE := 0.4
const CHEST_AT := 1.1
var focus := 0.0
var _focus_on: CharBody
var _click := false
var _dry := false
var _shot_w := -1
var _shot_t := 0.0
var _gun_blocked := false
var dead := false
var invuln := 0.0
var hurt_t := 0.0
var calm_t := 0.0
var aim_point := Vector3.ZERO
var aiming := false
var target: CharBody
var interact: PlayerInteract

var body: CharBody
var _surface := WorldChunk.SurfaceCache.new()
var _last_push := Vector3.ZERO
var _audio: EngineAudio
var phone_input_locked := false
var _busy := false
var _entry_requested := false
var _entry_car: Vehicle
var _hint_t := 0.0
var _entry_side := -1.0
var _entry_path: Array[Vector3] = []
var _entry_timeout := 0.0
var _entry_time := -1.0
var _entry_taken := false
var _entry_had_driver := false
var _entry_reversing := false
var _entry_cancel_requested := false
var _entry_move_armed := false
var _entry_yaw := 0.0

const ENTRY_MAX_SPEED := 2.5
const JACK_MAX_SPEED := 7.0
const JACK_HINT_RANGE := 7.0
const JACK_LEASH := 6.0
const ENTRY_CANCEL_WINDOW := 0.0
const EXIT_LOCKOUT := 0.35
var _exit: VehicleExit
var _seat_time := 0.0
var _exit_hit := {}
const DOOR_SWING := 1.16
const BODY_MASK := 1 | 2 | WindProps.PROP_LAYER
const PROP_PUSH := 0.35
var _shape: CollisionShape3D
var _facing := Vector2(0, -1)
var _loco := CharLoco.player()
var _loco_frame := -10
const SLIDE_FROM := 0.84
const SLIDE_END := 0.72
const LEDGE_GRADE := 0.3
const SLIDE_MAX := 6.0
var _slope := Vector2.ZERO
var _sliding := false
var _slide_speed := 0.0
var _slide := 0.0
var _aim_dir := Vector2(0, -1)
var _aim_hold := 0.0
var _stick_aim := false
var _marks: Dictionary = {}
var _target_hold := 0.0
const Close := preload("res://scripts/combat/close_combat.gd")
var duel := Close.new()
var folk := preload("res://scripts/player/folk_bump.gd").new()
var _combo := 0
var _roll_t := 0.0
var _roll_cd := 0.0
var _roll_dir := Vector2.ZERO
var _roll_safe := Vector3.ZERO
var _exhausted := false
var _knock := Vector3.ZERO
var _tumble_t := 0.0
var _horn: AudioStreamPlayer
var _horn_tick := 0.0
var water_state := WaterState.DRY
var _splash_t := 0.0
var _bob_t := 0.0
const VAULT_PUSH_TIME := 0.2
const VAULT_RETRY := 0.6
const LEDGE_PUSH_TIME := 0.15
const LEDGE_TOUCH := 0.11
const LEDGE_DUR_CAP := 1.0
const LOW_LEDGE := 0.7
const LOW_LEDGE_DUR := 0.55
const DROP_FROM := 0.3
var _vault_t := -1.0
var _vault_dur := 0.0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_lift := 0.0
var _vault_climb := false
var _vault_push := 0.0
var _vault_wait := 0.0
var _ledge := {}
var _fall_v := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_to_group("traffic_obstacles")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 4
	collision_mask = BODY_MASK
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
	bag.setup(body)
	var layer := CanvasLayer.new()
	layer.layer = 24
	add_child(layer)
	layer.add_child(bag_ui)
	bag_ui.setup(inventory, self)
	CharMesh.set_outline(body.skel, 1.0)
	body.settled.connect(_on_body_settled)
	rifle.setup(body)
	rifle.shot_ready = _shot_ready
	rifle.shot_go = _release_shot
	inventory.shell_loaded.connect(func() -> void: Sfx.play_at("shell_in", global_position, -6.0))


func carrying() -> bool:
	return inventory.owned[WeaponDefs.LEVER]


func rifle_selected() -> bool:
	return inventory.current == WeaponDefs.LEVER


func _update_rifle(delta: float) -> void:
	if dead or vehicle or riding or is_instance_valid(_entry_car) or _exit != null or is_swimming() or body.is_down() or in_train():
		if rifle_selected():
			inventory.select(WeaponDefs.FISTS)
		gun_draw = 0.0
		gun_aim = 0.0
		_cycle = -1.0
	var holding := rifle_selected()
	var climb_hands := _vault_t >= 0.0 and not _ledge.is_empty()
	var one_hand := holding and (rolling() or (_vault_t >= 0.0 and _ledge.is_empty()))
	var ready := holding and not browsing and not climb_hands
	if ready and gun_draw == 0.0:
		Sfx.play_at("draw", global_position, -8.0)
	var quick := Input.is_action_pressed("aim") or _stick_aim
	var span := (DRAW_AIM_TIME if quick else DRAW_TIME) if ready else HOLSTER_TIME
	gun_draw = move_toward(gun_draw, 1.0 if ready else 0.0, delta / span)
	var settling := aiming and holding and gun_draw >= AIM_FROM
	gun_aim = move_toward(gun_aim, 1.0 if settling else 0.0, delta / (SETTLE_TIME if settling else 0.2))
	var unsteady := clampf(Vector2(velocity.x, velocity.z).length() / (walk_speed * AIM_PACE), 0.0, 1.0)
	bloom = move_toward(bloom, unsteady, delta * (4.0 if unsteady > bloom else 1.3))
	if not ready or one_hand:
		inventory.cancel_reload()
	if _shot_w >= 0:
		_shot_t += delta
		if not aiming or not ready or one_hand or _shot_t > SHOT_GIVE_UP:
			inventory.mag[_shot_w] += 1
			inventory.cooldown = 0.0
			inventory.changed.emit()
			_shot_w = -1
	_step_lever(delta)
	var working := _shot_w >= 0 or (_cycle >= 0.0 and _cycle < LEVER_DONE_AT)
	if working and holding and inventory.reload_t > 0.0:
		inventory.reload_t = float(WeaponDefs.get_def(WeaponDefs.LEVER)["reload"])
	rifle.draw = gun_draw
	rifle.aim = gun_aim
	rifle.cycle_t = _cycle
	rifle.reloading = holding and inventory.reload_t > 0.0 and not working
	rifle.one_hand_on = one_hand
	rifle.blocked = move_toward(rifle.blocked, 1.0 if _gun_blocked and holding else 0.0, delta / BLOCK_TIME)
	var climbing := is_instance_valid(_entry_car) and _entry_time >= 0.0 and not _entry_car.two_wheel
	if _exit != null:
		climbing = not (is_instance_valid(_exit.vehicle) and _exit.vehicle.two_wheel)
	rifle.set_state(carrying() and not climbing, global_basis.inverse() * velocity, delta)
	body.stride_k = 1.0 - 0.2 * gun_aim
	if camera is TopDownCamera:
		var reach := clampf(Vector2(aim_point.x - global_position.x, aim_point.z - global_position.z).length(), 0.0, 10.0)
		(camera as TopDownCamera).aim_lead = Vector3(_aim_dir.x, 0.0, _aim_dir.y) * reach * 0.3 * gun_aim


func _step_lever(delta: float) -> void:
	if _cycle < 0.0:
		return
	var before := _cycle
	_cycle += delta
	if before < LEVER_OPEN_AT and _cycle >= LEVER_OPEN_AT:
		Sfx.play_at("lever_open", global_position, -3.0)
		if Combat.inst:
			Combat.inst.shot_fx().eject(rifle.port(), rifle.right_axis())
	if before < LEVER_CLOSE_AT and _cycle >= LEVER_CLOSE_AT:
		Sfx.play_at("lever_close", global_position, -3.0)
	if _cycle >= float(WeaponDefs.get_def(WeaponDefs.LEVER)["rate"]):
		_cycle = -1.0


func _update_body() -> void:
	var on_foot := vehicle == null and riding == null
	var gun := WeaponDefs.is_gun(inventory.current)
	body.set_aim(aiming and gun and on_foot and not rolling() and _tumble_t <= 0.0, true)
	if aiming and on_foot and not rolling():
		body.look_at_point(aim_point, 0.25)
	if aiming and gun and on_foot:
		body.set_aim_target(aim_point.lerp(_chest_of(_focus_on), smoothstep(0.0, 1.0, focus)) if focus > 0.0 and is_instance_valid(_focus_on) else aim_point)
	else:
		body.clear_aim_target()


func _on_body_settled() -> void:
	if not dead:
		return
	global_position = Terrain.at(body.ground_pos())
	add_child(Combat.make_puddle())


func _knockdown(push: Vector3, lift: float, ignore: PhysicsBody3D) -> void:
	_cancel_entry()
	_cancel_vault()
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


func in_train() -> bool:
	return rider != null and rider.active


func train_use() -> bool:
	if rider == null or rider.system == null:
		return false
	return rider.system.use_outside()


func train_prompt() -> String:
	if rider == null or rider.system == null:
		return ""
	return rider.system.train_prompt()


func can_interact() -> bool:
	if browsing or dead or phone_input_locked or _busy or vehicle != null or riding != null or is_instance_valid(_entry_car) or in_train():
		return false
	if water_state != WaterState.DRY or _tumble_t > 0.0 or _roll_t > 0.0 or _vault_t >= 0.0 or body.is_down() or aiming:
		return false
	return Wanted.inst == null or Wanted.inst.stars() == 0


func vehicle_in_reach() -> bool:
	for node in get_tree().get_nodes_in_group("vehicles"):
		var v := node as Vehicle
		if _entry_available(v) and absf(v.global_position.y - global_position.y) <= 2.0 and _dist_to_vehicle(v) < enter_range:
			return true
	return false


func hold_at(at: Vector2, yaw: float, delta: float) -> void:
	var cur := Vector2(global_position.x, global_position.z).move_toward(at, 3.5 * delta)
	global_position.x = cur.x
	global_position.z = cur.y
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-8.0 * delta))
	velocity = Vector3.ZERO
	_snap_ground(delta)


func rolling() -> bool:
	return _roll_t > 0.0


func _bag_available() -> bool:
	return not (dead or phone_input_locked or _busy or vehicle or riding or is_instance_valid(_entry_car)
		or in_train() or _exit != null or _vault_t >= 0.0 or duel.committed()
		or _entry_requested or water_state != WaterState.DRY or _tumble_t > 0 or rolling()
		or body.is_down() or aiming or (interact and interact.holding()) or inventory.reload_t > 0
		or inventory.cooldown > 0 or velocity.length() > 0.05)


func close_bag() -> void:
	if browsing:
		browsing = false
		bag_ui.hide()


func _input(event: InputEvent) -> void:
	if browsing:
		if event.is_action_pressed("inventory") or event.is_action_pressed("pause"):
			close_bag()
		elif bag_ui.visible:
			bag_ui.handle(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_stick_aim = false
	if phone_input_locked:
		return
	if not is_instance_valid(_entry_car):
		return
	if event.is_action_pressed("enter_vehicle") or event.is_action_pressed("dodge"):
		_entry_cancel_requested = true
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if dead or phone_input_locked:
		return
	if in_train():
		if event.is_action_pressed("enter_vehicle"):
			rider.use()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		if Hud.inst and Hud.inst.minimap.big:
			return
		var move := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if _bag_available() and move.is_zero_approx() and not Input.is_action_pressed("fire") and not Input.is_action_pressed("aim"):
			browsing = true
		elif Hud.inst:
			Hud.inst.toast("Stand still")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("board_bus") and not _busy and vehicle == null and not is_instance_valid(_entry_car):
		if riding:
			_alight()
		else:
			_try_board()
		return
	if event.is_action_pressed("enter_vehicle") and not _busy and riding == null:
		if vehicle:
			_exit_vehicle()
		else:
			_entry_requested = true
		return
	if event.is_action_pressed("weapon_next"):
		inventory.cycle(1)
	elif event.is_action_pressed("weapon_prev"):
		inventory.cycle(-1)
	elif event.is_action_pressed("reload"):
		if not rifle_selected() or gun_draw >= 1.0:
			inventory.start_reload()
	else:
		for i in WeaponDefs.PLAYER.size():
			if event.is_action_pressed("weapon_%d" % (i + 1)):
				inventory.select(WeaponDefs.PLAYER[i])


func _physics_process(delta: float) -> void:
	move_intent = Vector2.ZERO
	var t0 := Prof.t()
	_player_step(delta)
	var on_foot := vehicle == null and riding == null and not dead
	_slide = move_toward(_slide, 1.0 if _sliding and on_foot else 0.0, delta * 4.0)
	body.slide = _slide
	_update_rifle(delta)
	_bag_dt += delta
	if _bag_frame != Engine.get_process_frames() or _bag_dt > 0.06:
		_bag_frame = Engine.get_process_frames()
		bag.update_pose(body, body.global_basis.inverse() * velocity, browsing, _bag_dt)
		_bag_dt = 0.0
	if browsing and bag.progress >= 1.0 and not bag_ui.visible:
		bag_ui.open()
	Prof.add(&"player", t0)


var _bag_dt := 0.0
var _bag_frame := -1


func _sync_interpolation() -> void:
	var want := Node.PHYSICS_INTERPOLATION_MODE_OFF if (vehicle or riding or in_train()) else Node.PHYSICS_INTERPOLATION_MODE_ON
	if physics_interpolation_mode != want:
		physics_interpolation_mode = want
		reset_physics_interpolation()


func _player_step(delta: float) -> void:
	_sync_interpolation()
	if dead:
		duel.interrupt()
		return
	if duel.pause > 0.0:
		duel.pause -= delta
		return
	if vehicle or riding or _busy or is_instance_valid(_entry_car) or body.is_down() or inventory.current != duel.weapon or phone_input_locked:
		duel.interrupt()
	if duel.advance(delta, body) and Combat.inst:
		duel.connected = Combat.inst.melee(self, duel.weapon, "player", duel)
	invuln = maxf(0.0, invuln - delta)
	hurt_t = maxf(0.0, hurt_t - delta)
	calm_t += delta
	_jack_hint_scan(delta)
	inventory.tick(delta)
	if browsing and not _bag_available():
		close_bag()
	if browsing:
		velocity = Vector3.ZERO
		return
	var care := max_hp * Growth.mod("self_care", 0.25)
	if calm_t > 5.0 and hp < care:
		hp = minf(hp + 4.0 * delta, care)
	if _busy:
		return
	if _entry_requested:
		_entry_requested = false
		if is_instance_valid(_entry_car):
			_entry_cancel_requested = true
		elif interact != null and interact.holding():
			interact.stand()
		elif vehicle == null and riding == null and _vault_t < 0.0:
			_try_enter()
			if not is_instance_valid(_entry_car) and interact != null:
				interact.use()
	if is_instance_valid(_entry_car):
		_step_entry(delta)
		return
	if _entry_time >= 0.0 or not _entry_path.is_empty():
		_cancel_entry()
	_update_aim(delta)
	_update_target(delta)
	_update_body()
	if in_train():
		rider.step(delta)
		return
	if riding:
		if not is_instance_valid(riding):
			riding = null
			visible = true
			_set_collisions(true)
			return
		global_position = riding.global_position
		return
	if vehicle:
		if not is_instance_valid(vehicle):
			vehicle = null
			visible = true
			_set_collisions(true)
			return
		global_position = vehicle.global_position
		if phone_input_locked:
			vehicle.clear_controls()
			_update_horn(delta, false)
			return
		_seat_time += delta
		_apply_drive_input()
		_update_horn(delta, Input.is_action_pressed("horn"))
		if Input.is_action_just_pressed("signal_left"):
			vehicle.toggle_indicator(-1)
		if Input.is_action_just_pressed("signal_right"):
			vehicle.toggle_indicator(1)
		if Input.is_action_just_pressed("hazard_lights"):
			vehicle.toggle_indicator(2)
		return
	_update_horn(delta, false)
	if interact != null and interact.holding():
		velocity = Vector3.ZERO
		return
	_move_on_foot(delta)
	if not phone_input_locked:
		_attack_on_foot()


func _apply_drive_input() -> void:
	var t := Input.get_action_strength("move_up")
	var b := Input.get_action_strength("move_down")
	var s := Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	vehicle.set_controls(t, b, s, Input.is_action_pressed("handbrake"))
	vehicle.sprint_want = vehicle.kind == "bike" and Input.is_action_pressed("run")


const WALK_TURN := 3.6
const RUN_TURN := 2.7
const TURN_RAMP := 24.0
const BACK_PACE := 0.7

var _turn_rate := 0.0
var _move_latch := InputLatch.new()
var move_intent := Vector2.ZERO


func turns_with_keys() -> bool:
	return Settings.walk_mode == Settings.WalkMode.CHARACTER and not InteriorState.active and not in_train()


func _walk_dir(delta: float) -> Vector2:
	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if phone_input_locked:
		raw = Vector2.ZERO
	if aiming or not turns_with_keys():
		_turn_rate = 0.0
		return _move_latch.map(raw, _view_yaw())
	var top := lerpf(WALK_TURN, RUN_TURN, clampf((velocity.length() - walk_speed) / (run_speed - walk_speed), 0.0, 1.0))
	_turn_rate = move_toward(_turn_rate, -raw.x * top, TURN_RAMP * delta)
	if _roll_t <= 0.0 and not _sliding:
		rotation.y = wrapf(rotation.y + _turn_rate * delta, -PI, PI)
	return Vector2.UP.rotated(-rotation.y) * -raw.y


func _view_yaw() -> float:
	if camera is TopDownCamera:
		return (camera as TopDownCamera).input_yaw()
	return 0.0


func _update_aim(delta: float) -> void:
	if phone_input_locked:
		aiming = false
		_aim_hold = 0.0
		_gun_blocked = false
		return
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	var origin := target_position()
	if stick.length() > 0.3:
		_stick_aim = true
		_aim_dir = stick.normalized().rotated(-_view_yaw())
		_aim_hold = 0.3
	if _stick_aim:
		aim_point = origin + Vector3(_aim_dir.x, 0, _aim_dir.y) * 12.0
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
	var able := water_state != WaterState.SWIM and _vault_t < 0.0 and not rolling() and vehicle == null and riding == null and not browsing
	if able and not rifle_selected() and carrying() and Input.is_action_just_pressed("aim"):
		inventory.select(WeaponDefs.LEVER)
	if rifle_selected():
		var want := able and (Input.is_action_pressed("aim") or (_stick_aim and _aim_hold > 0.0))
		_probe_gun(able, want)
		aiming = want and gun_draw >= AIM_FROM and not _gun_blocked
	else:
		_gun_blocked = false
		aiming = (Input.is_action_pressed("aim") or Input.is_action_pressed("fire") or _aim_hold > 0.0) and water_state != WaterState.SWIM and _vault_t < 0.0


func _probe_gun(able: bool, want: bool) -> void:
	if not able:
		_gun_blocked = false
		return
	var unit: float = rifle.unit
	var fwd := Vector3(_aim_dir.x, 0.0, _aim_dir.y) if want else -global_basis.z
	var right := fwd.cross(Vector3.UP).normalized()
	var from := global_position + right * 0.11 * unit + Vector3.UP * 1.545 * unit
	var to := from + fwd * 1.08 * unit
	if not want:
		from = global_position + right * 0.13 * unit + Vector3.UP * 1.065 * unit
		to = global_position - right * 0.27 * unit + Vector3.UP * 1.065 * unit + fwd * 0.93 * unit
	to += (to - from).normalized() * (BLOCK_LEAVE if _gun_blocked else BLOCK_ENTER)
	_gun_blocked = false
	for side: float in [0.0, -0.05, 0.05]:
		if _gun_ray(from + right * side, to + right * side):
			_gun_blocked = true
			break
	if _gun_blocked:
		var over := global_position + fwd * 0.3
		rifle.overhead = _gun_ray(over + Vector3.UP * 1.4 * unit, over + Vector3.UP * 2.1 * unit)


func _gun_ray(from: Vector3, to: Vector3) -> bool:
	var skip: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2, skip)
	var space := get_world_3d().direct_space_state
	for i in 3:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return false
		var car := hit["collider"] as Vehicle
		if car == null or car.body_height > LOW_HULL:
			return true
		skip.append(car.get_rid())
		q.exclude = skip
	return true


func _chest_of(b: CharBody) -> Vector3:
	if b.is_riding() and b.get_parent() is BikeRider:
		return (b.get_parent() as BikeRider).chest_position()
	return b.global_position + Vector3(0.0, CHEST_AT * CharLook.VIS, 0.0)


func _update_focus(delta: float) -> void:
	if not is_instance_valid(_focus_on):
		_focus_on = null
		focus = 0.0
	var on := aiming and rifle_selected() and target != null and gun_aim >= 1.0 and gun_draw >= 1.0
	if on and (target == _focus_on or focus <= 0.0):
		_focus_on = target
		var cap := 1.0 - FOCUS_MOVE * clampf(Vector2(velocity.x, velocity.z).length() / (walk_speed * AIM_PACE), 0.0, 1.0)
		focus = move_toward(focus, cap, delta / FOCUS_TIME if cap > focus else delta * 2.0)
	else:
		focus = move_toward(focus, 0.0, delta * FOCUS_DECAY)
	rifle.focus = smoothstep(0.0, 1.0, focus) if _focus_on != null else 0.0
	if rifle.focus <= 0.0:
		return
	rifle.focus_point = _chest_of(_focus_on)
	var to := Vector2(rifle.focus_point.x - global_position.x, rifle.focus_point.z - global_position.z)
	if aiming and to.length() > 0.2:
		_aim_dir = _aim_dir.slerp(to.normalized(), rifle.focus).normalized()


func shot_accuracy() -> float:
	var spread := float(WeaponDefs.get_def(WeaponDefs.LEVER)["spread"])
	var accuracy := lerpf(1.0 - bloom * 0.45, (2.0 * spread + 0.12) / (spread + 0.12), focus)
	return minf(accuracy, SHAKE_ACCURACY) if Growth.shaking() else accuracy


func _update_target(delta: float) -> void:
	var prev := target
	target = null
	var keep := is_instance_valid(prev) and not prev.dead and prev.is_visible_in_tree()
	if _gun_blocked:
		_target_hold = 0.0
	if aiming:
		_target_hold = 0.3
	else:
		_target_hold = maxf(0.0, _target_hold - delta)
		if keep and _target_hold > 0.0:
			target = prev
	if aiming:
		var best := 1.1
		for o in CharBody.all:
			var b := o as CharBody
			if b == null or b == body or b.dead or not b.is_visible_in_tree():
				continue
			var p := b.global_position
			if b.is_riding():
				var rider := b.get_parent() as BikeRider
				if not is_instance_valid(rider) or not is_instance_valid(rider.vehicle) or rider.vehicle.driver == self:
					continue
				p = rider.chest_position()
			var dd := Vector2(p.x - aim_point.x, p.z - aim_point.z).length()
			if dd < best:
				best = dd
				target = b
	_update_focus(delta)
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
		CharMesh.set_outline(b.skel, ease(a, 0.4), ease(a, 0.4))


func _snap_ground(delta: float) -> void:
	if InteriorState.active:
		water_state = WaterState.DRY
		global_position.y = InteriorState.floor_y
		return
	var was_swimming := is_swimming()
	if Terrain.has_water():
		_update_water(delta)
	else:
		water_state = WaterState.DRY
	var snap := was_swimming != is_swimming()
	var bob := sin(_bob_t * 3.0) * 0.04
	var y := WaterState.foot_y(global_position, water_state, _surface, 0.0 if snap else delta, bob)
	var falling := not snap and delta > 0.0 and water_state == WaterState.DRY and global_position.y - y > (0.0 if _fall_v > 0.0 else DROP_FROM)
	_fall_v = _fall_v + 9.8 * delta if falling else 0.0
	global_position.y = maxf(y, global_position.y - _fall_v * delta) if falling else y


func _place_on_surface(pos: Vector3) -> void:
	global_position = pos
	_snap_ground(0.0)
	reset_physics_interpolation()


func is_swimming() -> bool:
	return water_state == WaterState.SWIM


func _update_water(delta: float) -> void:
	var p := global_position
	var ns := WaterState.char_state(WaterState.depth_at(p.x, p.z), water_state)
	if ns != water_state:
		water_state = ns
		if ns != WaterState.DRY:
			Splash.burst(p.x, p.z, Splash.Kind.BIG if ns == WaterState.SWIM else Splash.Kind.SPLASH, 0.6)
	if water_state == WaterState.DRY:
		_splash_t = 0.0
		return
	if water_state == WaterState.SWIM:
		_bob_t += delta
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
		_stop_engine_audio()
	elif riding == v:
		riding = null
	else:
		return
	_tumble_t = 0.0
	velocity = Vector3.ZERO
	_place_on_surface(spot)
	visible = true
	_set_collisions(true)
	vehicle_changed.emit(null)


func _move_on_foot(delta: float) -> void:
	_roll_cd = maxf(0.0, _roll_cd - delta)
	_vault_wait = maxf(0.0, _vault_wait - delta)
	if _vault_t >= 0.0:
		_step_vault(delta)
		return
	if _tumble_t > 0.0:
		velocity = Vector3.ZERO
		_loco.vel = Vector2.ZERO
		if body.is_ragdoll():
			global_position = Terrain.at(body.ground_pos())
		elif not body.is_down():
			_tumble_t = 0.0
			_knock = Vector3.ZERO
		return
	var dir := _walk_dir(delta)
	var steering := turns_with_keys() and not aiming
	var backing := steering and Input.get_axis("move_up", "move_down") > 0.1
	if _roll_t > 0.0:
		_roll_t -= delta
		velocity = Vector3(_roll_dir.x, 0, _roll_dir.y) * roll_speed
		_loco.vel = _roll_dir * walk_speed
		_loco_frame = Engine.get_physics_frames()
		var from := global_position
		move_and_slide()
		_hold_ledge(from)
		_snap_ground(delta)
		if _body_embedded():
			global_position = _roll_safe
			_roll_t = 0.0
			velocity = Vector3.ZERO
			_loco.vel = Vector2.ZERO
		else:
			_roll_safe = global_position
		return
	if duel.stun > 0.0:
		velocity = _knock
		_knock = _knock.move_toward(Vector3.ZERO, 18.0 * delta)
		var from := global_position
		move_and_slide()
		_hold_ledge(from)
		_snap_ground(delta)
		return
	if not phone_input_locked and Input.is_action_just_pressed("dodge") and dir.length() <= 0.2 and duel.ready() and _roll_cd <= 0.0 and stamina >= 10.0:
		duel.guard = 0.5
		_roll_cd = 0.8
		stamina -= 10.0
		body.play(CharBody.Gesture.GUARD, duel.guard)
	if Input.is_action_just_pressed("dodge"):
		var heading := dir if dir.length() > 0.2 else Vector2(-sin(rotation.y), -cos(rotation.y))
		var up := _ledge_ahead(heading)
		if not up.is_empty():
			_start_ledge(up)
			return
	if not duel.committed() and duel.recovery <= 0.0 and Input.is_action_just_pressed("dodge") and _roll_cd <= 0.0 and stamina >= 25.0 and dir.length() > 0.2 and water_state == WaterState.DRY:
		_roll_t = 0.35 * (CARRY_ROLL if carrying() else 1.0)
		_roll_cd = 0.7
		_roll_dir = dir.normalized()
		_roll_safe = global_position
		stamina -= 25.0
		rotation.y = atan2(-_roll_dir.x, -_roll_dir.y)
		body.play(CharBody.Gesture.ROLL, _roll_t)
		Sfx.play_at("throw", global_position, -10.0)
		return
	move_intent = dir
	var free_stride := not aiming and not duel.committed() and duel.recovery <= 0.0 and duel.guard <= 0.0
	var running := free_stride and not backing and Input.is_action_pressed("run") and dir.length() > 0.1 and not _exhausted and water_state == WaterState.DRY
	var night := Atmosphere.night > 0.5
	var run_cost := Growth.mod("night_run_cost") if night else 1.0
	if running:
		stamina = maxf(0.0, stamina - 12.0 * run_cost * delta)
		if stamina <= 0.0:
			_exhausted = true
	else:
		stamina = minf(100.0, stamina + 18.0 * (1.0 if night else Growth.mod("day_recovery")) * delta)
		if stamina > 25.0:
			_exhausted = false
	var spd := run_speed * (CARRY_PACE if carrying() else 1.0) if running else walk_speed
	if backing:
		spd *= BACK_PACE
	if aiming:
		spd = minf(spd, walk_speed * (AIM_PACE if rifle_selected() else 0.95))
	elif rifle_selected():
		spd = minf(spd, run_speed * READY_PACE)
	if duel.committed() or duel.recovery > 0.0 or duel.guard > 0.0:
		spd = minf(spd, 1.65)
	spd *= WaterState.speed_k(water_state, spd) * folk.slow
	_update_slope(delta)
	spd *= slope_speed(_slope, dir)
	spd *= 1.0 - clampf((inventory.weight() - 4.0) / 60.0, 0.0, 0.12)
	if running:
		stamina = maxf(0.0, stamina - 14.0 * run_cost * maxf(_slope.dot(dir), 0.0) * delta)
	var frame := Engine.get_physics_frames()
	if frame - _loco_frame > 2:
		_loco.snap(rotation.y)
	_loco_frame = frame
	_loco.heading = rotation.y
	var agility := CARRY_TURN if carrying() else 1.0
	_loco.turn_idle = 16.0 * agility
	_loco.turn_run = 9.0 * agility
	_loco.turn_acc = 135.0 * agility
	var flow := _loco.step(dir, spd * dir.length(), delta, aiming or steering)
	if _sliding:
		var down := -_slope.normalized()
		var theta := atan(_slope.length())
		var pull := 9.8 * maxf(sin(theta) - 0.45 * cos(theta), 0.0)
		_slide_speed = minf(maxf(_slide_speed, _loco.vel.dot(down)) + pull * delta, SLIDE_MAX)
		flow = down * _slide_speed + (dir - down * dir.dot(down)) * 1.6
		_loco.vel = flow
	else:
		_slide_speed = 0.0
	velocity = Vector3(flow.x, 0, flow.y) + _knock
	var knock := _knock
	_knock = _knock.move_toward(Vector3.ZERO, 18.0 * delta)
	var before := global_position
	move_and_slide()
	var stopped := _hold_ledge(before)
	_push_props(Vector3(flow.x, 0.0, flow.y))
	folk.step(self, delta)
	var actual := (global_position - before) / delta if stopped else get_real_velocity()
	var held := Vector2(actual.x - knock.x, actual.z - knock.z)
	if held.length_squared() < flow.length_squared():
		_loco.vel = held
	_snap_ground(delta)
	if aiming:
		var facing := atan2(-_aim_dir.x, -_aim_dir.y)
		if rifle_selected():
			var turn := angle_difference(rotation.y, facing) * (1.0 - exp(-12.0 * delta))
			rotation.y += clampf(turn, -6.5 * delta, 6.5 * delta)
		else:
			rotation.y = facing
		_loco.snap(rotation.y, _loco.vel)
	elif steering:
		_facing = Vector2.UP.rotated(-rotation.y)
		_loco.snap(rotation.y, _loco.vel)
	elif dir.length() > 0.1:
		_facing = dir.normalized()
		rotation.y = _loco.heading
	_update_vault_push(dir, delta)


static func slope_speed(grad: Vector2, dir: Vector2) -> float:
	if dir.length_squared() < 0.0001:
		return 1.0
	var d := dir.normalized()
	var along := grad.dot(d)
	var k := 1.0 / (1.0 + 1.25 * along) if along > 0.0 else 1.0 - 0.5 * smoothstep(0.18, 0.85, -along)
	return k * (1.0 - 0.14 * minf(absf(grad.cross(d)), 1.0))


func _update_slope(delta: float) -> void:
	var raw := Vector2.ZERO
	if not InteriorState.active and water_state == WaterState.DRY:
		var p := global_position
		var at := Vector2(p.x, p.z)
		raw = Vector2(_rise_across(at, Vector2(0.6, 0.0)), _rise_across(at, Vector2(0.0, 0.6))) / 1.2
	_slope = _slope.lerp(raw.limit_length(1.6), 1.0 - exp(-10.0 * delta))
	_sliding = _slope.length() > (SLIDE_END if _sliding else SLIDE_FROM) and not _on_ledge()


func _rise_across(at: Vector2, half: Vector2) -> float:
	var a := at - half
	var b := at + half
	var rise := WorldChunk.ground_height(b.x, b.y) - WorldChunk.ground_height(a.x, a.y)
	if absf(rise) > VaultProbe.LEDGE_STEP and VaultProbe.stepped(a if rise > 0.0 else b, b if rise > 0.0 else a):
		return 0.0
	return rise


func _on_ledge() -> bool:
	var p := global_position
	var up := _slope.normalized() * 0.6
	var here := WorldChunk.ground_height(p.x, p.z)
	return minf(WorldChunk.ground_height(p.x + up.x, p.z + up.y) - here, here - WorldChunk.ground_height(p.x - up.x, p.z - up.y)) < 0.6 * LEDGE_GRADE


func _vault_obstacle(dir: Vector2) -> Vector3:
	if dir.length() < 0.3 or phone_input_locked or body.is_down() or duel.committed() or duel.recovery > 0.0 or _vault_wait > 0.0:
		return Vector3.ZERO
	var want := Vector3(dir.x, 0.0, dir.y).normalized()
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if not VaultProbe.solid(c.get_collider()):
			continue
		var n := c.get_normal()
		n.y = 0.0
		if n.length_squared() < 0.01:
			continue
		n = n.normalized()
		if want.dot(-n) >= 0.55:
			return -n
	return Vector3.ZERO


func _hold_ledge(before: Vector3) -> bool:
	if InteriorState.active or is_swimming():
		return false
	var kept := VaultProbe.hold(before, global_position)
	if kept.is_equal_approx(global_position):
		return false
	global_position = kept
	return true


func _ledge_ahead(dir: Vector2) -> Dictionary:
	if dir.length() < 0.3 or phone_input_locked or body.is_down() or duel.committed() or duel.recovery > 0.0 or _vault_wait > 0.0:
		return {}
	if InteriorState.active or water_state != WaterState.DRY:
		return {}
	return VaultProbe.ledge(get_world_3d().direct_space_state, global_position, dir)


func _start_ledge(plan: Dictionary) -> void:
	var load_k := clampf((inventory.weight() - 4.0) / 30.0, 0.0, 1.0) * 0.08 + (0.07 if carrying() else 0.0)
	_ledge = plan
	_vault_from = global_position
	_vault_to = plan["to"]
	var low := float(plan["rise"]) < LOW_LEDGE
	_vault_dur = minf((LOW_LEDGE_DUR if low else float(plan["dur"])) + load_k, LEDGE_DUR_CAP)
	body.ledge_low = low
	body.ledge_normal = plan["normal"]
	body.ledge_from = global_position
	body.ledge_to = plan["to"]
	_vault_climb = false
	_vault_t = 0.0
	_vault_push = 0.0
	_fall_v = 0.0
	collision_mask = 0
	velocity = Vector3.ZERO
	_loco.vel = Vector2.ZERO
	_knock = Vector3.ZERO
	body.play(CharBody.Gesture.CLIMB, _vault_dur)
	body.ledge_u = 0.0
	body.ledge_point = plan["lip"]


func _step_ledge(delta: float) -> void:
	_vault_t += delta
	var s := clampf(_vault_t / _vault_dur, 0.0, 1.0)
	var normal: Vector3 = _ledge["normal"]
	var whole := Vector2(_vault_to.x - _vault_from.x, _vault_to.z - _vault_from.z).length()
	var near := clampf(float(_ledge["edge"]) - 0.28, 0.0, whole)
	var more := whole - near
	var rise := _vault_to.y - _vault_from.y
	var run_keys := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.2, near), Vector2(0.36, near), Vector2(0.58, near + more * 0.12),
		Vector2(0.72, near + more * 0.45), Vector2(0.9, near + more * 0.92), Vector2(1.0, whole)])
	var rise_keys: PackedVector2Array
	if body.ledge_low:
		run_keys = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.2, whole * 0.2), Vector2(0.5, whole * 0.5), Vector2(0.8, whole * 0.85), Vector2(1.0, whole)])
		rise_keys = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.18, 0.0), Vector2(0.5, rise * 0.45), Vector2(0.82, rise), Vector2(1.0, rise)])
	else:
		var hang := clampf(rise - 1.6, 0.0, rise)
		rise_keys = PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.2, hang), Vector2(0.32, hang), Vector2(0.56, maxf(rise - 0.75, hang)),
			Vector2(0.72, maxf(rise - 0.28, hang)), Vector2(0.9, rise), Vector2(1.0, rise)])
	var flat := _vault_from + normal * eased(run_keys, s)
	global_position = Vector3(flat.x, _vault_from.y + eased(rise_keys, s), flat.z)
	rotation.y = lerp_angle(rotation.y, atan2(-normal.x, -normal.z), 1.0 - exp(-18.0 * delta))
	velocity = Vector3.ZERO
	body.ledge_u = s
	if s >= 1.0:
		_finish_vault()


static func eased(keys: PackedVector2Array, s: float) -> float:
	var i := 0
	while i < keys.size() - 2 and s > keys[i + 1].x:
		i += 1
	var a := keys[i]
	var b := keys[i + 1]
	var h := b.x - a.x
	var t := clampf((s - a.x) / h, 0.0, 1.0)
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * a.y + (t3 - 2.0 * t2 + t) * h * _key_slope(keys, i) \
		+ (3.0 * t2 - 2.0 * t3) * b.y + (t3 - t2) * h * _key_slope(keys, i + 1)


static func _key_slope(keys: PackedVector2Array, i: int) -> float:
	if i <= 0 or i >= keys.size() - 1:
		return 0.0
	var before := (keys[i].y - keys[i - 1].y) / (keys[i].x - keys[i - 1].x)
	var after := (keys[i + 1].y - keys[i].y) / (keys[i + 1].x - keys[i].x)
	return 0.0 if before * after <= 0.0 else 2.0 * before * after / (before + after)


func _drop_ledge() -> void:
	_ledge = {}
	body.ledge_u = -1.0


func _flinch_off_ledge() -> void:
	if _vault_t < 0.0 or _ledge.is_empty() or _vault_t / _vault_dur >= 0.6:
		return
	_cancel_vault()
	body.stop_gesture(CharBody.Gesture.CLIMB)
	_vault_wait = VAULT_RETRY


func _update_vault_push(dir: Vector2, delta: float) -> void:
	var up := _ledge_ahead(dir)
	if not up.is_empty() and float(up["edge"]) <= VaultProbe.LEDGE_KEEP + LEDGE_TOUCH:
		_vault_push += delta
		if _vault_push >= LEDGE_PUSH_TIME:
			_start_ledge(up)
		return
	var fwd := _vault_obstacle(dir)
	if fwd == Vector3.ZERO:
		_vault_push = 0.0
		return
	_vault_push += delta
	if _vault_push < VAULT_PUSH_TIME:
		return
	_vault_push = 0.0
	if not _start_vault(fwd):
		_vault_wait = VAULT_RETRY


func _start_vault(fwd: Vector3) -> bool:
	var swim := is_swimming()
	var plan := VaultProbe.plan(get_world_3d().direct_space_state, global_position, fwd, swim)
	if plan.is_empty():
		return false
	_drop_ledge()
	_vault_from = global_position
	_vault_to = plan["to"]
	_vault_dur = float(plan["dur"]) * (CARRY_VAULT if carrying() else 1.0)
	_vault_climb = swim
	_vault_lift = maxf(0.15, float(plan["top"]) + 0.2 - (_vault_from.y + _vault_to.y) * 0.5)
	_vault_t = 0.0
	collision_mask = 0
	velocity = Vector3.ZERO
	_loco.vel = Vector2.ZERO
	_knock = Vector3.ZERO
	body.play(CharBody.Gesture.CLIMB if swim else CharBody.Gesture.VAULT, _vault_dur)
	if swim:
		Splash.burst(global_position.x, global_position.z, Splash.Kind.BIG, 0.5)
	return true


func _step_vault(delta: float) -> void:
	if not _ledge.is_empty():
		_step_ledge(delta)
		return
	_vault_t += delta
	var s := clampf(_vault_t / _vault_dur, 0.0, 1.0)
	var hs := s
	var y := 0.0
	if _vault_climb:
		hs = smoothstep(0.45, 1.0, s)
		y = lerpf(_vault_from.y, _vault_to.y, smoothstep(0.0, 0.75, s))
	else:
		y = lerpf(_vault_from.y, _vault_to.y, s) + _vault_lift * sin(PI * s)
	var flat := _vault_from.lerp(_vault_to, hs)
	global_position = Vector3(flat.x, y, flat.z)
	var d := _vault_to - _vault_from
	rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-18.0 * delta))
	velocity = Vector3.ZERO
	if s >= 1.0:
		_finish_vault()


func _finish_vault() -> void:
	var climbed := not _ledge.is_empty()
	_drop_ledge()
	_vault_t = -1.0
	collision_mask = BODY_MASK
	global_position = _vault_to
	if not VaultProbe.is_free(get_world_3d().direct_space_state, _vault_to):
		global_position = _vault_from
	_snap_ground(0.0)
	_vault_wait = 0.3
	_vault_push = 0.0
	body.land(0.2 if climbed else 0.55)
	velocity = Vector3.ZERO


func _cancel_vault() -> void:
	if _vault_t >= 0.0:
		_vault_t = -1.0
		collision_mask = BODY_MASK
		_drop_ledge()


func _attack_on_foot() -> void:
	if not duel.ready() or rolling() or _tumble_t > 0.0 or _vault_t >= 0.0 or water_state == WaterState.SWIM:
		return
	if rifle_selected():
		_fire_rifle()
		return
	if not Input.is_action_pressed("fire") or Combat.inst == null:
		return
	rotation.y = atan2(-_aim_dir.x, -_aim_dir.y)
	_aim_hold = 0.5
	if inventory.try_use():
		duel.start(_combo as Close.Strike, inventory.current, randf_range(0.04, 0.13), body)
		_combo = (_combo + 1) % 4


func _fire_rifle() -> void:
	var held := Input.is_action_pressed("fire")
	var pressed := Input.is_action_just_pressed("fire")
	if not held:
		_dry = false
	if Combat.inst == null or not aiming or gun_aim < 1.0 or gun_draw < 1.0 or _shot_w >= 0:
		_click = false
		return
	var w := inventory.current
	var early := float(WeaponDefs.get_def(w)["rate"]) * QUICK_CUT
	var left := inventory.cooldown
	if pressed and left <= early + CLICK_BUFFER:
		_click = true
	var clicked := _click and left <= early
	var repeat := held and not _dry and left <= 0.0 and inventory.mag[w] > 0 and inventory.reload_t <= 0.0
	if not clicked and not repeat:
		return
	_click = false
	inventory.cooldown = 0.0
	if not inventory.try_use():
		if inventory.mag[w] == 0:
			_dry = true
			Sfx.play_at("dry_click", global_position, -2.0)
		return
	_shot_w = w
	_shot_t = 0.0


func _off_target() -> float:
	return absf(angle_difference(rotation.y, atan2(-_aim_dir.x, -_aim_dir.y)))


func _shot_ready() -> bool:
	if _shot_w < 0 or Combat.inst == null or not aiming or gun_aim < 1.0 or gun_draw < 1.0 or not rifle.steady():
		return false
	return _off_target() <= SHOT_ON_TARGET or _shot_t >= SHOT_WAIT


func _release_shot() -> void:
	var w := _shot_w
	_shot_w = -1
	var def := WeaponDefs.get_def(w)
	var dir := _aim_dir
	if _off_target() > SHOT_ON_TARGET:
		dir = Vector2(-sin(rotation.y), -cos(rotation.y))
	var muzzle := global_position + Vector3(0, 1.3, 0) + Vector3(dir.x, 0, dir.y) * 0.6
	var aim_at := Vector3.INF
	if focus >= 0.99 and is_instance_valid(_focus_on) and not _focus_on.dead:
		aim_at = _chest_of(_focus_on)
	elif is_instance_valid(target) and target.is_riding() and target.get_parent() is BikeRider:
		aim_at = (target.get_parent() as BikeRider).chest_position()
	var air := _air_target(muzzle, float(def["range"]))
	if air.is_finite():
		aim_at = air
	Combat.inst.fire(self, muzzle, dir, w, shot_accuracy(), "player", rifle.muzzle(), aim_at)
	inventory.cooldown = float(def["rate"])
	_cycle = 0.0
	bloom = 1.0
	body.recoil(1.4)
	_knock -= Vector3(dir.x, 0, dir.y) * SHOT_PUSH
	if Combat.inst.camera:
		Combat.inst.camera.kick(-Vector3(dir.x, 0, dir.y) * 0.9)
		Combat.inst.camera.add_shake(0.28)


func _air_target(origin: Vector3, reach: float) -> Vector3:
	if camera == null or Wanted.inst == null or not is_instance_valid(Wanted.inst.helicopter):
		return Vector3.INF
	var heli := Wanted.inst.helicopter
	if heli.destroyed or camera.is_position_behind(heli.global_position):
		return Vector3.INF
	var d := heli.global_position - origin
	var bearing := Vector2(d.x, d.z)
	if bearing.length() > reach * 0.96:
		return Vector3.INF
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	if stick.length_squared() > 0.09:
		return heli.global_position if stick.normalized().dot(bearing.normalized()) > 0.99 else Vector3.INF
	var pointer := get_viewport().get_mouse_position()
	var ray_from := camera.project_ray_origin(pointer)
	var ray_to := ray_from + camera.project_ray_normal(pointer) * camera.far
	var hull := AABB(Vector3(-0.9, -0.75, -2.35), Vector3(1.8, 1.5, 4.7))
	if hull.intersects_segment(heli.to_local(ray_from), heli.to_local(ray_to)) == null:
		return Vector3.INF
	return heli.global_position


func take_damage(amount: float, info: Dictionary) -> void:
	if dead or invuln > 0.0:
		return
	if (vehicle or riding) and String(info.get("kind", "")) != "explosion":
		return
	calm_t = 0.0
	close_bag()
	var d := amount
	if String(info.get("kind", "")) == "fall" and Growth.has("stuntman"):
		d = minf(d, STUNT_FALL_CAP)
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
	var hit_k := clampf(d / 30.0, 0.2, 1.0)
	var hit_from: Vector3 = info.get("from", global_position)
	if hit_k >= 0.45 and hit_k < 1.0:
		var away := global_position - hit_from
		away.y = 0.0
		body.stagger(away.normalized() if away.length() > 0.01 else -global_basis.z, hit_k)
	else:
		body.flinch(hit_from, hit_k)
	if Combat.inst and Combat.inst.camera:
		Combat.inst.camera.add_shake(clampf(d / 60.0, 0.05, 0.6))
	if hp <= 0.0:
		hp = 0.0
		die()
		return
	_flinch_off_ledge()
	var on_foot := vehicle == null and riding == null
	if on_foot and kind == "melee" and (push.length() >= 6.0 or hp < max_hp * 0.25):
		_knockdown(push, 0.65, null)
	elif on_foot and (kind == "vehicle" or kind == "explosion") and push.length() > 6.0 and _tumble_t <= 0.0:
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
	_vault_t = -1.0
	_roll_t = 0.0
	velocity = Vector3.ZERO
	_set_collisions(false)
	visible = true
	body.ragdoll(_last_push * 1.2, 1.0, 0.4, true)
	Sfx.play_at("fail", global_position, -2.0)
	downed.emit(false)


func get_busted() -> void:
	if dead:
		return
	_leave_vehicle_now()
	dead = true
	_vault_t = -1.0
	velocity = Vector3.ZERO
	body.set_aim(false)
	body.hold(CharBody.Gesture.HANDS_UP)
	Sfx.play_at("fail", global_position, -2.0)
	downed.emit(true)


func _reset_actions() -> void:
	move_intent = Vector2.ZERO
	_move_latch.reset()
	_loco.snap(rotation.y)
	close_bag()
	if interact != null and interact.holding():
		interact.stand()
	_entry_requested = false
	_loco.snap(rotation.y)
	velocity = Vector3.ZERO
	_roll_t = 0.0
	_roll_cd = 0.0
	_aim_hold = 0.0
	_stick_aim = false
	aiming = false
	target = null
	if _shot_w >= 0:
		inventory.mag[_shot_w] += 1
		_shot_w = -1
	inventory.reload_t = 0.0
	inventory.cooldown = 0.0
	inventory.select(WeaponDefs.FISTS)
	gun_draw = 0.0
	gun_aim = 0.0
	bloom = 0.0
	_cycle = -1.0


func respawn(pos: Vector3, was_busted: bool) -> int:
	_reset_actions()
	var fee := int(money * (0.12 if was_busted else 0.08))
	if was_busted:
		fee = clampi(int(money * 0.12 * Growth.mod("fine")), 0, maxi(money, 0))
	money -= fee
	hp = max_hp
	if was_busted:
		inventory.halve_ammo()
	else:
		armor = 0.0
	stamina = 100.0
	_exhausted = false
	dead = false
	invuln = 2.0
	_knock = Vector3.ZERO
	_tumble_t = 0.0
	_last_push = Vector3.ZERO
	for c in get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh is QuadMesh:
			c.queue_free()
	body.reset()
	_place_on_surface(pos)
	visible = true
	_set_collisions(true)
	return fee


func place_at(pos: Vector3) -> void:
	_leave_vehicle_now()
	_reset_actions()
	_vault_t = -1.0
	_drop_ledge()
	_knock = Vector3.ZERO
	if body.is_down() and not dead:
		body.reset()
	_place_on_surface(pos)
	visible = true
	_set_collisions(true)


func _leave_vehicle_now() -> void:
	_cancel_entry()
	_exit_hit = {}
	if is_instance_valid(_exit):
		_exit.cancel()
	if in_train():
		rider.force_exit()
	_tumble_t = 0.0
	if vehicle:
		var v := vehicle
		v.horn = false
		_update_horn(0.0, false)
		v.clear_controls()
		v.handbrake = true
		v.driver = null
		vehicle = null
		_stop_engine_audio()
		var spot := v.exit_point(-1)
		_place_on_surface(spot)
		vehicle_changed.emit(null)
	if riding:
		var spot2 := riding.exit_point(1)
		riding = null
		_place_on_surface(spot2)
		vehicle_changed.emit(null)


func _entry_available(v: Vehicle) -> bool:
	return is_instance_valid(v) and not v.is_queued_for_deletion() and not v.wrecked and not v.flooded and not v.is_tipped() \
		and not (v.driver is Player or v.driver is HeavyUnit) and (v.linear_velocity.length() <= ENTRY_MAX_SPEED or jackable(v)) \
		and (not is_instance_valid(v.entry_user) or v.entry_user == self)


func entry_target() -> Vehicle:
	return _entry_car if is_instance_valid(_entry_car) else null


func jackable(v: Vehicle) -> bool:
	if v is Aircraft or not v.driver is TrafficDriver or v.driver is PoliceDriver:
		return false
	var d := v.driver as TrafficDriver
	return d.enabled and d.response.panic <= 0.0 and v.linear_velocity.length() <= JACK_MAX_SPEED


func _jack_hint_scan(delta: float) -> void:
	_hint_t -= delta
	if _hint_t > 0.0:
		return
	_hint_t = 0.12
	if vehicle or riding or is_instance_valid(_entry_car) or body.is_down():
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 1.0:
		return
	var heading := flat.normalized()
	for node in get_tree().get_nodes_in_group("vehicles"):
		var v := node as Vehicle
		if v == null or not jackable(v) or v.linear_velocity.length() < 0.3:
			continue
		var to := v.global_position - global_position
		if absf(to.y) > 2.0:
			continue
		to.y = 0.0
		var dist := to.length()
		if dist > JACK_HINT_RANGE or dist < 0.01:
			continue
		if heading.dot(to / dist) < 0.7:
			continue
		if absf(v.global_basis.x.dot(to / dist)) < 0.6:
			continue
		v.jack_hint = 0.5


func _try_enter() -> void:
	if water_state == WaterState.SWIM or body.is_down() or _roll_t > 0.0:
		return
	var best_d := enter_range
	for node in get_tree().get_nodes_in_group("vehicles"):
		var v := node as Vehicle
		if not _entry_available(v) or absf(v.global_position.y - global_position.y) > 2.0:
			continue
		var distance := _dist_to_vehicle(v)
		if distance >= best_d:
			continue
		var side := v.entry_side(global_position)
		if v.has_entry_door() and not v.has_entry_door(side):
			side = -side
		var path := _find_entry_path(v, side)
		if path.is_empty() and v.two_wheel:
			side = -side
			path = _find_entry_path(v, side)
		if path.is_empty():
			continue
		best_d = distance
		_entry_car = v
		_entry_side = side
		_entry_path = path
	if not is_instance_valid(_entry_car):
		return
	if jackable(_entry_car) and not is_instance_valid(_entry_car.jack_claim):
		_entry_car.jack_claim = self
	_entry_move_armed = Input.get_vector("move_left", "move_right", "move_up", "move_down").length() < 0.2
	_entry_timeout = 7.0
	_entry_time = -1.0
	aiming = false
	target = null
	body.set_aim(false)
	body.clear_look()
	body.stop_gesture()


func _find_entry_path(v: Vehicle, side: float) -> Array[Vector3]:
	var stand := v.entry_stand(side)
	if _blocked(v.to_global(stand)):
		return []
	if _entry_segment_clear(global_position, v.to_global(stand)):
		return [stand]
	# Route around either bumper using clearance for the player's capsule.
	var start_side := -1.0 if v.to_local(global_position).x < 0.0 else 1.0
	var edge := v.width * 0.5 + 0.62
	var best: Array[Vector3] = []
	var best_length := INF
	for end_sign: float in [-1.0, 1.0]:
		var z := end_sign * (v.length * 0.5 + 0.65)
		var near := Vector3(start_side * edge, 0.0, z)
		var far := Vector3(side * edge, 0.0, z)
		var route: Array[Vector3] = [far, stand]
		if start_side != side and not _entry_segment_clear(global_position, v.to_global(far)):
			route.push_front(near)
		var length := 0.0
		var from := global_position
		for point in route:
			var to := v.to_global(point)
			if not _entry_segment_clear(from, to):
				length = INF
				break
			length += from.distance_to(to)
			from = to
		if length < best_length:
			best_length = length
			best = route
	return best


func _entry_segment_clear(from: Vector3, to: Vector3) -> bool:
	var start := RailNetwork.deck_at(from, 0.95)
	var motion := RailNetwork.deck_at(to, 0.95) - start
	if motion.length_squared() < 0.0025:
		return true
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape.shape
	query.transform.origin = start
	query.motion = motion
	query.collision_mask = 1 | 2
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.cast_motion(query)[0] >= 0.999


func _entry_door_clear(v: Vehicle) -> bool:
	var exclude: Array[RID] = [v.get_rid(), get_rid()]
	return VehicleExit.door_clear(v, _entry_side, exclude)


func _step_entry(delta: float) -> void:
	var v := _entry_car
	if not _entry_available(v) or _tumble_t > 0.0 or water_state == WaterState.SWIM:
		_cancel_entry()
		return
	var moving := not phone_input_locked and Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.25
	if _entry_cancel_requested or (moving and _entry_move_armed) or (not phone_input_locked and Input.is_action_just_pressed("dodge")):
		if _entry_time < 0.0:
			_cancel_entry()
			return
		if _entry_time < ENTRY_CANCEL_WINDOW:
			_entry_reversing = true
		_entry_cancel_requested = false
	_entry_move_armed = _entry_move_armed or not moving
	if _entry_time >= 0.0:
		_animate_entry(v, delta)
		return
	_entry_timeout -= delta
	if _entry_timeout <= 0.0 or (v.jack_claim == self and _dist_to_vehicle(v) > JACK_LEASH):
		_cancel_entry()
		return
	var target_point := v.to_global(_entry_path[0])
	var direction := target_point - global_position
	direction.y = 0.0
	if direction.length() <= (0.18 if _entry_path.size() > 1 else 0.10):
		if _entry_path.size() == 1 and v.linear_velocity.length() > ENTRY_MAX_SPEED:
			velocity = Vector3.ZERO
			return
		_entry_path.pop_front()
		if _entry_path.is_empty():
			if _entry_door_clear(v):
				_entry_time = 0.0
				_entry_taken = false
				_entry_had_driver = is_instance_valid(v.driver)
				_entry_yaw = rotation.y
				v.entry_user = self
				if v.two_wheel:
					v.freeze = false
				v.clear_controls()
				velocity = Vector3.ZERO
			else:
				_cancel_entry()
		return
	velocity = direction.limit_length(walk_speed * delta) / delta
	rotation.y = atan2(-direction.x, -direction.z)
	move_and_slide()
	_snap_ground(delta)


func _animate_entry(v: Vehicle, delta: float) -> void:
	var door := v.has_entry_door(_entry_side)
	var occupied := is_instance_valid(v.driver)
	var impact := 0.96 if door else 0.36
	var pull_end := 1.19 if door else 0.60
	var mount_start := pull_end if _entry_had_driver else (0.78 if door else 0.23)
	var mount_end := mount_start + (1.02 if door else 0.72)
	var previous := _entry_time
	var pace := Growth.mod("mount_speed") if v.two_wheel else 1.0
	_entry_time = maxf(0.0, _entry_time + delta * pace * (-2.8 if _entry_reversing else 1.0))
	if _entry_time == 0.0 and _entry_reversing:
		_cancel_entry()
		return
	var t := _entry_time
	var crouch := smoothstep(mount_start, mount_start + 0.30, t) if door else 0.0
	var mount := smoothstep(mount_start + (0.39 if door else 0.0), mount_end, t)
	var shut := smoothstep(mount_end - 0.04, mount_end + 0.24, t)
	var open := smoothstep(0.31, 0.77, t)
	var angle := DOOR_SWING * open * (1.0 - shut)
	v.set_entry_door(angle if door else 0.0, _entry_side)
	var stand := v.to_global(v.entry_stand(_entry_side))
	var sill := v.to_global(v.entry_sill(_entry_side)) + Vector3.UP * v.deck
	var ground := RailNetwork.deck_at(stand)
	var seat := sill - v.global_basis.x * (_entry_side * (0.36 if door else 0.0))
	seat.y = ground.y + (maxf(sill.y - ground.y, 0.0) * 0.22 if door else sin(mount * PI) * 0.16)
	if v.two_wheel:
		seat.y += v.mount_height(body) * mount
	var recoil := sin(smoothstep(impact - 0.16, pull_end, t) * PI) if _entry_had_driver else 0.0
	var clearance_step := Vector3.ZERO
	if door:
		# Make room for the swinging edge while keeping the handle in front of the shoulder.
		clearance_step = v.door_step(_entry_side, t, crouch, mount)
	global_position = ground.lerp(seat, mount) + clearance_step + v.global_basis.x * (_entry_side * recoil * 0.16)
	var face := (sill - stand).normalized()
	var face_yaw := atan2(-face.x, -face.z)
	var grip := v.entry_grip(angle, _entry_side)
	if door:
		var hand_dir := grip - global_position
		var hand_yaw := atan2(-hand_dir.x, -hand_dir.z)
		var track_handle := open * (1.0 - crouch) * (1.0 - smoothstep(0.74, 0.96, t))
		face_yaw += clampf(angle_difference(face_yaw, hand_yaw), -1.12, 1.12) * track_handle
	if door:
		var inward := -v.global_basis.x * _entry_side
		face_yaw = lerp_angle(face_yaw, atan2(-inward.x, -inward.z), crouch)
	var turn_to_seat := smoothstep(0.25, 0.94, mount) if door else smoothstep(0.58, 0.97, mount)
	rotation.y = lerp_angle(lerp_angle(_entry_yaw, face_yaw, smoothstep(0.0, 0.24, t)),
		v.global_rotation.y, turn_to_seat)
	var grab := 0.0
	if _entry_had_driver and not (_entry_reversing and _entry_taken):
		var occupant := v.entry_driver_position(_entry_side)
		if door:
			occupant.y += 0.84
		grab = smoothstep(0.74 if door else 0.12, impact, t) * (1.0 - smoothstep(impact, pull_end, t))
		grip = grip.lerp(occupant, grab)
	var reach := smoothstep(0.02, 0.29 if door else 0.21, t) * (1.0 - (crouch if door else smoothstep(0.32, 0.95, mount)))
	if door:
		var limit := v.entry_roof_height(_entry_side) - 0.055
		body.entry_pose(grip, reach, mount, _entry_side, false, grab, crouch, limit, maxf(sill.y - global_position.y, 0.0))
		var outward := v.global_basis.x * _entry_side
		body.set_entry_clip(outward if crouch > 0.30 else Vector3.ZERO, v.global_position - outward * v.width * 0.5)
		body.visible = true
	else:
		body.entry_pose(grip, reach, mount, _entry_side, true, grab)
	CarOccupants.ride_in(v, body, mount)
	if _entry_reversing:
		return
	if door and previous < 0.31 and t >= 0.31:
		Sfx.play_at("door_latch", stand, -8.0)
	if occupied and not _entry_taken and t >= impact:
		_entry_taken = true
		if not door:
			Sfx.play_at("punch", grip, -8.0)
		if Combat.inst:
			Combat.inst.eject_driver(v, self, _entry_side)
		else:
			if v.driver.has_method("release"):
				v.driver.call("release")
			v.driver = null
	if t >= mount_end + (0.24 if door else 0.0):
		if door:
			Sfx.play_at("door_close", stand, -7.0)
		_cancel_entry(false)
		_finish_enter(v)


func _cancel_entry(restore_position := true) -> void:
	_entry_requested = false
	_entry_cancel_requested = false
	_entry_reversing = false
	if _entry_time >= 0.0:
		if is_instance_valid(_entry_car) and _entry_car.entry_user == self:
			if restore_position:
				_place_on_surface(_entry_car.to_global(_entry_car.entry_stand(_entry_side)))
			_entry_car.set_entry_door(0.0)
			_entry_car.entry_user = null
			_entry_car.clear_controls()
			_entry_car.handbrake = _entry_car.driver == null
		body.visible = true
		body.clear_entry_pose()
		CarOccupants.ride_out(body)
	_entry_time = -1.0
	_entry_path.clear()
	if is_instance_valid(_entry_car) and _entry_car.jack_claim == self:
		_entry_car.jack_claim = null
	_entry_car = null
	velocity = Vector3.ZERO


func _finish_enter(best: Vehicle) -> void:
	if best.police:
		best.siren = false
		Wanted.crime_at(0.6, best.global_position)
	var alarm := best.get_node_or_null("Alarm") as CarAlarm
	if alarm and best.driver == null:
		if alarm.untouched:
			Growth.gain("burglary", Growth.value("gains", "parked_car"))
		if not _entry_taken and not Growth.has("hotwire") and alarm.on_entry():
			if best.police or not Growth.has("professional_courtesy"):
				Wanted.crime_at(0.35, best.global_position)
		alarm.untouched = false
	if best.two_wheel:
		best.clear_mount()
	best.driver = self
	best.auto_reverse = true
	best.freeze = false
	best.handbrake = false
	vehicle = best
	CarOccupants.seat_player(best, body)
	visible = false
	_seat_time = 0.0
	_set_collisions(false)
	if not phone_input_locked:
		_apply_drive_input()
	if DisplayServer.get_name() != "headless":
		_audio = EngineAudio.new()
		_audio.vehicle = best
		if best.kind == "bus":
			_audio.cylinders = 6
		best.add_child(_audio)
	vehicle_changed.emit(vehicle)


func boardable_bus() -> Vehicle:
	if dead or water_state == WaterState.SWIM or rolling() or _tumble_t > 0.0 or body.is_down():
		return null
	for v in get_tree().get_nodes_in_group("vehicles"):
		var veh := v as Vehicle
		if veh.kind != "bus" or not (veh.driver is RouteDriver) or veh.wrecked or veh.flooded:
			continue
		if absf(veh.speed()) < 1.2 and _dist_to_vehicle(veh) < 5.0:
			return veh
	return null


func _try_board() -> void:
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
	_place_on_surface(spot)
	visible = true
	_busy = true
	await get_tree().physics_frame
	_set_collisions(true)
	_busy = false


func _set_collisions(on: bool) -> void:
	_shape.disabled = not on
	collision_layer = 4 if on else 0
	collision_mask = BODY_MASK if on else 0


func _dist_to_vehicle(v: Vehicle) -> float:
	var local := v.global_transform.affine_inverse() * global_position
	var dx := maxf(absf(local.x) - v.width * 0.5, 0.0)
	var dz := maxf(absf(local.z) - v.length * 0.5, 0.0)
	return Vector2(dx, dz).length()


func _stop_engine_audio() -> void:
	if is_instance_valid(_audio):
		_audio.stop()
		_audio.queue_free()
	_audio = null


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
	_stop_engine_audio()
	_busy = true
	velocity = Vector3.ZERO
	_place_on_surface(v.global_position)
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
	if _seat_time < EXIT_LOCKOUT:
		return
	if vehicle is Aircraft and not (vehicle as Aircraft).can_exit():
		if Hud.inst:
			Hud.inst.toast("Land first")
		return
	var v := vehicle
	var urgent := VehicleExit.is_urgent(v)
	v.clear_controls()
	v.horn = false
	v.driver = null
	vehicle = null
	_update_horn(0.0, false)
	_stop_engine_audio()
	_busy = true
	velocity = Vector3.ZERO
	visible = true
	vehicle_changed.emit(null)
	_exit = VehicleExit.create(body, v, urgent, self)
	_exit.dive_handler = _exit_dive
	_exit.finished.connect(_on_exit_finished)
	_exit.start()


func _exit_dive(push: Vector3, v: Vehicle) -> void:
	_knockdown(push, VehicleExit.DIVE_LIFT, v)
	Sfx.play_at("punch", global_position, -2.0, 0.7)
	_exit_hit = {"dmg": clampf((v.linear_velocity.length() - 4.0) * 1.6, 0.0, 35.0), "push": push}


func _on_exit_finished(mode: int) -> void:
	_exit = null
	if mode != VehicleExit.Mode.DIVE:
		_place_on_surface(global_position)
	_set_collisions(true)
	_busy = false
	if not _exit_hit.is_empty():
		var hit := _exit_hit
		_exit_hit = {}
		if float(hit["dmg"]) > 0.0:
			take_damage(float(hit["dmg"]), {"kind": "fall", "push": hit["push"]})


func _push_props(motion: Vector3) -> void:
	var speed := motion.length()
	if speed < 0.3:
		return
	for i in get_slide_collision_count():
		var rb := get_slide_collision(i).get_collider() as RigidBody3D
		if rb == null or (rb.collision_layer & WindProps.PROP_LAYER) == 0:
			continue
		var n := get_slide_collision(i).get_normal()
		var dir := Vector3(-n.x, 0.0, -n.z)
		if dir.length_squared() < 0.0001:
			continue
		rb.apply_central_impulse(dir.normalized() * minf(speed, 6.0) * rb.mass * PROP_PUSH + Vector3(0.0, rb.mass * 0.3, 0.0))


func _body_embedded() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.5
	q.shape = cap
	q.transform = Transform3D(Basis(), global_position + Vector3(0.0, 0.95, 0.0))
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _blocked(p: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.4
	q.shape = sph
	q.transform = Transform3D(Basis(), RailNetwork.deck_at(p, 0.9))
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
	return {"pos": [p.x, p.z], "hp": hp, "armor": armor, "money": money, "inventory": inventory.to_dict(),
		"stamina": stamina, "exhausted": _exhausted, "searched": InteriorLoot.taken.keys()}


func from_dict(d: Dictionary) -> void:
	stamina = clampf(float(d.get("stamina", 100.0)), 0.0, 100.0)
	_exhausted = stamina <= 0.0 or (stamina <= 25.0 and bool(d.get("exhausted", false)))
	hurt_t = 0.0
	invuln = 0.0
	calm_t = 0.0
	hp = clampf(float(d.get("hp", max_hp)), 1.0, max_hp)
	armor = clampf(float(d.get("armor", 0.0)), 0.0, 100.0)
	money = int(d.get("money", 0))
	inventory.from_dict(d.get("inventory", {}))
	InteriorLoot.reset()
	for id: String in d.get("searched", []):
		InteriorLoot.taken[id] = true
