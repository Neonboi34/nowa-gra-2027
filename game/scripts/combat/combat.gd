class_name Combat
extends Node3D

const Close := preload("res://scripts/combat/close_combat.gd")
const MAX_DECALS := 90
const IMPACT_MIN_SPEED := 2.5
const ShotFx := preload("res://scripts/combat/shot_fx.gd")
const PIERCE_REACH := 6.0
const PIERCE_MASS := 60.0

signal shot_fired(pos: Vector3)

static var inst: Combat
static var _puddle_mat: StandardMaterial3D
static var _scorch_mat: StandardMaterial3D

var player: Player
var streamer: WorldStreamer
var traffic: TrafficManager
var pedestrians: PedestrianManager
var camera: TopDownCamera
var tokens := preload("res://scripts/combat/close_combat.gd").new()
var kills := 0
var wrecks := 0

var _tracer_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var effects: ShotFx
var _decals: Array[Node3D] = []
var _hit_cool: Dictionary = {}
var _time := 0.0
var _light_check := -1.0
var _lit := false
var _horn_on := false
var _rng := RandomNumberGenerator.new()


class Observation:
	var suspicion := 0.0
	var wait := 0.0
	var accumulated := 0.0
	var seen := false
	var alerted := false
	var close := false

	func sample(c: Combat, observer: Node3D, target: Vector3, reach: float, delta: float, interval: float) -> bool:
		wait -= delta
		accumulated += delta
		var offset := target - observer.global_position
		offset.y = 0.0
		var distance := offset.length()
		var entered := not close and distance <= 6.0
		close = distance <= 6.0
		if wait > 0.0 and not alerted and not entered:
			return seen
		var elapsed := accumulated
		accumulated = 0.0
		wait = interval
		var instant := distance <= 6.0 or alerted
		alerted = false
		var eligible := instant or (distance <= reach and -observer.global_basis.z.dot(offset.normalized()) >= 0.573576 and distance <= reach * c.visibility_scale(target))
		if not eligible or not c.line_of_sight(observer.global_position, target, observer):
			suspicion = 0.0
			seen = false
			return false
		var delay := 0.3 + 1.2 * clampf((distance - 6.0) / (reach - 6.0), 0.0, 1.0)
		suspicion = 1.0 if instant else minf(1.0, suspicion + elapsed / delay)
		seen = suspicion >= 1.0
		return seen


func visibility_scale(target: Vector3) -> float:
	if Atmosphere.night < 0.5:
		return 1.0
	if _time >= _light_check:
		_light_check = _time + 0.3
		_lit = false
		for node in get_tree().get_nodes_in_group("light_pools"):
			var pools := node as MultiMeshInstance3D
			var local := pools.to_local(target)
			if not pools.get_aabb().grow(7.0).has_point(local):
				continue
			for i in pools.multimesh.instance_count:
				if pools.multimesh.get_instance_transform(i).origin.distance_squared_to(local) < 49.0:
					_lit = true
					return 1.0
	return 1.0 if _lit else 0.6


func _enter_tree() -> void:
	inst = self
	get_tree().node_added.connect(_watch_vehicle)
	for v in Vehicle.all:
		_watch_vehicle(v)


func _watch_vehicle(node: Node) -> void:
	if node is Vehicle:
		var callback := _crash_noise.bind(node)
		if not node.impact.is_connected(callback):
			node.impact.connect(callback)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_watch_vehicle)
	if inst == self:
		inst = null


func setup(p: Player, s: WorldStreamer, t: TrafficManager, pm: PedestrianManager, cam: TopDownCamera) -> void:
	player = p
	streamer = s
	traffic = t
	pedestrians = pm
	camera = cam
	_rng.randomize()
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.92, 0.6)
	_tracer_mat.emission_enabled = true
	_tracer_mat.emission = Color(1.0, 0.85, 0.4)
	_tracer_mat.emission_energy_multiplier = 2.0
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1.0, 0.75, 0.3, 0.9)
	_flash_mat.albedo_texture = ProcTex.puff()
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	shot_fx()


func shot_fx() -> ShotFx:
	if effects == null:
		effects = ShotFx.new()
		add_child(effects)
	return effects


func sound_space(pos: Vector3) -> String:
	if InteriorState.active:
		return "room"
	var space := get_world_3d().direct_space_state
	var walls := 0
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.4, pos + Vector3.UP * 0.4 + dir * 18.0, 1)
		if not space.intersect_ray(q).is_empty():
			walls += 1
	return "street" if walls >= 2 else "field"


static func make_puddle() -> MeshInstance3D:
	if _puddle_mat == null:
		_puddle_mat = StandardMaterial3D.new()
		_puddle_mat.albedo_color = Color(0.28, 0.03, 0.03, 0.85)
		_puddle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puddle_mat.albedo_texture = ProcTex.puff()
		_puddle_mat.roughness = 0.25
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	mi.material_override = _puddle_mat
	mi.position = Vector3(0, 0.22, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * 0.2
	return mi


func line_of_sight(from: Vector3, to: Vector3, exclude: Node = null) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 1.3, 0), to + Vector3(0, 1.3, 0), 1)
	if exclude is CollisionObject3D:
		q.exclude = [(exclude as CollisionObject3D).get_rid()]
	return space.intersect_ray(q).is_empty()


func _excludes(shooter: Node) -> Array[RID]:
	var out: Array[RID] = []
	if shooter is CollisionObject3D:
		out.append((shooter as CollisionObject3D).get_rid())
	if shooter is Player:
		var p := shooter as Player
		if p.vehicle:
			out.append(p.vehicle.get_rid())
		if p.riding:
			out.append(p.riding.get_rid())
	return out


func fire(shooter: Node3D, origin: Vector3, dir2: Vector2, w: int, accuracy: float, team: String, vis := Vector3.INF, aim_at := Vector3.INF, range_override := 0.0) -> void:
	shot_fired.emit(origin)
	if not vis.is_finite():
		vis = origin
	var def := WeaponDefs.get_def(w)
	var heavy := WeaponDefs.is_heavy(w)
	var pellets: int = def["pellets"]
	var spread: float = float(def["spread"]) * (2.0 - accuracy) + (1.0 - accuracy) * 0.12
	var rng: float = range_override if range_override > 0.0 else def["range"]
	var knock: float = def["knock"]
	var aim_offset := aim_at - origin
	var base := Vector2(aim_offset.x, aim_offset.z).normalized() if aim_at.is_finite() else dir2.normalized()
	var space := get_world_3d().direct_space_state
	var by_player := shooter is Player
	var struck := false
	for i in pellets:
		var a := _rng.randfn(0.0, spread * 0.5)
		var d2 := base.rotated(a)
		var distance := rng * _rng.randf_range(0.92, 1.0)
		var end := origin + Vector3(d2.x, 0, d2.y) * distance
		if aim_at.is_finite():
			end.y += aim_offset.y * distance / maxf(Vector2(aim_offset.x, aim_offset.z).length(), 0.1)
		else:
			end.y = InteriorState.ground(end.x, end.z) + origin.y - InteriorState.ground(origin.x, origin.z)
		var ex := _excludes(shooter)
		var passed: Array[Node] = []
		var dmg: float = def["dmg"]
		var passes := 2 if heavy else 1
		var hit_pos := end
		while passes > 0:
			passes -= 1
			var q := PhysicsRayQueryParameters3D.create(origin, end, 1 | 2 | 4 | 8 | 16)
			q.exclude = ex
			var hit := space.intersect_ray(q)
			hit_pos = end
			var hit_t := 1.0
			var collider: Object = null
			if not hit.is_empty():
				hit_pos = hit["position"]
				collider = hit["collider"]
				hit_t = origin.distance_to(hit_pos) / maxf(origin.distance_to(end), 0.01)
			var ped := _ped_on_ray(origin, end, hit_t, shooter, aim_at.is_finite(), passed)
			var play := _street_play()
			if play:
				var near_t := hit_t if ped == null else _along(origin, end, ped.global_position)
				var actor := play.actor_on_ray(origin, end, near_t, aim_at.is_finite())
				if actor:
					ped = play.turn_loose(actor, Vector2(origin.x, origin.z))
			var rider_limit := hit_pos
			if ped:
				var ped_pos := ped.global_position
				var ped_distance := Vector2(ped_pos.x - origin.x, ped_pos.z - origin.z).dot(d2)
				rider_limit = origin.lerp(end, ped_distance / distance)
			var rider_hit := _rider_on_ray(origin, end, rider_limit, shooter, team)
			var seat_limit := hit_t if ped == null else minf(hit_t, _along(origin, end, ped.global_position))
			var seated := {} if rider_hit else CarOccupants.on_ray(origin, end, seat_limit, collider if ped == null else null, shooter, team, not aim_at.is_finite())
			var info := {"source": shooter, "kind": "bullet", "from": origin, "push": Vector3(d2.x, 0, d2.y) * knock, "team": team}
			var through := false
			if rider_hit:
				hit_pos = rider_hit.rider.chest_position()
				var thrown := rider_hit.knock_rider(0.0, origin)
				if thrown:
					thrown.call("take_damage", dmg, info)
					_burst(hit_pos, Color(0.6, 0.05, 0.04), 10, 2.5)
					struck = true
			elif not seated.is_empty():
				var car: Vehicle = seated["car"]
				hit_pos = seated["point"]
				car.occupants.damage(seated["seat"], dmg, info)
				car.take_damage(float(def.get("car_dmg", dmg * 0.8)) * 0.25, info)
				_impact("spark", hit_pos, d2, heavy)
				_burst(hit_pos, Color(0.6, 0.75, 0.85), 8, 2.0)
				_burst(hit_pos, Color(0.6, 0.05, 0.04), 24 if heavy else 10, 4.5 if heavy else 2.5)
				struck = true
			elif ped:
				hit_pos = ped.global_position + Vector3(0, 1.1 * CharLook.VIS, 0)
				ped.take_damage(dmg, info)
				_burst(hit_pos, Color(0.6, 0.05, 0.04), 24 if heavy else 10, 4.5 if heavy else 2.5)
				struck = true
				passed.append(ped)
				through = true
				end = origin.lerp(end, minf(1.0, (origin.distance_to(ped.global_position) + PIERCE_REACH) / distance))
				dmg *= 0.6
			elif collider and collider.has_method("take_damage"):
				if collider is Vehicle:
					collider.take_damage(float(def.get("car_dmg", dmg * 0.8)), info)
					_impact("spark", hit_pos, d2, heavy)
					struck = true
				elif collider is Fighter or collider is Player:
					if not (team == "police" and collider is Fighter and (collider as Fighter).team == "police"):
						var hit_damage := dmg
						if collider is Player and shooter.is_in_group("mission") and Wanted.inst:
							hit_damage *= Wanted.inst.director.dmg_mult()
						collider.take_damage(hit_damage, info)
						hit_pos.y = maxf(hit_pos.y, (collider as Node3D).global_position.y + 1.1 * CharLook.VIS)
						_burst(hit_pos, Color(0.6, 0.05, 0.04), 24 if heavy else 10, 4.5 if heavy else 2.5)
						struck = true
						if collider is Fighter:
							ex.append((collider as Fighter).get_rid())
							through = true
							end = origin.lerp(end, minf(1.0, (origin.distance_to(hit_pos) + PIERCE_REACH) / distance))
							dmg *= 0.6
				elif collider is PoliceHelicopter and team != "police":
					(collider as PoliceHelicopter).take_damage(dmg, info)
					_impact("spark", hit_pos, d2, heavy)
					struck = true
			elif collider is RigidBody3D and heavy and (collider as RigidBody3D).mass <= PIERCE_MASS:
				var body := collider as RigidBody3D
				body.apply_impulse(Vector3(d2.x, 0.25, d2.y) * minf(body.mass * knock, 90.0), hit_pos - body.global_position)
				_impact("splinter", hit_pos, d2, heavy)
				ex.append(body.get_rid())
				through = true
			elif collider:
				_impact("wall", hit_pos, d2, heavy)
				if _rng.randf() < 0.25:
					Sfx.play_at("ricochet", hit_pos, -8.0)
			elif not InteriorState.active and Terrain.has_water() and Terrain.water_depth(hit_pos.x, hit_pos.z) > 0.15:
				Splash.burst(hit_pos.x, hit_pos.z, Splash.Kind.SPLASH, 0.5)
			if not through:
				break
		if by_player and i == 0:
			_alert_targets(origin, hit_pos)
		_tracer(vis, hit_pos, 0.025 if heavy else 0.05)
	if heavy:
		var forward := Vector3(base.x, 0, base.y)
		var barrel := Callable()
		var follow := Callable()
		if by_player:
			barrel = (shooter as Player).rifle.muzzle
			follow = (shooter as Player).rifle.muzzle_xf
		shot_fx().shot(vis, forward, barrel, follow)
		Sfx.shot(origin, sound_space(origin))
		if by_player and struck:
			shot_fx().hit_stop()
		noise(origin, float(def["noise"]), shooter, CharEvents.Kind.GUNSHOT)
	else:
		_flash(vis)
		Sfx.play_at(String(def["sound"]), origin, 0.0 if by_player else -3.0)
		noise(origin, float(def["noise"]), shooter)
	if by_player:
		Wanted.crime_at(0.25, origin)


func _impact(kind: String, at: Vector3, d2: Vector2, heavy: bool) -> void:
	if heavy:
		shot_fx().puff(kind, at, Vector3(-d2.x, 0.45, -d2.y))
	elif kind == "spark":
		_burst(at, Color(1.0, 0.85, 0.4), 6, 4.0)
	else:
		_burst(at, Color(0.85, 0.8, 0.7), 5, 3.0)


func _along(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	return Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(ab.length_squared(), 0.01)


func _street_play() -> StreetPlay:
	return get_tree().get_first_node_in_group("street_play") as StreetPlay


func _rider_on_ray(origin: Vector3, end: Vector3, limit: Vector3, shooter: Node, team: String) -> Vehicle:
	var dir := origin.direction_to(end)
	var best_dist := origin.distance_to(limit)
	var best: Vehicle
	for v in Vehicle.all:
		if not is_instance_valid(v.rider) or not is_instance_valid(v.rider.body):
			continue
		if not is_instance_valid(v.driver) or v.driver == shooter or (team == "police" and v.police):
			continue
		var offset := v.rider.chest_position() - origin
		var along := offset.dot(dir)
		var radius := 0.42 * CharLook.VIS
		var chord := radius * radius - (offset - dir * along).length_squared()
		if chord <= 0.0:
			continue
		var distance := along - sqrt(chord)
		if distance > 0.0 and distance < best_dist:
			best = v
			best_dist = distance
	return best


func _ped_on_ray(a: Vector3, b: Vector3, max_t: float, shooter: Node, check_height: bool, skip: Array[Node] = []) -> Pedestrian:
	var a2 := Vector2(a.x, a.z)
	var ab := Vector2(b.x, b.z) - a2
	var l2 := ab.length_squared()
	if l2 < 0.01:
		return null
	var best: Pedestrian = null
	var best_t := max_t
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		if ped == shooter or skip.has(ped) or ped.state == Pedestrian.State.DOWN:
			continue
		var p := ped.pos2() - a2
		var t := p.dot(ab) / l2
		if t <= 0.0 or t >= best_t:
			continue
		if (p - ab * t).length() < 0.42:
			var height := lerpf(a.y, b.y, t) - ped.global_position.y
			if check_height and (height < 0.0 or height > 1.85 * CharLook.VIS):
				continue
			best_t = t
			best = ped
	return best


func melee(attacker: Node3D, w: int, team: String, move: Close) -> bool:
	var def := WeaponDefs.get_def(w)
	var reach: float = def["range"]
	var dmg: float = def["dmg"]
	if w == WeaponDefs.FISTS:
		dmg *= move.POWER[move.strike]
	var fwd := -attacker.global_transform.basis.z
	var f2 := Vector2(fwd.x, fwd.z).normalized()
	var a2 := Vector2(attacker.global_position.x, attacker.global_position.z)
	var info := {"source": attacker, "kind": "melee", "from": attacker.global_position, "push": Vector3(f2.x, 0, f2.y) * float(def["knock"]), "team": team}
	if w == WeaponDefs.FISTS:
		info["push"] = Vector3(f2.x, 0, f2.y) * move.impact()
	var targets: Array = []
	if attacker is Player:
		for n in get_tree().get_nodes_in_group("fighters"):
			if (n as Fighter).alive and not (n as Fighter).body.is_down():
				targets.append(n)
		for n in get_tree().get_nodes_in_group("pedestrians"):
			if (n as Pedestrian).state not in [Pedestrian.State.DOWN, Pedestrian.State.KNOCKED]:
				targets.append(n)
		var play := _street_play()
		if play:
			for actor in play.actors_in_front(a2, f2, reach + 0.35):
				var turned := play.turn_loose(actor, a2)
				if turned:
					targets.append(turned)
	if player and not (attacker is Player) and not player.dead and player.vehicle == null and player.riding == null:
		targets.append(player)
	var hit_any := false
	for n in targets:
		var t := n as Node3D
		var rel := Vector2(t.global_position.x, t.global_position.z) - a2
		var dist := rel.length()
		if dist > reach + 0.35 or (dist > 0.3 and rel.normalized().dot(f2) < 0.45):
			continue
		if not line_of_sight(attacker.global_position, t.global_position, attacker):
			continue
		if t is Player and (player.rolling() or player.body.is_down() or player.invuln > 0.0):
			continue
		if t is Fighter or t is Player:
			var defence: Close = t.get("duel")
			if defence.evade > 0.0:
				continue
			if defence.guard > 0.0 and t.global_basis.z.dot(t.global_position - attacker.global_position) > 0.0:
				Sfx.play_at("punch", t.global_position, -10.0, 0.75)
				return true
			defence.stagger()
		t.call("take_damage", dmg, info)
		var victim_body := t.get("body") as CharBody
		if victim_body:
			victim_body.contact_pause = Close.PAUSE
		hit_any = true
		_burst(t.global_position + Vector3(0, 1.1 * CharLook.VIS, 0), Color(0.6, 0.05, 0.04), 5, 1.5)
		CharEvents.emit(t.global_position, 14.0, CharEvents.Kind.FIGHT, 1.0)
		break
	if not hit_any and player and not (attacker is Player) and (player.vehicle or player.riding):
		var car: Vehicle = player.vehicle if player.vehicle else player.riding
		var rel2 := Vector2(car.global_position.x, car.global_position.z) - a2
		if rel2.length() < car.length * 0.5 + reach + 0.6:
			car.take_damage(dmg * 0.5, info)
			hit_any = true
	if hit_any:
		move.pause = Close.PAUSE
		var attacker_body := attacker.get("body") as CharBody
		if attacker_body:
			attacker_body.contact_pause = Close.PAUSE
		if camera and attacker is Player:
			camera.add_shake(0.13)
		Sfx.play_at("punch", attacker.global_position, -4.0)
	elif move.active >= Close.ACTIVE:
		Sfx.play_at("throw", attacker.global_position, -14.0)
	return hit_any


func _alert_targets(origin: Vector3, end: Vector3) -> void:
	for node in get_tree().get_nodes_in_group("fighters"):
		var f := node as Fighter
		if not f.alive or f._los or (f.team != "police" and not f.hostile()):
			continue
		var chest := f.global_position + Vector3.UP * 1.2
		if Geometry3D.get_closest_point_to_segment(chest, origin, end).distance_squared_to(chest) < 1.44:
			f.vision.alerted = true
			f._los = f.vision.sample(self, f, player.target_position(), 32.0, 0.0, 0.15)
	for node in get_tree().get_nodes_in_group("police_cars"):
		var v := node as Vehicle
		var driver := v.driver as PoliceDriver
		if driver and not driver.vision.seen and Geometry3D.get_closest_point_to_segment(v.global_position, origin, end).distance_to(v.global_position) < v.length * 0.6:
			driver.vision.alerted = true
			driver.vision.sample(self, v, player.target_position(), 40.0, 0.0, 0.3)


func investigate_noise(pos: Vector3, radius: float, source: Node = null) -> void:
	for node in get_tree().get_nodes_in_group("fighters"):
		var f := node as Fighter
		if f != source and f.global_position.distance_squared_to(pos) <= radius * radius:
			f.hear(pos)
	for node in get_tree().get_nodes_in_group("police_cars"):
		var car := node as Vehicle
		if car.driver is PoliceDriver and car.global_position.distance_squared_to(pos) <= radius * radius:
			(car.driver as PoliceDriver).hear(pos)


func noise(pos: Vector3, radius: float, source: Node = null, kind := -1) -> void:
	investigate_noise(pos, radius, source)
	for v in Vehicle.all:
		var driver := v.driver as TrafficDriver
		if driver and not driver is PoliceDriver and not v.police and not v.wrecked and v.global_position.distance_squared_to(pos) <= 900.0:
			driver.response.gunfire(driver, pos)
	if kind < 0:
		kind = CharEvents.Kind.EXPLOSION if radius >= 60.0 else CharEvents.Kind.GUNSHOT
	CharEvents.emit(pos, radius * 1.3, kind)
	if kind == CharEvents.Kind.GUNSHOT and _street_play():
		_street_play().scare(pos, 12.0)
	if pedestrians and radius > 6.0:
		pedestrians.panic_around(Vector2(pos.x, pos.z), radius, 7.0)


func explode(pos: Vector3, radius: float, dmg: float, source: Node) -> void:
	var p2 := Vector2(pos.x, pos.z)
	var by_player := source is Player
	var info_base := {"source": source, "kind": "explosion", "from": pos}
	for n in get_tree().get_nodes_in_group("pedestrians"):
		var ped := n as Pedestrian
		var d := ped.pos2().distance_to(p2)
		if d < radius:
			var info := info_base.duplicate()
			var away := (ped.pos2() - p2).normalized()
			info["push"] = Vector3(away.x, 0, away.y) * 9.0
			ped.take_damage(dmg * (1.0 - d / radius) + 10.0, info)
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		var d := f.pos2().distance_to(p2)
		if f.alive and d < radius:
			var info := info_base.duplicate()
			var away := (f.pos2() - p2).normalized()
			info["push"] = Vector3(away.x, 0, away.y) * 9.0
			f.take_damage(dmg * (1.0 - d / radius) + 10.0, info)
	if player and not player.dead:
		var pp := player.global_position
		var d := Vector2(pp.x, pp.z).distance_to(p2)
		if d < radius and player.vehicle == null and player.riding == null:
			var info := info_base.duplicate()
			var away := (Vector2(pp.x, pp.z) - p2).normalized()
			info["push"] = Vector3(away.x, 0, away.y) * 9.0
			player.take_damage(dmg * (1.0 - d / radius) + 5.0, info)
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		var vp := Vector2(v.global_position.x, v.global_position.z)
		var d := vp.distance_to(p2)
		if d < radius * 1.3 and v != source:
			var away := (vp - p2) / maxf(d, 0.05)
			var k := 1.0 - d / (radius * 1.3)
			v.apply_central_impulse(Vector3(away.x, 0, away.y) * v.vehicle_mass * 7.0 * k)
			v.apply_torque_impulse(Vector3(0, _rng.randf_range(-1.0, 1.0) * v.vehicle_mass * 6.0 * k, 0))
			var info := info_base.duplicate()
			v.take_damage(dmg * 3.5 * k, info)
	if Terrain.has_water() and Terrain.water_depth(pos.x, pos.z) > 0.2:
		Splash.burst(pos.x, pos.z, Splash.Kind.BIG, 1.0)
	_explosion_fx(pos, radius)
	Sfx.play_at("boom", pos, 4.0)
	noise(pos, 70.0)
	if camera and player:
		var cd := Vector2(player.global_position.x, player.global_position.z).distance_to(p2)
		camera.add_shake(clampf(1.4 - cd / 40.0, 0.0, 1.2))
	if by_player:
		Wanted.crime_at(1.0, pos)


func _physics_process(delta: float) -> void:
	var t0 := Prof.t()
	_combat_step(delta)
	Prof.add(&"combat", t0)


func _combat_step(delta: float) -> void:
	_time += delta
	var honking := player != null and player.vehicle != null and player.vehicle.horn
	if honking and not _horn_on:
		investigate_noise(player.vehicle.global_position, 20.0)
	_horn_on = honking
	_run_over_checks()


func _run_over_checks() -> void:
	var actors: Array = []
	if player and not player.dead and player.vehicle == null and player.riding == null and player.visible:
		actors.append(player)
	for n in get_tree().get_nodes_in_group("fighters"):
		if (n as Fighter).alive:
			actors.append(n)
	if actors.is_empty():
		return
	for vn in get_tree().get_nodes_in_group("vehicles"):
		var v := vn as Vehicle
		var vel := v.linear_velocity
		var spd := Vector2(vel.x, vel.z).length()
		if spd < 3.0:
			continue
		var vp := v.global_position
		var reach := v.length * 0.5 + 1.0
		for a in actors:
			var act := a as Node3D
			var ap := act.global_position
			if absf(ap.x - vp.x) > reach or absf(ap.z - vp.z) > reach or absf(ap.y - vp.y) > 2.5:
				continue
			if act is Player and (act as Player).in_train():
				continue
			var local := v.global_transform.affine_inverse() * ap
			if absf(local.x) > v.width * 0.5 + 0.35 or absf(local.z) > v.length * 0.5 + 0.35:
				continue
			var normal := v.global_transform.basis.x * signf(local.x if absf(local.x) > 0.01 else 1.0)
			if absf(local.z) - v.length * 0.5 > absf(local.x) - v.width * 0.5:
				normal = v.global_transform.basis.z * signf(local.z)
			normal.y = 0.0
			normal = normal.normalized()
			var vv := Vector3(vel.x, 0, vel.z)
			var walker_v: Vector3 = act.velocity if act is CharacterBody3D else Vector3.ZERO
			var car_part := vv.dot(normal)
			var closing := car_part - walker_v.dot(normal) * 0.25
			if car_part < IMPACT_MIN_SPEED or closing < 3.0:
				continue
			var id := act.get_instance_id()
			if float(_hit_cool.get(id, -1.0)) > _time:
				continue
			_hit_cool[id] = _time + 0.6
			var side := v.global_transform.basis.x * signf(local.x if absf(local.x) > 0.01 else 1.0)
			var push := vv * 0.8 + side * 3.0
			var info := {"source": v.driver if v.driver else v, "kind": "vehicle", "from": vp, "push": push, "vehicle": v}
			var dmg := (closing - 3.0) * 7.0
			act.call("take_damage", dmg, info)
			if act is Fighter and (act as Fighter).alive:
				(act as Fighter).knock(push)
			v.apply_central_impulse(-vel.normalized() * minf(spd, 20.0) * 50.0)
			v.impact.emit(clampf(spd * 0.25, 1.6, 6.0))
			v.crash_sound(clampf(spd * 0.25, 1.6, 6.0), Sfx.Hit.PERSON)
			Sfx.play_at("splat", ap, -2.0)


func eject_driver(v: Vehicle, by: Player, side: float) -> void:
	var drv := v.driver
	if drv == null or drv is Player:
		return
	if v.two_wheel:
		Wanted.crime_at(0.35, v.global_position)
		v.knock_rider(4.5, v.global_position + v.global_basis.x * side)
		return
	if drv.has_method("release"):
		drv.call("release")
	v.driver = null
	var seated := CarOccupants.take_driver(v)
	CarOccupants.clear(v)
	if seated and (drv is PoliceDriver or pedestrians == null):
		seated.queue_free()
		seated = null
	var spot := v.entry_driver_position(side)
	var push := (v.global_basis.x * side + v.global_basis.z * 0.62).normalized() * 4.1
	Sfx.play_at("punch", spot, -7.0)
	if drv is PoliceDriver:
		var cop := spawn_fighter("police", spot, WeaponDefs.PISTOL, 70.0, 0.0)
		cop.body.pose_dragged_from_seat(push, spot)
		cop.body.ragdoll(push, 0.8, 0.65, false, 1.1, v)
		cop.say("Hey! That's a police car!")
		Wanted.crime_at(1.0, spot)
		return
	if drv is TrafficDriver or drv is RouteDriver:
		Wanted.crime_at(0.35, spot)
		if drv is TrafficDriver and _rng.randf() < 0.2:
			if seated:
				seated.queue_free()
			var fighter := _road_rage_driver(spot, "Get out of my car!")
			fighter.body.pose_dragged_from_seat(push, spot)
			fighter.body.ragdoll(push, 0.8, 0.65, false, 1.25, v)
		elif pedestrians:
			var ped := pedestrians.spawn_loose(Vector2(spot.x, spot.z), Vector2(by.global_position.x, by.global_position.z), seated)
			CarOccupants.hand_over(ped, seated)
			ped.body.pose_dragged_from_seat(push, spot)
			ped.thrown(push, 2.0, v)
		else:
			var fighter := spawn_fighter("rage", spot, WeaponDefs.FISTS, 60.0, 0.0)
			fighter.body.pose_dragged_from_seat(push, spot)
			fighter.body.ragdoll(push, 0.8, 0.65, false, 1.25, v)


func _crash_noise(dv: float, v: Vehicle) -> void:
	if dv >= IMPACT_MIN_SPEED and is_inside_tree():
		var radius := clampf(dv * 3.0, 12.0, 45.0)
		CharEvents.emit(v.global_position, radius, CharEvents.Kind.CRASH)
		investigate_noise(v.global_position, radius)


func on_vehicle_hit(v: Vehicle, other: Vehicle, dv: float) -> void:
	if not player:
		return
	if player.vehicle == v and other.driver is PoliceDriver:
		Wanted.crime_at(0.5, other.global_position)
	_react(v, other, dv)
	_react(other, v, dv)


func _react(car: Vehicle, other: Vehicle, dv: float) -> void:
	var driver := car.driver as TrafficDriver
	if not driver or driver is PoliceDriver or car.wrecked or car.two_wheel or car.police:
		return
	driver.response.impact(driver, dv, player.vehicle == other or player.riding == other, player)


func _road_rage_driver(spot: Vector3, line: String) -> Fighter:
	var r := _rng.randi_range(0, 9)
	var w := WeaponDefs.FISTS if r < 9 else WeaponDefs.PISTOL
	var f := spawn_fighter("rage", spot, w, 60.0, 0.0)
	f.give_up = 25.0
	f.speed = 5.2
	f.say(line, 2.0)
	return f


func spawn_fighter(team: String, pos: Vector3, w: int, hp: float, armor: float) -> Fighter:
	var f := Fighter.new()
	f.team = team
	f.weapon = w
	f.hp = hp
	f.max_hp = hp
	f.armor = armor
	if team == "police":
		f.jacket = Color(0.12, 0.17, 0.32) if armor <= 0.0 else Color(0.1, 0.1, 0.12)
		f.cap = Color(0.06, 0.08, 0.16) if armor <= 0.0 else Color(0.2, 0.2, 0.22)
		f.accuracy = 0.6 if armor <= 0.0 else 0.75
	else:
		f.jacket = Pedestrian.JACKETS[_rng.randi() % Pedestrian.JACKETS.size()]
		f.cap = Color(0, 0, 0, 0)
		f.accuracy = 0.45
	add_child(f)
	f.global_position = pos
	f._snap_feet(0.0)
	return f


func free_spot(p: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.45
	q.shape = sph
	q.transform = Transform3D(Basis(), Terrain.at(p, 0.9))
	q.collision_mask = 1 | 2
	return space.intersect_shape(q, 1).is_empty()


func clear_police() -> void:
	for n in get_tree().get_nodes_in_group("fighters"):
		if not n.is_in_group("mission"):
			n.queue_free()


func _tracer(a: Vector3, b: Vector3, width: float) -> void:
	var len_ab := a.distance_to(b)
	if len_ab < 0.3:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, len_ab)
	mi.mesh = bm
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_interval(0.045)
	tw.tween_callback(mi.queue_free)


func _flash(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	mi.mesh = q
	mi.material_override = _flash_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = p
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 0.3, 0.05)
	tw.tween_callback(mi.queue_free)


func _burst(p: Vector3, col: Color, amount: int, vel: float) -> void:
	var fx := CPUParticles3D.new()
	fx.one_shot = true
	fx.explosiveness = 1.0
	fx.amount = amount
	fx.lifetime = 0.45
	fx.direction = Vector3.UP
	fx.spread = 80.0
	fx.initial_velocity_min = vel * 0.4
	fx.initial_velocity_max = vel
	fx.gravity = Vector3(0, -9.0, 0)
	fx.scale_amount_min = 0.08
	fx.scale_amount_max = 0.16
	fx.color = col
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	bm.material = m
	fx.mesh = bm
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fx)
	fx.global_position = p
	fx.emitting = true
	fx.finished.connect(fx.queue_free)


func _explosion_fx(p: Vector3, radius: float) -> void:
	var fire := CPUParticles3D.new()
	fire.one_shot = true
	fire.explosiveness = 0.9
	fire.amount = 40
	fire.lifetime = 0.9
	fire.direction = Vector3.UP
	fire.spread = 180.0
	fire.initial_velocity_min = radius * 0.6
	fire.initial_velocity_max = radius * 1.4
	fire.damping_min = radius * 1.2
	fire.damping_max = radius * 1.8
	fire.gravity = Vector3(0, 2.0, 0)
	fire.scale_amount_min = 1.6
	fire.scale_amount_max = 3.4
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.9, 0.5, 1.0))
	grad.add_point(0.35, Color(1.0, 0.45, 0.1, 0.9))
	grad.set_color(grad.get_point_count() - 1, Color(0.15, 0.13, 0.12, 0.0))
	fire.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_texture = ProcTex.puff()
	q.material = m
	fire.mesh = q
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fire)
	fire.global_position = p + Vector3(0, 0.8, 0)
	fire.emitting = true
	fire.finished.connect(fire.queue_free)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 9.0
	light.omni_range = radius * 3.0
	add_child(light)
	light.global_position = p + Vector3(0, 3.0, 0)
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.7)
	tw.tween_callback(light.queue_free)
	_decal(p, radius * 0.7, _scorch())


func _scorch() -> StandardMaterial3D:
	if _scorch_mat == null:
		_scorch_mat = StandardMaterial3D.new()
		_scorch_mat.albedo_color = Color(0.03, 0.03, 0.03, 0.8)
		_scorch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_scorch_mat.albedo_texture = ProcTex.puff()
	return _scorch_mat


func _decal(p: Vector3, size: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size) * 2.0
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_transform = Transform3D(Terrain.align(Terrain.normal(p.x, p.z, 1.5), _rng.randf() * TAU), Terrain.at(p, 0.235))
	_decals.append(mi)
	while _decals.size() > MAX_DECALS:
		var old: Node3D = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()
