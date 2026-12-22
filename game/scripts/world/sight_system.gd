class_name SightSystem
extends Node

const MASK_PX := 1024
const SIDE_STEP := 32.0
const SIDE_MIN := 64.0
const SIDE_MAX := 1024.0
const CPU_MAX := 150.0
const GROUND_DROP := 10.0
const LIGHT_FOOT := 22.0
const LIGHT_VEH := 36.0
const LIGHT_RATE := 40.0
const MAX_SEEN := 512
const HIDE_DELAY := 0.25
const ACTOR_STEP := 0.08
const FAN_PERIOD := 0.1
const FAN_JUMP := 4.0
const FAN_STILL := 0.05
const AIR_LOW := 7.0
const AIR_HIGH := 16.0

var player: Player
var camera: Camera3D
var pedestrians: PedestrianManager
var pass_node: SightPass
var suspended := false
var radius := 60.0
var reach := 60.0
var rays_ms := 0.0
var hidden_vehicles := 0
var hidden_peds := 0
var hidden_fighters := 0

var _on := false
var _vp: SubViewport
var _root2: Node2D
var _shadow_root: Node2D
var _seen_root: Node2D
var _shadow_mat: ShaderMaterial
var _shadow_nodes: Dictionary = {}
var _shadow_ver := -1
var _pool: Array[Polygon2D] = []
var _pool_used := 0
var _side := SIDE_MIN
var _org := Vector2.ZERO
var _eye := Vector2.ZERO
var _inside := false
var _light_r := LIGHT_FOOT
var _in_veh := false
var _dirty := true
var _drawn_eye := Vector2(INF, INF)
var _drawn_org := Vector2(INF, INF)
var _drawn_side := 0.0
var _drawn_inside := false
var _fan_t := 0.0
var _fan_eye := Vector2(INF, INF)
var _fan_r := 0.0
var _fan_ver := -1
var _now := 0.0
var _recent_facades := {}
var _facade_version := -1
var _facade_refresh := INF
var _act_t := 0.0
var _purge_t := 0.0
var _seen_at: Dictionary = {}
var _veil: ColorRect
var _air_k := 0.0
var _drawn_air := -1.0


func _ready() -> void:
	process_priority = 10
	_vp = SubViewport.new()
	_vp.size = Vector2i(MASK_PX, MASK_PX)
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.msaa_2d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	var base := ColorRect.new()
	base.color = Color.WHITE
	base.size = Vector2(MASK_PX, MASK_PX)
	_vp.add_child(base)
	_root2 = Node2D.new()
	_vp.add_child(_root2)
	_shadow_root = Node2D.new()
	_root2.add_child(_shadow_root)
	_seen_root = Node2D.new()
	_root2.add_child(_seen_root)
	_veil = ColorRect.new()
	_veil.color = Color(1.0, 1.0, 1.0, 0.0)
	_veil.size = Vector2(MASK_PX, MASK_PX)
	_vp.add_child(_veil)
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://shaders/sight_shadow.gdshader") as Shader
	RenderingServer.global_shader_parameter_set("los_mask", _vp.get_texture().get_rid())
	RenderingServer.global_shader_parameter_set("los_rect", Vector4(0, 0, SIDE_MIN, 0))
	RenderingServer.global_shader_parameter_set("los_eye", Vector4(0, 0, LIGHT_FOOT, 0))
	Sight.ensure()


func _exit_tree() -> void:
	Sight.active = false
	RenderingServer.global_shader_parameter_set("los_rect", Vector4(0, 0, SIDE_MIN, 0))
	RenderingServer.global_shader_parameter_set("los_eye", Vector4(0, 0, LIGHT_FOOT, 0))
	RenderingServer.global_shader_parameter_set("los_mask", RID())


func debug() -> Dictionary:
	return {"enabled": _on, "reach": snappedf(reach, 0.1), "radius": snappedf(radius, 0.1), "light_r": snappedf(_light_r, 0.1), "in_vehicle": _in_veh,
		"rays_ms": snappedf(rays_ms, 0.01), "eye_inside": _inside, "seen_buildings": Sight.seen.size(), "registered_chunks": Sight.chunks.size(),
		"shadow_chunks": _shadow_nodes.size(), "mask_side": snappedf(_side, 0.1), "texel": snappedf(_side / float(MASK_PX), 0.001),
		"hidden": {"vehicles": hidden_vehicles, "peds": hidden_peds, "fighters": hidden_fighters},
		"pass": _pass_debug(), "mask": _mask_debug()}


func _pass_debug() -> Dictionary:
	if pass_node == null:
		return {"exists": false}
	return {"exists": true, "visible": pass_node.visible, "in_tree": pass_node.is_inside_tree(),
		"visible_in_tree": pass_node.is_visible_in_tree(),
		"camera_current": (pass_node.get_parent() as Camera3D).current if pass_node.get_parent() is Camera3D else false}


func _mask_debug() -> Dictionary:
	var img := _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return {"image": "none"}
	var k := float(MASK_PX) / _side
	var ep := (_eye - _org) * k
	var d := 30.0 * k
	var probes := {"eye": ep, "east_30m": ep + Vector2(d, 0.0), "west_30m": ep - Vector2(d, 0.0),
		"north_30m": ep - Vector2(0.0, d), "south_30m": ep + Vector2(0.0, d)}
	var out := {"size": [img.get_width(), img.get_height()], "rect": [snappedf(_org.x, 0.01), snappedf(_org.y, 0.01), snappedf(_side, 0.1)]}
	for key in probes:
		var p: Vector2 = probes[key]
		out[key] = snappedf(img.get_pixel(clampi(int(p.x), 0, img.get_width() - 1), clampi(int(p.y), 0, img.get_height() - 1)).r, 0.01)
	var lit := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			if img.get_pixel(x, y).r > 0.5:
				lit += 1
	out["lit_fraction"] = snappedf(float(lit) / float((img.get_width() / 8) * (img.get_height() / 8)), 0.001)
	return out


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player) or camera == null or not is_instance_valid(camera):
		return
	var want_on := Settings.sight and not suspended
	if pass_node and pass_node.visible != want_on:
		pass_node.visible = want_on
	if not want_on:
		if _on:
			_disable()
		return
	if not _on:
		_on = true
		_dirty = true
	var t0 := Prof.t()
	var in_veh := player.vehicle != null or player.riding != null
	_in_veh = in_veh
	var tp := player.target_position()
	var e := Vector2(tp.x, tp.z)
	_eye = e
	var ac := (player.vehicle if player.vehicle else player.riding) as Aircraft
	var was_open := _air_k >= 0.999
	_air_k = smoothstep(AIR_LOW, AIR_HIGH, ac.altitude) if ac != null else 0.0
	var ground_y := tp.y - (maxf(ac.altitude, 0.0) if ac != null else 0.0)
	_footprint(e, ground_y)
	Sight.reach = maxf(reach, Sight.radius)
	_light_r = move_toward(_light_r, LIGHT_VEH if in_veh else LIGHT_FOOT, LIGHT_RATE * delta)
	_inside = Sight.inside_building(e)
	if Sight.version != _shadow_ver:
		_sync_shadows()
	_fan_t += delta
	_now += delta
	var want_r := minf(reach, CPU_MAX)
	var moved := e.distance_to(_fan_eye)
	if _air_k >= 0.999:
		_fan_eye = Vector2(INF, INF)
	else:
		if was_open:
			_fan_ver = -1
		if Sight.version != _fan_ver or moved > FAN_JUMP or (_fan_t >= FAN_PERIOD and (moved > FAN_STILL or absf(want_r - _fan_r) > 1.0)):
			_fan_t = 0.0
			_fan_eye = e
			_fan_r = want_r
			radius = want_r
			var t := Time.get_ticks_usec()
			Sight.compute(e, want_r, reach)
			rays_ms = lerpf(rays_ms, float(Time.get_ticks_usec() - t) / 1000.0, 0.1)
			_fan_ver = Sight.version
			_update_seen()
		elif _now >= _facade_refresh:
			_update_seen()
	_update_mask(e)
	RenderingServer.global_shader_parameter_set("los_eye", Vector4(e.x, e.y, _light_r, 1.0))
	_act_t -= delta
	if _act_t <= 0.0:
		_act_t = ACTOR_STEP
		_actors(_air_k > 0.5)
	Prof.add(&"sight", t0)


func _footprint(e: Vector2, ey: float) -> void:
	var vs := get_viewport().get_visible_rect().size
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	if camera is TopDownCamera and (camera as TopDownCamera).iso_blend() > 0.0:
		_footprint_iso(e, ey)
		return
	var cp := camera.global_position
	var h := maxf(cp.y - (ey - GROUND_DROP), 1.0)
	var hz := h * t
	var hx := hz * vs.x / maxf(vs.y, 1.0)
	var c := Vector2(cp.x, cp.z)
	var dx := absf(c.x - e.x)
	var dz := absf(c.y - e.y)
	reach = sqrt((dx + hx) * (dx + hx) + (dz + hz) * (dz + hz)) * 1.05 + 4.0
	var half := maxf(maxf(hx, hz) * 1.08 + 6.0, maxf(dx, dz) + 8.0)
	_side = clampf(ceilf(2.0 * half / SIDE_STEP) * SIDE_STEP, SIDE_MIN, SIDE_MAX)
	var texel := _side / float(MASK_PX)
	_org = Vector2(floorf((c.x - _side * 0.5) / texel) * texel, floorf((c.y - _side * 0.5) / texel) * texel)


func _footprint_iso(e: Vector2, ey: float) -> void:
	var r := (camera as TopDownCamera).ground_rect(ey - GROUND_DROP)
	var c := r.get_center()
	var far := maxf(maxf(absf(r.position.x - e.x), absf(r.end.x - e.x)), 1.0)
	var farz := maxf(maxf(absf(r.position.y - e.y), absf(r.end.y - e.y)), 1.0)
	reach = sqrt(far * far + farz * farz) * 1.05 + 4.0
	var half := maxf(maxf(r.size.x, r.size.y) * 0.54 + 6.0, maxf(absf(c.x - e.x), absf(c.y - e.y)) + 8.0)
	_side = clampf(ceilf(2.0 * half / SIDE_STEP) * SIDE_STEP, SIDE_MIN, SIDE_MAX)
	var texel := _side / float(MASK_PX)
	_org = Vector2(floorf((c.x - _side * 0.5) / texel) * texel, floorf((c.y - _side * 0.5) / texel) * texel)


func _update_mask(e: Vector2) -> void:
	var k := float(MASK_PX) / _side
	_root2.scale = Vector2(k, k)
	_root2.position = -_org * k
	_shadow_mat.set_shader_parameter("eye_px", (e - _org) * k)
	_shadow_mat.set_shader_parameter("on", 0.0 if _inside else 1.0)
	RenderingServer.global_shader_parameter_set("los_rect", Vector4(_org.x, _org.y, _side, 1.0))
	var open_still := _air_k >= 0.999 and _drawn_air >= 0.999
	var air_moved := absf(_air_k - _drawn_air) > 0.002
	if _dirty or air_moved or (not open_still and (e != _drawn_eye or _org != _drawn_org or _side != _drawn_side or _inside != _drawn_inside)):
		_drawn_air = _air_k
		_veil.color.a = _air_k
		_drawn_eye = e
		_drawn_org = _org
		_drawn_side = _side
		_drawn_inside = _inside
		_dirty = false
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _sync_shadows() -> void:
	_shadow_ver = Sight.version
	for key in _shadow_nodes.keys():
		var rec: Array = _shadow_nodes[key]
		if not Sight.chunks.has(key) or int(rec[0]) != int((Sight.chunks[key] as Dictionary)["uid"]):
			(rec[1] as Node).queue_free()
			_shadow_nodes.erase(key)
			_dirty = true
	for key in Sight.chunks:
		if _shadow_nodes.has(key):
			continue
		var ent: Dictionary = Sight.chunks[key]
		var mesh := ent.get("shadow_mesh") as Mesh
		if mesh == null:
			continue
		var node := MeshInstance2D.new()
		node.mesh = mesh
		node.material = _shadow_mat
		node.position = ent["org"]
		_shadow_root.add_child(node)
		_shadow_nodes[key] = [int(ent["uid"]), node]
		_dirty = true


func _update_seen() -> void:
	var anchor := Vector2(floorf(_fan_eye.x / Sight.CHUNK) * Sight.CHUNK, floorf(_fan_eye.y / Sight.CHUNK) * Sight.CHUNK)
	_seen_root.position = anchor
	var shift := Transform2D(0.0, -anchor)
	# Keep grazing rays from toggling an entire facade at the visibility boundary.
	# This cache is visual only. NPC visibility still uses the current ray fan.
	if _facade_version != Sight.version:
		_recent_facades.clear()
		_facade_version = Sight.version
	for key in Sight.seen:
		_recent_facades[key] = [Sight.seen[key], _now]
	_facade_refresh = INF
	var keys := Sight.seen.keys()
	for key in _recent_facades.keys():
		if Sight.seen.has(key):
			continue
		if _now - float(_recent_facades[key][1]) >= 0.45:
			_recent_facades.erase(key)
		else:
			keys.append(key)
			_facade_refresh = _now + 0.05
	var n := 0
	for key in keys:
		if n >= MAX_SEEN:
			break
		if n >= _pool.size():
			var pg := Polygon2D.new()
			pg.color = Color.WHITE
			_seen_root.add_child(pg)
			_pool.append(pg)
		var node := _pool[n]
		node.polygon = shift * (_recent_facades[key][0] as PackedVector2Array)
		node.color.a = 1.0 - smoothstep(0.20, 0.45, _now - float(_recent_facades[key][1]))
		node.visible = true
		n += 1
	for i in range(n, _pool_used):
		_pool[i].visible = false
	_pool_used = n
	_dirty = true


func _disable() -> void:
	_on = false
	Sight.active = false
	_fan_ver = -1
	_fan_eye = Vector2(INF, INF)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	RenderingServer.global_shader_parameter_set("los_rect", Vector4(0, 0, SIDE_MIN, 0))
	RenderingServer.global_shader_parameter_set("los_eye", Vector4(0, 0, LIGHT_FOOT, 0))
	_actors(true)


func _show(id: int, vis: bool) -> bool:
	if vis:
		_seen_at[id] = _now
		return true
	return _now - float(_seen_at.get(id, -100.0)) < HIDE_DELAY


func _veh_visible(v: Vehicle) -> bool:
	var p := v.global_position
	if Sight.is_visible(p):
		return true
	var f := -v.global_transform.basis.z * (v.length * 0.4)
	return Sight.is_visible(p + f) or Sight.is_visible(p - f)


func _actors(force: bool) -> void:
	_purge_t -= ACTOR_STEP
	if _purge_t <= 0.0:
		_purge_t = 3.0
		for id in _seen_at.keys():
			if _now - float(_seen_at[id]) > 3.0:
				_seen_at.erase(id)
	var hv := 0
	var own := player.vehicle if player.vehicle else player.riding
	for v in Vehicle.all:
		if not is_instance_valid(v):
			continue
		var show := true
		if not force and v != own and not (v.driver is Player):
			show = _show(v.get_instance_id(), _veh_visible(v))
		if v.sight_hidden == show:
			v.set_sight_hidden(not show)
		if not show:
			hv += 1
	hidden_vehicles = hv
	var hp := 0
	if pedestrians:
		for p in pedestrians.peds:
			if not is_instance_valid(p):
				continue
			var ped := p as Pedestrian
			var show := force or _show(ped.get_instance_id(), Sight.is_visible(ped.global_position))
			if ped.sight_hidden == show:
				ped.sight_hidden = not show
				ped.body.visible = show
				ped.sight_acc = 0.0
				ped.sight_n = 0
			if not show:
				hp += 1
	hidden_peds = hp
	var hf := 0
	for n in get_tree().get_nodes_in_group("fighters"):
		var f := n as Fighter
		if f == null:
			continue
		var show := force or _show(f.get_instance_id(), Sight.is_visible(f.global_position))
		if f.sight_hidden == show:
			f.set_sight_hidden(not show)
		if not show:
			hf += 1
	hidden_fighters = hf
	if Pickups.inst:
		for n in Pickups.inst.sight_nodes():
			var show := force or _show(n.get_instance_id(), Sight.is_visible(n.global_position))
			if n.visible != show:
				n.visible = show
