extends SceneTree

const BED := Vector3(20.0, 0.0, 20.0)

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		_fails += 1


func _solid(at: Vector3, shape: Shape3D, parent: Node) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	body.position = at
	parent.add_child(body)


func _walk(kind: int, obstacle: bool) -> float:
	var built := ChunkBuilder.build({"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": [],
			"props": [[BED.x, BED.z, 0.0, kind]], "trees": []})
	var faces: PackedVector3Array = built["faces"]
	for entry: Dictionary in built["props"].get("breakables", []):
		faces.append_array(entry["faces"])
	var world := Node3D.new()
	root.add_child(world)
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		_solid(Vector3.ZERO, shape, world)
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(40.0, 1.0, 40.0)
	_solid(BED + Vector3(0, -0.5, 0), floor_box, world)
	if obstacle:
		var wall := BoxShape3D.new()
		wall.size = Vector3(5.0, 0.3, 3.0)
		_solid(BED + Vector3(0, 0.15, 0), wall, world)
	var walker := CharacterBody3D.new()
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	col.shape = capsule
	col.position.y = 0.9
	walker.add_child(col)
	walker.position = BED + Vector3(0, 0.05, -4.0)
	world.add_child(walker)
	await physics_frame
	for i in 240:
		walker.velocity = Vector3(0, -2.0, 3.0)
		walker.move_and_slide()
		await physics_frame
	var reached := walker.position.z - BED.z
	world.free()
	return reached


func _run() -> void:
	_check(await _walk(40, true) < 0.0, "a 0.3 m box does stop the test body")
	_check(await _walk(40, false) > 3.0, "a body walks across the vegetable bed")
	_check(await _walk(4, false) > 3.0, "a body walks across the flower bed")
	print("test_garden_walk ", "PASS" if _fails == 0 else "FAIL")
	quit(1 if _fails > 0 else 0)
