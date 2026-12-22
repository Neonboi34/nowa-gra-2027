class_name VehicleBody
extends RefCounted

const Style := preload("res://scripts/vehicles/body_style.gd")
const ARC_STEPS := 8
const DECAL_STEP := 0.006

static var _cache: Dictionary = {}
static var _entry_cache: Dictionary = {}
static var _mat: ShaderMaterial
static var _rims: Dictionary = {}


static func styled_wheel(source: ArrayMesh, style: int) -> ArrayMesh:
	var key := "%d/%d" % [source.get_instance_id(), style]
	if _rims.has(key):
		return _rims[key]
	var arrays := source.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var radius := source.get_aabb().size.x * 0.5
	for i in range(0, vertices.size(), 3):
		var center := (vertices[i] + vertices[i + 1] + vertices[i + 2]) / 3.0
		if Vector2(center.x, center.z).length() > radius * 0.64:
			continue
		var col := Color("#36383a")
		if style == 2:
			col = Color("#d5d0c4")
		elif style == 3:
			var sector := floori(atan2(center.z, center.x) * 10.0 / TAU)
			col = Color("#bac4ce") if sector % 2 == 0 else Color("#303338")
		for j in 3:
			colors[i + j] = col
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh_out := ArrayMesh.new()
	mesh_out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_rims[key] = mesh_out
	return mesh_out


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/vehicle.gdshader")
		var glass := ShaderMaterial.new()
		glass.shader = load("res://shaders/vehicle_glass.gdshader")
		_mat.next_pass = glass
	return _mat


static func role_color(role: String, shade: float, lift: float) -> Color:
	match role:
		"paint":
			return Color(shade * 0.5, lift, 0.0, 0.6)
		"paint2":
			return Color(shade * 0.5, lift, 1.0, 0.6)
		"glass":
			return Color(0.10, 0.13, 0.18, 0.2)
		"chrome":
			return Color(0.75, 0.75, 0.75, 0.8)
		"trim":
			return Color(0.08, 0.08, 0.08, 1.0)
		"dark":
			return Color(0.03, 0.03, 0.03, 1.0)
		"light":
			return Color(0.86, 0.86, 0.80, 1.0)
		"red":
			return Color(0.30, 0.06, 0.05, 1.0)
		"amber":
			return Color(0.95, 0.60, 0.10, 1.0)
		"white":
			return Color(0.92, 0.92, 0.90, 1.0)
	if role.begins_with("#"):
		var c := Color.html(role)
		return Color(c.r * shade, c.g * shade, c.b * shade, 1.0)
	return Color(0.5, 0.0, 0.0, 0.6)


static func mesh(model_id: String, livery: String = "", variant: int = 0) -> ArrayMesh:
	var key := "%s|%s|%d" % [model_id, livery, variant]
	if _cache.has(key):
		return _cache[key]
	if model_id in COACHWORK:
		return entry_meshes(model_id, livery, variant)["body"]
	var parts := VehicleModels.assemble(model_id, livery, variant)
	var spec := VehicleModels.spec(model_id)
	var m := TwoWheelMesh.new().body(spec, parts["blocks"], variant) if spec["two_wheel"] else build(parts["blocks"], parts["decals"])
	_cache[key] = m
	return m


const COACHWORK := {
	"bis": 4, "piatka": 4, "szostka": 4,
	"tik": 5, "lipa": 5, "zajac": 5,
	"beskid": 6, "plus": 6, "mis": 6,
	"kant": 7, "kant_k": 7, "jamnik": 7,
	"borewicz": 8, "mazur": 8, "stratos": 8,
	"mazur_s": 9, "mazur_k": 9, "bursztyn": 9,
	"fala": 10, "fala_s": 10, "kropka": 10,
	"szosa": 11, "perla": 11, "smuga": 11,
	"bawaria": 12, "morawa_rs": 12, "luk": 12,
	"grot": 13, "zar_am": 13, "stolica_gt": 13,
	"klin": [-0.934, 0.235, 1.016, 1.023],
	"szlak": [-1.055, 0.185, 1.003, 0.978],
	"szlak_x": [-1.13, 0.221, 1.053, 1.062],
	"polo": [-0.86, 0.304, 0.949, 0.97],
	"szlak_s": [-1.055, 0.185, 0.99, 0.978],
	"sport": [-0.557, 0.767, 0.924, 0.815],
	"brzdac": [-0.61, 0.533, 0.785, 0.811],
	"zuk_a": [-0.91, 0.792, 0.94, 1.085],
	"zar": [-0.564, 0.828, 1.049, 0.909],
	"morawa": 14, "iskra": 14, "trakt": 14,
	"wektor": 15, "step": 15, "kropla": 15,
	"odra": 16, "mewa": 16, "bosto": 16,
	"garbuska": 17, "stolica": 17, "vistula": 17,
	"tarpan": 18, "puszcza": 18,
}


static func _coachwork_meshes(id: String, layout: Dictionary) -> Dictionary:
	var lenses := {}
	var mounts := {}
	var shape: Array = Style.SHAPES.get(id, [])
	var design: Array = Style.FRONTS.get(id, [])
	var end := float(VehicleModels.spec(id)["L"])*0.5
	var parts: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/coachwork/%s.json" % id))
	var dim: Array = parts[1].get("layout", COACHWORK[id])
	layout["front"] = dim[0]
	layout["rear"] = dim[1]
	layout["hinge"] = Vector3(-dim[2], layout["sill"], dim[0])
	layout["handle"] = Vector3(-dim[2]-0.04, dim[3], dim[1]-0.135)
	for i in 2:
		var part: Dictionary = parts[i]
		var points := PackedVector3Array()
		for p: Array in part["vertices"]:
			points.append(Style.fascia(Style.sculpt(Vector3(p[0], p[2], p[1]), shape), design, end))
		var colors := PackedColorArray()
		for role: String in part["roles"]:
			var col := role_color("#cf923d" if role == "gold" else role, 1.0, 0.0)
			if i == 1 and role == "paint":
				col.b = 0.25
			colors.append(col)
		var buffers := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		var corners := {}
		for f: Array in part["faces"]:
			var role: String = part["roles"][int(f[0])]
			var a := points[int(f[1])]
			var b := points[int(f[2])]
			var c := points[int(f[3])]
			if role in ["light", "red", "amber"]:
				var key := Vector3i(int(signf(a.x)), int(role == "amber"), int(signf(a.z)))
				if not lenses.has(key):
					lenses[key] = PackedVector3Array()
				for j in range(1,4):
					var raw: Array = part["vertices"][int(f[j])]
					var point := Vector3(raw[0],raw[2],raw[1])
					var box: AABB = mounts.get(key,AABB(point,Vector3.ZERO))
					mounts[key] = box.expand(point)
				lenses[key].append_array(PackedVector3Array([a, b, c]))
				continue
			var first: int = buffers[0].size()
			var finish: Color = colors[int(f[0])]
			if id in ["plus","iskra","perla","kropka","bursztyn"] and role == "paint" and i == 0 and minf(a.y,minf(b.y,c.y)) > float(layout["top"])*0.925:
				finish.b = 0.4
			_tri(buffers[0], buffers[1], buffers[2], a, b, c, finish, Vector3.ZERO)
			if first == buffers[0].size():
				continue
			for j in 3:
				var key := Vector2i(int(f[j+1]), int(f[0]))
				if not corners.has(key):
					corners[key] = []
				corners[key].append(first + j)
			if role == "glass":
				for j in 3:
					buffers[2][-1-j] = colors[int(f[0])]
		_smooth_panels(buffers[0], buffers[1], corners)
		if i == 0:
			var rails: Array[PackedVector3Array] = []
			for row: Array in part["windscreen"]:
				var rail := PackedVector3Array()
				for p: Array in row:
					rail.append(Style.sculpt(Vector3(p[0], p[2], p[1]), shape))
				rails.append(rail)
			_wipers(buffers, rails[0], rails[1])
			Style.cabin(id, layout, buffers, 0.79 if id in ["stolica_gt", "luk", "grot", "zar_am", "stratos","smuga"] else 1.0)
		else:
			Style.lining(buffers, layout)
		layout["body" if i == 0 else "door"] = _surface(buffers[0], buffers[1], buffers[2])
	layout["lenses"] = {}
	for key: Vector3i in lenses:
		var vertices: PackedVector3Array = lenses[key]
		var bounds := AABB(vertices[0], Vector3.ZERO)
		for point in vertices:
			bounds = bounds.expand(point)
		var center: Vector3 = mounts[key].get_center()
		var uv := PackedVector2Array()
		var span := Vector2(maxf(bounds.size.x, 0.001), maxf(bounds.size.y, 0.001))
		for j in vertices.size():
			vertices[j] -= center
			uv.append(Vector2(vertices[j].x, -vertices[j].y) / span + Vector2.ONE * 0.5)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = uv
		if not design.is_empty() and key.y == 0:
			var pattern := PackedVector2Array()
			pattern.resize(uv.size())
			pattern.fill(Vector2(design[3 if key.z < 0 else 4],key.x))
			arrays[Mesh.ARRAY_TEX_UV2] = pattern
		var lens := ArrayMesh.new()
		lens.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		layout["lenses"][key] = [lens, center]
	return layout


static func _smooth_panels(points: PackedVector3Array, normals: PackedVector3Array, corners: Dictionary) -> void:
	var flat := normals.duplicate()
	for group: Array in corners.values():
		if group.size() < 2:
			continue
		var weighted := PackedVector3Array()
		for i: int in group:
			var start := i - i % 3
			var a := points[start + (i + 1) % 3] - points[i]
			var b := points[start + (i + 2) % 3] - points[i]
			weighted.append(flat[i] * a.angle_to(b))
		for i: int in group:
			var total := Vector3.ZERO
			for j in group.size():
				if flat[i].dot(flat[group[j]]) > 0.81:
					total += weighted[j]
			normals[i] = total.normalized()


static func _clip_panel(poly: PackedVector3Array, axis: int, limit: float, lower: bool) -> PackedVector3Array:
	var result := PackedVector3Array()
	if poly.is_empty():
		return result
	var a := poly[-1]
	for b in poly:
		if (a[axis] < limit) != (b[axis] < limit):
			result.append(a.lerp(b, (limit - a[axis]) / (b[axis] - a[axis])))
		if (b[axis] >= limit) == lower:
			result.append(b)
		a = b
	return result


static func _coachwork_stripe(buf: Array, area: AABB, direction: Vector3, role: String, checks := 0) -> void:
	var points: PackedVector3Array = buf[0]
	var colors: PackedColorArray = buf[2]
	var color := role_color(role, 1.0, 0.0)
	var offset := direction * DECAL_STEP
	var along := Vector3.AXIS_Z if direction == Vector3.LEFT else Vector3.AXIS_X
	var across := Vector3.AXIS_Y if direction == Vector3.LEFT else Vector3.AXIS_Z
	for i in range(0, points.size(), 3):
		if not is_equal_approx(colors[i].a, 0.6) or colors[i].b > 0.5:
			continue
		var a := points[i]
		var b := points[i+1]
		var c := points[i+2]
		if not area.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.0001)):
			continue
		if (c-a).cross(b-a).normalized().dot(direction) < 0.65:
			continue
		var poly := PackedVector3Array([a,b,c])
		for axis in 3:
			poly = _clip_panel(poly, axis, area.position[axis], true)
			poly = _clip_panel(poly, axis, area.end[axis], false)
		if poly.size() < 3:
			continue
		for cell in maxi(checks, 1):
			var patch := poly
			if checks > 0:
				var size := area.size[along] / checks
				var start := area.position[along] + cell * size
				patch = _clip_panel(patch, along, start, true)
				patch = _clip_panel(patch, along, start+size, false)
				patch = _clip_panel(patch, across, area.get_center()[across], cell % 2 == 0)
			for j in range(2, patch.size()):
				_tri(buf[0], buf[1], buf[2], patch[0]+offset, patch[j-1]+offset, patch[j]+offset, color, direction)


static func _roof_sign(buf: Array, layout: Dictionary, z: float, livery: String) -> void:
	var points: PackedVector3Array = buf[0]
	var y := 0.0
	for i in range(0, points.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(0, 4, z), Vector3.DOWN, points[i], points[i+1], points[i+2])
		if hit != null:
			y = maxf(y, hit.y)
	if livery in ["police", "patrol"]:
		_block({"x": [-0.62, 0.62], "z": [z-0.123,z+0.123], "y": [y-0.036,y+0.038],
			"r": 0.04, "side": "trim", "top": "trim"}, buf[0], buf[1], buf[2])
		layout["lightbar"] = Vector3(0, y+0.038, z)
		return
	var school := livery == "school"
	var sign := "#264db3" if school else ("dark" if livery == "taxi_y" else "#ffca22")
	if livery == "taxi_mint":
		sign = "#174d48"
	var height := 0.245 if school else 0.163
	var depth := 0.18 if school else 0.135
	var inset := 0.138 if school else 0.045
	_block({"x": [-0.343,0.343], "z": [z-depth,z+depth], "y": [y-0.021,y+height],
		"in": [inset,inset,0.05], "r": 0.035, "side": sign, "top": "white" if school else sign}, buf[0], buf[1], buf[2])
	if school:
		for side: float in [-1.0,1.0]:
			for rect: Rect2 in [Rect2(-0.066,0.047,0.045,0.154), Rect2(-0.021,0.047,0.099,0.041)]:
				var corners := PackedVector3Array()
				for p: Vector2 in [rect.position, Vector2(rect.end.x,rect.position.y), rect.end, Vector2(rect.position.x,rect.end.y)]:
					var d := depth - inset * (p.y+0.021) / (height+0.021)
					corners.append(Vector3(side*p.x,y+p.y,z+side*(d+DECAL_STEP)))
				for j: int in [1,2]:
					_tri(buf[0], buf[1], buf[2], corners[0], corners[j], corners[j+1], Color.WHITE, Vector3.BACK*side)
	else:
		var ink := "white" if livery in ["taxi_y","taxi_mint"] else "dark"
		for i in 8:
			var x := (i-4)*0.064
			var edge := z-0.064 if i%2 == 0 else z
			_block({"x": [x,x+0.064], "z": [edge,edge+0.064], "y": [y+height-0.01,y+height+0.005],
				"side": ink, "top": ink}, buf[0], buf[1], buf[2])


static func _marked_coachwork(id: String, livery: String) -> Dictionary:
	var layout := entry_meshes(id, "", 0).duplicate()
	var spec := VehicleModels.spec(id)
	var end := float(spec["L"]) * 0.5
	var handle: Vector3 = layout["handle"]
	var taxi := livery.begins_with("taxi")
	var role := ("white" if livery == "taxi_k" else "dark") if taxi else "paint2"
	var body: ArrayMesh = layout["body"]
	var shell := body.surface_get_arrays(0)
	var buf := [shell[Mesh.ARRAY_VERTEX], shell[Mesh.ARRAY_NORMAL], shell[Mesh.ARRAY_COLOR]]
	_roof_sign(buf, layout, 0.67 if id == "szlak" else 0.21, livery)
	if livery != "school":
		_coachwork_stripe(buf, AABB(Vector3(-0.756,0.8,-end+0.446), Vector3(1.512,0.77,0.189)),
			Vector3.UP, role, 16 if taxi else 0)
		if not taxi:
			var saloon := id in ["trakt","wektor"]
			var depth := 0.26 if saloon else (0.174 if id == "morawa" else 0.082)
			var rear := end-0.57 if saloon else end-depth-0.046
			_coachwork_stripe(buf, AABB(Vector3(-0.734,0.96,rear), Vector3(1.468,0.62,depth)), Vector3.UP, role)
			if not saloon:
				_coachwork_stripe(buf, AABB(Vector3(-0.708,handle.y+0.029,end-0.08), Vector3(1.416,0.118,0.063)), Vector3.BACK, role)
		var door: ArrayMesh = layout["door"]
		var panel := door.surface_get_arrays(0)
		var door_buf := [panel[Mesh.ARRAY_VERTEX], panel[Mesh.ARRAY_NORMAL], panel[Mesh.ARRAY_COLOR]]
		var front: float = layout["front"]
		var height := 0.123 if id == "szlak" else 0.174
		_coachwork_stripe(door_buf, AABB(Vector3(handle.x-0.04,handle.y-0.045-height,front+0.01),
			Vector3(0.16,height,float(layout["rear"])-front-0.02)), Vector3.LEFT, role, 12 if taxi else 0)
		layout["door"] = _surface(door_buf[0], door_buf[1], door_buf[2])
	layout["body"] = _surface(buf[0], buf[1], buf[2])
	return layout


# The moving panel uses the original paint and window geometry of the cabin.
static func entry_meshes(model_id: String, livery: String, variant: int) -> Dictionary:
	var key := "%s|%s|%d" % [model_id, livery, variant]
	if model_id in COACHWORK:
		key = model_id + "|" + livery
	if _entry_cache.has(key):
		return _entry_cache[key]
	var spec := VehicleModels.spec(model_id)
	if model_id in COACHWORK and livery in spec["liv"]:
		_entry_cache[key] = _marked_coachwork(model_id, livery)
		return _entry_cache[key]
	var layout := _door_layout(spec)
	if model_id in COACHWORK:
		_entry_cache[key] = _coachwork_meshes(model_id, layout)
		return _entry_cache[key]
	if layout.is_empty():
		return {"body": mesh(model_id, livery, variant)}
	var parts := VehicleModels.assemble(model_id, livery, variant)
	var shell := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var panel := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	for block: Dictionary in parts["blocks"]:
		_block(block, shell[0], shell[1], shell[2], layout, panel)
	_decals(parts["decals"], shell[0], shell[1], shell[2])
	var h: Vector3 = layout["handle"]
	var side: float = layout["side"]
	var x := h.x - side * 0.042
	_block({"x": [minf(x, h.x), maxf(x, h.x)], "y": [h.y - 0.021, h.y + 0.021],
		"z": [h.z - 0.073, h.z + 0.073], "side": "trim", "top": "trim", "r": 0.012},
		panel[0], panel[1], panel[2])
	Style.cabin(model_id, layout, shell, 1.0)
	Style.lining(panel, layout)
	layout["body"] = _surface(shell[0], shell[1], shell[2])
	layout["door"] = _surface(panel[0], panel[1], panel[2])
	_entry_cache[key] = layout
	return layout




static func _cabin_part(shell: Array, origin: Vector3, w: float, d: float, h: float, p: Array) -> void:
	_block({"x": [w*p[0], w*p[1]], "z": [origin.z+d*p[2], origin.z+d*p[3]],
		"y": [origin.y+h*p[4], origin.y+h*p[5]], "side": p[6], "top": p[6]},
		shell[0], shell[1], shell[2])


static func _door_layout(spec: Dictionary) -> Dictionary:
	if spec["two_wheel"]:
		return {}
	var side := 1.0 if spec["kind"] == "bus" else -1.0
	for cabin: Dictionary in spec["blocks"]:
		var windows: Array = cabin.get("win", [])
		if windows.is_empty() and cabin.get("front") != "glass":
			continue
		var yr: Array = cabin["y"]
		var zr: Array = cabin["z"]
		var xr: Array = cabin["x"]
		var inset := float(cabin.get("r", 0.0)) + 0.018
		var span: Array = zr if windows.is_empty() else windows[0]
		var front := maxf(float(zr[0]) + inset, float(span[0]) - 0.09)
		var rear := minf(float(zr[1]) - inset, float(span[1]) + 0.095)
		var x := absf(float(xr[0]))
		var sill := float(yr[0])
		var panel_x := x
		for lower: Dictionary in spec["blocks"]:
			var ly: Array = lower["y"]
			var lz: Array = lower["z"]
			var lx: Array = lower["x"]
			if not is_equal_approx(float(ly[1]), float(yr[0])) or float(lz[0]) >= front or float(lz[1]) <= rear:
				continue
			if absf(float(lx[0])) < x - 0.04 or absf(float(lx[0])) > x + 0.23:
				continue
			sill = float(ly[0])
			panel_x = absf(float(lx[0]))
			break
		var handle_y := lerpf(sill, float(yr[0]), 0.87)
		return {"paired": spec["kind"] != "bus", "side": side, "front": front, "rear": rear, "sill": sill, "top": float(yr[1]),
			"hinge": Vector3(side * panel_x, sill, front),
			"handle": Vector3(side * (panel_x + 0.035), handle_y, rear - 0.12)}
	return {}


static func build(blocks: Array, decals: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	for b in blocks:
		_block(b, verts, norms, cols)
	_decals(decals, verts, norms, cols)
	return _surface(verts, norms, cols)


static func _surface(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> ArrayMesh:
	var m := ArrayMesh.new()
	if verts.is_empty():
		return m
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _tri(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.dot(hint) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	verts.append(a)
	verts.append(b)
	verts.append(c)
	norms.append(n)
	norms.append(n)
	norms.append(n)
	if col.a < 0.3 and (a.y != b.y or a.y != c.y):
		var low := minf(a.y, minf(b.y, c.y))
		cols.append(Color(col.r, 1.0, float(a.y > low), col.a))
		cols.append(Color(col.r, 1.0, float(b.y > low), col.a))
		cols.append(Color(col.r, 1.0, float(c.y > low), col.a))
		return
	cols.append(col)
	cols.append(col)
	cols.append(col)


static func _ring(x0: float, x1: float, z0: float, z1: float, r: float, steps: int, cuts: PackedFloat32Array, tags: PackedInt32Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	tags.clear()
	var corners := [Vector2(x1 - r, z0 + r), Vector2(x1 - r, z1 - r), Vector2(x0 + r, z1 - r), Vector2(x0 + r, z0 + r)]
	var starts := [-PI * 0.5, 0.0, PI * 0.5, PI]
	var leave := [1, 2, 3, 0]
	for k in 4:
		var c: Vector2 = corners[k]
		var cnt := steps + 1
		for i in cnt:
			var ang: float = starts[k] + (PI * 0.5) * float(i) / float(maxi(steps, 1))
			if steps == 0:
				ang = starts[k] + PI * 0.25
			var p := c + Vector2(cos(ang), sin(ang)) * r
			if steps == 0:
				p = Vector2(x1 if k < 2 else x0, z0 if k == 0 or k == 3 else z1)
			pts.append(p)
			tags.append(4 if i < cnt - 1 else int(leave[k]))
		if k == 0:
			for z in cuts:
				pts.append(Vector2(x1, z))
				tags.append(1)
		elif k == 2:
			for i in range(cuts.size() - 1, -1, -1):
				pts.append(Vector2(x0, cuts[i]))
				tags.append(3)
	return pts


static func _mudguards(axle: Dictionary, cab_half: float, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var radius: float = axle["r"]
	var step := deg_to_rad(20.0)
	var inner := (radius + CarParts.SUSP_UP + 0.015) / cos(step * 0.5)
	var outer := inner + 0.055
	var edge := float(axle["x"]) + float(axle["w"]) * 0.5 + 0.02
	var paint := role_color("paint", 1.0, 0.0)
	var trim := role_color("trim", 1.0, 0.0)
	for side: float in [-1.0, 1.0]:
		var prev := PackedVector3Array()
		for i in 6:
			var angle := (i - 2.5) * step
			var radial := Vector3(0, cos(angle), sin(angle))
			var root := Vector3(side * (cab_half - 0.025), radius, axle["z"])
			var tip := Vector3(side * edge, radius, axle["z"])
			var ring := PackedVector3Array([root + radial * outer, tip + radial * outer, tip + radial * inner, root + radial * inner])
			if i == 0 or i == 5:
				var end := Vector3(0, -sin(angle), cos(angle)) * signf(angle)
				_tri(verts, norms, cols, ring[0], ring[1], ring[2], paint, end)
				_tri(verts, norms, cols, ring[0], ring[2], ring[3], paint, end)
			if i > 0:
				var hints := [radial, Vector3.RIGHT * side, -radial, Vector3.LEFT * side]
				for j in 4:
					var k := (j + 1) % 4
					var color := trim if j == 2 else paint
					_tri(verts, norms, cols, prev[j], prev[k], ring[k], color, hints[j])
					_tri(verts, norms, cols, prev[j], ring[k], ring[j], color, hints[j])
			prev = ring


static func _block(b: Dictionary, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, door: Dictionary = {}, panel: Array = []) -> void:
	if b.has("mudguards"):
		_mudguards(b["mudguards"], b["cab_half"], verts, norms, cols)
		return
	var xr: Array = b["x"]
	var zr: Array = b["z"]
	var yr: Array = b["y"]
	var x0: float = xr[0]
	var x1: float = xr[1]
	var z0: float = zr[0]
	var z1: float = zr[1]
	var y0: float = yr[0]
	var y1: float = yr[1]
	var inset: Array = b.get("in", [0.0, 0.0, 0.0])
	var tx0: float = x0 + float(inset[2])
	var tx1: float = x1 - float(inset[2])
	var tz0: float = z0 + float(inset[0])
	var tz1: float = z1 - float(inset[1])
	var r: float = minf(float(b.get("r", 0.0)), minf((x1 - x0) * 0.5, (z1 - z0) * 0.5) - 0.001)
	r = maxf(r, 0.0)
	var steps := ARC_STEPS if r >= 0.01 else 0
	var rt := minf(r, minf((tx1 - tx0) * 0.5, (tz1 - tz0) * 0.5) - 0.001)
	rt = maxf(rt, 0.0)
	var wins: Array = b.get("win", [])
	var cut_list: Array = []
	for w in wins:
		for e in w:
			var z: float = e
			if z > z0 + r + 0.005 and z < z1 - r - 0.005 and not cut_list.has(z):
				cut_list.append(z)
	var door_tag := 0
	if not door.is_empty() and y0 >= float(door["sill"]) - 0.001 and y1 <= float(door["top"]) + 0.001:
		var side: float = door["side"]
		var edge := x1 if side > 0.0 else -x0
		var front: float = door["front"]
		var rear: float = door["rear"]
		if edge > absf(float(door["hinge"].x)) - 0.24 and front > z0 + r and rear < z1 - r:
			door_tag = 1 if side > 0.0 else 3
			for z: float in [front, front + 0.009, rear - 0.009, rear]:
				if not cut_list.has(z):
					cut_list.append(z)
	cut_list.sort()
	var cb := PackedFloat32Array()
	var ct := PackedFloat32Array()
	for z: float in cut_list:
		cb.append(z)
		var along := (z - z0 - r) / maxf(z1 - z0 - 2.0 * r, 0.001)
		ct.append(lerpf(tz0 + rt, tz1 - rt, along))
	var tags := PackedInt32Array()
	var tags2 := PackedInt32Array()
	var base := _ring(x0, x1, z0, z1, r, steps, cb, tags)
	var top := _ring(tx0, tx1, tz0, tz1, rt, steps, ct, tags2)
	var n := base.size()
	var shade: float = b.get("shade", 0.88)
	var tshade: float = b.get("tshade", 1.0)
	var lift: float = b.get("lift", 0.0)
	var side_role: String = b.get("side", "paint")
	var cx := (x0 + x1) * 0.5
	var front_role: String = b.get("front", side_role)
	if b.get("front") == "glass" and b.get("wipers", true):
		_wipers([verts, norms, cols],
			PackedVector3Array([Vector3(cx, y0, z0), Vector3(x1-r, y0, z0)]),
			PackedVector3Array([Vector3(cx, y1, tz0), Vector3(tx1-rt, y1, tz0)]))
	var back_role: String = b.get("back", side_role)
	var top_role: String = b.get("top", "paint")
	var cz := (z0 + z1) * 0.5
	var underside := role_color("trim", 1.0, 0.0)
	for i in n:
		var j := (i + 1) % n
		var pa := Vector3(base[i].x, y0, base[i].y)
		var pb := Vector3(base[j].x, y0, base[j].y)
		var ta := Vector3(top[i].x, y1, top[i].y)
		var tb := Vector3(top[j].x, y1, top[j].y)
		var tag: int = tags[i]
		var role := side_role
		match tag:
			0:
				role = front_role
			2:
				role = back_role
			1, 3:
				var mz := (base[i].y + base[j].y) * 0.5
				for w in wins:
					if mz > float(w[0]) and mz < float(w[1]):
						role = "glass"
						break
		var col := role_color(role, shade, 0.0)
		if role == "glass" and b.get("tint", false):
			col.r = 0.035
		var mid := (pa + pb) * 0.5
		var hint := Vector3(mid.x - cx, 0.0, mid.z - cz)
		if hint.length_squared() < 1e-8:
			hint = Vector3(0.0, 0.0, 1.0)
		if door_tag != 0 and (tag == door_tag or (door["paired"] and tag == 4 - door_tag)) and mid.z > float(door["front"]) and mid.z < float(door["rear"]):
			# Leave a narrow shut line at both vertical edges.
			if tag == door_tag and mid.z > float(door["front"]) + 0.009 and mid.z < float(door["rear"]) - 0.009:
				_tri(panel[0], panel[1], panel[2], pa, pb, tb, col, hint)
				_tri(panel[0], panel[1], panel[2], pa, tb, ta, col, hint)
				var lining := role_color("trim", 1.0, 0.0)
				var inset_x := Vector3(-float(door["side"]) * 0.018, 0.0, 0.0)
				if role != "glass":
					_tri(panel[0], panel[1], panel[2], pa + inset_x, pb + inset_x, tb + inset_x, lining, -hint)
					_tri(panel[0], panel[1], panel[2], pa + inset_x, tb + inset_x, ta + inset_x, lining, -hint)
		else:
			_tri(verts, norms, cols, pa, pb, tb, col, hint)
			_tri(verts, norms, cols, pa, tb, ta, col, hint)
		_tri(verts, norms, cols, Vector3(cx, y0, cz), pa, pb, underside, Vector3.DOWN)
	if top_role != "":
		var tcol := role_color(top_role, tshade, lift)
		var cen := Vector3(cx + (tx0 + tx1 - x0 - x1) * 0.5, y1, cz + (tz0 + tz1 - z0 - z1) * 0.5)
		for i in n:
			var j := (i + 1) % n
			_tri(verts, norms, cols, cen, Vector3(top[i].x, y1, top[i].y), Vector3(top[j].x, y1, top[j].y), tcol, Vector3.UP)


static func _glass_point(rail: PackedVector3Array, x: float) -> Vector3:
	var d := absf(x) * (rail[-1].x - rail[0].x)
	for i in range(1, rail.size()):
		var end := rail[i].x - rail[0].x
		if d <= end:
			var p := rail[i].lerp(rail[i-1], (end-d) / (rail[i].x - rail[i-1].x))
			p.x = rail[0].x + signf(x)*d
			return p
	return rail[-1]


static func _wipers(buf: Array, bottom: PackedVector3Array, top: PackedVector3Array) -> void:
	var slope := top[0] - bottom[0]
	var normal := slope.cross(Vector3.RIGHT).normalized()
	var scale := clampf((bottom[-1].x - bottom[0].x) / 0.78, 0.9, 1.28)
	var rise := minf(0.103 * scale, slope.length() * 0.38)
	for x: float in [-0.46, 0.46]:
		var pivot := _glass_point(bottom, x + 0.29)
		var pin := pivot + normal * 0.026
		var joint := Vector3.ZERO
		var prev := Vector3.ZERO
		for i in 5:
			var u := x + (i - 2) * 0.20
			var h := (rise + (2-i) * 0.009) / slope.length()
			var p := _glass_point(bottom, u).lerp(_glass_point(top, u), h) + normal * 0.014
			if i > 0:
				_wiper_bar(buf, prev, p, normal, 0.031*scale, 0.019, Color("#101319"))
			if i == 2:
				joint = p + normal * 0.014
			prev = p
		var elbow := pin.lerp(joint, 0.32) + slope.normalized()*0.024
		_wiper_bar(buf, pin, elbow, normal, 0.035*scale, 0.022, Color("#242831"))
		_wiper_bar(buf, elbow, joint, normal, 0.022*scale, 0.016, Color("#353942"))
		_wiper_bar(buf, pivot, pin, Vector3.RIGHT, 0.047*scale, 0.048*scale, Color("#171a20"))
		_wiper_bar(buf, joint-Vector3.RIGHT*0.033, joint+Vector3.RIGHT*0.033, normal,
			0.04*scale, 0.024, Color("#202329"))


static func _wiper_bar(buf: Array, a: Vector3, b: Vector3, up: Vector3, width: float, depth: float, tint: Color) -> void:
	var axis := (b-a).normalized()
	var u := axis.cross(up).normalized() * (width*0.5)
	var v := u.cross(axis).normalized() * (depth*0.5)
	var offsets := [u+v, v-u, -u-v, u-v]
	for i in 4:
		var p: Vector3 = offsets[i]
		var q: Vector3 = offsets[(i+1)%4]
		var face := tint.lightened(0.14) if i == 0 else tint
		_tri(buf[0], buf[1], buf[2], a+p, a+q, b+q, face, p+q)
		_tri(buf[0], buf[1], buf[2], a+p, b+q, b+p, face, p+q)
		_tri(buf[0], buf[1], buf[2], a, a+p, a+q, tint, -axis)
		_tri(buf[0], buf[1], buf[2], b, b+p, b+q, tint, axis)


static func _decals(decals: Array, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var placed: Array = []
	for d in decals:
		if d.has("plane"):
			_plane_decal(d, verts, norms, cols)
			continue
		var y: float = d["y"]
		var rect := Rect2()
		var pts := PackedVector2Array()
		if d.has("rect"):
			var rc: Array = d["rect"]
			var x0: float = rc[0]
			var z0: float = rc[1]
			var x1: float = rc[2]
			var z1: float = rc[3]
			rect = Rect2(x0, z0, x1 - x0, z1 - z0)
			var r: float = minf(float(d.get("r", 0.0)), minf((x1 - x0) * 0.5, (z1 - z0) * 0.5))
			if r < 0.01:
				pts = PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])
			else:
				var tg := PackedInt32Array()
				pts = _ring(x0, x1, z0, z1, r, 3, PackedFloat32Array(), tg)
		else:
			var c: Array = d["circle"]
			var rad: float = c[2]
			rect = Rect2(float(c[0]) - rad, float(c[1]) - rad, rad * 2.0, rad * 2.0)
			for i in 14:
				var ang := TAU * float(i) / 14.0
				pts.append(Vector2(float(c[0]) + cos(ang) * rad, float(c[1]) + sin(ang) * rad))
		var layer := 1
		for e in placed:
			if absf(float(e[0]) - y) < 0.003 and (e[1] as Rect2).intersects(rect):
				layer = maxi(layer, int(e[2]) + 1)
		placed.append([y, rect, layer])
		var yy := y + DECAL_STEP * float(layer)
		var col := role_color(String(d["role"]), float(d.get("shade", 1.0)), float(d.get("lift", 0.0)))
		var cen := Vector2.ZERO
		for p in pts:
			cen += p
		cen /= float(pts.size())
		var cv := Vector3(cen.x, yy, cen.y)
		for i in pts.size():
			var j := (i + 1) % pts.size()
			_tri(verts, norms, cols, cv, Vector3(pts[i].x, yy, pts[i].y), Vector3(pts[j].x, yy, pts[j].y), col, Vector3.UP)


static func _plane_decal(d: Dictionary, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray) -> void:
	var pts: Array = d["pts"]
	var off: float = d["off"]
	var along_x: bool = d["plane"] == "x"
	var col := role_color(String(d["role"]), float(d.get("shade", 1.0)), float(d.get("lift", 0.0)))
	var sides: Array = [off, -off] if (along_x and d.get("both", false)) else [off]
	for o: float in sides:
		var hint := Vector3(signf(o), 0.0, 0.0) if along_x else Vector3(0.0, 0.0, signf(o))
		var v: Array = []
		for p in pts:
			var u: float = p[0]
			var h: float = p[1]
			v.append(Vector3(o, h, u) if along_x else Vector3(u, h, o))
		for i in range(1, v.size() - 1):
			_tri(verts, norms, cols, v[0], v[i], v[i + 1], col, hint)
