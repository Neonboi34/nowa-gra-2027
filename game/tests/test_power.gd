extends SceneTree

var _failures := 0


func _expect(condition: bool, label: String) -> void:
	print("ok " if condition else "FAIL ", label)
	if not condition:
		_failures += 1


func _vertices(mesh: ArrayMesh) -> PackedVector3Array:
	if mesh == null or mesh.get_surface_count() != 1:
		return PackedVector3Array()
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _finite(vertices: PackedVector3Array) -> bool:
	for vertex in vertices:
		if not vertex.is_finite():
			return false
	return true


func _ring_at(vertices: PackedVector3Array, x: float, shift: float) -> Dictionary:
	var ring := {}
	for v in vertices:
		if absf(v.x - x) < 0.0001:
			ring[v + Vector3(shift, 0, 0)] = true
	return ring


func _init() -> void:
	for kind in PowerMeshes.COUNT:
		var mesh := PowerMeshes.mesh(kind)
		var vertices := _vertices(mesh)
		_expect(vertices.size() >= 36 and _finite(vertices), "finite procedural mesh %d" % kind)
		var site := PowerBuilder.build({"sites": [[10, 10, 0.3, kind]]}, [0, 0])
		var box_faces: PackedVector3Array = site["box_faces"]
		_expect(box_faces.size() >= 30 and _finite(box_faces), "finite collider %d" % kind)

	var poles := [[236, 30, PI * 0.5, PowerMeshes.LV], [276, 30, PI * 0.5, PowerMeshes.WOOD]]
	var worker := Thread.new()
	var started := worker.start(PowerBuilder.build.bind({"poles": poles, "spans": [[0, 1, PowerMeshes.LV]]}, [0, 0]))
	_expect(started == OK, "power build starts on worker thread")
	if started != OK:
		quit(1)
		return
	var built: Dictionary = worker.wait_to_finish()
	var buffers: Dictionary = built["instances"]
	_expect(buffers[PowerMeshes.LV].size() == 16 and buffers[PowerMeshes.WOOD].size() == 16, "two pole instances")
	_expect(is_equal_approx(buffers[PowerMeshes.LV][3], 236.0), "chunk-local instance transform")
	var faces: PackedVector3Array = built["box_faces"]
	_expect(faces.size() == 60 and _finite(faces), "only poles contribute collision")
	var full := _vertices(built["cables"])
	_expect(full.size() == 960 and _finite(full), "four LV catenaries, 10 segments each")
	var min_y := INF
	for v in full:
		min_y = minf(min_y, v.y)
	_expect(min_y > 6.9 and min_y < 7.2, "cable sags below the insulator endpoints")

	var west := PowerBuilder.build({"poles": [poles[0]], "ends": poles,
		"spans": [[0, 1, PowerMeshes.LV, 0.0, 0.5]]}, [0, 0])
	var east := PowerBuilder.build({"poles": [[20, 30, PI * 0.5, PowerMeshes.WOOD]],
		"ends": [[-20, 30, PI * 0.5, PowerMeshes.LV], [20, 30, PI * 0.5, PowerMeshes.WOOD]],
		"spans": [[0, 1, PowerMeshes.LV, 0.5, 1.0]]}, [256, 0])
	var left := _vertices(west["cables"])
	var right := _vertices(east["cables"])
	_expect(left.size() + right.size() == full.size(), "both chunk halves cover the span once")
	var left_ring := _ring_at(left, 256, 0)
	_expect(left_ring.size() == 16 and left_ring == _ring_at(right, 0, 256), "matching cable rings at the seam")
	_expect(west["instances"].size() == 1 and east["instances"].size() == 1, "endpoint references never spawn poles")

	for kind: int in [PowerMeshes.MV, PowerMeshes.HV]:
		var electrical := PowerBuilder.build({"ends": [[0, 0, 0, kind], [0, 40, 0, kind]],
			"spans": [[0, 1, kind]]}, [0, 0])
		var wires := _vertices(electrical["cables"])
		_expect(wires.size() == 720 and _finite(wires), "three finite wires for line type %d" % kind)
		_expect(electrical["box_faces"].is_empty(), "span-only chunk has no collision")
	var empty := PowerBuilder.build({}, [0, 0])
	_expect(empty["instances"].is_empty() and empty["cables"] == null and empty["box_faces"].is_empty(), "legacy chunk defaults")
	quit(1 if _failures else 0)
