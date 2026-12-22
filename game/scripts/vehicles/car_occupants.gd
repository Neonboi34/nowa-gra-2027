class_name CarOccupants
extends Node3D

const RANGE := 45.0
const DROP := 52.0
const CAP := 14
const HP := 40.0
const HIT_RADIUS := 0.34
const NARROW := ["stolica_gt", "luk", "grot", "zar_am", "stratos", "smuga"]
const POLICE_JACKET := Color(0.12, 0.17, 0.32)
const POLICE_CAP := Color(0.06, 0.08, 0.16)


class Seat:
	var side := -1.0
	var look: CharLook
	var body: CharBody
	var hp := HP
	var dead := false
	var raised := false
	var head := Vector3.ZERO


static var bodies := 0
static var _made_frame := -1

var vehicle: Vehicle
var seats: Array[Seat] = []
var _driver_id := 0


static func supports(v: Vehicle) -> bool:
	return not v.two_wheel and not (v is Aircraft) and not v.cabin_layout().is_empty()


static func tick(v: Vehicle) -> void:
	if (Engine.get_process_frames() + v.get_instance_id()) % 4 != 0:
		return
	if v.occupants == null:
		if v.driver == null or not supports(v) or _range2(v) > RANGE * RANGE:
			return
		_ensure(v)
	v.occupants._refresh()


static func _ensure(v: Vehicle) -> CarOccupants:
	if v.occupants == null:
		var o := CarOccupants.new()
		o.name = "Occupants"
		o.vehicle = v
		v.tilt_node().add_child(o)
		v.occupants = o
	return v.occupants


static func _range2(v: Vehicle) -> float:
	return Vector2(v.global_position.x - Vehicle.focus.x, v.global_position.z - Vehicle.focus.z).length_squared()


static func hands_up(v: Vehicle, on: bool) -> void:
	if v.occupants == null:
		return
	for seat: Seat in v.occupants.seats:
		if seat.dead:
			continue
		seat.raised = on
		if seat.body != null:
			v.occupants._settle(seat)


static func clear(v: Vehicle) -> void:
	if v.occupants != null:
		v.occupants._reset()


static func seat_player(v: Vehicle, from: CharBody) -> void:
	if not supports(v) or v.driver == null:
		return
	var o := _ensure(v)
	o._reset()
	o._driver_id = v.driver.get_instance_id()
	var mi := from.skel.get_node_or_null("Mesh") as MeshInstance3D
	if mi != null and mi.mesh is ArrayMesh:
		CharMesh.store(from.look, mi.mesh as ArrayMesh)
	var seat := Seat.new()
	seat.look = from.look
	o.seats.append(seat)
	o._make(seat)
	CharMesh.set_outline(seat.body.skel, 1.0)


static func take_driver(v: Vehicle) -> CharBody:
	if v.occupants == null:
		return null
	for seat: Seat in v.occupants.seats:
		if seat.side > 0.0 or seat.dead or seat.body == null:
			continue
		var body := seat.body
		seat.body = null
		bodies -= 1
		v.occupants.remove_child(body)
		body.transform = Transform3D.IDENTITY
		body.stop_gesture()
		_shade(body, true)
		body.set_process(true)
		return body
	return null


static func hand_over(ped: Node3D, body: CharBody) -> void:
	if body != null and body.get_parent() != ped:
		ped.add_child(body)


func _refresh() -> void:
	var v := vehicle
	if v.wrecked or v.flooded:
		_reset()
		return
	if v.driver != null:
		if v.driver.get_instance_id() != _driver_id:
			_reset()
			_driver_id = v.driver.get_instance_id()
			_fill()
	elif is_instance_valid(v.entry_user) or not seats.any(func(s: Seat) -> bool: return s.dead):
		_reset()
		return
	var human := v.driver is Player
	var d2 := _range2(v)
	if not human and (v.sight_hidden or d2 > DROP * DROP):
		for seat in seats:
			_drop(seat)
		return
	if not human and d2 > RANGE * RANGE:
		return
	for seat in seats:
		if seat.body != null:
			continue
		if not human and (bodies >= CAP or _made_frame == Engine.get_process_frames()):
			return
		if seat.look == null:
			seat.look = _new_look()
		if seat.look == null:
			return
		_made_frame = Engine.get_process_frames()
		_make(seat)
		if human:
			CharMesh.set_outline(seat.body.skel, 1.0)


func _fill() -> void:
	var drv := vehicle.driver
	var first := Seat.new()
	if drv is Player:
		first.look = (drv as Player).body.look
	seats.append(first)
	if drv is Player or vehicle.kind == "bus" or str(VehicleModels.spec(vehicle.model)["cat"]) in ["bus", "tractor"]:
		return
	if hash(vehicle.get_instance_id()) % 3 == 0:
		var second := Seat.new()
		second.side = 1.0
		seats.append(second)


func _new_look() -> CharLook:
	if vehicle.police:
		return LookPool.take(LookPool.Mode.UNIFORM, POLICE_JACKET, POLICE_CAP)
	return LookPool.take(LookPool.Mode.RANDOM)


func _make(seat: Seat) -> void:
	var body := CharBody.new()
	body.setup(seat.look)
	add_child(body)
	body.set_process(false)
	_shade(body, false)
	(body.skel.get_node("Mesh") as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seat.body = body
	bodies += 1
	_settle(seat)


func _settle(seat: Seat) -> void:
	var spot := place(vehicle, seat.side, seat.look)
	seat.body.transform = spot["xf"]
	seat.body.dead = seat.dead
	_pose(seat.body, spot, seat.side, seat.dead, seat.raised)
	var skel := seat.body.skel
	seat.head = seat.body.transform * skel.get_bone_global_pose(CharMesh.HEAD).origin


func _drop(seat: Seat) -> void:
	if seat.body != null:
		seat.body.queue_free()
		seat.body = null
		bodies -= 1


func _reset() -> void:
	for seat in seats:
		_drop(seat)
	seats.clear()
	_driver_id = 0


func _exit_tree() -> void:
	_reset()


static func _shade(body: CharBody, on: bool) -> void:
	if body._shade != null:
		body._shade.visible = on


static func place(v: Vehicle, side: float, look: CharLook) -> Dictionary:
	var layout := v.cabin_layout()
	var hinge: Vector3 = layout["hinge"]
	var depth := float(layout["rear"]) - hinge.z
	var half := absf(hinge.x) * (0.79 if v.model in NARROW else 1.0)
	var height := float(layout["top"]) - hinge.y
	var floor_y := hinge.y + height * 0.055
	var mesh_top: float = (layout["body"] as Mesh).get_aabb().end.y
	var ceiling := minf(minf(float(layout["top"]), v.roof_height), mesh_top) - 0.06
	var s := look.body_scale()
	var k := minf(0.9, (ceiling - floor_y) / (s * 0.99))
	var hips := clampf(ceiling - 0.9 * s * k, floor_y + 0.09 * s * k, maxf(floor_y + 0.09 * s * k, hinge.y + height * 0.23 + 0.09 * s * k))
	var at := Vector3(side * 0.47 * half, floor_y, hinge.z + depth * 0.7)
	return {
		"xf": Transform3D(Basis.from_scale(Vector3.ONE * k), at),
		"k": k,
		"hips": (hips - floor_y) / k,
		"feet": -depth * 0.52 / k,
		"wheel": (Vector3(-half * 0.47, hinge.y + height * 0.465, hinge.z + depth * 0.31) - at) / k,
		"rim": minf(0.184, half * 0.207) / k,
		"belt": (layout["handle"] as Vector3).y,
		"roof": minf(float(layout["top"]), v.roof_height),
	}


static func _pose(body: CharBody, spot: Dictionary, side: float, slumped: bool, raised := false) -> void:
	var skel := body.skel
	var s := body.look.body_scale()
	for i in CharMesh.COUNT:
		skel.set_bone_pose_rotation(i, Quaternion.IDENTITY)
	var hips: float = spot["hips"]
	skel.set_bone_pose_position(CharMesh.HIPS, Vector3(0.0, hips, 0.0))
	if slumped:
		skel.set_bone_pose_rotation(CharMesh.SPINE, Quaternion.from_euler(Vector3(-0.3, 0.0, -0.22)))
		skel.set_bone_pose_rotation(CharMesh.CHEST, Quaternion.from_euler(Vector3(-0.22, 0.0, -0.18)))
		skel.set_bone_pose_rotation(CharMesh.HEAD, Quaternion.from_euler(Vector3(-0.55, 0.3, -0.35)))
	elif raised:
		skel.set_bone_pose_rotation(CharMesh.SPINE, Quaternion.from_euler(Vector3(-0.18, 0.0, 0.0)))
		skel.set_bone_pose_rotation(CharMesh.HEAD, Quaternion.from_euler(Vector3(-0.35, 0.0, 0.0)))
	var hw := CharMesh.hip_x(body.look) * s
	for sx: float in [-1.0, 1.0]:
		var leg := CharMesh.ULEG_L if sx < 0.0 else CharMesh.ULEG_R
		body._ik(leg, Vector3(sx * hw * 1.1, 0.085 * s, spot["feet"]), Vector3(sx * 0.2, 1.0, -0.3), Quaternion.IDENTITY, false)
		var arm := CharMesh.UARM_L if sx < 0.0 else CharMesh.UARM_R
		var hand := Vector3(sx * 0.15 * s, hips + 0.04 * s, -0.24 * s)
		if side < 0.0 and not slumped:
			var wheel: Vector3 = spot["wheel"]
			hand = wheel + Vector3(sx * float(spot["rim"]), 0.02, 0.04)
		if raised and not slumped:
			hand = Vector3(sx * 0.27 * s, hips + 0.62 * s, -0.16 * s)
		body._ik(arm, hand, Vector3(sx * 0.3, -1.0, 0.4), Quaternion.IDENTITY, true)


static func ride_in(v: Vehicle, body: CharBody, mount: float) -> bool:
	if not supports(v):
		return false
	var w := smoothstep(0.5, 1.0, mount)
	var parent := body.get_parent() as Node3D
	if w <= 0.0 or parent == null:
		ride_out(body)
		return true
	if not body.has_meta(&"seat_hook"):
		body.set_meta(&"seat_hook", body.pose_hook)
	var before: Callable = body.get_meta(&"seat_hook")
	body.pose_hook = func(dt: float) -> void:
		if before.is_valid():
			before.call(dt)
		if is_instance_valid(v):
			_blend(v, body, w)
	var spot := place(v, -1.0, body.look)
	var goal: Transform3D = parent.global_transform.affine_inverse() * v.tilt_node().global_transform * (spot["xf"] as Transform3D)
	body.transform = Transform3D.IDENTITY.interpolate_with(goal, w)
	_shade(body, w < 0.3)
	if w >= 0.999:
		_blend(v, body, w)
	return true


static func ride_out(body: CharBody) -> void:
	if body == null or not body.has_meta(&"seat_hook"):
		return
	body.pose_hook = body.get_meta(&"seat_hook")
	body.remove_meta(&"seat_hook")
	body.transform = Transform3D.IDENTITY
	_shade(body, true)


static func _blend(v: Vehicle, body: CharBody, w: float) -> void:
	var skel := body.skel
	var was: Array[Quaternion] = []
	for i in CharMesh.COUNT:
		was.append(skel.get_bone_pose_rotation(i))
	var hips := skel.get_bone_pose_position(CharMesh.HIPS)
	_pose(body, place(v, -1.0, body.look), -1.0, false)
	for i in CharMesh.COUNT:
		skel.set_bone_pose_rotation(i, was[i].slerp(skel.get_bone_pose_rotation(i), w))
	skel.set_bone_pose_position(CharMesh.HIPS, hips.lerp(skel.get_bone_pose_position(CharMesh.HIPS), w))


static func on_ray(origin: Vector3, end: Vector3, max_t: float, collider: Object, shooter: Node, team: String, flat: bool) -> Dictionary:
	var best := {}
	var best_t := INF
	for v in Vehicle.all:
		var o := v.occupants
		if o == null or o.seats.is_empty() or v.driver is Player or (v.driver != null and v.driver == shooter) or (team == "police" and v.police):
			continue
		var inverse := v.tilt_node().global_transform.affine_inverse()
		var from := inverse * origin
		var ray := inverse * end - from
		var flat_len := ray.x * ray.x + ray.z * ray.z
		if flat_len < 0.01:
			continue
		for seat: Seat in o.seats:
			if seat.body == null or seat.dead:
				continue
			var t := ((seat.head.x - from.x) * ray.x + (seat.head.z - from.z) * ray.z) / flat_len
			if t <= 0.0 or t > 1.0 or t >= best_t or (t > max_t and collider != v):
				continue
			if Vector2(from.x + ray.x * t - seat.head.x, from.z + ray.z * t - seat.head.z).length() > HIT_RADIUS:
				continue
			var spot := place(v, seat.side, seat.look)
			var belt: float = spot["belt"]
			var roof: float = spot["roof"]
			var y := from.y + ray.y * t
			if flat and y > belt - 0.9 and y < roof + 0.8:
				y = clampf(y, belt + 0.02, roof - 0.02)
			if y < belt or y > roof:
				continue
			best_t = t
			var local := Vector3(from.x + ray.x * t, y, from.z + ray.z * t)
			best = {"car": v, "seat": seat, "t": t, "point": v.tilt_node().global_transform * local}
	return best


func damage(seat: Seat, amount: float, info: Dictionary) -> void:
	if seat.dead:
		return
	seat.hp -= amount
	var by_player := info.get("source") is Player
	if seat.hp > 0.0:
		if by_player:
			Wanted.crime_at(0.4, vehicle.global_position)
		return
	seat.dead = true
	if seat.body != null:
		_settle(seat)
	if by_player:
		Growth.took_life()
		if Combat.inst:
			Combat.inst.kills += 1
		Wanted.crime_at(1.0, vehicle.global_position)
	if seat.side < 0.0:
		var drv := vehicle.driver
		if drv != null and drv.has_method("release"):
			drv.call("release")
		vehicle.driver = null
		vehicle.auto_reverse = false
		vehicle.clear_controls()
		vehicle.set_controls(0.0, 0.35, 0.0, false)
