class_name CarParts
extends Node3D

enum { WHEEL, MIRROR, BUMPER, HEAD, TAIL }

const CYCLE_WHEEL_DV := 18.0
const PART_HP := {WHEEL: 11.0, MIRROR: 3.0, BUMPER: 6.0, HEAD: 4.0, TAIL: 4.0}
const REACH := 1.6
const SUSP_UP := 0.1
const SUSP_DOWN := 0.14
const SUSP_K := 260.0
const SUSP_C := 19.0
const STEER_SHOWN := 0.56
const BENT_SHOWN := 0.14

static var _cycle_material: StandardMaterial3D
static var _rubber: StandardMaterial3D
static var _alloy: StandardMaterial3D
static var _trim: StandardMaterial3D
static var _chrome: StandardMaterial3D
static var _glass: StandardMaterial3D
static var _red_glass: StandardMaterial3D
static var _shard_mesh: BoxMesh
static var _cache: Dictionary = {}

var vehicle: Vehicle
var parts: Array = []
var missing_wheels := PackedInt32Array([0, 0, 0, 0])
var heads_left := 2
var bend := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _paint: StandardMaterial3D
var _sparks: Array = []
var _scrape: AudioStreamPlayer3D
static var _scrape_wav: AudioStreamWAV
var extras: Array = []
var _bars: MeshInstance3D
var _arms: Array[MeshInstance3D] = []
var _spin := Vector2.ZERO
var _pedals: Array[MeshInstance3D] = []
var bar_bend := 0.0
var _steer := 0.0
var travel := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _travel_v := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


static func plain_wheels() -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	for key: String in _cache:
		if key.begins_with("wheel_"):
			out.append(_cache[key] as ArrayMesh)
	return out


func setup(v: Vehicle) -> void:
	vehicle = v
	_shared()
	var sp := VehicleModels.spec(v.model)
	var pk := "paint_" + v.body_color.to_html()
	if not _cache.has(pk):
		var pm := StandardMaterial3D.new()
		pm.albedo_color = v.body_color
		pm.roughness = 0.45
		_cache[pk] = pm
	_paint = _cache[pk]
	var hpk := v.part_hp_k
	if v.two_wheel:
		var ride: Dictionary = sp["ride"]
		var bars: Array = ride["bars"]
		var k: float = sp["visual_scale"]
		if _cycle_material == null:
			_cycle_material = StandardMaterial3D.new()
			_cycle_material.vertex_color_use_as_albedo = true
		var key := "bars_" + v.model
		if not _cache.has(key):
			_cache[key] = TwoWheelMesh.new().bars(float(bars[2]) / k, k)
		_bars = _mesh(_cache[key], _cycle_material, Vector3(0, bars[0], bars[1]))
		if ride.has("crank"):
			var pedal := BoxMesh.new()
			pedal.size = Vector3(0.094, 0.025, 0.081) * k
			var arm := BoxMesh.new()
			arm.size = Vector3(0.018 * k, 0.024 * k, ride["crank"])
			for i in 2:
				_arms.append(_mesh(arm, _chrome, Vector3.ZERO))
				_pedals.append(_mesh(pedal, _trim, Vector3.ZERO))
			set_crank(0.0)
	for ax in sp["axles"]:
		var r: float = ax["r"]
		var hx: float = ax["x"]
		var pair: int = ax["pair"]
		var wk := "wheel_%.2f_%.2f" % [r, float(ax["w"]) * (2.2 if ax["dual"] else 1.0)]
		if VehicleBody.COACHWORK.has(v.model):
			wk = "rim_" + v.model
			if not _cache.has(wk):
				_cache[wk] = _wheel_mesh(r, ax["w"], v.model)
		elif v.two_wheel:
			wk = "cycle_%.6f_%.6f" % [r, float(ax["w"])]
			if not _cache.has(wk):
				_cache[wk] = TwoWheelMesh.new().wheel(r, ax["w"], v.kind == "bike")
		if not _cache.has(wk):
			_cache[wk] = _wheel_mesh(r, float(ax["w"]) * (2.2 if ax["dual"] else 1.0))
		var wheel: Mesh = _cache[wk]
		var sides: Array = [0.0] if hx == 0.0 else [-1.0, 1.0]
		for si in sides.size():
			var sx: float = sides[si]
			var mi := _mesh(wheel, _cycle_material if v.two_wheel else _rubber, Vector3(sx * hx, r, ax["z"]))
			if v.two_wheel:
				mi.name = "wheel_front" if pair == 0 else "wheel_rear"
			else:
				mi.rotation = Vector3(0, 0, PI * 0.5)
				if VehicleBody.COACHWORK.has(v.model):
					mi.material_override = _alloy
			if pair < 0:
				extras.append(mi)
				continue
			parts.append({"kind": WHEEL, "node": mi, "pos": mi.position, "hp": PART_HP[WHEEL] * hpk, "index": pair * 2 + si, "lie": r * 0.35, "single": hx == 0.0, "half_width": float(ax["w"]) * 0.5, "r": r, "spin": 0.0})
	var bs: Dictionary = sp["bumpers"]
	if bs["style"] != "none":
		var shaped := VehicleBody.COACHWORK.has(v.model)
		var bk := "bumper_" + v.model if shaped else "bumper_%.2f" % float(bs["w"])
		if not _cache.has(bk):
			var half := float(bs["w"]) * 0.5
			var depth := 0.56 if v.model == "zuk_a" else 0.23
			if v.model in ["plus", "luk", "beskid", "zar_am", "smuga", "perla", "fala", "kropla", "garbuska", "mewa"]:
				half *= 0.88
				depth = 0.355
			elif v.model in ["kropka", "szostka", "stratos", "bursztyn", "bawaria", "fala_s", "mazur",
					"iskra", "trakt", "wektor", "stolica", "bosto", "vistula", "morawa"]:
				half *= 0.94
				depth = 0.29
			var height := 0.058 if v.model == "brzdac" else 0.076
			_cache[bk] = _rounded_part(half, height, -0.072, depth, depth * 0.49) if shaped else _rounded_part(half, 0.1, -0.1, 0.1, 0.067)
		var bumper: Mesh = _cache[bk]
		for bz in bs["z"]:
			var bumper_y: float = 0.39 if v.model == "sport" else bs["y"]
			var finish := _chrome if bs["style"] == "chrome" or v.model == "sport" else _trim
			if v.model in ["luk", "morawa_rs", "perla", "smuga", "bawaria", "stolica_gt", "kropka", "szostka", "fala", "fala_s", "plus",
					"morawa", "iskra", "trakt", "wektor", "kropla"]:
				finish = _paint
			elif v.model == "bosto":
				finish = _chrome
			var mi := _mesh(bumper, finish, Vector3(0, bumper_y, bz))
			if shaped and bz > 0.0:
				mi.rotation.y = PI
			parts.append({"kind": BUMPER, "node": mi, "pos": mi.position, "hp": PART_HP[BUMPER] * hpk, "lie": 0.1})
	for mp: Array in sp["mirrors"]:
		var pos := Vector3(mp[0], mp[1], mp[2])
		var side := signf(pos.x)
		var mount: Vector3
		if v.two_wheel:
			var bars: Array = sp["ride"]["bars"]
			mount = _bars.position + Vector3.RIGHT * side * (float(bars[2]) - 0.061 * float(sp["visual_scale"]))
			pos.y = maxf(pos.y, mount.y + 0.13)
		elif v.model in ["stolica_gt", "morawa_rs"]:
			var gt := v.model == "stolica_gt"
			mount = Vector3(side * 0.92, 1.025 if gt else 1.143, -0.811 if gt else -1.13)
			pos = mount + Vector3(side * 0.246, 0.159, 0)
		elif VehicleBody.COACHWORK.get(v.model) is int and int(VehicleBody.COACHWORK[v.model]) >= 14:
			var layout := VehicleBody.entry_meshes(v.model, v.livery, v.variant)
			var handle: Vector3 = layout["handle"]
			mount = Vector3(side * (absf(handle.x) - 0.098), handle.y + 0.119, float(layout["front"]) - 0.057)
			pos = mount + Vector3(side * 0.205, 0.151, 0)
		else:
			var belt: float = sp["belt"]
			var half := VehicleModels.surface_half(sp, pos.z, belt)
			mount = Vector3(side * (half - 0.035), belt - 0.035, pos.z)
		var key := "mirror_%s_%s" % [v.model, side]
		if not _cache.has(key):
			_cache[key] = _mirror_mesh(mount - pos)
		var mi := _mesh(_cache[key], _chrome if v.model == "brzdac" else _paint, pos)
		if v.two_wheel:
			mi.reparent(_bars, false)
			mi.position -= _bars.position
		parts.append({"kind": MIRROR, "node": mi, "pos": pos, "hp": PART_HP[MIRROR] * hpk, "lie": 0.05})
	for h in v.lamp_heads():
		parts.append({"kind": HEAD, "node": h, "pos": h.position, "hp": PART_HP[HEAD] * hpk, "lie": 0.03})
	for t in v.lamp_tails():
		parts.append({"kind": TAIL, "node": t, "pos": t.position, "hp": PART_HP[TAIL] * hpk, "lie": 0.03})
	heads_left = v.lamp_heads().size()


static func _rounded_part(half: float, height: float, front: float, back: float, radius: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var prev := PackedVector3Array()
	var bevel := minf(height * 0.42, radius * 0.64)
	for row: Vector2 in [Vector2(-1, 1), Vector2(-0.88, 0.28), Vector2(-0.58, 0),
			Vector2(0.58, 0), Vector2(0.88, 0.28), Vector2(1, 1)]:
		var inset := row.y * bevel
		var outline := VehicleBody._ring(-half+inset, half-inset, front+inset, back-inset,
			radius-inset, 6, PackedFloat32Array(), PackedInt32Array())
		var ring := PackedVector3Array()
		for p in outline:
			ring.append(Vector3(p.x, row.x*height, p.y))
		var center := Vector3(0, row.x*height, (front+back)*0.5)
		for i in ring.size():
			var j := (i+1) % ring.size()
			if absf(row.x) == 1.0:
				VehicleBody._tri(verts, norms, cols, center, ring[i], ring[j], Color.WHITE, Vector3.UP*row.x)
			if not prev.is_empty():
				var n := (ring[j]-ring[i]).cross(ring[i]-prev[i]).normalized()
				_quad(verts, norms, cols, prev[i], prev[j], ring[j], ring[i], -n, Color.WHITE)
		prev = ring
	return VehicleBody._surface(verts, norms, cols)


static func _mirror_mesh(offset: Vector3) -> ArrayMesh:
	var housing := _rounded_part(0.08, 0.045, -0.065, 0.065, 0.048)
	var stalk := CylinderMesh.new()
	stalk.top_radius = 0.015
	stalk.bottom_radius = 0.023
	stalk.height = offset.length()
	stalk.radial_segments = 10
	stalk.rings = 0
	var surface := SurfaceTool.new()
	surface.append_from(housing, 0, Transform3D.IDENTITY)
	surface.index()
	surface.append_from(stalk, 0, Transform3D(Basis(Quaternion(Vector3.UP, offset.normalized())), offset * 0.5))
	return surface.commit()


static func _shared() -> void:
	if _rubber:
		return
	_rubber = StandardMaterial3D.new()
	_rubber.albedo_color = Color("#d0d4da")
	_rubber.roughness = 0.9
	_rubber.vertex_color_use_as_albedo = true
	_alloy = StandardMaterial3D.new()
	_alloy.vertex_color_use_as_albedo = true
	_alloy.roughness = 0.54
	_trim = StandardMaterial3D.new()
	_trim.albedo_color = Color(0.17, 0.17, 0.18)
	_trim.roughness = 0.7
	_chrome = StandardMaterial3D.new()
	_chrome.albedo_color = Color(0.75, 0.75, 0.78)
	_chrome.metallic = 0.6
	_chrome.roughness = 0.3
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.85, 0.9, 0.95)
	_glass.roughness = 0.1
	_red_glass = StandardMaterial3D.new()
	_red_glass.albedo_color = Color(0.7, 0.08, 0.06)
	_red_glass.roughness = 0.2
	_shard_mesh = BoxMesh.new()
	_shard_mesh.size = Vector3(0.09, 0.015, 0.07)


static func _wheel_mesh(r: float, w: float, model := "") -> ArrayMesh:
	var spokes: int = VehicleBody.Style.SPOKES.get(model, 0)
	var segs := 40 if model != "" else 28
	if spokes > 0:
		segs = spokes * maxi(3, roundi(40.0/spokes))
	var spoked := w < 0.08
	if spoked:
		segs = 24
	var hw := w * 0.5
	var tread := hw if spoked else hw * 0.73
	var tyre := Color(0.07, 0.07, 0.08)
	var wall := Color(0.065, 0.069, 0.077)
	var rim := Color(0.62, 0.63, 0.66)
	var hub := Color(0.16, 0.16, 0.17)
	var rr := r * 0.62
	if model in ["luk", "morawa_rs", "smuga", "bawaria", "stolica_gt", "zar_am", "trakt", "iskra"]:
		rr = r * 0.735
		rim = Color("#a4b0ba")
	elif model in ["brzdac", "bis", "kant", "kant_k", "tik", "mewa", "bosto", "garbuska", "stolica", "vistula",
			"step", "odra", "tarpan", "puszcza"]:
		rr = r * 0.56
	var hr := r * 0.22
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		var nm := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_quad(verts, norms, cols, Vector3(c0.x * r, -tread, c0.y * r), Vector3(c1.x * r, -tread, c1.y * r), Vector3(c1.x * r, tread, c1.y * r), Vector3(c0.x * r, tread, c0.y * r), nm, tyre)
		for sgn in [-1.0, 1.0]:
			var y: float = sgn * hw
			var ny := Vector3(0.0, sgn, 0.0)
			if spoked:
				var r1 := r * 0.86
				var r2 := r * 0.78
				_quad(verts, norms, cols, Vector3(c0.x * r, y, c0.y * r), Vector3(c1.x * r, y, c1.y * r), Vector3(c1.x * r1, y, c1.y * r1), Vector3(c0.x * r1, y, c0.y * r1), ny, tyre)
				var ys: float = y + sgn * 0.004
				_quad(verts, norms, cols, Vector3(c0.x * r1, ys, c0.y * r1), Vector3(c1.x * r1, ys, c1.y * r1), Vector3(c1.x * r2, ys, c1.y * r2), Vector3(c0.x * r2, ys, c0.y * r2), ny, rim)
				if i % 2 == 0:
					var sp := Vector3(c0.x, 0.0, c0.y)
					var tp := Vector3(-c0.y, 0.0, c0.x) * 0.012
					_quad(verts, norms, cols, sp * r * 0.1 + tp + Vector3(0.0, ys, 0.0), sp * r2 + tp + Vector3(0.0, ys, 0.0), sp * r2 - tp + Vector3(0.0, ys, 0.0), sp * r * 0.1 - tp + Vector3(0.0, ys, 0.0), ny, rim)
				continue
			var u := Vector3(c0.x, 0, c0.y)
			var v := Vector3(c1.x, 0, c1.y)
			var shoulder := r * 0.91
			var edge := r * 0.978
			var lip := ny * (hw + 0.004)
			_quad(verts, norms, cols, u*r + ny*tread, v*r + ny*tread,
				v*edge + ny*hw*0.93, u*edge + ny*hw*0.93, (nm + ny*0.42).normalized(), tyre)
			_quad(verts, norms, cols, u*edge + ny*hw*0.93, v*edge + ny*hw*0.93,
				v*shoulder + ny*hw, u*shoulder + ny*hw, (ny + nm*0.44).normalized(), wall)
			_quad(verts, norms, cols, u*rr + ny*hw, v*rr + ny*hw, v*rr + lip, u*rr + lip, nm, rim)
			var yr: float = y + sgn * 0.004
			_quad(verts, norms, cols, u*shoulder + ny*hw, v*shoulder + ny*hw, Vector3(c1.x * rr, y, c1.y * rr), Vector3(c0.x * rr, y, c0.y * rr), ny, wall)
			if model != "":
				var sector := i >> 1
				var mid := rr * (0.79 if model == "brzdac" else 0.89)
				var spoke := Color("#bf934e") if model in ["zar", "zar_am"] else rim
				var inset := hub if sector % 2 == 0 else spoke
				if model == "brzdac":
					inset = Color("#d5d3c7") if sector % 4 != 0 else Color("#646464")
				elif model == "sport":
					inset = Color("#e6d9bb")
				elif model in ["mewa", "bosto", "garbuska", "stolica", "vistula", "kropla"]:
					inset = Color("#dcd8c9") if sector % 4 != 0 else rim
				elif model in ["kant", "kant_k", "jamnik", "bis", "tik", "zajac", "step", "tarpan", "odra", "puszcza"]:
					inset = Color("#d4d0c7") if sector % 4 != 0 else hub
				elif model == "stolica_gt":
					inset = Color("#d5c6a9") if sector % 4 < 3 else hub
				elif model == "morawa_rs":
					inset = Color("#515967") if sector % 2 == 0 else hub
				elif model in ["grot", "stratos"]:
					inset = spoke if sector % 4 < 2 else hub
				elif model in ["zuk_a", "szlak_s", "piatka", "lipa", "borewicz", "mazur_s", "mazur_k"]:
					inset = Color("#98a1aa") if sector % 4 < 2 else rim
				if spokes > 0:
					var step := segs / spokes
					var slot := i % step
					var polished := model in ["perla","bawaria","wektor","kropka","szlak_x"]
					spoke = Color("#d5d9de") if polished else Color("#828e99")
					inset = spoke if slot < step/2 else Color("#222630")
					if model in ["bawaria","trakt","szlak_x"] and slot == step-2:
						inset = Color("#b5bcc6")
				_quad(verts, norms, cols, Vector3(c0.x*rr,yr,c0.y*rr), Vector3(c1.x*rr,yr,c1.y*rr),
					Vector3(c1.x*mid,yr,c1.y*mid), Vector3(c0.x*mid,yr,c0.y*mid), ny, rim)
				var dish := ny * (hw - r*0.083)
				_quad(verts, norms, cols, u*mid + lip, v*mid + lip, v*mid + dish, u*mid + dish, -nm, rim)
				_quad(verts, norms, cols, u*mid + dish, v*mid + dish, v*hr + lip, u*hr + lip,
					(ny + nm*0.22).normalized(), inset)
			else:
				var ring := rr * 0.84
				var vent := hub if i % 4 == 0 else rim
				_quad(verts, norms, cols, u*rr+lip, v*rr+lip, v*ring+lip, u*ring+lip, ny, rim)
				_quad(verts, norms, cols, u*ring+lip, v*ring+lip, v*hr+lip, u*hr+lip, ny, vent)
			var yh: float = y + sgn * 0.008
			var h0 := Vector3(c0.x * hr, yh, c0.y * hr)
			var h1 := Vector3(c1.x * hr, yh, c1.y * hr)
			_quad(verts, norms, cols, u*hr + lip, v*hr + lip, h1, h0, nm, rim)
			if (h1 - Vector3(0.0, yh, 0.0)).cross(h0 - Vector3(0.0, yh, 0.0)).dot(ny) < 0.0:
				var t := h0
				h0 = h1
				h1 = t
			verts.append_array([Vector3(0.0, yh, 0.0), h0, h1])
			norms.append_array([ny, ny, ny])
			cols.append_array([hub, hub, hub])
	var m := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _quad(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var pts := [a, b, c, a, c, d]
	for k in range(0, 6, 3):
		var p0: Vector3 = pts[k]
		var p1: Vector3 = pts[k + 1]
		var p2: Vector3 = pts[k + 2]
		if (p2 - p0).cross(p1 - p0).dot(n) < 0.0:
			var t := p1
			p1 = p2
			p2 = t
		verts.append_array([p0, p1, p2])
		norms.append_array([n, n, n])
		cols.append_array([col, col, col])


func _mesh(m: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func set_crank(angle: float) -> void:
	var ride: Dictionary = VehicleModels.spec(vehicle.model)["ride"]
	var feet: Array = ride["feet"]
	var radius: float = ride["crank"]
	for i in 2:
		var phase := angle + (PI if i == 0 else 0.0)
		var side := -1.0 if i == 0 else 1.0
		var center := Vector3(0, feet[0], feet[1])
		var offset := Vector3(0, -sin(phase), -cos(phase)) * radius
		_arms[i].rotation.x = -phase
		_arms[i].position = center + offset * 0.5 + Vector3.RIGHT * side * 0.086 * CharLook.VIS
		_pedals[i].position = center + offset + Vector3(side * float(feet[2]), -0.0125 * CharLook.VIS, 0)


func steer_wheels(angle: float, roll_dist := 0.0) -> void:
	_steer = angle
	if _bars:
		_bars.rotation = Vector3(0.0, -angle * 0.45 / vehicle.steer_max + bar_bend, bar_bend * 0.5)
	if vehicle.two_wheel:
		for p in parts:
			if p["kind"] != WHEEL or not p.has("node"):
				continue
			var index: int = p["index"]
			var axle := index >> 1
			var wheel := p["node"] as Node3D
			_spin[axle] = fposmod(_spin[axle] - roll_dist / float(p["r"]), TAU)
			wheel.rotation = Vector3(_spin[axle], bend[index] - (angle if axle == 0 else 0.0), 0)
		return
	for p in parts:
		if p["kind"] == WHEEL and p.has("node"):
			if roll_dist != 0.0:
				p["spin"] = fposmod(float(p["spin"]) + roll_dist / float(p["r"]), TAU)
			_pose_wheel(p)


func set_far(far: bool) -> void:
	for p in parts:
		if p.has("node") and (p["kind"] == MIRROR or p["kind"] == BUMPER):
			(p["node"] as Node3D).visible = not far


func seat_cycle(tilt: Transform3D, sink: float, upright: bool) -> float:
	var lift := 0.0
	var count := 0
	for p: Dictionary in parts:
		if p["kind"] != WHEEL or not p.has("node"):
			continue
		var wheel := p["node"] as Node3D
		wheel.position = p["pos"]
		var center := tilt * wheel.position
		var axle_y := (tilt.basis * wheel.basis.x).y
		var extent := float(p["r"]) * sqrt(maxf(0.0, 1.0 - axle_y * axle_y)) + float(p["half_width"]) * absf(axle_y)
		var dy := WorldChunk.ground_height(center.x, center.z) + sink + extent - center.y
		travel[int(p["index"])] = dy
		lift += dy
		count += 1
	if count < 2:
		return lift
	lift *= 0.5
	if upright:
		for p: Dictionary in parts:
			if p["kind"] == WHEEL and p.has("node"):
				(p["node"] as Node3D).position.y += (travel[int(p["index"])] - lift) / tilt.basis.y.y
	return lift


func suspend(tilt: Transform3D, dt: float, snap: bool) -> bool:
	var up := tilt.basis.y
	var upright := up.y > 0.35
	var moving := false
	var step := minf(dt, 0.05)
	for p in parts:
		if p["kind"] != WHEEL or not p.has("node"):
			continue
		var i: int = p["index"]
		var node := p["node"] as Node3D
		var target := 0.0
		if upright:
			var w := tilt * Vector3(node.position.x, 0.0, node.position.z)
			var axis_y := (tilt.basis * node.basis.y).y
			var edge := float(p["half_width"]) * absf(axis_y)
			var floor_y := WorldChunk.ground_height(w.x, w.z)
			target = clampf((floor_y + edge - w.y) / up.y, -SUSP_DOWN, SUSP_UP)
		var t := travel[i]
		if snap:
			t = target
			_travel_v[i] = 0.0
		else:
			var v := _travel_v[i]
			v += ((target - t) * SUSP_K - v * SUSP_C) * step
			t += v * step
			_travel_v[i] = v
			if absf(v) < 0.002 and absf(target - t) < 0.0015:
				t = target
				_travel_v[i] = 0.0
			else:
				moving = true
		t = clampf(t, -SUSP_DOWN, SUSP_UP)
		travel[i] = t
		var pos := node.position
		pos.y = float(p["pos"].y) + maxf(t, target - 0.006)
		node.position = pos
	return moving


func _pose_wheel(p: Dictionary) -> void:
	var i := int(p["index"])
	var b := bend[i]
	var shown := clampf(b * 0.5, -BENT_SHOWN, BENT_SHOWN)
	var yaw := clampf((-_steer if i < 2 else 0.0) + shown, -STEER_SHOWN, STEER_SHOWN)
	var roll_z := PI * 0.5 + absf(shown) * 0.6 * (-1.0 if i % 2 == 0 else 1.0)
	(p["node"] as Node3D).basis = Basis.from_euler(Vector3(0.0, yaw, roll_z)) * Basis(Vector3.UP, float(p["spin"]))


func bend_wheel(i: int, amount: float) -> void:
	if missing_wheels[i] == 1:
		return
	bend[i] = clampf(bend[i] + amount, -0.4, 0.4)
	if vehicle.two_wheel:
		return
	for p in parts:
		if p["kind"] == WHEEL and int(p["index"]) == i and p.has("node"):
			_pose_wheel(p)


func bend_bars(amount: float) -> void:
	bar_bend = clampf(bar_bend + amount, -0.6, 0.6)
	if _bars:
		_bars.rotation = Vector3(0.0, -_steer * 0.45 / vehicle.steer_max + bar_bend, bar_bend * 0.5)


func axle_toe(front: bool) -> float:
	var a := 0 if front else 2
	return (bend[a] + bend[a + 1]) * 0.5


func axle_bend(front: bool) -> float:
	var a := 0 if front else 2
	return absf(bend[a]) + absf(bend[a + 1])


func detach(p: Dictionary, dv: float) -> void:
	if p.has("node"):
		_detach(p, dv)


func rebuild() -> void:
	if _bars:
		_bars.queue_free()
		_bars = null
		for node: MeshInstance3D in _arms + _pedals:
			node.queue_free()
		_arms.clear()
		_pedals.clear()
		bar_bend = 0.0
	for p in parts:
		if p.has("node") and p["kind"] != HEAD and p["kind"] != TAIL:
			var old := p["node"] as Node
			if vehicle.two_wheel and p["kind"] == WHEEL:
				old.name = "retired_" + String(old.name)
			old.queue_free()
	for fx in _sparks:
		(fx as Node).queue_free()
	_sparks.clear()
	if is_instance_valid(_scrape):
		_scrape.stop()
	for e in extras:
		(e as Node).queue_free()
	extras.clear()
	parts.clear()
	missing_wheels.fill(0)
	bend.fill(0.0)
	setup(vehicle)


func hit(local: Vector3, dv: float, keep_wheels := false) -> void:
	if dv < 1.2:
		return
	_crash_fx(local, dv)
	var lost := []
	for p in parts:
		if not p.has("node") or (p["kind"] == WHEEL and (keep_wheels or (vehicle.two_wheel and dv < CYCLE_WHEEL_DV))):
			continue
		var pp: Vector3 = p["pos"]
		var d := Vector2(pp.x - local.x, pp.z - local.z).length()
		if d > REACH:
			continue
		p["hp"] = float(p["hp"]) - dv * (1.0 - d / REACH)
		if float(p["hp"]) <= 0.0:
			lost.append(p)
	for p in lost:
		_detach(p, dv)


func _crash_fx(local: Vector3, dv: float) -> void:
	if dv < 2.0 or not vehicle.is_inside_tree():
		return
	var at := vehicle.to_global(Vector3(local.x, 0.55, local.z))
	var out := (at - vehicle.to_global(Vector3(0, 0.3, 0))).normalized()
	var carry := vehicle.linear_velocity * 0.35
	var k := clampf(dv / 8.0, 0.25, 2.0)
	var heavy := smoothstep(4.0, 11.0, dv)
	var paint := vehicle.body_color
	ParticleKit.burst("crash_dust", at + Vector3.UP * 0.5, out + Vector3.UP * 0.4, k * 0.6)
	ParticleKit.burst("metal_sparks", at, out + Vector3.UP * 0.5, k * (1.0 + heavy), Color(0, 0, 0, 0), carry)
	ParticleKit.burst("paint_chips", at + Vector3.UP * 0.3, out + Vector3.UP, k * (0.4 + heavy), Color(paint.r, paint.g, paint.b, 1.0), carry)
	if heavy > 0.0:
		ParticleKit.burst("crash_cloud", at + Vector3.UP * 0.9, out + Vector3.UP * 0.5, 0.4 + heavy * 1.4)
		ParticleKit.burst("glass_shards", at + Vector3.UP * 0.8, out + Vector3.UP, heavy * 1.5, Color(0, 0, 0, 0), carry)
		ParticleKit.burst("crash_bits", at + Vector3.UP * 0.5, out + Vector3.UP, heavy * 1.6, Color(0, 0, 0, 0), carry)


func hit_from(world_from: Vector3, amount: float) -> void:
	var local := vehicle.to_local(world_from)
	local.y = 0.0
	if local.length() < 0.01:
		return
	var k := minf((vehicle.width * 0.5) / maxf(absf(local.x), 0.01), (vehicle.length * 0.5) / maxf(absf(local.z), 0.01))
	hit(local * k, amount)


func blow_off() -> void:
	var lost := []
	for p in parts:
		if p.has("node") and (p["kind"] != WHEEL or randf() < 0.3):
			lost.append(p)
	for p in lost:
		_detach(p, 9.0)


func _detach(p: Dictionary, dv: float) -> void:
	var node: Node3D = p["node"]
	p.erase("node")
	var kind: int = p["kind"]
	var world := vehicle.get_tree().current_scene if vehicle.is_inside_tree() else null
	var out := Vector3(p["pos"].x, 0, p["pos"].z).normalized()
	var push := vehicle.global_transform.basis * out * randf_range(1.5, 3.0 + dv * 0.3)
	var v0 := vehicle.linear_velocity * 0.7 + push + Vector3(0, randf_range(1.5, 3.5), 0)
	if kind == WHEEL:
		v0 = _loose_velocity(p["pos"])
	match kind:
		HEAD, TAIL:
			var mat := _glass if kind == HEAD else _red_glass
			for i in 4:
				var jitter := Vector3(randf_range(-1, 1), randf_range(0, 1.5), randf_range(-1, 1))
				Debris.spawn(world, _shard_mesh, mat, node.global_transform.orthonormalized(), v0 * 0.6 + jitter, 0.03, vehicle)
			ParticleKit.burst("glass_shards", node.global_position, push + Vector3.UP, 0.6, Color(0, 0, 0, 0) if kind == HEAD else Color(0.8, 0.12, 0.08, 1.0))
			vehicle.lamp_broken(node as MeshInstance3D, kind == HEAD)
			if kind == HEAD:
				heads_left -= 1
		_:
			var mi := node as MeshInstance3D
			var debris := Debris.spawn(world, mi.mesh, mi.material_override, node.global_transform, v0, float(p["lie"]), vehicle)
			if debris and kind == WHEEL:
				debris.roll_free(p["r"], p["half_width"], Vector3.RIGHT if vehicle.two_wheel else Vector3.UP)
			node.queue_free()
			if kind == WHEEL:
				var wi := int(p["index"])
				missing_wheels[wi] = 1
				bend[wi] = 0.0
				if p.get("single", false):
					missing_wheels[wi + 1] = 1
					bend[wi + 1] = 0.0
				_add_sparks(p["pos"])
	vehicle.impact.emit(1.2)


func _loose_velocity(at: Vector3) -> Vector3:
	var lever := vehicle.global_transform.basis * Vector3(at.x, 0.0, at.z)
	var carried := vehicle.linear_velocity
	var before := vehicle._tick_vel.length()
	carried = carried.limit_length(minf(before + 4.0, 30.0))
	carried += vehicle.angular_velocity.limit_length(3.0).cross(lever)
	carried.y = 0.0
	var side := vehicle.global_transform.basis.x * signf(at.x)
	return carried.limit_length(30.0) + side * randf_range(0.5, 1.4) + Vector3.UP * randf_range(0.6, 1.4)


func _add_sparks(pos: Vector3) -> void:
	var fx := ParticleKit.stream("drag_sparks", self)
	fx.direction = Vector3(0, 0.25, 1)
	fx.position = Vector3(pos.x, 0.08, pos.z)
	_sparks.append(fx)


func update_sparks(speed: float) -> void:
	for fx in _sparks:
		(fx as ParticleStream).emitting = speed > 3.0
	var dragging := not _sparks.is_empty() and speed > 1.0 and not vehicle.two_wheel
	if not dragging:
		if is_instance_valid(_scrape):
			_scrape.stop()
		return
	if not is_instance_valid(_scrape):
		_scrape = AudioStreamPlayer3D.new()
		_scrape.stream = _scrape_stream()
		_scrape.unit_size = 6.0
		_scrape.max_distance = 45.0
		add_child(_scrape)
	var k := clampf(speed / 14.0, 0.0, 1.0)
	_scrape.volume_db = lerpf(-20.0, -7.0, k)
	_scrape.pitch_scale = lerpf(0.7, 1.25, k)
	if not _scrape.playing:
		_scrape.play()


static func _scrape_stream() -> AudioStreamWAV:
	if _scrape_wav:
		return _scrape_wav
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var count := 11025
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	var band := 0.0
	for i in count:
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * 0.55
		band += (low - band) * 0.12
		var chatter := 0.65 + 0.35 * sin(TAU * 23.0 * float(i) / 22050.0)
		data.encode_s16(i * 2, int(clampf((low - band) * chatter, -1.0, 1.0) * 14000.0))
	_scrape_wav = AudioStreamWAV.new()
	_scrape_wav.format = AudioStreamWAV.FORMAT_16_BITS
	_scrape_wav.mix_rate = 22050
	_scrape_wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_scrape_wav.loop_end = count
	_scrape_wav.data = data
	return _scrape_wav


func axle_missing(front: bool) -> int:
	return missing_wheels[0] + missing_wheels[1] if front else missing_wheels[2] + missing_wheels[3]
