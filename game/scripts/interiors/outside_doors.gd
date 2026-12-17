class_name OutsideDoors
extends Node3D

const SCAN_STEP := 0.5
const RADIUS := 45.0
const MAX_LEAVES := 14
const TRIGGER := 3.2
const ANGLE := 1.45
const SPEED := 4.0

var player: Player
var streamer: WorldStreamer
var peds: PedestrianManager
var manager: InteriorManager

var leaves := {}
var _t := 0.0
var _mat: Array[StandardMaterial3D] = []
var _mesh: ArrayMesh


func _ready() -> void:
	for c in [Color(0.36, 0.22, 0.14), Color(0.2, 0.3, 0.26), Color(0.32, 0.2, 0.22), Color(0.22, 0.26, 0.36), Color(0.4, 0.34, 0.2), Color(0.28, 0.28, 0.28)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.9
		_mat.append(m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := InteriorLayout.DOOR_W - 0.1
	var h := InteriorLayout.DOOR_H - 0.05
	InteriorBuilder.add_box(st, Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, 0.12), Color.WHITE)
	InteriorBuilder.add_box(st, Vector3(w * 0.5, h * 0.76, 0.07), Vector3(w * 0.7, h * 0.26, 0.03), Color(0.85, 0.85, 0.85))
	InteriorBuilder.add_box(st, Vector3(w * 0.5, h * 0.3, 0.07), Vector3(w * 0.7, h * 0.4, 0.03), Color(0.85, 0.85, 0.85))
	InteriorBuilder.add_box(st, Vector3(w - 0.3, h * 0.46, 0.1), Vector3(0.1, 0.1, 0.12), Color(0.9, 0.8, 0.4))
	_mesh = st.commit()


func _actors() -> Array[Vector2]:
	var out: Array[Vector2] = []
	if player != null:
		out.append(Vector2(player.global_position.x, player.global_position.z))
	if peds != null:
		for p in peds.peds:
			if is_instance_valid(p):
				out.append((p as Pedestrian).pos2())
	return out


func _scan(pp: Vector2) -> void:
	var seen := {}
	for rec: Dictionary in streamer.enterable_near(pp, RADIUS):
		if leaves.size() >= MAX_LEAVES and not leaves.has(int(rec["hs"])):
			continue
		if not manager.enterable(rec):
			continue
		var key := int(rec["hs"])
		seen[key] = true
		if leaves.has(key):
			continue
		var d := manager.door_info(rec)
		if d.is_empty():
			continue
		leaves[key] = _make(key, rec, d)
	for key: int in leaves.keys():
		if not seen.has(key):
			(leaves[key]["node"] as Node3D).queue_free()
			leaves.erase(key)


func _make(key: int, rec: Dictionary, d: Dictionary) -> Dictionary:
	var pos: Vector2 = d["pos"]
	var out: Vector2 = d["out"]
	var tan := Vector2(out.y, -out.x)
	var hw := InteriorLayout.DOOR_W * 0.5 - 0.05
	var hinge := pos - tan * hw + out * 0.1
	var node := Node3D.new()
	node.name = "DoorLeaf"
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.material_override = _mat[absi(key) % _mat.size()]
	node.add_child(mi)
	add_child(node)
	node.global_position = Vector3(hinge.x, Terrain.at2(pos).y, hinge.y)
	var base := atan2(out.x, out.y)
	node.rotation.y = base
	return {"node": node, "pos": pos, "out": out, "base": base, "open": 0.0, "rec": rec}


func _process(delta: float) -> void:
	if player == null or streamer == null or manager == null:
		return
	visible = not InteriorState.active
	if InteriorState.active:
		return
	var pp := Vector2(player.global_position.x, player.global_position.z)
	_t -= delta
	if _t <= 0.0:
		_t = SCAN_STEP
		_scan(pp)
	var actors := _actors()
	var k := 1.0 - exp(-SPEED * delta)
	for key: int in leaves:
		var l: Dictionary = leaves[key]
		var front: Vector2 = (l["pos"] as Vector2) + (l["out"] as Vector2) * 1.0
		var goal := 0.0
		if manager.open_now(l["rec"]):
			for a in actors:
				if a.distance_to(front) < TRIGGER:
					goal = 1.0
					break
		var o: float = lerpf(l["open"], goal, k)
		if absf(o - goal) < 0.005:
			o = goal
		l["open"] = o
		(l["node"] as Node3D).rotation.y = float(l["base"]) - o * ANGLE
