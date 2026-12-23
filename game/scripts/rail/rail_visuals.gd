class_name RailVisuals
extends Node3D

const TRACK_CHUNK := 96.0
const MAST_STRAIGHT := 48.0
const MAST_CURVE := 24.0
const LOOP_MAST := 20.0
const ARM_UP := 1.3
const SIGN_Y := 3.08
const REAR_PATH := 22.0
const PROP_SCALE := 1.5


class BrokenArm extends RigidBody3D:
	func _physics_process(_delta: float) -> void:
		var pos := global_position
		if pos.y < WorldChunk.ground_height(pos.x, pos.z):
			queue_free()


class Barrier extends StaticBody3D:
	const BREAK_SPEED := 1.5
	var broken := false
	var _lift := INF
	var _base := Basis.IDENTITY

	func _init() -> void:
		collision_layer = 0
		collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.18, 0.32, 4.38)
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position.z = 2.19
		add_child(col)

	func pose(base: Basis, lift: float) -> void:
		if lift != _lift or base != _base:
			_lift = lift
			_base = base
			transform.basis = base * Basis(Vector3.RIGHT, -lift)
		var layer := 1 if not broken and lift < 0.18 else 0
		if collision_layer != layer:
			collision_layer = layer

	func strike(speed: float, velocity: Vector3, pushed := false) -> bool:
		if broken or collision_layer == 0 or (speed < BREAK_SPEED and not pushed):
			return false
		broken = true
		collision_layer = 0
		_snap.call_deferred(velocity)
		return true

	func _snap(velocity: Vector3) -> void:
		hide()
		var piece := BrokenArm.new()
		piece.mass = 12.0
		piece.collision_layer = 0
		piece.collision_mask = 1
		piece.continuous_cd = true
		var col := CollisionShape3D.new()
		col.shape = (get_child(0) as CollisionShape3D).shape
		piece.add_child(col)
		var mesh := MeshInstance3D.new()
		mesh.mesh = (get_child(1) as MeshInstance3D).mesh
		mesh.position.z = -2.19
		piece.add_child(mesh)
		get_parent().add_child(piece)
		piece.global_transform = global_transform.translated_local(Vector3(0, 0, 2.19))
		piece.linear_velocity = velocity.limit_length(22.0) * 0.55 + Vector3.UP * 3.5
		piece.angular_velocity = Vector3(1, 3, 1)
		get_tree().create_timer(8.0).timeout.connect(piece.queue_free)
		get_tree().create_timer(45.0).timeout.connect(_restore)

	func _restore() -> void:
		broken = false
		show()


var net: RailNetwork
var line: RailLine
var crossing_nodes: Array[Dictionary] = []
var signal_nodes: Array[Dictionary] = []
var lights: Array[OmniLight3D] = []
var boards: Array[Dictionary] = []
var machines: Array[Dictionary] = []
var _blink := 0.0
var _lights_on := false
var busy := false


static func frame(origin: Vector3, z: Vector3) -> Transform3D:
	var zf := z.normalized()
	var x := Vector3.UP.cross(zf).normalized()
	return Transform3D(Basis(x, Vector3.UP, zf), origin)


func build(n: RailNetwork) -> void:
	net = n
	line = n.line
	_build_track()
	_build_buffers()
	for i in net.stations.size():
		_build_station(i)
	_build_crossings()
	_build_signals()
	_build_catenary()


func _add_mesh(mesh: Mesh, xf: Transform3D, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.transform = xf
	(parent if parent != null else self).add_child(mi)
	return mi


func _add_box_body(center: Vector3, size: Vector3, basis: Basis) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.transform = Transform3D(basis, center)
	add_child(body)
	return body


func _exit_tree() -> void:
	if net != null:
		net.slabs.clear()


func _track_points(a: float, b: float, lane: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var count := maxi(2, ceili((b - a) / 2.0) + 1)
	for i in count:
		var s := lerpf(a, b, float(i) / float(count - 1))
		pts.append(line.lane_pos(s, lane))
	return pts


func _build_track() -> void:
	var s := 0.0
	while s < line.length - 0.01:
		var e := minf(s + TRACK_CHUNK, line.length)
		_add_mesh(RailMeshes.track_segment(_track_points(s, e, 0)), Transform3D.IDENTITY)
		s = e
	if line.has_loop:
		s = line.loop_s0
		while s < line.loop_s1 - 0.01:
			var e := minf(s + TRACK_CHUNK, line.loop_s1)
			_add_mesh(RailMeshes.track_segment(_track_points(s, e, 1)), Transform3D.IDENTITY)
			s = e


func _build_buffers() -> void:
	var mesh := RailMeshes.buffer_stop()
	var t0 := line.flat_tangent(0.0)
	_add_mesh(mesh, frame(line.pos(0.0), -t0))
	var t1 := line.flat_tangent(line.length)
	_add_mesh(mesh, frame(line.pos(line.length), t1))


func _platform_frame(pf: Dictionary, mid: float) -> Transform3D:
	var o: Vector2 = pf["o"]
	var t: Vector2 = pf["t"]
	var mirror: bool = pf["mirror"]
	var l_edge: float = pf["l1"] if mirror else pf["l0"]
	var base: Vector2 = (pf["origin"] as Vector2) + t * mid + o * l_edge
	var z2 := t * float(pf["ramp_end"])
	if mirror:
		z2 = t * float(pf["ramp_end"])
	return frame(Vector3(base.x, float(pf["y"]), base.y), Vector3(z2.x, 0.0, z2.y))


func _build_station(i: int) -> void:
	var st := net.stations[i]
	var len: float = st["length"]
	var s_mid: float = st["s"]
	var island: bool = st["island"]
	var wide := (float(st["width"]) * 0.5) if island else float(st["width"])
	var platform_mesh := RailMeshes.platform(len, wide, RailNetwork.RAMP)
	for pf: Dictionary in st["platforms"]:
		var xf := _platform_frame(pf, len * 0.5)
		_add_mesh(platform_mesh, xf)
		var o: Vector2 = pf["o"]
		var t: Vector2 = pf["t"]
		var mid_l := (float(pf["l0"]) + float(pf["l1"])) * 0.5
		var c2: Vector2 = (pf["origin"] as Vector2) + t * (len * 0.5) + o * mid_l
		var top := float(pf["y"]) + RailNetwork.FLOOR
		var along := Vector3(t.x, 0.0, t.y)
		net.slabs.append(_add_box_body(Vector3(c2.x, top - 0.12 - 0.5, c2.y), Vector3(float(pf["l1"]) - float(pf["l0"]), 1.0, len), Basis.looking_at(along, Vector3.UP)))
	var pf0: Dictionary = (st["platforms"] as Array)[0]
	var o0: Vector2 = pf0["o"]
	var t0: Vector2 = pf0["t"]
	var top_y := float(pf0["y"]) + RailNetwork.FLOOR
	var out3 := Vector3(o0.x, 0.0, o0.y)
	var base_s := Vector2(line.pos(s_mid).x, line.pos(s_mid).z)
	var sign_l := float(pf0["l0"]) + 2.4
	var sign_p := base_s + o0 * sign_l + t0 * (0.0 if island else -len * 0.28)
	var sign_xf := frame(Vector3(sign_p.x, top_y, sign_p.y), out3)
	var sign_node := Node3D.new()
	sign_node.transform = sign_xf
	add_child(sign_node)
	_add_mesh(RailMeshes.station_sign(), Transform3D.IDENTITY, sign_node)
	for sx: float in [-2.11, 0.0, 2.11]:
		var sh := Vector3(0.3, 3.0, 0.3) if sx != 0.0 else Vector3(5.5, 1.1, 0.3)
		var sy := 1.5 if sx != 0.0 else SIGN_Y
		_add_box_body(sign_xf * Vector3(sx, sy, 0.1), sh, sign_xf.basis)
	var caption: String = st["name"]
	for face in [1.0, -1.0]:
		var label := Label3D.new()
		label.text = caption
		label.font_size = 64
		var font := ThemeDB.fallback_font
		label.font = font
		var size := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 64)
		label.pixel_size = minf(4.9 / maxf(size.x, 1.0), 0.8 / maxf(size.y, 1.0))
		label.outline_size = 0
		label.modulate = Color("#12304a")
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.shaded = false
		label.double_sided = false
		label.position = Vector3(0.0, SIGN_Y, 0.085 * face)
		if face < 0.0:
			label.rotation = Vector3(0.0, PI, 0.0)
		sign_node.add_child(label)
	if not island:
		var sp := base_s + o0 * (float(pf0["l0"]) + 2.7) + t0 * (len * 0.2)
		_add_mesh(RailMeshes.station_shelter(), frame(Vector3(sp.x, top_y, sp.y), out3))
		var sh_basis := Basis(Vector3.UP.cross(out3).normalized(), Vector3.UP, out3)
		var sh_at := Vector3(sp.x, top_y, sp.y)
		_add_box_body(sh_at + Vector3.UP * 1.7 + out3 * 1.06, Vector3(6.32, 3.4, 0.2), sh_basis)
		for sx: float in [-3.1, 3.1]:
			_add_box_body(sh_at + sh_basis * Vector3(sx, 1.7, 0.55), Vector3(0.12, 3.4, 1.1), sh_basis)
		_add_box_body(sh_at + sh_basis * Vector3(0.0, 3.96, -0.12), Vector3(6.83, 0.15, 3.06), sh_basis * Basis(Vector3.RIGHT, 0.107))
		_add_box_body(Vector3(sp.x, top_y + 0.6, sp.y) + out3 * 0.3, Vector3(4.7, 1.2, 0.8), sh_basis)
	if bool(st.get("building", false)):
		var bp := base_s + o0 * (float(pf0["l1"]) + 4.2) - t0 * 4.0
		var bpos := Vector3(bp.x, top_y - 0.12, bp.y)
		var bf := frame(bpos, out3)
		_add_mesh(RailMeshes.station_building(), bf)
		var plinth := TrainMeshes.Builder.new()
		plinth.box(Vector3(0, -0.6, 0), Vector3(14.0, 1.3, 7.2), RailMeshes.CONCRETE.darkened(0.18))
		_add_mesh(plinth.finish(PropMeshes.material(PropMeshes.BENCH)), bf)
		_add_box_body(bpos + Vector3.UP * 2.4, Vector3(13.8, 5.0, 7.0), bf.basis)
	for pf: Dictionary in st["platforms"]:
		if bool(pf["mirror"]):
			continue
		for k in 2:
			var o: Vector2 = pf["o"]
			var t: Vector2 = pf["t"]
			var p: Vector2 = (pf["origin"] as Vector2) + t * (len * (0.15 + 0.7 * k)) + o * (float(pf["l0"]) + (2.4 if not island else 2.4))
			var light := OmniLight3D.new()
			light.position = Vector3(p.x, float(pf["y"]) + RailNetwork.FLOOR + 3.6, p.y)
			light.omni_range = 16.0
			light.light_energy = 0.0
			light.light_color = Color(1.0, 0.86, 0.6)
			light.shadow_enabled = false
			light.visible = false
			add_child(light)
			lights.append(light)
	for pf: Dictionary in st["platforms"]:
		if bool(pf["rear"]):
			_build_rear(pf, bool(st.get("building", false)))
	_build_board(i, pf0, base_s, top_y, island, len)
	_build_machine(i, pf0, base_s, top_y, island, len)


func _gy(p: Vector2) -> float:
	return Terrain.height(p.x, p.y) if Terrain.loaded() else 0.0


func _prop(kind: int, pos: Vector3, back: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = PropMeshes.mesh(kind)
	mi.material_override = PropMeshes.material(kind)
	var fr := frame(pos, back)
	mi.transform = Transform3D(fr.basis.scaled(Vector3.ONE * PROP_SCALE), pos)
	add_child(mi)
	return mi


func _build_rear(pf: Dictionary, full: bool) -> void:
	var o: Vector2 = pf["o"]
	var t: Vector2 = pf["t"]
	var out3 := Vector3(o.x, 0.0, o.y)
	var across := Vector3.UP.cross(out3).normalized()
	var o2 := Vector2(across.x, across.z)
	var base: Vector2 = (pf["origin"] as Vector2) + t * float(pf["rear_a"]) + o * float(pf["l1"])
	var ramp_xf := frame(Vector3(base.x, float(pf["y"]), base.y), out3)
	_add_mesh(RailMeshes.rear_ramp(RailNetwork.REAR_HALF * 2.0, RailNetwork.REAR_RAMP, float(pf["foot"])), ramp_xf)
	var d0 := RailNetwork.REAR_RAMP - 0.4
	var d1 := RailNetwork.REAR_RAMP + (REAR_PATH if full else 6.0)
	var b := TrainMeshes.Builder.new()
	var basis := Basis(across, Vector3.UP, out3)
	var d := d0
	while d < d1:
		var step := minf(4.0, d1 - d)
		var c := base + o * (d + step * 0.5)
		b.box(Vector3(c.x, _gy(c) + 0.02, c.y), Vector3(RailNetwork.REAR_HALF * 2.0, 0.1, step + 0.05), RailMeshes.CONCRETE, basis)
		d += step
	if full:
		var pc := base + o * (d1 + 3.0)
		b.box(Vector3(pc.x, _gy(pc) + 0.02, pc.y), Vector3(10.0, 0.1, 8.0), RailMeshes.CONCRETE.darkened(0.06), basis)
		var hedge := Color("#2f5a2a")
		for sgn: float in [-1.0, 1.0]:
			var hc := base + o * (RailNetwork.REAR_RAMP + 8.0) + o2 * (sgn * 4.6)
			var hs := Vector3(0.8, 1.0, 14.0)
			var hp := Vector3(hc.x, _gy(hc) + 0.5, hc.y)
			b.box(hp, hs, hedge, basis)
			_add_box_body(hp, hs, basis)
	_add_mesh(b.finish(PropMeshes.material(PropMeshes.BENCH)), Transform3D.IDENTITY)
	if not full:
		return
	var spots: Array[Array] = [
		[RailNetwork.REAR_RAMP + 4.0, 2.7, "lamp"], [RailNetwork.REAR_RAMP + 14.0, 2.7, "lamp"],
		[RailNetwork.REAR_RAMP + 8.0, 2.8, "bench"], [RailNetwork.REAR_RAMP + 9.8, 2.8, "bin"],
		[d1 + 3.0, 4.3, "lamp"], [d1 + 1.0, 3.6, "bench"], [d1 + 5.0, 3.6, "bench"], [d1 + 6.6, 4.3, "bin"],
	]
	for sgn: float in [-1.0, 1.0]:
		for sp: Array in spots:
			var c := base + o * float(sp[0]) + o2 * (sgn * float(sp[1]))
			var pos := Vector3(c.x, _gy(c), c.y)
			var back := across * sgn
			match String(sp[2]):
				"lamp":
					_prop(PropMeshes.PARK_LAMP, pos, back)
					_prop(PropMeshes.PARK_HEAD, pos, back)
					_add_box_body(pos + Vector3.UP * 2.5, Vector3(0.3, 5.0, 0.3), basis)
					var light := OmniLight3D.new()
					light.position = pos + Vector3.UP * 5.6
					light.omni_range = 14.0
					light.light_energy = 0.0
					light.light_color = Color(1.0, 0.86, 0.6)
					light.shadow_enabled = false
					light.visible = false
					add_child(light)
					lights.append(light)
				"bench":
					_prop(PropMeshes.BENCH, pos, back)
					_add_box_body(pos + Vector3.UP * 0.7, Vector3(0.9, 1.4, 2.5), basis)
				"bin":
					_prop(PropMeshes.BIN, pos, back)
					_add_box_body(pos + Vector3.UP * 0.8, Vector3(0.9, 1.6, 0.9), basis)


func _build_board(i: int, pf0: Dictionary, base_s: Vector2, top_y: float, island: bool, len: float) -> void:
	var o0: Vector2 = pf0["o"]
	var t0: Vector2 = pf0["t"]
	var out3 := Vector3(o0.x, 0.0, o0.y)
	var p := base_s + o0 * (float(pf0["l0"]) + 2.4) + t0 * (len * (0.3 if island else 0.4))
	var node := Node3D.new()
	node.transform = frame(Vector3(p.x, top_y, p.y), out3)
	add_child(node)
	var b := TrainMeshes.Builder.new()
	b.box(Vector3(0.0, 1.1, 0.0), Vector3(0.12, 2.2, 0.12), Color("#3a4350"))
	b.box(Vector3(0.0, 2.55, 0.0), Vector3(3.3, 1.5, 0.14), Color("#10151c"))
	b.box(Vector3(0.0, 3.34, 0.0), Vector3(3.3, 0.08, 0.2), Color("#c9922e"))
	_add_mesh(b.finish(PropMeshes.material(PropMeshes.BENCH)), Transform3D.IDENTITY, node)
	var labels: Array[Label3D] = []
	for face in [1.0, -1.0]:
		var label := Label3D.new()
		label.font = ThemeDB.fallback_font
		label.font_size = 40
		label.pixel_size = 0.0049
		label.outline_size = 0
		label.modulate = Color("#ffcf6b")
		label.shaded = false
		label.double_sided = false
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.width = 3000.0
		label.position = Vector3(-1.5 if face > 0.0 else 1.5, 2.55, 0.085 * face)
		if face < 0.0:
			label.rotation = Vector3(0.0, PI, 0.0)
		node.add_child(label)
		labels.append(label)
	_add_box_body(Vector3(p.x, top_y + 1.1, p.y), Vector3(0.3, 2.2, 0.3), Basis.IDENTITY)
	_add_box_body(Vector3(p.x, top_y + 1.65, p.y), Vector3(3.3, 3.3, 0.3), node.transform.basis)
	boards.append({"station": i, "labels": labels, "pos": Vector3(p.x, top_y, p.y)})


func _build_machine(i: int, pf0: Dictionary, base_s: Vector2, top_y: float, island: bool, len: float) -> void:
	var o0: Vector2 = pf0["o"]
	var t0: Vector2 = pf0["t"]
	var out3 := Vector3(o0.x, 0.0, o0.y)
	var l := (float(pf0["l0"]) + float(pf0["l1"])) * 0.5 if island else float(pf0["l1"]) - 0.7
	var p := base_s + o0 * l + t0 * (len * (-0.3 if island else -0.12))
	var xf := frame(Vector3(p.x, top_y, p.y), -out3)
	var b := TrainMeshes.Builder.new()
	b.box(Vector3(0.0, 0.8, 0.0), Vector3(0.74, 1.6, 0.46), Color("#2d5f8a"))
	b.box(Vector3(0.0, 1.62, 0.0), Vector3(0.8, 0.1, 0.52), Color("#1d3d58"))
	b.box(Vector3(0.0, 1.15, 0.24), Vector3(0.5, 0.3, 0.02), Color("#a8dcff"))
	b.box(Vector3(0.0, 0.7, 0.24), Vector3(0.42, 0.16, 0.02), Color("#e9c24a"))
	_add_mesh(b.finish(PropMeshes.material(PropMeshes.BENCH)), xf)
	_add_box_body(Vector3(p.x, top_y + 0.8, p.y), Vector3(0.8, 1.6, 0.8), xf.basis)
	machines.append({"station": i, "pos": Vector3(p.x, top_y, p.y)})


func set_board(i: int, text: String) -> void:
	for bd: Dictionary in boards:
		if int(bd["station"]) == i:
			for l: Label3D in bd["labels"]:
				if l.text != text:
					l.text = text


func _build_crossings() -> void:
	var deck := RailMeshes.level_crossing()
	var arm_mesh := RailMeshes.barrier_arm()
	for c: Dictionary in net.crossings:
		var p: Vector3 = c["pos"]
		var xf := frame(p, c["tangent"])
		_add_mesh(deck, xf)
		for sgn in [1.0, -1.0]:
			_add_box_body(xf * Vector3(3.17 * sgn, 2.3, -4.74 * sgn), Vector3(0.4, 4.6, 0.4), xf.basis)
			_add_box_body(xf * (RailMeshes.BARRIER_PIVOT * Vector3(sgn, 1.0, sgn) + Vector3(0, -0.6, 0)), Vector3(0.7, 1.2, 0.7), xf.basis)
		var arms: Array[Node3D] = []
		var bases: Array[Basis] = []
		for sgn in [1.0, -1.0]:
			var pivot := Barrier.new()
			var local := RailMeshes.BARRIER_PIVOT * Vector3(sgn, 1.0, sgn)
			var base := xf.basis * Basis(Vector3.UP, 0.0 if sgn > 0.0 else PI)
			pivot.transform = Transform3D(base * Basis(Vector3.RIGHT, -ARM_UP), xf * local)
			add_child(pivot)
			_add_mesh(arm_mesh, Transform3D.IDENTITY, pivot)
			arms.append(pivot)
			bases.append(base)
		var lamp_nodes: Array[MeshInstance3D] = []
		for k in 2:
			lamp_nodes.append(_add_mesh(RailMeshes.crossing_light(k), xf))
			lamp_nodes[k].visible = false
		var bell := AudioStreamPlayer3D.new()
		bell.stream = TrainAudio.bell()
		bell.volume_db = -6.0
		bell.max_distance = 90.0
		bell.unit_size = 14.0
		bell.position = p + Vector3.UP * 3.0
		add_child(bell)
		crossing_nodes.append({"c": c, "arms": arms, "bases": bases, "lamps": lamp_nodes, "bell": bell})


func _build_signals() -> void:
	var body := RailMeshes.railway_signal(3)
	var lamp_colors := [Color("#35e06a"), Color("#ffc02e"), Color("#ff3b2d")]
	for sg: Dictionary in net.signals:
		var s: float = sg["s"]
		var dir: float = sg["dir"]
		var lane: int = sg["lane"]
		var pos := line.lane_pos(s, lane)
		var t := line.flat_tangent(s) * dir
		var right := t.cross(Vector3.UP)
		var xf := frame(pos + right * 3.1 - Vector3.UP * 0.0, t)
		var root := Node3D.new()
		root.transform = xf
		add_child(root)
		_add_mesh(body, Transform3D.IDENTITY, root)
		_add_box_body(pos + right * 3.1 + Vector3.UP * 2.8, Vector3(0.7, 5.6, 0.7), xf.basis)
		var lamps: Array[MeshInstance3D] = []
		for i in 3:
			lamps.append(_add_mesh(RailMeshes.signal_lamp(i, lamp_colors[i]), Transform3D.IDENTITY, root))
			lamps[i].visible = false
		signal_nodes.append({"sig": sg, "lamps": lamps})


func _build_catenary() -> void:
	var mast_main := RailMeshes.catenary_mast(1)
	var mast_loop := RailMeshes.catenary_mast(-1)
	var s := 6.0
	var main_nodes: Array[float] = []
	while s < line.length - 4.0:
		main_nodes.append(s)
		var curve := line.limit_at(s) < line.speed_cap - 0.5
		s += MAST_CURVE if curve else MAST_STRAIGHT
	main_nodes.append(line.length - 4.0)
	for i in main_nodes.size():
		var ms := main_nodes[i]
		var mxf := frame(line.pos(ms), line.flat_tangent(ms))
		_add_mesh(mast_main, mxf)
		_add_box_body(mxf * Vector3(3.36, 4.0, 0.0), Vector3(0.7, 8.0, 0.7), mxf.basis)
		if i > 0:
			_add_mesh(RailMeshes.catenary_wire(line.pos(main_nodes[i - 1]), line.pos(ms)), Transform3D.IDENTITY)
	if line.has_loop:
		var a := line.loop_s0 + 8.0
		var b := line.loop_s1 - 8.0
		var count := maxi(2, ceili((b - a) / LOOP_MAST) + 1)
		var last := Vector3.INF
		for i in count:
			var ls := lerpf(a, b, float(i) / float(count - 1))
			var p := line.lane_pos(ls, 1)
			var lxf := frame(p, line.flat_tangent(ls))
			_add_mesh(mast_loop, lxf)
			_add_box_body(lxf * Vector3(-3.36, 4.0, 0.0), Vector3(0.7, 8.0, 0.7), lxf.basis)
			if last != Vector3.INF:
				_add_mesh(RailMeshes.catenary_wire(last, p), Transform3D.IDENTITY)
			last = p


func update_state(delta: float, lights_on: bool) -> void:
	_blink += delta
	var blink_a := fmod(_blink, 0.8) < 0.4
	busy = false
	for cn: Dictionary in crossing_nodes:
		var c: Dictionary = cn["c"]
		var state: int = c["state"]
		var arm := float(c["arm"])
		busy = busy or (arm > 0.0 and arm < 1.0)
		var arms: Array[Node3D] = cn["arms"]
		var bases: Array[Basis] = cn["bases"]
		for k in arms.size():
			var lift := ARM_UP * (1.0 - smoothstep(0.0, 1.0, arm))
			(arms[k] as Barrier).pose(bases[k], lift)
		var lamps: Array[MeshInstance3D] = cn["lamps"]
		var on := state != RailNetwork.OPEN
		lamps[0].visible = on and blink_a
		lamps[1].visible = on and not blink_a
		var bell: AudioStreamPlayer3D = cn["bell"]
		if on and not bell.playing:
			bell.play()
		elif not on and bell.playing:
			bell.stop()
	for sn: Dictionary in signal_nodes:
		var sg: Dictionary = sn["sig"]
		var lamps: Array[MeshInstance3D] = sn["lamps"]
		var aspect := int(sg["state"])
		lamps[0].visible = aspect == 0
		lamps[1].visible = aspect == 1
		lamps[2].visible = aspect == 2
	if lights_on != _lights_on:
		_lights_on = lights_on
		for l in lights:
			l.visible = lights_on
			l.light_energy = 1.6 if lights_on else 0.0
