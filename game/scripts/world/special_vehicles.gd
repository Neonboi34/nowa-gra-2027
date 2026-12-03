class_name SpecialVehicles
extends Node3D

signal car_spawned(v: Vehicle)

const ENTRIES := [
	{
		"id": "ute68", "model": "ute68", "color": Color(0.62, 0.06, 0.08), "paint2": Color(0.06, 0.06, 0.07),
		"wear": Vector4(0.08, 0.0, 0.05, 6811.0), "opt": 0,
		"place": "Hajnówka", "street": "Białostocka", "toward": "Białystok", "beyond": 30.0, "search": 600.0,
	},
]

const CLASS_RANK := {
	"motorway": 7, "trunk": 6, "trunk_link": 5, "primary": 5, "primary_link": 4, "secondary": 4,
	"secondary_link": 3, "tertiary": 3, "residential": 2, "unclassified": 1,
}
const SPAWN_NEAR := 160.0
const KEEP_UNTOUCHED := 220.0
const KEEP_LOOSE := 250.0
const SLIDE := [0.0, 5.0, -5.0, 10.0, -10.0, 15.0, -15.0, 20.0]

var streamer: WorldStreamer
var focus: Node3D
var camera: Camera3D

var _slots: Array = []
var _tick := 0.0
var _box: BoxShape3D
var _query: PhysicsShapeQueryParameters3D


static func _pt(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _oriented(e: Dictionary, from_node: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in e["pts"]:
		out.append(_pt(q))
	if int(e["a"]) != from_node:
		out.reverse()
	return out


static func _dir_at(pts: PackedVector2Array, from_end: bool) -> Vector2:
	if from_end:
		var last := pts[pts.size() - 1]
		for i in range(pts.size() - 2, -1, -1):
			if pts[i].distance_to(last) >= 3.0 or i == 0:
				return (last - pts[i]).normalized()
	for i in range(1, pts.size()):
		if pts[i].distance_to(pts[0]) >= 3.0 or i == pts.size() - 1:
			return (pts[i] - pts[0]).normalized()
	return Vector2.RIGHT


static func resolve(region: Dictionary, roads: Dictionary, entry: Dictionary) -> Dictionary:
	var centre := Vector2.INF
	for c in region.get("centers", []):
		if String(c["name"]) == String(entry["place"]):
			centre = _pt(c["pos"])
	if centre.x == INF:
		return {}
	var nodes: Array = roads["nodes"]
	var edges: Array = roads["edges"]
	var adj: Dictionary = {}
	for ei in edges.size():
		for n in [int(edges[ei]["a"]), int(edges[ei]["b"])]:
			if not adj.has(n):
				adj[n] = []
			adj[n].append(ei)
	var street: Array = []
	var end_node := -1
	var far := -1.0
	for ei in edges.size():
		var e: Dictionary = edges[ei]
		if String(e.get("name", "")) != String(entry["street"]):
			continue
		var near := false
		for q in e["pts"]:
			if _pt(q).distance_to(centre) <= float(entry["search"]):
				near = true
				break
		if not near:
			continue
		street.append(ei)
		for n in [int(e["a"]), int(e["b"])]:
			var d := _pt(nodes[n]).distance_to(centre)
			if d > far:
				far = d
				end_node = n
	if end_node < 0:
		return {}
	var prev_edge := -1
	for ei in street:
		if int(edges[ei]["a"]) == end_node or int(edges[ei]["b"]) == end_node:
			prev_edge = ei
	var first := _oriented(edges[prev_edge], end_node)
	var arrive := -_dir_at(first, false)
	var cur := end_node
	var remaining := float(entry["beyond"])
	var trail := [prev_edge]
	var pos := _pt(nodes[end_node])
	var heading := arrive
	var width := float(edges[prev_edge]["w"])
	for step in 16:
		var best := -1
		var best_score := INF
		for ej in adj.get(cur, []):
			if ej == prev_edge:
				continue
			var e: Dictionary = edges[ej]
			if not CLASS_RANK.has(String(e["cls"])):
				continue
			var pts := _oriented(e, cur)
			var out_dir := _dir_at(pts, false)
			if out_dir.dot((pos - centre).normalized()) < 0.0 and cur == end_node:
				continue
			var score := absf(arrive.angle_to(out_dir)) - 0.15 * float(CLASS_RANK[String(e["cls"])])
			if absf(arrive.angle_to(out_dir)) < 1.2 and score < best_score:
				best_score = score
				best = ej
		if best < 0:
			break
		var be: Dictionary = edges[best]
		var bp := _oriented(be, cur)
		trail.append(best)
		width = float(be["w"])
		var done := false
		for i in range(bp.size() - 1):
			var seg := bp[i].distance_to(bp[i + 1])
			heading = (bp[i + 1] - bp[i]).normalized()
			if remaining <= seg:
				pos = bp[i] + heading * remaining
				done = true
				break
			remaining -= seg
			pos = bp[i + 1]
		if done:
			break
		arrive = _dir_at(bp, true)
		prev_edge = best
		cur = int(be["b"]) if int(be["a"]) == cur else int(be["a"])
	var names := []
	for ei in trail:
		names.append("%s#%d" % [String(edges[ei].get("name", "")), ei])
	return {"pos": pos, "heading": heading, "width": width, "centre": centre, "edges": names}


func setup(s: WorldStreamer, focus_node: Node3D, cam: Camera3D) -> void:
	streamer = s
	focus = focus_node
	camera = cam
	_slots.clear()
	for entry in ENTRIES:
		var r := resolve(s.region, s.roads, entry)
		var slot := {"entry": entry, "spot": r, "car": null, "home": Vector2.ZERO}
		if r.is_empty():
			print("SpecialVehicles: %s not resolved" % entry["id"])
		else:
			var h: Vector2 = r["heading"]
			var base: Vector2 = r["pos"] + Vector2(-h.y, h.x) * (float(r["width"]) * 0.5 + 1.4)
			slot["home"] = base
			print("SpecialVehicles: %s spot=(%.1f, %.1f) heading=(%.2f, %.2f) edges=%s" % [entry["id"], base.x, base.y, h.x, h.y, r["edges"]])
		_slots.append(slot)


func debug_info() -> Array:
	var out := []
	var fp := _focus_pos()
	for slot in _slots:
		var car: Variant = slot["car"]
		var alive := is_instance_valid(car)
		var d := -1.0
		if alive:
			d = snappedf(Vector2((car as Node3D).global_position.x, (car as Node3D).global_position.z).distance_to(fp), 0.1)
		out.append({"id": slot["entry"]["id"], "spot": [snappedf(slot["home"].x, 0.1), snappedf(slot["home"].y, 0.1)], "alive": alive, "distance": d})
	return out


func _focus_pos() -> Vector2:
	return Vector2(focus.global_position.x, focus.global_position.z)


func _view_radius() -> float:
	var h := 40.0
	if camera:
		h = camera.global_position.y - Terrain.height(camera.global_position.x, camera.global_position.z)
	return clampf(h * 1.2, 50.0, 125.0)


func _process(delta: float) -> void:
	if focus == null or _slots.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	var fp := _focus_pos()
	for slot in _slots:
		if slot["spot"].is_empty():
			continue
		var car: Variant = slot["car"]
		if is_instance_valid(car):
			_track(slot, car as Vehicle, fp)
		else:
			slot["car"] = null
			_try_spawn(slot, fp)


func _track(slot: Dictionary, v: Vehicle, fp: Vector2) -> void:
	var vp := Vector2(v.global_position.x, v.global_position.z)
	var d := vp.distance_to(fp)
	if v.driver != null:
		return
	var untouched := vp.distance_to(slot["home"]) < 3.0
	if d > KEEP_LOOSE or (untouched and d > KEEP_UNTOUCHED):
		v.queue_free()
		slot["car"] = null


func _try_spawn(slot: Dictionary, fp: Vector2) -> void:
	var home: Vector2 = slot["home"]
	var d := home.distance_to(fp)
	if d > SPAWN_NEAR or d < _view_radius():
		return
	if not streamer.is_area_loaded(Vector3(home.x, 0, home.y)):
		return
	var entry: Dictionary = slot["entry"]
	var r: Dictionary = slot["spot"]
	var h: Vector2 = r["heading"]
	var spec := VehicleModels.spec(entry["model"])
	var half := float(r["width"]) * 0.5 + 1.4
	for side in [1.0, -1.0]:
		var base: Vector2 = r["pos"] + Vector2(-h.y, h.x) * half * side
		for off in SLIDE:
			var p: Vector2 = base + h * float(off)
			if _blocked(p, h, float(spec["W"]), float(spec["L"])):
				continue
			_spawn(slot, p, h)
			return


func _blocked(p: Vector2, h: Vector2, w: float, ln: float) -> bool:
	if _query == null:
		_box = BoxShape3D.new()
		_query = PhysicsShapeQueryParameters3D.new()
		_query.shape = _box
		_query.collision_mask = 1 | 2
	_box.size = Vector3(w + 0.3, 1.0, ln + 0.4)
	_query.transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.y)), Terrain.at2(p, 0.8))
	return not get_world_3d().direct_space_state.intersect_shape(_query, 1).is_empty()


func _spawn(slot: Dictionary, p: Vector2, h: Vector2) -> void:
	var entry: Dictionary = slot["entry"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6811
	var car := VehicleFactory.make(entry["model"], rng, "", entry["color"], int(entry["opt"]))
	car.paint2 = entry["paint2"]
	car.wear = entry["wear"]
	car.name = "Special_%s" % entry["id"]
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.y)), Terrain.at2(p))
	car.auto_reverse = false
	car.set_controls(0, 0, 0, true)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	slot["home"] = p
	slot["car"] = car
	car_spawned.emit(car)
