extends SceneTree

const T_ACCEL := 90.0
const T_BRAKE := 15.0
const T_STEER := 8.0

var fails: Array[String] = []
var cars: Array[Vehicle] = []
var ids := PackedStringArray()
var top := PackedFloat32Array()
var t60 := PackedFloat32Array()
var v0 := PackedFloat32Array()
var bdist := PackedFloat32Array()
var bdone := PackedByteArray()
var bstart: Array[Vector3] = []
var tipped := PackedByteArray()
var bad := PackedByteArray()
var vsteer := PackedFloat32Array()
var t := 0.0
var phase := 0
var prewarm_ms := 0.0
var mesh_info: Dictionary = {}
var started := false


func _initialize() -> void:
	prewarm_ms = VehicleFactory.prewarm()
	ids = VehicleModels.ids()


func _process(_delta: float) -> bool:
	if started:
		return false
	started = true
	_static_checks()
	var dump := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			dump = a.substr(7)
	if dump != "":
		_dump(dump)
	_setup_drive()
	return false


func _fail(msg: String) -> void:
	fails.append(msg)
	print("FAIL ", msg)


func _combos(sp: Dictionary) -> Array:
	var out := []
	var livs: Array = [""]
	livs.append_array(sp["liv"])
	for lv in livs:
		for o in sp["opts"].size() + 1:
			if VehicleModels.compatible_variant(sp, lv, o) == o:
				out.append([lv, o])
	return out


func _static_checks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var count := 0
	var liveries := {}
	if ids.size() < 73:
		_fail("missing vehicle models")
	for id in ids:
		var sp := VehicleModels.spec(id)
		var first := RandomNumberGenerator.new()
		var second := RandomNumberGenerator.new()
		first.seed = 134
		second.seed = first.seed
		var a := VehicleFactory.make(id, first)
		var b := VehicleFactory.make(id, second)
		if a.variant != b.variant or a.body_color != b.body_color or a.paint2 != b.paint2 or a.wear != b.wear:
			_fail("unstable seeded appearance " + id)
		a.free()
		b.free()
		if sp["id"] != id or sp["W"] < 0.5 or sp["W"] > 3.1 or sp["L"] <= sp["W"] or sp["L"] > 13.0:
			_fail("invalid dimensions or fallback " + id)
		if sp["phys"]["vehicle_mass"] <= 0.0 or sp["phys"]["tire_mu"] <= 0.0 or sp["phys"]["peak_torque"] <= 0.0:
			_fail("invalid physics " + id)
		for lv: String in sp["liv"]:
			liveries[lv] = true
			if not VehicleModels.LIVERIES.has(lv):
				_fail("unknown livery " + lv)
			if id in VehicleBody.COACHWORK:
				_check_coachwork_livery(id, lv)
		var exp_wheels := 0
		for ax in sp["axles"]:
			exp_wheels += 1 if float(ax["x"]) == 0.0 else 2
		for combo in _combos(sp):
			var v := VehicleFactory.make(id, rng, combo[0], Color(0, 0, 0, 0), combo[1])
			root.add_child(v)
			var tag := "%s/%s/%d" % [id, combo[0], combo[1]]
			_check_mesh(v, sp, tag)
			var wheels := 0
			for p in v.parts.parts:
				if p["kind"] == CarParts.WHEEL:
					wheels += 1
			wheels += v.parts.extras.size()
			if wheels != exp_wheels:
				_fail("%s wheels %d expected %d" % [tag, wheels, exp_wheels])
			if v.lamp_heads().size() != sp["lamps"]["head"].size():
				_fail("%s heads %d expected %d" % [tag, v.lamp_heads().size(), sp["lamps"]["head"].size()])
			if v.lamp_tails().size() != sp["lamps"]["tail"].size():
				_fail("%s tails" % tag)
			v.free()
			count += 1
	for lv: String in VehicleModels.LIVERIES:
		if not liveries.has(lv):
			_fail("unused livery " + lv)
	print("static checks: %d samples, %d failures" % [count, fails.size()])


func _check_coachwork_livery(id: String, lv: String) -> void:
	var plain := VehicleBody.entry_meshes(id, "", 0)
	var marked := VehicleBody.entry_meshes(id, lv, 0)
	var tag := id + "/" + lv
	if plain["body"] == marked["body"] or plain["body"] != VehicleBody.mesh(id, "", 1) or marked["body"] != VehicleBody.mesh(id, lv, 1):
		_fail(tag + " coachwork cache")
	if plain["hinge"] != marked["hinge"] or plain["handle"] != marked["handle"]:
		_fail(tag + " changed door layout")
	if lv == "school" or lv.begins_with("taxi"):
		var body: ArrayMesh = marked["body"]
		var base: ArrayMesh = plain["body"]
		var vertices: PackedVector3Array = body.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var sign_top := 0.0
		for i in range(base.surface_get_array_len(0), vertices.size()):
			if absf(vertices[i].z) < 1.0:
				sign_top = maxf(sign_top, vertices[i].y)
		if sign_top < float(VehicleModels.spec(id)["roof"]) + 0.07:
			_fail(tag + " missing roof sign")
	if lv.begins_with("taxi") and plain["door"] == marked["door"]:
		_fail(tag + " missing door checkers")
	if lv not in ["police", "patrol"]:
		return
	var stripe := AABB()
	for part: String in ["body", "door"]:
		var mesh: ArrayMesh = marked[part]
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var count := 0
		for i in colors.size():
			if colors[i].b > 0.9 and is_equal_approx(colors[i].a, 0.6):
				stripe = stripe.expand(vertices[i])
				count += 1
		if count == 0:
			_fail(tag + " missing paint2 on " + part)
	if stripe.position.z > -1.5 or stripe.end.z < 1.5:
		_fail(tag + " missing bonnet or boot stripe")


func _check_mesh(v: Vehicle, sp: Dictionary, tag: String) -> void:
	var m := v._body.mesh as ArrayMesh
	if m == null or m.get_surface_count() == 0:
		_fail("%s empty mesh" % tag)
		return
	var arr := m.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for p in vs:
		lo = lo.min(p)
		hi = hi.max(p)
	var hw: float = float(sp["W"]) * 0.5 + 0.05
	var hl: float = float(sp["L"]) * 0.5 + 0.05
	if lo.x < -hw or hi.x > hw or lo.z < -hl or hi.z > hl:
		_fail("%s aabb xz out of bounds %s %s" % [tag, lo, hi])
	if hi.y > float(sp["roof"]) + 0.3 or lo.y < -0.01:
		_fail("%s aabb y %s %s roof %.2f" % [tag, lo.y, hi.y, sp["roof"]])
	var degenerate := 0
	var wrong := 0
	for i in range(0, vs.size(), 3):
		var a := vs[i]
		var b := vs[i + 1]
		var c := vs[i + 2]
		if (c - a).cross(b - a).length_squared() < 1e-10:
			degenerate += 1
			continue
		if ns[i].y > 0.5:
			var area2 := (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)
			if area2 <= 0.0:
				wrong += 1
	if degenerate > 0:
		_fail("%s degenerate triangles %d" % [tag, degenerate])
	if wrong > 0:
		_fail("%s upward triangles not front-facing %d" % [tag, wrong])
	mesh_info[tag] = vs.size() / 3


func _setup_drive() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in ids.size():
		var v := VehicleFactory.make(ids[i], rng, "", Color(0, 0, 0, 0), 0)
		root.add_child(v)
		v.collision_mask = 0
		if v.two_wheel:
			var rider_stub := Node.new()
			root.add_child(rider_stub)
			v.driver = rider_stub
		v.position = Vector3(float(i) * 30.0, 0.0, 0.0)
		cars.append(v)
		top.append(0.0)
		t60.append(-1.0)
		v0.append(0.0)
		bdist.append(-1.0)
		bdone.append(0)
		bstart.append(Vector3.ZERO)
		tipped.append(0)
		bad.append(0)
		vsteer.append(0.0)


func _physics_process(delta: float) -> bool:
	if cars.is_empty():
		return false
	t += delta
	if phase == 0:
		for i in cars.size():
			var c := cars[i]
			c.set_controls(1.0, 0.0, 0.0, false)
			var s := c.speed()
			if s > top[i]:
				top[i] = s
			if t60[i] < 0.0 and s >= 60.0 / 3.6:
				t60[i] = t
		if t >= T_ACCEL:
			phase = 1
			for i in cars.size():
				var c := cars[i]
				v0[i] = minf(top[i], 50.0 / 3.6) if top[i] > 70.0 / 3.6 else top[i]
				c.linear_velocity = c.forward() * v0[i]
				bstart[i] = c.global_position
				c.set_controls(0.0, 1.0, 0.0, false)
	elif phase == 1:
		for i in cars.size():
			var c := cars[i]
			if bdone[i] == 0:
				c.set_controls(0.0, 1.0, 0.0, false)
				if c.speed() < 0.4:
					bdone[i] = 1
					bdist[i] = c.global_position.distance_to(bstart[i])
			else:
				c.set_controls(0.0, 1.0, 0.0, true)
		if t >= T_ACCEL + T_BRAKE:
			phase = 2
			for i in cars.size():
				var c := cars[i]
				c.handbrake = false
				vsteer[i] = minf(15.0, top[i] * 0.6)
				c.linear_velocity = c.forward() * vsteer[i]
				c.angular_velocity = Vector3.ZERO
	elif phase == 2:
		var ts := t - T_ACCEL - T_BRAKE
		var st := 0.5 if ts < T_STEER * 0.5 else -0.5
		for i in cars.size():
			var c := cars[i]
			c.set_controls(0.3, 0.0, st, false)
			var p := c.global_position
			if is_nan(p.x) or is_nan(p.y) or is_nan(p.z) or is_nan(c.linear_velocity.x):
				bad[i] = 1
			if c.roll.tipped:
				tipped[i] = 1
		if t >= T_ACCEL + T_BRAKE + T_STEER:
			_finish()
			return true
	return false


func _finish() -> void:
	print("")
	print("%-12s %7s %7s %7s %8s %8s %6s %s" % ["model", "vmax", "top", "0-60", "v0", "brake_m", "steer", "result"])
	var all_ok := fails.is_empty()
	for i in cars.size():
		var sp := VehicleModels.spec(ids[i])
		var vm: float = sp["vmax_kmh"]
		var tk := top[i] * 3.6
		var tol := 0.2 if sp["cat"] == "bike" else 0.15
		var ok := absf(tk - vm) <= vm * tol
		var why := ""
		if not ok:
			why += " top"
		if bad[i] == 1:
			ok = false
			why += " nan"
		if tipped[i] == 1:
			ok = false
			why += " tipped"
		if bdone[i] == 0:
			ok = false
			why += " nobrake"
		if not ok:
			all_ok = false
		print("%-12s %7.1f %7.1f %7s %8.1f %8.1f %6s %s%s" % [ids[i], vm, tk, ("%.1f" % t60[i]) if t60[i] > 0.0 else "-", v0[i] * 3.6,
			bdist[i], "ok" if (bad[i] == 0 and tipped[i] == 0) else "bad", "PASS" if ok else "FAIL", why])
	print("prewarm ms: %.1f" % prewarm_ms)
	print("static failures: %d" % fails.size())
	print("OVERALL: ", "PASS" if all_ok else "FAIL")
	quit(0 if all_ok else 1)


func _decode(c: Color, v: Vehicle) -> Color:
	if c.a > 0.95:
		return Color(c.r, c.g, c.b)
	if c.a > 0.75:
		return Color(c.r, c.g, c.b)
	if c.a > 0.5:
		var base := v.paint2 if c.b > 0.5 else v.body_color
		var k := c.r * 2.0
		var col := Color(base.r * k, base.g * k, base.b * k)
		return col.lerp(Color(1, 1, 1), c.g)
	if c.g > 0.95:
		return Color(0.17, 0.26, 0.32)
	return Color(c.r, c.g, c.b)


func _flat(out: Array, tr: Transform3D, m: Mesh, col: Color, v: Vehicle, decode: bool, vcol := false) -> void:
	if m == null:
		return
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var n := idx.size() if idx.size() > 0 else vs.size()
		for i in range(0, n, 3):
			var row := []
			var k0 := idx[i] if idx.size() > 0 else i
			for j in 3:
				var corner := 3 - j if j > 0 and tr.basis.determinant() < 0.0 else j
				var k := idx[i + corner] if idx.size() > 0 else i + corner
				var p := tr * vs[k]
				row.append(snappedf(p.x, 0.001))
				row.append(snappedf(p.y, 0.001))
				row.append(snappedf(p.z, 0.001))
			var c := col
			if decode and cs.size() > 0:
				c = _decode(cs[k0], v)
			elif vcol and cs.size() > 0:
				c = cs[k0]
			row.append(snappedf(clampf(c.r, 0.0, 1.0), 0.01))
			row.append(snappedf(clampf(c.g, 0.0, 1.0), 0.01))
			row.append(snappedf(clampf(c.b, 0.0, 1.0), 0.01))
			out.append(row)


func _dump_entry(v: Vehicle, label: String, cat: String) -> Dictionary:
	var tris := []
	_flat(tris, Transform3D.IDENTITY, v._body.mesh, Color.WHITE, v, true)
	var nodes: Array = []
	for ch in v._tilt.get_children():
		if ch is MeshInstance3D:
			nodes.append([ch, (ch as Node3D).transform])
		elif ch is Node3D:
			for sub in ch.get_children():
				if sub is MeshInstance3D:
					nodes.append([sub, (ch as Node3D).transform * (sub as Node3D).transform])
	for e in nodes:
		var mi := e[0] as MeshInstance3D
		if mi == v._body:
			continue
		if mi.name in ["DriverDoor", "PassengerDoor"]:
			_flat(tris, e[1], mi.mesh, Color.WHITE, v, true)
			continue
		var col := Color(0.1, 0.1, 0.1)
		var mat := mi.material_override
		if mat is StandardMaterial3D:
			col = (mat as StandardMaterial3D).albedo_color
		elif v.lamp_heads().has(mi):
			col = Color(0.9, 0.86, 0.72)
		elif v.lamp_tails().has(mi):
			col = Color(0.65, 0.04, 0.03)
		var vc := mat is StandardMaterial3D and (mat as StandardMaterial3D).vertex_color_use_as_albedo
		_flat(tris, e[1], mi.mesh, col, v, false, vc)
	return {"label": label, "cat": cat, "L": v.length, "W": v.width, "tris": tris}


func _dump(path: String) -> void:
	var entries := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for id in ids:
		var sp := VehicleModels.spec(id)
		var combos := [["", 0]]
		for lv in sp["liv"]:
			combos.append([lv, 0])
		for o in range(1, sp["opts"].size() + 1):
			combos.append(["", o])
		for combo in combos:
			var v := VehicleFactory.make(id, rng, combo[0], Color(0, 0, 0, 0), combo[1])
			root.add_child(v)
			var label := id
			if combo[0] != "":
				label += "/" + String(combo[0])
			if combo[1] > 0:
				label += "/" + String(sp["opts"][combo[1] - 1]["name"])
			entries.append(_dump_entry(v, label, sp["cat"]))
			v.free()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(entries))
	f.close()
	print("dump written: %s (%d entries)" % [path, entries.size()])
