class_name InteriorBuilder
extends RefCounted

const PLAYER_LAYER := 1
const TALL := CharLook.VIS * 1.3
const P := InteriorMesh.Pat
const CAP := Color(0.2, 0.11, 0.07)
const TRIM := Color(0.86, 0.83, 0.74)
const F := CharLook.VIS
const RADIO_STYLES: Array[String] = ["prl", "village", "elderly"]

static var _mat: StandardMaterial3D
static var _surface: ShaderMaterial


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.88
	return _mat


static func surface() -> ShaderMaterial:
	if _surface == null:
		_surface = ShaderMaterial.new()
		_surface.shader = load("res://shaders/interior.gdshader")
	return _surface


static func _flat_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = col
	return m


static func _glow_mat(tint: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/interior_glow.gdshader")
	m.set_shader_parameter("tint", tint)
	return m


static func _node(parent: Node3D, nm: String, mesh: ArrayMesh, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build(layout: InteriorLayout) -> InteriorScene:
	var scene := InteriorScene.new()
	scene.name = "Interior"
	scene.layout = layout
	var win := StandardMaterial3D.new()
	win.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win.vertex_color_use_as_albedo = true
	scene.window_mat = win
	scene.patch_mat = _glow_mat(Color.WHITE)
	scene.street_mat = _glow_mat(Color(1.0, 0.62, 0.2))
	scene.ghost_dark = _flat_mat(Color(0.045, 0.055, 0.085))
	scene.ghost_seen = _flat_mat(Color(0.085, 0.095, 0.13))
	_void(scene, layout)
	for i in layout.rooms.size():
		scene.rooms.append(_room(scene, layout, i))
		scene.lit.append(true)
	_leaves(scene, layout)
	scene.set_night(0.0)
	return scene


static func _void(scene: InteriorScene, l: InteriorLayout) -> void:
	var m := InteriorMesh.new()
	var c := l.bounds.get_center()
	m.flat(Vector3(c.x, -0.35, c.y), l.bounds.size.x + 90.0, l.bounds.size.y + 90.0, Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/interior_void.gdshader")
	mat.set_shader_parameter("centre", c)
	mat.set_shader_parameter("radius", maxf(l.bounds.size.x, l.bounds.size.y) * 0.5 + 14.0)
	_node(scene, "Void", m.commit(), mat, false)


static func _room(scene: InteriorScene, l: InteriorLayout, i: int) -> Dictionary:
	var info: Dictionary = l.rooms[i]
	var rect: Rect2 = info["rect"]
	var st := l.style_of(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = l.hs * 6007 + i * 131 + l.floor_i * 7919 + 5
	var node := Node3D.new()
	node.name = "Room%d_%s" % [i, info["type"]]
	scene.add_child(node)
	var geo: Array[GeometryInstance3D] = []
	var bodies: Array[StaticBody3D] = []
	var walls: Array[Dictionary] = []
	var m := InteriorMesh.new()
	var gm := InteriorMesh.new()
	var tall: Array[InteriorMesh] = [InteriorMesh.new(), InteriorMesh.new(), InteriorMesh.new(), InteriorMesh.new()]
	var tall_lids: Array[Array] = [[], [], [], []]
	_floor(m, l, i)
	_body(node, bodies, Vector3(rect.get_center().x, -0.25, rect.get_center().y), Vector3(rect.size.x, 0.5, rect.size.y), scene)
	for fi in l.furniture.size():
		var f: Dictionary = l.furniture[fi]
		if f["room"] != i:
			continue
		var type: String = f["type"]
		var sz: Vector3 = f["size"]
		var yaw: float = f["yaw"]
		var pos: Vector2 = f["pos"]
		var side := _back_side(l, f) if sz.y > TALL and type != "stairs" else -1
		var target := m if side < 0 else tall[side]
		target.reset()
		target.at(Vector3(pos.x, 0.0, pos.y), yaw)
		if type == "stairs" and _is_down(l, f):
			_stair_well(target, sz)
		else:
			InteriorFurniture.build(target, type, sz, f["col"], f["col2"], st, rng)
			gm.reset()
			gm.at(Vector3(pos.x, 0.0, pos.y), yaw)
			InteriorFurniture.glow(gm, type, sz, st)
		if not InteriorLayout.FLAT.has(type):
			_body(node, bodies, Vector3(pos.x, sz.y * 0.5, pos.y), Vector3(sz.x, sz.y, sz.z), scene, yaw, "F_" + type)
		if InteriorFurniture.CONTAINERS.has(type):
			var lid := _container(scene, node, geo, l, fi, i, st)
			if side >= 0 and lid != null:
				tall_lids[side].append(lid)
		if type in ["tv", "sink"] or (type == "coffee" and RADIO_STYLES.has(info["style"])):
			_fx(scene, node, l, fi, i)
	for side in 4:
		var normal: Vector2 = _side_frame(rect, side)["normal"]
		var parts: Array = tall_lids[side]
		if not tall[side].is_empty():
			var mi := _node(node, "Tall%d" % side, tall[side].commit(), surface())
			geo.append(mi)
			parts.append(mi)
		for part: MeshInstance3D in parts:
			walls.append({"node": part, "normal": normal, "lintel": false, "fit": false, "tall": true, "k": 1.0})
	m.reset()
	_clutter(m, l, i, rng)
	var shade := InteriorMesh.new()
	var lamp := _pendant(m, gm, shade, l, i)
	var decor := _node(node, "Decor", m.commit(), surface())
	geo.append(decor)
	var glow: MeshInstance3D = null
	var glow_mat := _flat_mat(Color.WHITE)
	if not gm.is_empty():
		glow = _node(node, "Glow", gm.commit(), glow_mat, false)
		geo.append(glow)
	for side in 4:
		_wall_side(scene, l, i, side, node, geo, bodies, walls, rng)
	var shades: Array[MeshInstance3D] = []
	if not shade.is_empty():
		shades.append(_node(node, "Shade", shade.commit(), glow_mat, false))
	var patches := _patches(scene, l, i, node, geo)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.position = lamp
	light.omni_range = maxf(rect.size.x, rect.size.y) * 0.8 + 3.5
	var warm := Color(1.0, 0.78, 0.5)
	if info["type"] in ["bath", "sales", "storage", "office"]:
		warm = Color(1.0, 0.92, 0.8) if info["type"] != "storage" else Color(0.9, 0.93, 1.0)
	light.light_color = warm
	light.omni_attenuation = 1.1
	light.shadow_bias = 0.06
	light.shadow_blur = 1.5
	light.shadow_enabled = false
	node.add_child(light)
	var extra: Array[OmniLight3D] = []
	for f in l.furniture:
		if f["room"] == i and f["type"] == "lamp" and extra.is_empty():
			var e := OmniLight3D.new()
			e.name = "FloorLamp"
			e.light_color = Color(1.0, 0.68, 0.36)
			e.omni_range = 5.0
			e.omni_attenuation = 1.4
			e.position = Vector3((f["pos"] as Vector2).x, (f["size"] as Vector3).y - 0.2, (f["pos"] as Vector2).y)
			node.add_child(e)
			extra.append(e)
	var ghost := _ghost(scene, l, i)
	return {"node": node, "geo": geo, "bodies": bodies, "walls": walls, "light": light, "energy": 1.5, "extra": extra,
		"glow": glow_mat, "shades": shades, "patches": patches, "ghost": ghost, "visited": false, "alpha": 0.0, "goal": 0.0}


static func _back_side(l: InteriorLayout, f: Dictionary) -> int:
	var front := l.front_of(f)
	if absf(front.x) > absf(front.y):
		return InteriorLayout.SIDE_W if front.x > 0.0 else InteriorLayout.SIDE_E
	return InteriorLayout.SIDE_N if front.y > 0.0 else InteriorLayout.SIDE_S


static func _is_down(l: InteriorLayout, f: Dictionary) -> bool:
	var c := l.to_world(f, Vector2(0, (f["size"] as Vector3).z * 0.5 + 0.45))
	return not l.stairs_down.is_empty() and (l.stairs_down["zone"] as Rect2).get_center().distance_to(c) < 0.1


static func _down_hole(l: InteriorLayout, room: int) -> Rect2:
	if l.stairs_down.is_empty() or int(l.stairs_down["room"]) != room:
		return Rect2()
	for f in l.furniture:
		if f["room"] == room and f["type"] == "stairs" and _is_down(l, f):
			return l.footprint_of("stairs", f["yaw"], f["pos"]).grow(-0.08)
	return Rect2()


static func _floor(m: InteriorMesh, l: InteriorLayout, i: int) -> void:
	var info: Dictionary = l.rooms[i]
	var rect: Rect2 = info["rect"]
	var col: Color = info["floor"]
	m.reset()
	m.use(int(info["floor_pat"]))
	var hole := _down_hole(l, i)
	var parts: Array[Rect2] = [rect]
	if hole.has_area():
		parts = [Rect2(rect.position.x, rect.position.y, rect.size.x, hole.position.y - rect.position.y),
			Rect2(rect.position.x, hole.end.y, rect.size.x, rect.end.y - hole.end.y),
			Rect2(rect.position.x, hole.position.y, hole.position.x - rect.position.x, hole.size.y),
			Rect2(hole.end.x, hole.position.y, rect.end.x - hole.end.x, hole.size.y)]
	for r in parts:
		if r.size.x > 0.01 and r.size.y > 0.01:
			m.box(Vector3(r.get_center().x, -0.1, r.get_center().y), Vector3(r.size.x, 0.2, r.size.y), col)
	var wood: Color = l.style_of(i)["wood"]
	m.use(P.GRAIN)
	for d in l.doors:
		if d["a"] != i:
			continue
		var p: Vector2 = d["pos"]
		var sz := Vector3(0.66, 0.04, InteriorLayout.DOOR_W) if d["axis"] == 0 else Vector3(InteriorLayout.DOOR_W, 0.04, 0.66)
		m.box(Vector3(p.x, 0.012, p.y), sz, wood.darkened(0.3))
	if not l.entrance.is_empty() and l.entrance["room"] == i:
		var p: Vector2 = l.entrance["pos"]
		m.use(P.TERRAZZO)
		m.box(Vector3(p.x, 0.012, p.y - 0.16), Vector3(InteriorLayout.DOOR_W, 0.04, 0.34), Color(0.4, 0.38, 0.36))
		m.use(P.FABRIC)
		m.box(Vector3(p.x, 0.03, p.y - 1.0), Vector3(1.5, 0.035, 0.8), Color(0.34, 0.24, 0.14))


static func _stair_well(m: InteriorMesh, s: Vector3) -> void:
	var w := s.x - 0.16
	var d := s.z - 0.16
	m.use(P.TERRAZZO)
	for i in 8:
		var y := -0.25 * float(i + 1)
		var z := d * 0.5 - (float(i) + 0.5) * d / 8.0
		var shade := 0.12 + 0.1 * float(i)
		m.box(Vector3(0, y - 0.1, z), Vector3(w, 0.2, d / 8.0), Color(0.6, 0.58, 0.54).darkened(shade))
	m.use(P.PLAIN)
	m.box(Vector3(0, -1.2, -d * 0.5 - 0.02), Vector3(w, 2.4, 0.04), Color(0.14, 0.13, 0.13))
	for sx: float in [-1.0, 1.0]:
		m.box(Vector3(sx * w * 0.5, -1.2, 0), Vector3(0.04, 2.4, d), Color(0.24, 0.22, 0.2))
	var iron := Color(0.15, 0.15, 0.17)
	var x := s.x * 0.5 - 0.05
	var zb := -s.z * 0.5 + 0.05
	for sx: float in [-1.0, 1.0]:
		for k in 7:
			m.box(Vector3(sx * x, 0.6, lerpf(zb, -zb, float(k) / 6.0)), Vector3(0.05, 1.2, 0.05), iron)
		m.use(P.GRAIN)
		m.box(Vector3(sx * x, 1.23, 0), Vector3(0.12, 0.1, s.z), Color(0.36, 0.18, 0.08))
		m.use(P.PLAIN)
	for k in 7:
		m.box(Vector3(lerpf(-x, x, float(k) / 6.0), 0.6, zb), Vector3(0.05, 1.2, 0.05), iron)
	m.box(Vector3(0, 1.23, zb), Vector3(s.x, 0.1, 0.12), Color(0.36, 0.18, 0.08))


static func _container(scene: InteriorScene, node: Node3D, geo: Array[GeometryInstance3D], l: InteriorLayout, fi: int, room: int, st: Dictionary) -> MeshInstance3D:
	var f: Dictionary = l.furniture[fi]
	var m := InteriorMesh.new()
	var spec := InteriorFurniture.lid(m, f["type"], f["size"], f["col"], st)
	if spec.is_empty():
		return null
	var yaw: float = f["yaw"]
	var base := Vector3((f["pos"] as Vector2).x, 0.0, (f["pos"] as Vector2).y) + Basis(Vector3.UP, yaw) * (spec["pos"] as Vector3)
	var mi := _node(node, "Lid%d" % fi, m.commit(), surface())
	mi.position = base
	mi.rotation.y = yaw
	geo.append(mi)
	scene.containers[fi] = {"node": mi, "base": base, "yaw": yaw, "kind": spec["kind"], "amount": spec["amount"], "open": 0.0, "hold": 0.0, "room": room}
	return mi


static func _top_items(type: String, style: Dictionary, rng: RandomNumberGenerator) -> Array:
	var own: Array = style["clutter"]
	match type:
		"table":
			return ["plate", "mug", ["fruit_bowl", "vase", "bread", "crystal_bowl"][rng.randi() % 4], "glass", "plate"]
		"coffee":
			return ["remote", "newspaper" if rng.randf() < 0.5 else "magazine", own[rng.randi() % own.size()]]
		"nightstand":
			return ["table_lamp", ["book_single", "glass", "phone"][rng.randi() % 3]]
		"dresser":
			return [own[rng.randi() % own.size()], "photo_frames", own[rng.randi() % own.size()]]
		"cabinet":
			return [own[rng.randi() % own.size()], "doily"]
		"counter":
			return [["kettle", "toaster", "microwave"][rng.randi() % 3], "cutting_board", ["jar", "pan", "bread", "plate_stack"][rng.randi() % 4]]
		"bookshelf":
			return ["cardboard_box", "vase"]
		"crate":
			return [["crate_small", "sack", "toolbox", "bucket"][rng.randi() % 4]]
	return []


static func _clutter(m: InteriorMesh, l: InteriorLayout, i: int, rng: RandomNumberGenerator) -> void:
	var info: Dictionary = l.rooms[i]
	var st := l.style_of(i)
	for f in l.furniture:
		if f["room"] != i:
			continue
		var type: String = f["type"]
		var items := _top_items(type, st, rng)
		if items.is_empty():
			continue
		var s: Vector3 = f["size"]
		var span := s.x * 0.74
		var n := items.size()
		for k in n:
			var x := -span * 0.5 + span * (float(k) + 0.5) / float(n)
			var z := rng.randf_range(-s.z * 0.14, s.z * 0.14)
			if type == "table":
				z = (s.z * 0.26) * (1.0 if k % 2 == 0 else -1.0) if items[k] == "plate" else 0.0
			var p := l.to_world(f, Vector2(x, z))
			InteriorProps.place(m, items[k], Vector3(p.x, s.y + (0.012 if type != "bookshelf" else 0.03), p.y), float(f["yaw"]) + rng.randf_range(-0.3, 0.3), rng)
	var floor_items: Array = []
	match info["type"]:
		"living":
			floor_items = ["flower_pot", "book_stack", "basket"]
		"bedroom":
			floor_items = ["slippers", "laundry_pile", "backpack"]
		"kitchen":
			floor_items = ["broom", "bucket", "basket", "crate_small"]
		"hall":
			floor_items = ["shoes", "slippers", "boots", "backpack", "umbrella"]
		"bath":
			floor_items = ["drying_rack", "bucket", "mop", "basket"]
		"stair":
			floor_items = ["cardboard_box", "bucket", "mop"]
		"sales":
			floor_items = ["cardboard_box", "crate_small", "sack", "cardboard_box"]
		"storage", "open":
			floor_items = ["barrel", "sack", "cardboard_box", "ladder", "toolbox", "tyre", "hay_fork" if l.kind == "barn" else "cardboard_box"]
		"office":
			floor_items = ["paper_stack", "cardboard_box"]
	match info["style"]:
		"student":
			floor_items.append_array(["pizza_box", "can", "beer_bottle", "laundry_pile", "pizza_box"])
		"village":
			floor_items.append_array(["basket", "sack", "bucket"])
		"elderly":
			floor_items.append_array(["knitting", "slippers"])
	if floor_items.is_empty():
		return
	var inner := l.inner_rect(i)
	var zones := l.door_zones(i)
	var placed: Array[Vector2] = []
	var want := 3 + rng.randi() % 3
	for attempt in 40:
		if placed.size() >= want:
			break
		var side := rng.randi() % 4
		var t := rng.randf()
		var p := Vector2(lerpf(inner.position.x + 0.4, inner.end.x - 0.4, t), inner.position.y + 0.4 if side == 0 else inner.end.y - 0.4)
		if side >= 2:
			p = Vector2(inner.position.x + 0.4 if side == 2 else inner.end.x - 0.4, lerpf(inner.position.y + 0.4, inner.end.y - 0.4, t))
		var bad := not _near_wall_free(l, i, p)
		for z in zones:
			bad = bad or z.has_point(p)
		for q in placed:
			bad = bad or q.distance_to(p) < 0.9
		if bad:
			continue
		placed.append(p)
		var id: String = floor_items[rng.randi() % floor_items.size()]
		var yaw: float = rng.randf() * TAU if not id in ["broom", "mop", "ladder", "hay_fork", "tyre"] else [0.0, PI, PI * 0.5, -PI * 0.5][side]
		InteriorProps.place(m, id, Vector3(p.x, 0.0, p.y), yaw, rng)


static func _near_wall_free(l: InteriorLayout, room: int, p: Vector2) -> bool:
	for f in l.furniture:
		if f["room"] == room and not InteriorLayout.FLAT.has(f["type"]) and l.footprint_of(f["type"], f["yaw"], f["pos"]).grow(0.3).has_point(p):
			return false
	return true


static func _pendant(m: InteriorMesh, gm: InteriorMesh, sm: InteriorMesh, l: InteriorLayout, i: int) -> Vector3:
	var info: Dictionary = l.rooms[i]
	var rect: Rect2 = info["rect"]
	var st := l.style_of(i)
	var c := rect.get_center()
	for f in l.furniture:
		if f["room"] == i and f["type"] == ("coffee" if info["type"] == "living" else "table"):
			c = f["pos"]
	var h := InteriorLayout.WALL_H
	var rtype: String = info["type"]
	m.reset()
	gm.reset()
	if rtype in ["sales", "office"]:
		var n := 2 if rect.size.x > 9.0 else 1
		for k in n:
			var x := rect.position.x + rect.size.x * (float(k) + 0.5) / float(n)
			sm.box(Vector3(x, h - 0.08, c.y), Vector3(1.7, 0.08, 0.3), Color(0.7, 0.72, 0.72))
			sm.box(Vector3(x, h - 0.14, c.y), Vector3(1.6, 0.05, 0.22), Color(0.94, 0.98, 1.0), Color(-1, 0, 0), true)
		return Vector3(c.x, h - 0.6, c.y)
	var y := h - 0.34
	m.use(P.PLAIN)
	m.box(Vector3(c.x, (h + y) * 0.5, c.y), Vector3(0.025, h - y, 0.025), Color(0.12, 0.1, 0.09))
	var shade: Color = st["curtain"]
	var warm := Color(1.0, 0.86, 0.56)
	if rtype in ["stair", "storage", "open", "civic"]:
		sm.ball(Vector3(c.x, y, c.y), 0.13, Color(1.0, 0.9, 0.62), 8)
	elif rtype in ["bath", "hall"]:
		sm.cyl(Vector3(c.x, y + 0.04, c.y), 0.12, 0.22, 0.16, warm.lightened(0.3), 12, warm)
	elif info["style"] in ["modern", "student"]:
		sm.ball(Vector3(c.x, y, c.y), 0.24, Color(0.98, 0.88, 0.64) if info["style"] == "student" else shade.lerp(warm, 0.5), 10, 0.85)
	else:
		sm.cyl(Vector3(c.x, y + 0.04, c.y), 0.12, 0.34, 0.26, shade.lerp(warm, 0.62), 12, warm)
		sm.cyl(Vector3(c.x, y - 0.11, c.y), 0.345, 0.35, 0.04, shade, 12, warm, false)
	return Vector3(c.x, y - 0.45, c.y)


static func _side_frame(r: Rect2, side: int) -> Dictionary:
	var t := InteriorLayout.WALL_T
	match side:
		InteriorLayout.SIDE_N:
			return {"xf": Transform3D(Basis.IDENTITY, Vector3(0, 0, r.position.y + t)), "sign": 1.0, "lo": r.position.x, "hi": r.end.x, "normal": Vector2(0, -1)}
		InteriorLayout.SIDE_S:
			return {"xf": Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, r.end.y - t)), "sign": -1.0, "lo": r.position.x, "hi": r.end.x, "normal": Vector2(0, 1)}
		InteriorLayout.SIDE_W:
			return {"xf": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(r.position.x + t, 0, 0)), "sign": -1.0, "lo": r.position.y + t, "hi": r.end.y - t, "normal": Vector2(-1, 0)}
	return {"xf": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(r.end.x - t, 0, 0)), "sign": 1.0, "lo": r.position.y + t, "hi": r.end.y - t, "normal": Vector2(1, 0)}


static func _span(m: InteriorMesh, sg: float, a: float, b: float, y0: float, y1: float, info: Dictionary, cap: bool, skirt: bool) -> void:
	var t := InteriorLayout.WALL_T
	var u := (a + b) * 0.5 * sg
	var w := b - a
	m.use(int(info["wall_pat"]), float(info["wall_par"]))
	m.box(Vector3(u, (y0 + y1) * 0.5, -t * 0.5), Vector3(w, y1 - y0, t), info["wall"])
	if cap:
		m.use(P.PLAIN)
		m.box(Vector3(u, y1 + 0.015, -t * 0.5), Vector3(w + 0.01, 0.05, t + 0.02), CAP)
	if skirt:
		m.use(P.GRAIN)
		m.box(Vector3(u, 0.09, 0.018), Vector3(w, 0.18, 0.036), Color(0.3, 0.17, 0.09))


static func _wall_side(scene: InteriorScene, l: InteriorLayout, room: int, side: int, node: Node3D, geo: Array[GeometryInstance3D], bodies: Array[StaticBody3D], walls: Array[Dictionary], rng: RandomNumberGenerator) -> void:
	var r: Rect2 = l.rooms[room]["rect"]
	var info: Dictionary = l.rooms[room]
	var frame := _side_frame(r, side)
	var sg: float = frame["sign"]
	var xf: Transform3D = frame["xf"]
	var lo: float = frame["lo"]
	var hi: float = frame["hi"]
	var normal: Vector2 = frame["normal"]
	var t := InteriorLayout.WALL_T
	var h := InteriorLayout.WALL_H
	var hw := InteriorLayout.DOOR_W * 0.5
	var horizontal := side == InteriorLayout.SIDE_N or side == InteriorLayout.SIDE_S
	var line := 0.0
	match side:
		InteriorLayout.SIDE_N:
			line = r.position.y + t * 0.5
		InteriorLayout.SIDE_S:
			line = r.end.y - t * 0.5
		InteriorLayout.SIDE_W:
			line = r.position.x + t * 0.5
		_:
			line = r.end.x - t * 0.5
	var gaps := l.side_gaps(room, side)
	var wins: Array[float] = []
	for w in l.windows:
		if w["room"] == room and w["side"] == side:
			wins.append(w["at"])
	wins.sort()
	var spans: Array[Vector2] = []
	var cursor := lo
	for g in gaps:
		if g - hw > cursor:
			spans.append(Vector2(cursor, g - hw))
		cursor = g + hw
	if hi > cursor:
		spans.append(Vector2(cursor, hi))
	var shell := InteriorMesh.new()
	shell.xf = xf
	var hww := InteriorLayout.WIN_W * 0.5
	var sill := InteriorLayout.SILL_H
	var head := sill + InteriorLayout.WIN_H
	for sp in spans:
		var x := sp.x
		for at in wins:
			if at - hww < sp.x or at + hww > sp.y:
				continue
			if at - hww > x:
				_span(shell, sg, x, at - hww, 0.0, h, info, true, true)
			_span(shell, sg, at - hww, at + hww, 0.0, sill, info, false, true)
			_span(shell, sg, at - hww, at + hww, head, h, info, true, false)
			x = at + hww
		if sp.y - x > 0.04:
			_span(shell, sg, x, sp.y, 0.0, h, info, true, true)
		var mid := (sp.x + sp.y) * 0.5
		var size := Vector3(sp.y - sp.x, h, t) if horizontal else Vector3(t, h, sp.y - sp.x)
		var c := Vector3(mid, h * 0.5, line) if horizontal else Vector3(line, h * 0.5, mid)
		if sp.y - sp.x >= 0.05:
			_body(node, bodies, c, size, scene, 0.0, "W")
	if not shell.is_empty():
		var mi := _node(node, "Wall%d" % side, shell.commit(), surface())
		geo.append(mi)
		walls.append({"node": mi, "normal": normal, "lintel": false, "fit": false, "k": 1.0})
	if not gaps.is_empty():
		var lintel := InteriorMesh.new()
		lintel.xf = xf
		lintel.y_off = InteriorLayout.DOOR_H
		for g in gaps:
			_span(lintel, sg, g - hw, g + hw, 0.0, h - InteriorLayout.DOOR_H, info, true, false)
		var li := _node(node, "Lintel%d" % side, lintel.commit(), surface())
		li.position.y = InteriorLayout.DOOR_H
		geo.append(li)
		walls.append({"node": li, "normal": normal, "lintel": true, "fit": false, "k": 1.0})
	var fit := InteriorMesh.new()
	fit.xf = xf
	var panes := InteriorMesh.new()
	panes.xf = xf
	_trim(fit, l, room, gaps, sg, lo, hi, rng)
	for at in wins:
		_window(fit, panes, l, room, side, at, sg, rng)
	_wall_decor(fit, l, room, side, gaps, wins, sg, lo, hi, rng)
	if not fit.is_empty():
		var fi := _node(node, "Fit%d" % side, fit.commit(), surface(), false)
		geo.append(fi)
		walls.append({"node": fi, "normal": normal, "lintel": false, "fit": true, "k": 1.0})
		if not panes.is_empty():
			geo.append(_node(fi, "Panes", panes.commit(), scene.window_mat, false))


static func _trim(m: InteriorMesh, l: InteriorLayout, room: int, gaps: Array[float], sg: float, lo: float, hi: float, rng: RandomNumberGenerator) -> void:
	var hw := InteriorLayout.DOOR_W * 0.5
	var dh := InteriorLayout.DOOR_H
	var wood: Color = l.style_of(room)["wood"]
	var frame := TRIM if l.style_of(room)["panel"] == 0.0 else wood
	for g in gaps:
		var u := g * sg
		m.use(P.GRAIN)
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(u + s * (hw + 0.06), dh * 0.5 + 0.04, 0.03), Vector3(0.14, dh + 0.08, 0.075), frame)
		m.box(Vector3(u, dh + 0.1, 0.03), Vector3(InteriorLayout.DOOR_W + 0.34, 0.16, 0.085), frame)
		var sw := g * sg + hw + 0.38
		if sw < maxf(lo * sg, hi * sg) - 0.15:
			m.use(P.GLOSS)
			m.box(Vector3(sw, F * 1.05, 0.02), Vector3(0.17, 0.17, 0.035), Color(0.92, 0.91, 0.86))
			m.box(Vector3(sw, F * 1.05, 0.042), Vector3(0.09, 0.11, 0.012), Color(0.74, 0.73, 0.68))
	if hi - lo > 3.0:
		var at := rng.randf_range(lo + 0.6, hi - 0.6)
		var clear := true
		for g in gaps:
			clear = clear and absf(g - at) > hw + 0.4
		if clear:
			m.use(P.GLOSS)
			m.box(Vector3(at * sg, 0.4, 0.02), Vector3(0.18, 0.18, 0.035), Color(0.92, 0.91, 0.86))
			for s: float in [-0.035, 0.035]:
				m.box(Vector3(at * sg + s, 0.4, 0.04), Vector3(0.03, 0.03, 0.008), Color(0.1, 0.1, 0.1))


static func _window(m: InteriorMesh, panes: InteriorMesh, l: InteriorLayout, room: int, side: int, at: float, sg: float, rng: RandomNumberGenerator) -> void:
	var st := l.style_of(room)
	var rtype: String = l.rooms[room]["type"]
	var u := at * sg
	var t := InteriorLayout.WALL_T
	var w := InteriorLayout.WIN_W
	var sill := InteriorLayout.SILL_H
	var wh := InteriorLayout.WIN_H
	var mid := sill + wh * 0.5
	panes.poly([Vector3(u - w * 0.5, sill, -t + 0.04), Vector3(u + w * 0.5, sill, -t + 0.04), Vector3(u + w * 0.5, sill + wh, -t + 0.04), Vector3(u - w * 0.5, sill + wh, -t + 0.04)], Vector3.BACK, Color.WHITE)
	panes.poly([Vector3(u - w * 0.5, sill, -t + 0.045), Vector3(u + w * 0.5, sill, -t + 0.045), Vector3(u + w * 0.5, sill + wh * 0.3, -t + 0.045), Vector3(u - w * 0.5, sill + wh * 0.36, -t + 0.045)], Vector3.BACK, Color(0.66, 0.72, 0.7))
	var frame := Color(0.9, 0.89, 0.83) if st["heat"] != "tiled_stove" else Color(0.34, 0.2, 0.1)
	m.use(P.GRAIN)
	for s: float in [-1.0, 0.0, 1.0]:
		m.box(Vector3(u + s * (w * 0.5 - 0.035), mid, -t + 0.09), Vector3(0.07, wh, 0.07), frame)
	for y: float in [sill + 0.04, sill + wh * 0.68, sill + wh - 0.04]:
		m.box(Vector3(u, y, -t + 0.09), Vector3(w, 0.07, 0.065), frame)
	m.box(Vector3(u, sill + 0.01, -t * 0.5 + 0.09), Vector3(w + 0.16, 0.07, t + 0.16), Color(0.86, 0.83, 0.74))
	if rng.randf() < 0.75 and rtype != "stair":
		InteriorProps.place(m, ["flower_pot", "cactus", "flower_pot", "jar"][rng.randi() % 4], Vector3(u + w * rng.randf_range(-0.3, 0.3), sill + 0.045, -0.02), 0.0, rng, 0.8)
	var bare := rtype in ["storage", "open", "sales", "stair", "civic"]
	var radiator: bool = rtype != "open" and rtype != "storage" and st["heat"] != "tiled_stove"
	var strip := l.window_rect({"room": room, "side": side, "at": at})
	for f in l.furniture:
		if f["room"] == room and not InteriorLayout.FLAT.has(f["type"]) and l.footprint_of(f["type"], f["yaw"], f["pos"]).intersects(strip.grow(-0.55) if strip.grow(-0.55).has_area() else strip):
			radiator = false
	if radiator:
		m.use(P.GLOSS)
		var rw := w * 0.72
		var k := 0
		var x := -rw * 0.5
		while x <= rw * 0.5:
			m.box(Vector3(u + x, sill * 0.5 - 0.02, 0.11), Vector3(0.085, sill * 0.6, 0.12), Color(0.9, 0.89, 0.84))
			x += 0.13
			k += 1
		for y: float in [sill * 0.26, sill * 0.7]:
			m.box(Vector3(u, y, 0.08), Vector3(rw + 0.08, 0.05, 0.05), Color(0.8, 0.79, 0.74))
	if bare:
		return
	if rtype != "bath":
		var net := Color(0.93, 0.92, 0.86)
		m.use(P.FABRIC)
		var x := -w * 0.5 + 0.06
		var k := 0
		while x < w * 0.5:
			var drop := wh * 0.34 + 0.07 * sin(float(k) * 1.1)
			if rtype == "kitchen":
				m.box(Vector3(u + x, sill + wh * 0.82 - drop * 0.25, -0.09), Vector3(0.11, drop * 0.7, 0.018), net)
			else:
				var long := wh * (0.92 if absf(x) > w * 0.22 else 0.26) + 0.05 * sin(float(k) * 1.7)
				m.box(Vector3(u + x, sill + wh - long * 0.5, -0.09), Vector3(0.085, long, 0.018), net.darkened(0.06 * float(k % 2)))
			x += 0.125
			k += 1
	var cloth: Color = st["curtain"]
	if rtype == "kitchen":
		m.use(P.CHECK)
		m.box(Vector3(u, sill + wh - 0.1, 0.05), Vector3(w + 0.1, 0.22, 0.05), cloth)
		return
	m.use(P.FABRIC)
	var top := sill + wh + 0.22
	for s: float in [-1.0, 1.0]:
		for k in 4:
			var x := u + s * (w * 0.5 - 0.04 + float(k) * 0.115)
			m.soft(Vector3(x, (top + 0.14) * 0.5, 0.075 + 0.04 * float(k % 2)), Vector3(0.14, top - 0.14, 0.1), cloth.darkened(0.14 * float(k % 2)), 0.045)
	m.use(P.METAL)
	m.box(Vector3(u, top + 0.03, 0.1), Vector3(w + 1.1, 0.05, 0.05), Color(0.62, 0.48, 0.2))


static func _against(l: InteriorLayout, room: int, side: int, f: Dictionary) -> Vector2:
	var inward: Array[Vector2] = [Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0)]
	if f["room"] != room or InteriorLayout.FLAT.has(f["type"]) or l.front_of(f).dot(inward[side]) < 0.9:
		return Vector2.INF
	var fp := l.footprint_of(f["type"], f["yaw"], f["pos"])
	var inner := l.inner_rect(room)
	var dist := 0.0
	match side:
		InteriorLayout.SIDE_N:
			dist = fp.position.y - inner.position.y
		InteriorLayout.SIDE_S:
			dist = inner.end.y - fp.end.y
		InteriorLayout.SIDE_W:
			dist = fp.position.x - inner.position.x
		_:
			dist = inner.end.x - fp.end.x
	if dist > 0.25:
		return Vector2.INF
	if side == InteriorLayout.SIDE_N or side == InteriorLayout.SIDE_S:
		return Vector2(fp.position.x, fp.end.x)
	return Vector2(fp.position.y, fp.end.y)


static func _wall_decor(m: InteriorMesh, l: InteriorLayout, room: int, side: int, gaps: Array[float], wins: Array[float], sg: float, lo: float, hi: float, rng: RandomNumberGenerator) -> void:
	var info: Dictionary = l.rooms[room]
	var st := l.style_of(room)
	var rtype: String = info["type"]
	var taken: Array[Vector2] = []
	for g in gaps:
		taken.append(Vector2(g - InteriorLayout.DOOR_W * 0.5 - 0.6, g + InteriorLayout.DOOR_W * 0.5 + 0.6))
	for at in wins:
		taken.append(Vector2(at - InteriorLayout.WIN_W * 0.5 - 0.6, at + InteriorLayout.WIN_W * 0.5 + 0.6))
	for f in l.furniture:
		var span := _against(l, room, side, f)
		if span == Vector2.INF:
			continue
		var mid := (span.x + span.y) * 0.5 * sg
		var w := span.y - span.x
		var type: String = f["type"]
		if rtype == "kitchen" and type in ["counter", "sink"]:
			var front: Color = st["front"]
			m.use(P.GRAIN)
			m.box(Vector3(mid, F * 1.83, 0.22), Vector3(w - 0.03, F * 0.5, 0.44), front)
			for s: float in [-0.25, 0.25]:
				m.box(Vector3(mid + s * w, F * 1.83, 0.45), Vector3(w * 0.46, F * 0.46, 0.025), front.lightened(0.07))
				m.use(P.METAL)
				m.box(Vector3(mid + s * w * 0.2, F * 1.65, 0.47), Vector3(0.04, 0.14, 0.03), Color(0.78, 0.62, 0.26))
				m.use(P.GRAIN)
		elif rtype == "kitchen" and type == "stove" and st["heat"] != "tiled_stove":
			m.use(P.METAL)
			var steel := Color(0.62, 0.64, 0.66)
			m.box(Vector3(mid, F * 1.62, 0.26), Vector3(w, 0.14, 0.52), steel)
			m.box(Vector3(mid, F * 2.02, 0.16), Vector3(w * 0.4, F * 0.68, 0.3), steel.darkened(0.1))
		elif type == "sofa" and st["seat"] == "wersalka" and st["wall_pat"] != P.PLAIN:
			InteriorProps.place(m, "doily", Vector3(mid, F * 1.0, 0.03), 0.0, rng, 0.2)
			m.at_add(Vector3(mid, F * 1.55, 0.0))
			InteriorProps.wall_item(m, "tapestry", rng, st)
			m.pop()
		elif type == "bed":
			m.at_add(Vector3(mid, F * 1.6, 0.0))
			InteriorProps.wall_item(m, "holy_frame" if info["style"] in ["village", "elderly", "prl"] else ("poster" if info["style"] == "student" else "picture"), rng, st)
			m.pop()
		elif type in ["basin"]:
			m.at_add(Vector3(mid, F * 1.38, 0.0))
			InteriorProps.wall_item(m, "mirror", rng, st)
			m.pop()
		if type in ["sofa", "bed", "basin", "stove", "counter", "sink"] or (f["size"] as Vector3).y > F * 1.2:
			taken.append(Vector2(span.x - 0.3, span.y + 0.3))
	var pool: Array = []
	match rtype:
		"living":
			pool = ["clock", "picture", "picture", "shelf_small", "calendar"]
			if info["style"] in ["village", "elderly"]:
				pool.append_array(["holy_frame", "plates_wall", "holy_frame"])
			if info["style"] == "student":
				pool.append_array(["poster", "poster", "poster"])
			if info["style"] == "prl":
				pool.append_array(["plates_wall", "tapestry"])
		"bedroom":
			pool = ["picture", "mirror", "shelf_small", "poster" if info["style"] in ["student", "nineties"] else "picture"]
		"kitchen":
			pool = ["clock", "kitchen_towel", "shelf_small", "calendar", "plates_wall"]
		"hall":
			pool = ["mirror", "calendar", "clock"]
		"bath":
			pool = ["mirror"]
		"stair":
			pool = ["calendar"]
		"office", "civic":
			pool = ["clock", "calendar", "picture"]
		"sales":
			pool = ["poster", "calendar", "clock"]
	var want := 2 if hi - lo > 6.0 else 1
	var done := 0
	for attempt in 14:
		if done >= want or pool.is_empty() or hi - lo < 2.4:
			break
		var at := rng.randf_range(lo + 0.9, hi - 0.9)
		var free := true
		for tk in taken:
			free = free and (at + 0.55 < tk.x or at - 0.55 > tk.y)
		if not free:
			continue
		taken.append(Vector2(at - 1.0, at + 1.0))
		var id: String = pool[rng.randi() % pool.size()]
		m.at_add(Vector3(at * sg, F * (1.5 if id != "clock" else 1.85), 0.0))
		InteriorProps.wall_item(m, id, rng, st)
		m.pop()
		done += 1
	if rtype == "bath" and hi - lo > 3.0:
		var at := lerpf(lo, hi, rng.randf_range(0.25, 0.75))
		var free := true
		for tk in taken:
			free = free and (at + 0.4 < tk.x or at - 0.4 > tk.y)
		if free:
			InteriorProps.place(m, "towel", Vector3(at * sg, F * 1.05, 0.06), 0.0, rng)


static func _patches(scene: InteriorScene, l: InteriorLayout, room: int, node: Node3D, geo: Array[GeometryInstance3D]) -> Array[MeshInstance3D]:
	var sun := InteriorMesh.new()
	var street := InteriorMesh.new()
	var hour := Atmosphere.hour
	var skew := clampf((hour - 12.0) / 6.0, -1.0, 1.0) * 1.7
	var depth := lerpf(2.1, 4.2, clampf(absf(hour - 12.0) / 7.0, 0.0, 1.0))
	var inner := l.inner_rect(room)
	var hw := InteriorLayout.WIN_W * 0.5
	for w in l.windows:
		if w["room"] != room:
			continue
		var side: int = w["side"]
		var frame := _side_frame(l.rooms[room]["rect"], side)
		var sg: float = frame["sign"]
		var at: float = w["at"]
		var horizontal := side == InteriorLayout.SIDE_N or side == InteriorLayout.SIDE_S
		var reach := inner.size.y if horizontal else inner.size.x
		for pass_i in 2:
			var mesh := sun if pass_i == 0 else street
			if pass_i == 1 and side != InteriorLayout.SIDE_S and side != InteriorLayout.SIDE_W:
				continue
			var sk := skew * sg if pass_i == 0 else -1.2
			var far := minf(depth if pass_i == 0 else 3.4, reach - 0.3)
			var lo := inner.position.x if horizontal else inner.position.y
			var hi := inner.end.x if horizontal else inner.end.y
			var u0 := at * sg - hw
			var u1 := at * sg + hw
			var f0 := clampf((u0 + sk) * sg, lo, hi) * sg
			var f1 := clampf((u1 + sk) * sg, lo, hi) * sg
			mesh.xf = frame["xf"]
			var y := 0.052 + 0.004 * float(pass_i)
			mesh.poly([Vector3(u0, y, 0.08), Vector3(u1, y, 0.08), Vector3(f1, y, far), Vector3(f0, y, far)], Vector3.UP, Color.WHITE, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var out: Array[MeshInstance3D] = []
	if not sun.is_empty():
		for pair: Array in [[sun, scene.patch_mat, "SunPatch"], [street, scene.street_mat, "StreetPatch"]]:
			var mesh: InteriorMesh = pair[0]
			if mesh.is_empty():
				continue
			var mi := _node(node, pair[2], mesh.commit(), pair[1], false)
			geo.append(mi)
			out.append(mi)
	return out


static func _ghost(scene: InteriorScene, l: InteriorLayout, i: int) -> MeshInstance3D:
	var rect: Rect2 = l.rooms[i]["rect"]
	var m := InteriorMesh.new()
	m.flat(Vector3(rect.get_center().x, -0.03, rect.get_center().y), rect.size.x - 0.04, rect.size.y - 0.04, Color(0.56, 0.56, 0.56))
	var hw := InteriorLayout.DOOR_W * 0.5
	for side in 4:
		var frame := _side_frame(rect, side)
		var sg: float = frame["sign"]
		m.xf = frame["xf"]
		var cursor: float = frame["lo"]
		var spans: Array[Vector2] = []
		for g in l.side_gaps(i, side):
			if g - hw > cursor:
				spans.append(Vector2(cursor, g - hw))
			cursor = g + hw
		if float(frame["hi"]) > cursor:
			spans.append(Vector2(cursor, frame["hi"]))
		for sp in spans:
			m.box(Vector3((sp.x + sp.y) * 0.5 * sg, 0.3, -0.15), Vector3(sp.y - sp.x, 0.6, 0.3), Color(0.8, 0.8, 0.8), Color(1.5, 1.5, 1.5))
	for f in l.furniture:
		if f["room"] != i or InteriorLayout.FLAT.has(f["type"]):
			continue
		var s: Vector3 = f["size"]
		var y := minf(s.y, 0.7)
		m.xf = Transform3D(Basis(Vector3.UP, f["yaw"]), Vector3((f["pos"] as Vector2).x, 0.0, (f["pos"] as Vector2).y))
		m.box(Vector3(0, y * 0.5, 0), Vector3(s.x, y, s.z), Color(0.7, 0.7, 0.7), Color(0.95, 0.95, 0.95))
	return _node(scene, "Ghost%d" % i, m.commit(), scene.ghost_dark, false)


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
		var wood: Color = l.style_of(d["a"])["wood"]
		var painted: bool = l.style_of(d["a"])["panel"] == 0.0 and l.hs % 3 == 0
		scene.doors.append(_leaf(scene, root, pos, int(d["axis"]), [int(d["a"]), int(d["b"])], n, TRIM.darkened(0.06) if painted else wood.lightened(0.08), false))
	for lk in l.locked:
		var lp: Vector2 = lk["pos"]
		lp.x += InteriorLayout.WALL_T * 0.5
		var ld := _leaf(scene, root, lp, 0, [int(lk["room"])], Vector2(-1, 0), Color(0.34, 0.16, 0.1), true)
		ld["locked"] = true
		scene.doors.append(ld)
	if not l.entrance.is_empty():
		var ep: Vector2 = l.entrance["pos"]
		ep.y -= InteriorLayout.WALL_T * 0.5
		var wood: Color = l.style_of(l.entrance["room"])["wood"]
		scene.doors.append(_leaf(scene, root, ep, 1, [int(l.entrance["room"])], Vector2(0, 1), wood.darkened(0.2), true))


static func _leaf(scene: InteriorScene, root: Node3D, pos: Vector2, axis: int, rooms: Array, normal: Vector2, col: Color, outer: bool) -> Dictionary:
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
	var m := InteriorMesh.new()
	m.use(P.GRAIN)
	m.box(Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, 0.1), col)
	for face: float in [-1.0, 1.0]:
		m.use(P.GRAIN)
		for s: float in [-0.21, 0.21]:
			m.soft(Vector3(w * (0.5 + s), h * 0.73, face * 0.055), Vector3(w * 0.32, h * 0.38, 0.03), col.lightened(0.1), 0.012)
			m.soft(Vector3(w * (0.5 + s), h * 0.24, face * 0.055), Vector3(w * 0.32, h * 0.34, 0.03), col.lightened(0.1), 0.012)
		m.use(P.METAL)
		m.box(Vector3(w - 0.22, h * 0.46, face * 0.08), Vector3(0.09, 0.22, 0.03), Color(0.74, 0.6, 0.28))
		m.box(Vector3(w - 0.3, h * 0.48, face * 0.12), Vector3(0.24, 0.05, 0.05), Color(0.82, 0.68, 0.32))
		if outer:
			m.box(Vector3(w * 0.5, h * 0.78, face * 0.075), Vector3(0.09, 0.09, 0.03), Color(0.82, 0.68, 0.32))
	var mi := MeshInstance3D.new()
	mi.name = "LeafMesh"
	mi.mesh = m.commit()
	mi.material_override = surface()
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
	return {"pivot": piv, "mesh": mi, "body": b, "pos": pos, "axis": axis, "rooms": rooms, "normal": normal, "open": 0.0, "side": 1.0, "base": base, "k": 1.0, "held": false, "outer": outer}


static func _fx(scene: InteriorScene, node: Node3D, l: InteriorLayout, fi: int, room: int) -> void:
	var f: Dictionary = l.furniture[fi]
	var type := "tv" if f["type"] == "tv" else ("radio" if f["type"] == "coffee" else "tap")
	var fr := l.front_of(f)
	var d := {"type": type, "furn": fi, "room": room, "on": false, "t": 0.0, "seed": float(fi) * 1.7, "light": null, "quad": null, "audio": null}
	var base := Vector3((f["pos"] as Vector2).x, 0.0, (f["pos"] as Vector2).y)
	var sz: Vector3 = f["size"]
	if type == "tv":
		var light := OmniLight3D.new()
		light.light_color = Color(0.45, 0.66, 1.0)
		light.omni_range = 7.0
		light.shadow_enabled = false
		light.light_energy = 0.0
		light.position = base + Vector3(fr.x, 0, fr.y) * 1.4 + Vector3(0, 1.4, 0)
		node.add_child(light)
		d["light"] = light
		var crt: bool = l.style_of(room)["tv"] == "crt"
		var sw := 0.86 if crt else sz.x * 0.78
		var sh := 0.64 if crt else 0.98
		var m := InteriorMesh.new()
		for k in 5:
			var tone := Color(0.5, 0.72, 0.95).lerp(Color(0.95, 0.75, 0.5), float(k % 3) / 2.0)
			m.box(Vector3(-sw * 0.4 + float(k) * sw * 0.2, 0, 0), Vector3(sw * 0.2, sh, 0.01), tone)
		var q := _node(node, "Screen", m.commit(), _flat_mat(Color.WHITE), false)
		var off := sz.z * 0.42 + 0.02 if crt else 0.02
		q.position = base + Vector3(fr.x, 0, fr.y) * off + Vector3(0, 1.1 if crt else 1.34, 0)
		if crt:
			q.position += Basis(Vector3.UP, f["yaw"]) * Vector3(-0.12, 0, 0)
		q.rotation.y = f["yaw"]
		q.visible = false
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
		if type == "radio":
			var m := InteriorMesh.new()
			m.at(base + Vector3(0, sz.y + 0.01, 0), f["yaw"])
			var rng := RandomNumberGenerator.new()
			rng.seed = l.hs + fi
			InteriorProps.place(m, "radio_set", Vector3(-sz.x * 0.3, 0, -sz.z * 0.18), 0.0, rng, 0.9)
			_node(node, "Radio", m.commit(), surface())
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
