class_name Fighter
extends CharacterBody3D

const ARREST_LINES := ["Police! Stop right there!", "Hands where I can see them!", "On the ground, now!", "You're under arrest!"]
const COMBAT_LINES := ["Shots fired!", "Suspect is armed!", "Flank them!", "Take cover!", "Requesting backup!"]
const RELOAD_LINES := ["Reloading!", "Cover me!"]
const RAGE_LINES := ["Get out of the car!", "You think that's funny?", "I'll teach you to drive!", "Come here!"]

var team := "police"
var hp := 70.0
var max_hp := 70.0
var armor := 0.0
var weapon := WeaponDefs.PISTOL
var mag := 12
var accuracy := 0.6
var speed := 4.6
var alive := true
var down_t := 0.0
const Close := preload("res://scripts/combat/close_combat.gd")
const Crash := preload("res://scripts/traffic/crash_response.gd")
var duel := Close.new()
var style := Crash.Temper.CALM
var return_driver: TrafficDriver
var incident_car: Vehicle
var blame_player := true
var inspect_time := 0.0
var escape_time := 0.0
var escape_from := Vector3.INF
var give_up := 0.0
var jacket := Color(0.12, 0.17, 0.32)
var cap := Color(0.08, 0.1, 0.2)

var _reload_t := 0.0
var _cd := 0.6
var _think_t := 0.0
var _strafe := 1.0
var _last_seen := Vector3.INF
var _los := false
var _flank_a := NAN
var _blocked_t := 0.0
var _loco := _fighter_loco()
var _move_frame := -10
var _detour_t := 0.0
var _detour := Vector3.ZERO
var _stagger_t := 0.0
var _push := Vector3.ZERO
var _wstate := WaterState.DRY
var _swim := false
var _far_t := 0.0
var _safe_t := 0.0
var _hold := false
var body: CharBody
var _surface := WorldChunk.SurfaceCache.new()
var _gun: MeshInstance3D
var _bubble: Label3D
var _bubble_t := 0.0
var _puddle: MeshInstance3D
var sight_hidden := false
var home_car: Vehicle = null
var home_driver := false
var abandoned := false
var _rng := RandomNumberGenerator.new()
var _cover: CoverFinder
var _cover_tick := 0.0
var _cover_verify := 0.0
var _under_fire := 0.0
var _peek_t := 0.0
var vision := Combat.Observation.new()
var _investigation := Vector3.INF
var _search_goal := Vector3.INF
var _look_time := 0.0
var _point_index := 0
var _search_angle := 0.0
var _route_points := PackedVector2Array()
var _route_index := 0
var _route_target := Vector3.INF
var _plan_time := 0.0
var _probe_time := 0.0
var _suppress := false
static var _plan_frame := -1
static var _slot_frame := -100


func hear(pos: Vector3) -> void:
	if not alive or _los or (team != "police" and not hostile()):
		return
	if _investigation.distance_squared_to(pos) < 4.0:
		return
	_investigation = pos
	_search_goal = pos
	_look_time = 0.0
	_point_index = 0


func _walk_net() -> PedNetwork:
	var pm := Combat.inst.pedestrians
	return pm.net if pm else null


func _near_node(net: PedNetwork, p: Vector2) -> int:
	var best := -1
	var closest := 24.0 * 24.0
	for edge in net.edges_near(p, 24.0):
		for id: int in [net.e_a[edge], net.e_b[edge]]:
			var d := net.nodes[id].distance_squared_to(p)
			if d < closest:
				best = id
				closest = d
	return best


func _navigate(goal: Vector3, delta: float) -> Vector3:
	var here := pos2()
	var end := Vector2(goal.x, goal.z)
	var direct := end - here
	_probe_time -= delta
	_plan_time -= delta
	if _route_target.distance_squared_to(goal) > 9.0:
		_route_points.clear()
		_route_target = goal
		_probe_time = 0.0
	if _probe_time <= 0.0 and direct.length_squared() > 1.0 and _route_index >= _route_points.size():
		_probe_time = 0.55 if sight_hidden else 0.3
		if Combat.inst.line_of_sight(global_position, goal, self):
			_route_points.clear()
		elif _plan_time <= 0.0 and _plan_frame != Engine.get_physics_frames():
			_plan_frame = Engine.get_physics_frames()
			_plan_time = 2.0
			var net := _walk_net()
			if net:
				var a := _near_node(net, here)
				var b := _near_node(net, end)
				if a >= 0 and b >= 0 and a != b:
					var steps := net.route(a, b, 1.0, 0.0, -1, 600)
					if not steps.is_empty():
						_route_points.clear()
						_route_index = 0
						for step in steps:
							_route_points.append_array(net.step_points(step))
	while _route_index < _route_points.size():
		var offset := _route_points[_route_index] - here
		if offset.length_squared() > 0.49:
			direct = offset
			break
		_route_index += 1
	return Vector3(direct.x, 0, direct.y).normalized()


func _next_point(center: Vector3) -> Vector3:
	var net := _walk_net()
	var origin := Vector2(center.x, center.z)
	var anchor := _near_node(net, origin) if net else -1
	for attempt in 4:
		var offset := Vector2.from_angle(_search_angle + attempt * 0.65) * _rng.randf_range(5.0, 10.0)
		if anchor >= 0:
			var id := _near_node(net, origin + offset)
			if id >= 0 and net.comp[id] == net.comp[anchor] and net.nodes[id].distance_to(origin) <= 14.0 and net.nodes[id].distance_to(pos2()) > 2.0:
				return Terrain.at(Vector3(net.nodes[id].x, 0, net.nodes[id].y))
		var point := Terrain.at(center + Vector3(offset.x, 0, offset.y))
		if Combat.inst.line_of_sight(global_position, point, self):
			return point
	return center


func _search(delta: float) -> void:
	body.set_aim(false)
	body.set_crouch(0.0)
	var center := _investigation if _investigation.is_finite() else _last_seen
	if not center.is_finite():
		center = Wanted.inst.search_c if team == "police" else global_position
		_last_seen = center
	if not _search_goal.is_finite():
		_search_goal = center
		_search_angle = _rng.randf() * TAU
	if vision.suspicion > 0.0:
		_move(Vector3.ZERO, delta)
		return
	if _look_time > 0.0:
		_look_time -= delta
		rotation.y += delta * 2.7
		_move(Vector3.ZERO, delta)
		if _look_time <= 0.0:
			if _investigation.is_finite():
				_investigation = Vector3.INF
				_search_goal = Vector3.INF
			else:
				_point_index = (_point_index + 1) % 5
				_search_angle += PI * 0.5
				_search_goal = center if _point_index == 0 else _next_point(center)
		return
	if pos2().distance_to(Vector2(_search_goal.x, _search_goal.z)) < 0.85:
		_look_time = 1.4
		_detour_t = 0.0
		if not sight_hidden:
			body.play(CharBody.Gesture.LOOK_AROUND, _look_time)
		_move(Vector3.ZERO, delta)
		return
	var dir := _navigate(_search_goal, delta)
	_face(dir, delta)
	_move(dir * speed * 0.8, delta)


static func _slots(tree: SceneTree, target: Vector3) -> void:
	if Engine.get_physics_frames() - _slot_frame < 24:
		return
	_slot_frame = Engine.get_physics_frames()
	var squad: Array[Fighter] = []
	for n in tree.get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f.alive and f.team == "police" and f._los and WeaponDefs.kind_of(f.weapon) == WeaponDefs.Kind.GUN:
			var rel := f.global_position - target
			f._flank_a = atan2(rel.z, rel.x)
			squad.append(f)
	var sum_dir := Vector2.ZERO
	for f in squad:
		sum_dir += Vector2.from_angle(f._flank_a)
	var start := sum_dir.angle() - PI
	for f in squad:
		f._flank_a = wrapf(f._flank_a, start, start + TAU)
	squad.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a._flank_a < b._flank_a)
	for i in squad.size():
		var f := squad[i]
		f._suppress = i % 3 == 1 and i + 1 < squad.size()
		f._flank_a = lerpf(f._flank_a, start + TAU * (i + 0.5) / squad.size(), 0.35)


func _ready() -> void:
	add_to_group("fighters")
	add_to_group("traffic_obstacles")
	_rng.randomize()
	style = Crash.personality(get_instance_id())
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 8
	collision_mask = 1 | 2 | 8
	var cs := CollisionShape3D.new()
	var cap_shape := CapsuleShape3D.new()
	cap_shape.radius = 0.33
	cap_shape.height = 1.8
	cs.shape = cap_shape
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	var look: CharLook
	if team == "police":
		look = LookPool.take(LookPool.Mode.UNIFORM, jacket, cap)
		if look == null:
			look = CharLook.uniform(jacket, cap, _rng)
	else:
		look = LookPool.take(LookPool.Mode.TINTED, jacket)
		if look == null:
			look = CharLook.random(_rng)
			look.jacket = jacket
	body = CharBody.new()
	body.setup(look)
	add_child(body)
	body.settled.connect(_on_body_settled)
	if WeaponDefs.kind_of(weapon) != WeaponDefs.Kind.MELEE:
		_gun = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.09, 0.09, 0.55 if weapon == WeaponDefs.PISTOL else 0.85)
		_gun.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.08, 0.08, 0.09)
		_gun.material_override = m
		_gun.rotation_degrees = Vector3(90, 0, 0)
		_gun.position = Vector3(0, -bm.size.z * 0.32, -0.02) * CharLook.VIS
		_gun.scale = Vector3.ONE * CharLook.VIS
		body.hand_r().add_child(_gun)
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.pixel_size = 0.012
	_bubble.font_size = 44
	_bubble.outline_size = 12
	_bubble.position = Vector3(0, 3.4, -1.2)
	_bubble.no_depth_test = true
	_bubble.visible = false
	Hud.tag_label(_bubble)
	add_child(_bubble)
	mag = int(WeaponDefs.get_def(weapon)["mag"])
	_strafe = 1.0 if _rng.randf() < 0.5 else -1.0


func pos2() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func say(text: String, t := 1.8) -> void:
	if alive and not body.is_down():
		if text in RAGE_LINES or text.ends_with("?!"):
			body.play(CharBody.Gesture.FIST)
		elif text == "Flank them!" or text == "Requesting backup!":
			body.play(CharBody.Gesture.POINT)
	_bubble.text = text
	_bubble.modulate = Color(0.75, 0.85, 1.0) if team == "police" else Color(1.0, 0.8, 0.7)
	_bubble.visible = not sight_hidden
	_bubble_t = t


func set_sight_hidden(h: bool) -> void:
	sight_hidden = h
	body.visible = not h
	_bubble.visible = _bubble_t > 0.0 and alive and not h


func hostile() -> bool:
	if not alive:
		return false
	if team == "police":
		return Wanted.inst != null and Wanted.inst.level > 0.0
	return give_up > 0.0


func take_damage(amount: float, info: Dictionary) -> void:
	if not alive:
		return
	var d := amount
	if armor > 0.0:
		var a := minf(d, armor) * 0.7
		armor -= a
		d -= a
	hp -= d
	duel.interrupt()
	inspect_time = 0.0
	var src: Variant = info.get("source")
	var by_player := src is Player
	if by_player:
		_under_fire = 6.0
		vision.alerted = true
		_los = vision.sample(Combat.inst, self, (src as Player).target_position(), 32.0, 0.0, 0.15) if Combat.inst else false
		if hp <= 0.0 and hostile() and Wanted.inst:
			Wanted.inst.director.on_kill()
		if team == "police":
			Wanted.crime_at(1.0 if hp > 0.0 else 1.6, global_position)
		elif team == "rage":
			give_up = maxf(give_up, 20.0)
	var push: Vector3 = info.get("push", Vector3.ZERO)
	var kind := String(info.get("kind", ""))
	_push = push
	if hp <= 0.0:
		_die(push, kind)
		return
	var hit_k := clampf(d / 30.0, 0.2, 1.0)
	var hit_from: Vector3 = info.get("from", global_position)
	if hit_k >= 0.45 and hit_k < 1.0:
		var away := global_position - hit_from
		away.y = 0.0
		body.stagger(away.normalized() if away.length() > 0.01 else -global_basis.z, hit_k)
	else:
		body.flinch(hit_from, hit_k)
	if team == "rage" and hp < max_hp * [0.45, 0.65, 0.16, 0.85][style]:
		give_up = 0.0
		escape_time = 6.0
	if kind == "melee" and (push.length() >= 6.0 or hp < max_hp * 0.25):
		_push = Vector3.ZERO
		body.ragdoll(push, 0.9, 0.65, false, 1.1)
	elif (kind == "vehicle" or kind == "explosion") and push.length() > 6.0:
		_push = Vector3.ZERO
		body.ragdoll(push, 0.6, 4.0 if kind == "explosion" else 1.6, false, _rng.randf_range(1.0, 2.2), info.get("vehicle") as PhysicsBody3D)
	elif kind == "vehicle":
		_stagger_t = 0.8


func knock(push: Vector3) -> void:
	if body.is_down():
		return
	_push = push
	_stagger_t = 0.9


func _die(push: Vector3, kind := "") -> void:
	alive = false
	remove_from_group("traffic_obstacles")
	collision_layer = 0
	collision_mask = 0
	_push = Vector3.ZERO
	down_t = 0.0
	_bubble.visible = false
	if _gun:
		_gun.visible = false
	var lift := 4.5 if kind == "explosion" else (1.6 if kind == "vehicle" else 0.3)
	body.ragdoll(push * 1.4, 1.1 if kind == "bullet" else 0.8, lift, true)
	CharEvents.emit(global_position, 24.0, CharEvents.Kind.SCREAM, 1.0)
	Sfx.play_at("splat", global_position, -4.0)
	if Pickups.inst:
		if WeaponDefs.kind_of(weapon) == WeaponDefs.Kind.GUN and _rng.randf() < 0.7:
			Pickups.inst.drop_weapon(global_position, weapon, maxi(mag, 6))
		elif team != "police":
			Pickups.inst.drop_cash(global_position, _rng.randi_range(10, 60))
	if Combat.inst:
		Combat.inst.kills += 1


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_fighter_step(delta)
	Prof.add(&"fighters", t0)


func _fighter_step(delta: float) -> void:
	if _bubble_t > 0.0:
		_bubble_t -= delta
		if _bubble_t <= 0.0:
			_bubble.visible = false
	if duel.pause > 0.0:
		duel.pause -= delta
		return
	var combat := Combat.inst
	if not alive or body.is_down() or not hostile() or not combat or not combat.player or combat.player.dead:
		duel.interrupt()
	if duel.advance(delta, body) and combat:
		duel.connected = combat.melee(self, weapon, team, duel)
	if combat and not duel.committed() and self in combat.tokens.holders:
		combat.tokens.holders.erase(self)
	if not alive:
		_tick_down(delta)
		return
	if body.is_down():
		body.set_aim(false)
		body.set_crouch(0.0)
		if body.is_ragdoll():
			global_position = Terrain.at(body.ground_pos())
		return
	_safe_t -= delta
	if _safe_t <= 0.0:
		_safe_t = 0.7
		_leave_building()
	if _push.length() > 0.05 or _stagger_t > 0.0 or duel.stun > 0.0:
		_stagger_t -= delta
		velocity = _push
		_push = _push.move_toward(Vector3.ZERO, 14.0 * delta)
		move_and_slide()
		_snap_feet(delta)
		return
	var c := Combat.inst
	if c == null or c.player == null:
		_snap_feet(delta)
		return
	var pl := c.player
	if escape_time > 0.0:
		escape_time -= delta
		var danger := incident_car.global_position if not blame_player and is_instance_valid(incident_car) else pl.target_position()
		var away := global_position - (escape_from if escape_from.is_finite() else danger)
		away.y = 0.0
		_face(away.normalized(), delta)
		_move(away.normalized() * speed, delta)
		return
	if inspect_time > 0.0:
		var before := inspect_time
		inspect_time -= delta
		if blame_player and before > 3.0 and inspect_time <= 3.0:
			body.play(CharBody.Gesture.POINT, 2.4)
			say("Look at the damage!")
		var focus := incident_car.global_position if (not blame_player or inspect_time > 3.0) and is_instance_valid(incident_car) else pl.target_position()
		_face((focus - global_position).normalized(), delta)
		_move(Vector3.ZERO, delta)
		return
	if give_up > 0.0 and team != "police":
		give_up -= delta
	var tp := pl.target_position()
	if team == "police" or hostile():
		_los = not pl.dead and vision.sample(c, self, tp, 32.0, delta, 0.15)
		if _los:
			_last_seen = tp
			_investigation = Vector3.INF
			_search_goal = Vector3.INF
			_look_time = 0.0
			_point_index = 0
	if not pl.dead and _investigation.is_finite() and not _los:
		_search(delta)
		return
	if not hostile() or pl.dead:
		_last_seen = Vector3.INF
		_search_goal = Vector3.INF
		_look_time = 0.0
		if _cover:
			_cover.clear()
		body.set_aim(false)
		body.set_crouch(0.0)
		body.set_mood(0.0, 0.5 if team == "rage" and give_up > 0.0 else 0.05, 0.0)
		if is_instance_valid(return_driver) and _home_ready(24.0) and return_driver.vehicle == home_car and home_car.linear_velocity.length() < 1.0:
			_board_walk(delta, 0.55)
			return
		if team == "police" and _home_ready(60.0):
			_board_walk(delta, 0.55)
			return
		_idle(delta, pl)
		return
	body.set_mood(0.0, 0.85 if team == "rage" else 0.35, 0.0)
	if _los:
		body.look_at_node(pl, 0.4)
	_reload_t = maxf(0.0, _reload_t - delta)
	_cd -= delta
	_think_t -= delta
	_under_fire = maxf(0.0, _under_fire - delta)
	var d := Vector3(tp.x - global_position.x, 0, tp.z - global_position.z)
	var dist := d.length()
	if not _los:
		_search(delta)
		return
	var in_car := pl.vehicle != null or pl.riding != null
	abandoned = false
	_hold = false
	if team == "police":
		if in_car:
			if _vehicle_chase(delta, pl, dist):
				return
		else:
			_far_t = 0.0
	var calm := team == "police" and Wanted.inst.level < 2.0 and _under_fire <= 0.0
	if calm and not in_car:
		body.set_aim(team == "police" and WeaponDefs.kind_of(weapon) != WeaponDefs.Kind.MELEE and _los, false)
		_arrest(delta, d, dist)
		return
	var melee := WeaponDefs.kind_of(weapon) == WeaponDefs.Kind.MELEE
	var pref := WeaponDefs.preferred_range(weapon)
	if _think_t <= 0.0:
		_think_t = _rng.randf_range(0.5, 1.1)
		if _rng.randf() < 0.3:
			_strafe = -_strafe
		if _bubble_t <= 0.0 and _rng.randf() < 0.08:
			say(RAGE_LINES[_rng.randi() % RAGE_LINES.size()] if team == "rage" else COMBAT_LINES[_rng.randi() % COMBAT_LINES.size()])
	var want := Vector3.ZERO
	var dir := d.normalized() if dist > 0.01 else Vector3.FORWARD
	var flank := not melee and team == "police" and Wanted.inst.level >= 3.0
	if flank:
		_slots(get_tree(), tp)
		if is_nan(_flank_a):
			_flank_a = atan2(-d.z, -d.x)
	if melee:
		var reach := 2.65 if in_car else float(WeaponDefs.get_def(weapon)["range"]) + 0.35
		if duel.decision <= 0.0 and duel.ready() and not _swim:
			duel.decision = 0.14
			if dist < 2.6 and pl.duel.wind > 0.0 and _rng.randf() < [0.48, 0.36, 0.22, 0.65][style]:
				if _rng.randf() < 0.5:
					duel.evade = 0.32
				else:
					duel.guard = 0.52
					body.play(CharBody.Gesture.GUARD, duel.guard)
			elif _los and dist < reach + 0.32 and _cd <= 0.0 and _facing_ok(dir) and c.tokens.reserve(self):
				var kind := _rng.randi_range(0, 3) as Close.Strike if weapon == WeaponDefs.FISTS else Close.Strike.HOOK
				duel.start(kind, weapon, _rng.randf_range(0.35, 0.95), body)
		want = duel.movement(dir, dist, _strafe, speed, reach)
	elif flank:
		var goal := tp + Vector3(cos(_flank_a), 0, sin(_flank_a)) * maxf(pref, 8.0)
		var to_goal := goal - global_position
		to_goal.y = 0
		var suppress := _los and dist < float(WeaponDefs.get_def(weapon)["range"]) * 0.85 and _suppress
		if suppress:
			want = Vector3(-dir.z, 0, dir.x) * _strafe * speed * 0.25
		elif to_goal.length() > 2.5:
			want = _navigate(goal, delta) * speed
		elif _los:
			want = Vector3(-dir.z, 0, dir.x) * _strafe * speed * 0.35
	elif dist > pref + 2.0:
		want = dir * speed
	elif dist < pref - 3.5:
		want = -dir * speed * 0.6
	else:
		want = Vector3(-dir.z, 0, dir.x) * _strafe * speed * 0.5
	var cover_goal := Vector3.INF
	if WeaponDefs.kind_of(weapon) == WeaponDefs.Kind.GUN and not _swim and not _hold:
		cover_goal = _cover_goal(delta, pl, tp, dist)
		if cover_goal.is_finite():
			var to_cover := cover_goal - global_position
			to_cover.y = 0.0
			want = _navigate(cover_goal, delta) * minf(speed, to_cover.length() * 5.0)
	if _hold:
		want = Vector3.ZERO
	want.y = 0.0
	_face(dir, delta)
	_move(want, delta)
	var aiming_now := not melee and not _swim and (_los or calm) and dist < float(WeaponDefs.get_def(weapon)["range"]) * 1.3
	body.set_aim(aiming_now, weapon != WeaponDefs.PISTOL)
	if aiming_now:
		body.set_aim_target(tp + Vector3(0, 1.2, 0))
	else:
		body.clear_aim_target()
	body.set_crouch(1.0 if cover_goal.is_finite() and not _swim and global_position.distance_to(cover_goal) < 0.8 else 0.0)
	if not melee and not calm and not _swim and _los and (not cover_goal.is_finite() or (_peek_t > 0.0 and global_position.distance_to(cover_goal) < 0.65)) and dist < float(WeaponDefs.get_def(weapon)["range"]) * 1.05 and _cd <= 0.0 and _reload_t <= 0.0 and _facing_ok(dir):
		_shoot(dir, in_car, pl)


func _cover_goal(delta: float, pl: Player, target_pos: Vector3, dist: float) -> Vector3:
	var threatened := _under_fire > 0.0 or _reload_t > 0.0 or hp < max_hp * 0.45
	if dist < 3.0 or dist > float(WeaponDefs.get_def(weapon)["range"]) * 1.25 or not threatened:
		if _cover:
			_cover.clear()
		return Vector3.INF
	_cover_tick -= delta
	_cover_verify -= delta
	if _cover_tick <= 0.0:
		_cover_tick = _rng.randf_range(0.10, 0.19)
		var space := get_world_3d().direct_space_state
		if _cover and _cover.cover.is_finite():
			if _detour_t > 0.0:
				_cover.clear()
			elif _cover_verify <= 0.0 or _cover.threat.distance_squared_to(target_pos) > 1.0:
				_cover.recheck(space, target_pos)
				_cover_verify = 0.55
		elif _cover and _cover.searching:
			if _cover.threat.distance_squared_to(target_pos) > 16.0 or global_position.distance_squared_to(_cover.origin) > 1.0:
				_cover.clear()
			else:
				_cover.step(space)
				if not _cover.searching and not _cover.cover.is_finite():
					_cover_tick = 1.2
		elif _los:
			if _cover == null:
				_cover = CoverFinder.new()
			var car: Vehicle = pl.vehicle if pl.vehicle else pl.riding
			_cover.start(global_position, target_pos, get_rid(), car.get_rid() if car else RID())
			_peek_t = -0.5
			_cover.step(space)
	if _cover == null:
		return Vector3.INF
	if _cover.searching:
		return global_position
	if not _cover.cover.is_finite():
		return Vector3.INF
	if _reload_t > 0.0:
		_peek_t = -0.45
	elif _peek_t > 0.0 or global_position.distance_to(_cover.cover) < 0.45:
		var was_peeking := _peek_t > 0.0
		_peek_t += delta if not was_peeking else -delta
		if not was_peeking and _peek_t >= 0.0:
			_peek_t = 0.95 + minf(_cover.cover.distance_to(_cover.peek) / speed, 1.6)
		elif was_peeking and _peek_t <= 0.0:
			_peek_t = -0.55
	return _cover.peek if _peek_t > 0.0 else _cover.cover


func _vehicle_chase(delta: float, pl: Player, dist: float) -> bool:
	var car: Vehicle = pl.vehicle if pl.vehicle else pl.riding
	if dist <= 14.0 or Vector2(car.linear_velocity.x, car.linear_velocity.z).length() <= 4.0:
		_far_t = 0.0
		return false
	_far_t += delta
	if _far_t <= (1.0 if home_driver else 1.6):
		return false
	if _home_ready(40.0):
		_board_walk(delta, 1.0)
		return true
	if dist <= 30.0:
		return false
	if dist > float(WeaponDefs.get_def(weapon)["range"]) * 1.3:
		abandoned = true
		body.set_aim(false)
		body.set_crouch(0.0)
		_idle(delta, pl)
		return true
	_hold = true
	return false


func _home_ready(max_d: float) -> bool:
	if not is_instance_valid(home_car):
		home_car = null
		return false
	var c := home_car
	return not c.wrecked and not c.flooded and c.driver == null and not is_instance_valid(c.entry_user) \
		and c.roll.wheels_down > 0 and c.global_position.distance_to(global_position) <= max_d


func _board_walk(delta: float, pace: float) -> void:
	var c := home_car
	var side := 1 if c.exit_point(1).distance_to(global_position) < c.exit_point(-1).distance_to(global_position) else -1
	var goal := c.exit_point(side)
	var d := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
	var dir := d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	body.set_aim(false)
	body.set_crouch(0.0)
	_face(dir, delta)
	_move(_navigate(goal, delta) * speed * pace, delta)
	if is_instance_valid(return_driver):
		if d.length() < 0.65:
			c.driver = return_driver
			return_driver.enabled = true
			c.set_indicator(0)
			c.clear_controls()
			c.handbrake = false
			set_physics_process(false)
			queue_free()
		return
	var local := c.to_local(global_position)
	if Vector2(maxf(absf(local.x) - c.width * 0.5, 0.0), maxf(absf(local.z) - c.length * 0.5, 0.0)).length() < 2.2:
		_board(c)


func _board(c: Vehicle) -> void:
	var drv := PoliceDriver.on_car(c)
	if drv != null and drv.deployed:
		drv.resume()
	set_physics_process(false)
	queue_free()


func _shoot(dir: Vector3, in_car: bool, pl: Player) -> void:
	var def := WeaponDefs.get_def(weapon)
	if mag <= 0:
		_reload_t = float(def["reload"]) * 1.3
		body.play(CharBody.Gesture.RELOAD, minf(_reload_t, 1.6))
		mag = int(def["mag"])
		if _bubble_t <= 0.0 and _rng.randf() < 0.4:
			say(RELOAD_LINES[_rng.randi() % RELOAD_LINES.size()], 1.2)
		return
	var acc := accuracy
	if Wanted.inst:
		acc = clampf(acc * Wanted.inst.director.accuracy(), 0.0, 1.0)
	var calm_cop := team == "police" and Wanted.inst.level < 3.0
	if calm_cop:
		acc *= 0.6
	if in_car:
		acc *= 0.7
	if pl.rolling():
		acc *= 0.3
	var muzzle := global_position + Vector3(0, 1.3, 0) + dir * 0.6
	body.recoil(0.15 + float(def["knock"]) * 0.06)
	var vis := muzzle
	if _gun:
		vis = body.hand_r().global_position + dir * (_gun.mesh as BoxMesh).size.z * 0.6 * CharLook.VIS
	Combat.inst.fire(self, muzzle, Vector2(dir.x, dir.z), weapon, acc, team, vis)
	mag -= 1
	_cd = float(def["rate"]) * _rng.randf_range(1.4, 2.2)
	if def["auto"]:
		_cd = float(def["rate"]) * 1.6
		if _rng.randf() < 0.18:
			_cd = _rng.randf_range(0.7, 1.3)
	if calm_cop:
		_cd = _cd * 2.5 + 0.6
	if Wanted.inst:
		_cd /= Wanted.inst.director.aggression()
	if mag <= 0:
		_reload_t = float(def["reload"]) * 1.3
		body.play(CharBody.Gesture.RELOAD, minf(_reload_t, 1.6))
		mag = int(def["mag"])


func _arrest(delta: float, d: Vector3, dist: float) -> void:
	var dir := d.normalized() if dist > 0.01 else Vector3.FORWARD
	_face(dir, delta)
	var want := Vector3.ZERO
	if dist > 1.0:
		want = dir * speed
	_move(want, delta)
	if dist < 1.6 and _los:
		Wanted.inst.bust_contact = true
	if _bubble_t <= 0.0 and _rng.randf() < delta * 0.4:
		say(ARREST_LINES[_rng.randi() % ARREST_LINES.size()], 1.6)


func _leave_building() -> void:
	var here := Vector2(global_position.x, global_position.z)
	if not Sight.inside_building(here):
		return
	var out := GroundClear.settle(here, 0.6)
	global_position.x = out.x
	global_position.z = out.y


func _idle(delta: float, pl: Player) -> void:
	var away := Vector3(global_position.x - pl.global_position.x, 0, global_position.z - pl.global_position.z)
	var want := Vector3.ZERO
	if team != "police" and away.length() < 25.0:
		want = away.normalized() * speed * 0.35
	_move(want, delta)
	if want.length() > 0.1:
		_face(want.normalized(), delta)


static func _fighter_loco() -> CharLoco:
	var l := CharLoco.npc()
	l.accel = 16.0
	l.brake = 26.0
	l.turn_idle = 12.0
	l.turn_run = 7.0
	l.turn_acc = 60.0
	return l


func _face(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.01:
		return
	_loco.heading = rotation.y
	_loco.turn_toward(atan2(-dir.x, -dir.z), _loco.vel.length(), delta)
	rotation.y = _loco.heading


func _facing_ok(dir: Vector3) -> bool:
	return absf(angle_difference(rotation.y, atan2(-dir.x, -dir.z))) < 0.5


func _move(want: Vector3, delta: float) -> void:
	if _detour_t > 0.0:
		_detour_t -= delta
		want = _detour * maxf(want.length(), speed * 0.8)
	if _wstate != WaterState.DRY:
		want *= WaterState.speed_k(_wstate, speed)
	var frame := Engine.get_physics_frames()
	if frame - _move_frame > 2:
		_loco.vel = Vector2.ZERO
	_move_frame = frame
	var flow := _loco.approach(Vector2(want.x, want.z), delta)
	velocity = Vector3(flow.x, want.y, flow.y)
	move_and_slide()
	var actual := get_real_velocity()
	if Vector2(actual.x, actual.z).length_squared() < flow.length_squared():
		_loco.vel = Vector2(actual.x, actual.z)
	_snap_feet(delta)
	if want.length() > 1.0 and get_real_velocity().length() < want.length() * 0.3:
		_blocked_t += delta
		if _blocked_t > 0.5 and _detour_t <= 0.0:
			_blocked_t = 0.0
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			_detour = want.normalized().rotated(Vector3.UP, side * 1.25)
			_route_points.clear()
			_detour_t = 1.0
			_strafe = -_strafe
	else:
		_blocked_t = 0.0


func _snap_feet(delta: float) -> void:
	var p := global_position
	_wstate = WaterState.char_state(WaterState.depth_at(p.x, p.z), _wstate)
	var was_swimming := _swim
	_swim = _wstate == WaterState.SWIM
	global_position.y = WaterState.foot_y(p, _wstate, _surface, 0.0 if was_swimming != _swim else delta)


func _on_body_settled() -> void:
	global_position = Terrain.at(body.ground_pos())
	if not alive and _puddle == null:
		down_t = 0.0
		_puddle = Combat.make_puddle()
		add_child(_puddle)


func _tick_down(delta: float) -> void:
	down_t += delta
	if body.is_ragdoll():
		global_position = Terrain.at(body.ground_pos())
	if _puddle:
		_puddle.scale = Vector3.ONE * minf(0.2 + down_t * 0.3, 1.8)
