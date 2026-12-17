extends SceneTree

var PHYSICS_HZ := int(Engine.physics_ticks_per_second)
const CELL := 0.25
const GRID := 240
const BANK_ROW := 80

var failures := 0
var _bodies: Array[Node] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _settle(seconds: float) -> void:
	for i in int(seconds * PHYSICS_HZ):
		await physics_frame


func _press_forward(back: bool) -> void:
	Input.action_release("move_up")
	Input.action_release("move_down")
	Input.action_press("move_down" if back else "move_up")


func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "run"]:
		Input.action_release(a)


func _box(center: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	root.add_child(b)
	b.global_position = center
	_bodies.append(b)


func _clear() -> void:
	for b in _bodies:
		b.queue_free()
	_bodies.clear()


func _reset_terrain() -> void:
	Terrain.data = PackedFloat32Array()
	Terrain.water = PackedFloat32Array()
	Terrain.w = 0
	Terrain.h = 0
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = 4.0


func _river_terrain() -> void:
	Terrain.w = GRID
	Terrain.h = GRID
	Terrain.ox = 0.0
	Terrain.oz = 0.0
	Terrain.cell = CELL
	Terrain.data = PackedFloat32Array()
	Terrain.water = PackedFloat32Array()
	Terrain.data.resize(GRID * GRID)
	Terrain.water.resize(GRID * GRID)
	for iz in GRID:
		for ix in GRID:
			var wet := iz < BANK_ROW
			Terrain.data[iz * GRID + ix] = -2.0 if wet else 1.3
			Terrain.water[iz * GRID + ix] = 0.0 if wet else Terrain.NO_WATER


func _walk(player: Player, back: bool, seconds: float, until_z: float) -> void:
	_press_forward(back)
	for i in int(seconds * PHYSICS_HZ):
		await physics_frame
		if (not back and player.global_position.z < until_z) or (back and player.global_position.z > until_z):
			if player._vault_t < 0.0:
				break
	_release()
	await _settle(0.3)


func _foot_case(player: Player, label: String, wall: Vector3, expect_cross: bool, start_z: float, wall_z: float) -> void:
	_clear()
	_box(Vector3(0.0, wall.y * 0.5, wall_z), wall)
	player.place_at(Vector3(0.0, 0.0, start_z))
	await _settle(0.4)
	var far := wall_z - wall.z * 0.5 - 0.5
	await _walk(player, false, 4.0, far)
	var p := player.global_position
	if expect_cross:
		_check(p.z < far + 0.2 and absf(p.y) < 0.05 and player._vault_t < 0.0, "%s: crossed and stands on the ground (z %.2f, y %.3f)" % [label, p.z, p.y])
		_check(player.collision_mask == Player.BODY_MASK, "%s: collision restored" % label)
	else:
		_check(p.z > wall_z + wall.z * 0.5 and player._vault_t < 0.0, "%s: blocked as before (z %.2f)" % [label, p.z])


func _run() -> void:
	InputSetup.ensure()
	_reset_terrain()
	var player := Player.new()
	root.add_child(player)
	await _settle(0.5)

	await _foot_case(player, "1.0 m thin railing", Vector3(8.0, 1.0, 0.08), true, -2.0, -6.0)
	await _foot_case(player, "1.2 m wide 0.8 m wall", Vector3(8.0, 0.8, 1.2), true, -2.0, -6.0)
	await _foot_case(player, "1.5 m street railing", Vector3(8.0, 1.5, 0.12), true, -2.0, -6.0)
	await _foot_case(player, "2.4 m wall", Vector3(8.0, 2.4, 0.3), false, -2.0, -6.0)
	await _foot_case(player, "1.8 m fence", Vector3(8.0, 1.8, 0.1), false, -2.0, -6.0)

	_clear()
	_box(Vector3(0.0, 0.5, -6.0), Vector3(8.0, 1.0, 0.08))
	player.place_at(Vector3(0.0, 0.0, -2.0))
	player.phone_input_locked = true
	await _settle(0.3)
	await _walk(player, false, 2.0, -9.0)
	_check(player.global_position.z > -6.0, "no vault with phone input locked")
	player.phone_input_locked = false

	_clear()
	var rail := Vector3(8.0, 1.0, 0.08)
	_box(Vector3(0.0, 0.5, -6.0), rail)
	player.place_at(Vector3(0.0, 0.0, -2.0))
	await _settle(0.3)
	_press_forward(false)
	var min_rate := INF
	var max_rate := 0.0
	var prev := player.global_position
	var vaulting := false
	var ticks := 0
	for i in 5 * PHYSICS_HZ:
		await physics_frame
		var cur := player.global_position
		if player._vault_t >= 0.0:
			vaulting = true
			ticks += 1
			var d := cur.distance_to(prev)
			max_rate = maxf(max_rate, d)
			min_rate = minf(min_rate, d)
		prev = cur
	_release()
	_check(vaulting and ticks >= int(0.4 * PHYSICS_HZ) and ticks <= int(0.8 * PHYSICS_HZ), "vault lasts %.2f s" % [float(ticks) / PHYSICS_HZ])
	_check(max_rate < 0.15, "vault motion is continuous (largest step %.3f m)" % max_rate)

	_clear()
	_river_terrain()
	player.place_at(Vector3(30.0, 0.0, 17.0))
	await _settle(0.6)
	_check(player.is_swimming(), "player swims in the test river")
	_box(Vector3(30.0, -0.6, 23.0), Vector3(20.0, 3.8, 6.0))
	_press_forward(true)
	var climbed := false
	for i in 6 * PHYSICS_HZ:
		await physics_frame
		if player._vault_t >= 0.0:
			climbed = true
		if climbed and player._vault_t < 0.0:
			break
	_release()
	await _settle(0.5)
	var p := player.global_position
	_check(climbed and p.z > 20.0 and absf(p.y - 1.3) < 0.1 and not player.is_swimming(), "climbs out of water onto the 1.3 m bank (z %.2f, y %.3f)" % [p.z, p.y])

	_clear()
	_reset_terrain()
	player.queue_free()
	await process_frame
	print("PASS vault" if failures == 0 else "FAIL vault (%d)" % failures)
	quit(0 if failures == 0 else 1)
