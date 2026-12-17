class_name InteriorBuilder
extends RefCounted

const LIGHT_Y := 3.7
const PLAYER_LAYER := 1

static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.88
	return _mat


static func build(layout: InteriorLayout) -> InteriorScene:
	var scene := InteriorScene.new()
	scene.name = "Interior"
	scene.layout = layout
	var win := StandardMaterial3D.new()
	win.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win.emission_enabled = true
	scene.window_mat = win
	for i in layout.rooms.size():
		scene.rooms.append(_room(scene, layout, i))
		scene.lit.append(true)
	_leaves(scene, layout)
	scene.set_night(0.0)
	return scene


static func _room(scene: InteriorScene, l: InteriorLayout, i: int) -> Dictionary:
	var info: Dictionary = l.rooms[i]
	var rect: Rect2 = info["rect"]
	var node := Node3D.new()
	node.name = "Room%d_%s" % [i, info["type"]]
	scene.add_child(node)
	var geo: Array[GeometryInstance3D] = []
	var bodies: Array[StaticBody3D] = []
	var walls: Array[Dictionary] = []
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var floor_col: Color = info["floor"]
	_box(st, Vector3(rect.get_center().x, -0.1, rect.get_center().y), Vector3(rect.size.x, 0.2, rect.size.y), floor_col, 0.0, floor_col.darkened(0.1))
	var strips := int(rect.size.x / 1.2)
	if info["type"] in ["living", "bedroom", "hall", "office", "civic"]:
		for s in strips:
			var x := rect.position.x + 1.2 * float(s)
			_box(st, Vector3(x, 0.003, rect.get_center().y), Vector3(0.03, 0.01, rect.size.y), floor_col.darkened(0.18))
	_body(node, bodies, Vector3(rect.get_center().x, -0.25, rect.get_center().y), Vector3(rect.size.x, 0.5, rect.size.y), scene)
	for f in l.furniture:
		if f["room"] != i:
			continue
		var type: String = f["type"]
		var sz: Vector3 = f["size"]
		var yaw: float = f["yaw"]
		var pos: Vector2 = f["pos"]
		var basis := Basis(Vector3.UP, yaw)
		for p: Array in InteriorFurniture.parts(type, sz, f["col"], f["col2"]):
			var c: Vector3 = p[0]
			_box(st, Vector3(pos.x, 0.0, pos.y) + basis * c, p[1], p[2], yaw)
		if not InteriorLayout.FLAT.has(type):
			_body(node, bodies, Vector3(pos.x, sz.y * 0.5, pos.y), Vector3(sz.x, sz.y, sz.z), scene, yaw, "F_" + type)
	for fi in l.furniture.size():
		var ff: Dictionary = l.furniture[fi]
		if ff["room"] == i and ff["type"] in ["tv", "nightstand", "sink"]:
			_fx(scene, node, l, fi, i)
	var decor := MeshInstance3D.new()
	decor.name = "Decor"
	decor.mesh = st.commit()
	decor.material_override = material()
	node.add_child(decor)
	geo.append(decor)
	for side in 4:
		_wall_side(scene, l, i, side, node, geo, bodies, walls, info["wall"])
	var wins := _windows(scene, l, i, node, geo)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.position = Vector3(rect.get_center().x, LIGHT_Y, rect.get_center().y)
	light.omni_range = maxf(rect.size.x, rect.size.y) * 1.15 + 3.0
	light.light_color = Color(1.0, 0.88, 0.68) if info["type"] != "bath" else Color(0.92, 0.95, 1.0)
	light.shadow_enabled = false
	light.omni_attenuation = 1.3
	node.add_child(light)
	var energy := 1.7
	light.light_energy = energy
	if wins != null:
		geo.append(wins)
	return {"node": node, "geo": geo, "bodies": bodies, "walls": walls, "light": light, "energy": energy, "alpha": 0.0, "goal": 0.0}


static func _leaves(scene: InteriorScene, l: InteriorLayout) -> void:
	var root := Node3D.new()
	root.name = "Doors"
	scene.add_child(root)
	for d in l.doors:
		var pos: Vector2 = d["pos"]
		var ca := (l.rooms[d["a"]]["rect"] as Rect2).get_center()
		var n := Vector2.ZERO
		if d["axis"] == 1:
			n = Vector2(0, signf(ca.y - pos.y)) * -1.0
		else:
			n = Vector2(signf(ca.x - pos.x), 0) * -1.0
		var col: Color = l.rooms[d["a"]]["wall"]
		scene.doors.append(_leaf(scene, root, pos, int(d["axis"]), [int(d["a"]), int(d["b"])], n, col.darkened(0.45)))
	for lk in l.locked:
		var lp: Vector2 = lk["pos"]
		lp.x += InteriorLayout.WALL_T * 0.5
		var lcol: Color = l.rooms[lk["room"]]["wall"]
		var ld := _leaf(scene, root, lp, 0, [int(lk["room"])], Vector2(-1, 0), lcol.darkened(0.6))
		ld["locked"] = true
		scene.doors.append(ld)
	if not l.entrance.is_empty():
		var ep: Vector2 = l.entrance["pos"]
		ep.y -= InteriorLayout.WALL_T * 0.5
		var col2: Color = l.rooms[l.entrance["room"]]["wall"]
		scene.doors.append(_leaf(scene, root, ep, 1, [int(l.entrance["room"])], Vector2(0, 1), col2.darkened(0.55)))


static func _leaf(scene: InteriorScene, root: Node3D, pos: Vector2, axis: int, rooms: Array, normal: Vector2, col: Color) -> Dictionary:
	var hw := InteriorLayout.DOOR_W * 0.5
	var w := InteriorLayout.DOOR_W - 0.06
	var h := InteriorLayout.DOOR_H - 0.04
	var piv := Node3D.new()
	piv.name = "Leaf"
	var base := 0.0
	if axis == 1:
		piv.position = Vector3(pos.x - hw + 0.03, 0.0, pos.y)
	else:
		piv.position = Vector3(pos.x, 0.0, pos.y - hw + 0.03)
		base = -PI * 0.5
	piv.rotation.y = base
	root.add_child(piv)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, 0.12), col, 0.0, col.darkened(0.2))
	_box(st, Vector3(w - 0.28, h * 0.46, 0), Vector3(0.1, 0.1, 0.22), Color(0.82, 0.74, 0.4))
	_box(st, Vector3(w * 0.5, h * 0.75, 0.065), Vector3(w * 0.7, h * 0.28, 0.02), col.lightened(0.12))
	_box(st, Vector3(w * 0.5, h * 0.3, 0.065), Vector3(w * 0.7, h * 0.4, 0.02), col.lightened(0.12))
	var mi := MeshInstance3D.new()
	mi.name = "LeafMesh"
	mi.mesh = st.commit()
	mi.material_override = material()
	piv.add_child(mi)
	var b := StaticBody3D.new()
	b.set_meta("part", "Door")
	b.collision_layer = PLAYER_LAYER
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, 0.14)
	cs.shape = bs
	b.add_child(cs)
	b.position = Vector3(w * 0.5, h * 0.5, 0)
	piv.add_child(b)
	return {"pivot": piv, "mesh": mi, "body": b, "pos": pos, "axis": axis, "rooms": rooms, "normal": normal, "open": 0.0, "side": 1.0, "base": base, "k": 1.0}


static func _fx(scene: InteriorScene, node: Node3D, l: InteriorLayout, fi: int, room: int) -> void:
	var f: Dictionary = l.furniture[fi]
	var type := "tv" if f["type"] == "tv" else ("radio" if f["type"] == "nightstand" else "tap")
	var fr := l.front_of(f)
	var d := {"type": type, "furn": fi, "room": room, "on": false, "t": 0.0, "seed": float(fi) * 1.7, "light": null, "quad": null, "audio": null}
	var base := Vector3((f["pos"] as Vector2).x, 0.0, (f["pos"] as Vector2).y)
	if type == "tv":
		var light := OmniLight3D.new()
		light.light_color = Color(0.55, 0.7, 1.0)
		light.omni_range = 7.0
		light.shadow_enabled = false
		light.light_energy = 0.0
		light.position = base + Vector3(fr.x, 1.4, fr.y) * Vector3(1.4, 1.0, 1.4)
		node.add_child(light)
		d["light"] = light
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sz: Vector3 = f["size"]
		_box(st, Vector3(0, 0, 0), Vector3(sz.x * 0.82, 0.9, 0.02), Color(0.6, 0.8, 1.0))
		var q := MeshInstance3D.new()
		q.mesh = st.commit()
		var qm := StandardMaterial3D.new()
		qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qm.vertex_color_use_as_albedo = true
		q.material_override = qm
		q.position = base + Vector3(fr.x, 0, fr.y) * (sz.z * 0.5 + 0.075) + Vector3(0, 1.3, 0)
		q.rotation.y = f["yaw"]
		q.visible = false
		node.add_child(q)
		d["quad"] = q
	else:
		var pl := AudioStreamPlayer3D.new()
		pl.stream = InteriorAudio.radio() if type == "radio" else InteriorAudio.water()
		pl.unit_size = 6.0
		pl.max_distance = 40.0
		pl.volume_db = -10.0 if type == "radio" else -16.0
		pl.position = base + Vector3(0, 1.0, 0)
		node.add_child(pl)
		d["audio"] = pl
	scene.fx.append(d)


static func _body(parent: Node3D, bodies: Array[StaticBody3D], center: Vector3, size: Vector3, scene: InteriorScene, yaw := 0.0, nm := "Col") -> void:
	var b := StaticBody3D.new()
	b.set_meta("part", nm)
	b.collision_layer = PLAYER_LAYER
	b.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	b.position = center
	b.rotation.y = yaw
	parent.add_child(b)
	bodies.append(b)
	scene.collider_count += 1


static func _gaps(l: InteriorLayout, room: int, side: int) -> Array[float]:
	var r: Rect2 = l.rooms[room]["rect"]
	var out: Array[float] = []
	var eps := 0.01
	for d in l.doors:
		if d["a"] != room and d["b"] != room:
			continue
		var p: Vector2 = d["pos"]
		if d["axis"] == 0:
			if (side == InteriorLayout.SIDE_W and absf(p.x - r.position.x) < eps) or (side == InteriorLayout.SIDE_E and absf(p.x - r.end.x) < eps):
				out.append(p.y)
		else:
			if (side == InteriorLayout.SIDE_N and absf(p.y - r.position.y) < eps) or (side == InteriorLayout.SIDE_S and absf(p.y - r.end.y) < eps):
				out.append(p.x)
	if not l.entrance.is_empty() and l.entrance["room"] == room and side == InteriorLayout.SIDE_S:
		out.append((l.entrance["pos"] as Vector2).x)
	out.sort()
	return out


static func _wall_side(scene: InteriorScene, l: InteriorLayout, room: int, side: int, node: Node3D, geo: Array[GeometryInstance3D], bodies: Array[StaticBody3D], walls: Array[Dictionary], col: Color) -> void:
	var r: Rect2 = l.rooms[room]["rect"]
	var t := InteriorLayout.WALL_T
	var horizontal := side == InteriorLayout.SIDE_N or side == InteriorLayout.SIDE_S
	var lo := r.position.x if horizontal else r.position.y + t
	var hi := r.end.x if horizontal else r.end.y - t
	if horizontal:
		lo = r.position.x
		hi = r.end.x
	var line := 0.0
	var normal := Vector2.ZERO
	match side:
		InteriorLayout.SIDE_N:
			line = r.position.y + t * 0.5
			normal = Vector2(0, -1)
		InteriorLayout.SIDE_S:
			line = r.end.y - t * 0.5
			normal = Vector2(0, 1)
		InteriorLayout.SIDE_W:
			line = r.position.x + t * 0.5
			normal = Vector2(-1, 0)
		_:
			line = r.end.x - t * 0.5
			normal = Vector2(1, 0)
	var gaps := _gaps(l, room, side)
	var cursor := lo
	var hw := InteriorLayout.DOOR_W * 0.5
	var spans: Array[Vector2] = []
	for g in gaps:
		if g - hw > cursor:
			spans.append(Vector2(cursor, g - hw))
		cursor = g + hw
	if hi > cursor:
		spans.append(Vector2(cursor, hi))
	for sp in spans:
		_wall_piece(scene, node, geo, bodies, walls, horizontal, line, sp.x, sp.y, 0.0, InteriorLayout.WALL_H, col, normal, false, true)
	for g in gaps:
		_wall_piece(scene, node, geo, bodies, walls, horizontal, line, g - hw, g + hw, InteriorLayout.DOOR_H, InteriorLayout.WALL_H, col, normal, true, false)


static func _wall_piece(scene: InteriorScene, node: Node3D, geo: Array[GeometryInstance3D], bodies: Array[StaticBody3D], walls: Array[Dictionary], horizontal: bool, line: float, a: float, b: float, y0: float, y1: float, col: Color, normal: Vector2, lintel: bool, solid: bool) -> void:
	var len := b - a
	if len < 0.05:
		return
	var t := InteriorLayout.WALL_T
	var mid := (a + b) * 0.5
	var size := Vector3(len, y1 - y0, t) if horizontal else Vector3(t, y1 - y0, len)
	var c := Vector3(mid, 0.0, line) if horizontal else Vector3(line, 0.0, mid)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0, size.y * 0.5, 0), size, col, 0.0, col.darkened(0.35))
	var mi := MeshInstance3D.new()
	mi.name = "Lintel" if lintel else "Wall"
	mi.mesh = st.commit()
	mi.material_override = material()
	mi.position = Vector3(c.x, y0, c.z)
	node.add_child(mi)
	geo.append(mi)
	walls.append({"node": mi, "normal": normal, "lintel": lintel, "k": 1.0})
	if solid:
		_body(node, bodies, Vector3(c.x, size.y * 0.5, c.z), size, scene, 0.0, "W")


static func _windows(scene: InteriorScene, l: InteriorLayout, room: int, node: Node3D, geo: Array[GeometryInstance3D]) -> MeshInstance3D:
	var r: Rect2 = l.rooms[room]["rect"]
	var t := InteriorLayout.WALL_T
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var sides := {InteriorLayout.SIDE_N: absf(r.position.y - l.bounds.position.y) < 0.01, InteriorLayout.SIDE_S: absf(r.end.y - l.bounds.end.y) < 0.01,
		InteriorLayout.SIDE_W: absf(r.position.x - l.bounds.position.x) < 0.01, InteriorLayout.SIDE_E: absf(r.end.x - l.bounds.end.x) < 0.01}
	for side: int in sides:
		if not sides[side]:
			continue
		var horizontal := side == InteriorLayout.SIDE_N or side == InteriorLayout.SIDE_S
		var lo := (r.position.x if horizontal else r.position.y) + 2.0
		var hi := (r.end.x if horizontal else r.end.y) - 2.0
		var gaps := _gaps(l, room, side)
		var x := lo + 0.5
		while x < hi:
			var ok := true
			for g in gaps:
				if absf(g - x) < InteriorLayout.DOOR_W + 1.0:
					ok = false
			var strip := Rect2()
			if horizontal:
				strip = Rect2(x - 1.3, r.position.y if side == InteriorLayout.SIDE_N else r.end.y - 1.6, 2.6, 1.6)
			else:
				strip = Rect2(r.position.x if side == InteriorLayout.SIDE_W else r.end.x - 1.6, x - 1.3, 1.6, 2.6)
			for f in l.furniture:
				if f["room"] == room and f["size"].y > 1.4 and l.footprint_of(f["type"], f["yaw"], f["pos"]).intersects(strip):
					ok = false
			if ok:
				var p := Vector3.ZERO
				var sz := Vector3.ZERO
				match side:
					InteriorLayout.SIDE_N:
						p = Vector3(x, 2.3, r.position.y + t + 0.01)
						sz = Vector3(2.0, 1.5, 0.04)
					InteriorLayout.SIDE_S:
						p = Vector3(x, 2.3, r.end.y - t - 0.01)
						sz = Vector3(2.0, 1.5, 0.04)
					InteriorLayout.SIDE_W:
						p = Vector3(r.position.x + t + 0.01, 2.3, x)
						sz = Vector3(0.04, 1.5, 2.0)
					_:
						p = Vector3(r.end.x - t - 0.01, 2.3, x)
						sz = Vector3(0.04, 1.5, 2.0)
				_box(st, p, sz, Color.WHITE)
				n += 1
			x += 5.2
	if n == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Windows"
	mi.mesh = st.commit()
	mi.material_override = scene.window_mat
	node.add_child(mi)
	return mi


static func add_box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	_box(st, c, size, col)


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color, yaw := 0.0, top_col := Color(-1, 0, 0)) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	for axis in 3:
		for sg in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sg
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 1.0
			var cc := col
			if axis == 1 and sg > 0.0 and top_col.r >= 0.0:
				cc = top_col
			var f := n * h[axis]
			var hu := h[(axis + 1) % 3]
			var hv := h[(axis + 2) % 3]
			var corners := [f - u * hu - v * hv, f + u * hu - v * hv, f + u * hu + v * hv, f - u * hu + v * hv]
			var pts: Array[Vector3] = []
			for q: Vector3 in corners:
				pts.append(c + b * q)
			_quad(st, pts, b * n, cc)


static func _quad(st: SurfaceTool, p: Array[Vector3], n: Vector3, col: Color) -> void:
	var cross := (p[1] - p[0]).cross(p[2] - p[0])
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if cross.dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for idx in order:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(p[idx])
