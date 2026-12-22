extends RefCounted

const TOUCH := 0.74
const SOLID := 0.55
const HELD_GAP := 0.9
const COOLDOWN := 0.8
const PUSH_TIME := 0.25
const YIELD := 0.6
const EDGE_PROBE := 0.45
const EDGE_STEP := 0.12

var slow := 1.0
var bumps := 0
var _slow_t := 0.0
var _pushes: Array[Dictionary] = []


func step(player: Player, delta: float) -> void:
	_slow_t = maxf(0.0, _slow_t - delta)
	if _slow_t <= 0.0:
		slow = 1.0
	_advance(player, delta)
	var me := player.global_position
	var motion := Vector2(player.velocity.x, player.velocity.z)
	var held := player.inventory.current != WeaponDefs.FISTS
	for other: CharBody in CharBody.all:
		if other == player.body:
			continue
		var at := other.global_position
		var rel := Vector2(at.x - me.x, at.z - me.z)
		var dist := rel.length()
		if dist >= TOUCH or absf(at.y - me.y) > 1.0:
			continue
		var owner := other.rig_owner
		if owner == null or other.is_down() or other.is_riding() or other.motion_frame != null or not other.is_visible_in_tree():
			continue
		var away := rel / dist if dist > 0.001 else Vector2(-sin(player.rotation.y), -cos(player.rotation.y))
		var closing := motion.dot(away)
		if closing > 0.6:
			_bump(player, other, owner, away, closing, held)
		if dist < SOLID - 0.004:
			var overlap := SOLID - dist
			var taken := overlap if _move(player, other, owner, away * overlap * YIELD) else 0.0
			var back := overlap - overlap * YIELD if taken > 0.0 else overlap
			player.move_and_collide(Vector3(-away.x * back, 0.0, -away.y * back))


func _bump(player: Player, other: CharBody, owner: Node3D, away: Vector2, closing: float, held: bool) -> void:
	var now := Engine.get_physics_frames()
	if now - int(other.get_meta(&"bumped", -1000)) < int(COOLDOWN * Engine.physics_ticks_per_second):
		return
	other.set_meta(&"bumped", now)
	bumps += 1
	var run := smoothstep(2.0, 4.5, closing)
	var right := player.global_basis.x
	var side := 1.0 if right.x * away.x + right.z * away.y >= 0.0 else -1.0
	player.body.brush(side, held, 0.7 + 0.3 * run)
	slow = lerpf(0.72, 0.5, run)
	_slow_t = lerpf(0.25, 0.45, run)
	if _seated(other, owner):
		other.flinch(player.global_position, lerpf(0.5, 1.0, run))
		return
	var strength := lerpf(0.32, 0.95, run) * (1.2 if held else 1.0)
	other.stagger(Vector3(away.x, 0.0, away.y), strength)
	_pushes.append({"body": other, "by": away * lerpf(0.16, 0.45, run), "left": PUSH_TIME})


func _advance(player: Player, delta: float) -> void:
	for i in range(_pushes.size() - 1, -1, -1):
		var push := _pushes[i]
		var other: Variant = push["body"]
		var left: float = push["left"]
		if not is_instance_valid(other) or (other as CharBody).rig_owner == null or left <= 0.0:
			_pushes.remove_at(i)
			continue
		var share := minf(delta, left) / PUSH_TIME
		push["left"] = left - delta
		var body := other as CharBody
		_move(player, body, body.rig_owner, (push["by"] as Vector2) * share)


static func _seated(body: CharBody, owner: Node3D) -> bool:
	if body.gesture() == CharBody.Gesture.SIT:
		return true
	return owner is Pedestrian and (owner as Pedestrian).mode == Pedestrian.Mode.SIT


func _move(player: Player, body: CharBody, owner: Node3D, by: Vector2) -> bool:
	if by.length_squared() < 0.0000001 or owner is PhysicsBody3D or _seated(body, owner):
		return false
	var from := owner.global_position
	var probe := from + Vector3(by.x, 0.0, by.y) + Vector3(by.x, 0.0, by.y).normalized() * EDGE_PROBE
	var floor_y := WorldChunk.ground_height(from.x, from.z)
	if absf(WorldChunk.ground_height(probe.x, probe.z) - floor_y) > EDGE_STEP:
		return false
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.9, Vector3(probe.x, from.y + 0.9, probe.z), 1)
	if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return false
	if owner is Pedestrian:
		return (owner as Pedestrian).shove(by)
	owner.global_position = from + Vector3(by.x, 0.0, by.y)
	return true
