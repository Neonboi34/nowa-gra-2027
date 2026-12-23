class_name RoadDetail
extends RefCounted

const LANE_LAYERS := ["road", "sidewalk", "curb"]
const CELL := 64.0
const LOCAL_CELL := 8.0
const REACH := 14.0
const LANE_W := 3.3
const MIN_DECAL_W := 4.5
const LIFT := 0.035
const STREET_FAR := 45.0
const STREET_NEAR := 9.0
const TRI_CELL := 8.0
const MANHOLE := 0
const GRATE := 1
const COVER := 2
const KINDS := 3
const MANHOLE_R := 0.5
const GRATE_HALF := Vector2(0.5, 0.26)
const COVER_HALF := 0.35

static var _state: Dictionary = {}
static var _meshes: Array[ArrayMesh] = []
static var _material: StandardMaterial3D


static func set_roads(roads: Dictionary) -> void:
	var edges: Array = roads.get("edges", [])
	var segs := PackedFloat32Array()
	var grid := {}
	var degree := {}
	for i in edges.size():
		var e: Dictionary = edges[i]
		var pts: Array = e["pts"]
		var half := float(e["w"]) * 0.5
		var pad := half + 5.0
		degree[int(e.get("a", -1))] = int(degree.get(int(e.get("a", -1)), 0)) + 1
		degree[int(e.get("b", -1))] = int(degree.get(int(e.get("b", -1)), 0)) + 1
		for j in pts.size() - 1:
			var ax := float(pts[j][0])
			var az := float(pts[j][1])
			var bx := float(pts[j + 1][0])
			var bz := float(pts[j + 1][1])
			if ax == bx and az == bz:
				continue
			var id := segs.size() / 6
			segs.append_array(PackedFloat32Array([ax, az, bx, bz, half, float(i)]))
			var x0 := int(floor((minf(ax, bx) - pad) / CELL))
			var x1 := int(floor((maxf(ax, bx) + pad) / CELL))
			var z0 := int(floor((minf(az, bz) - pad) / CELL))
			var z1 := int(floor((maxf(az, bz) + pad) / CELL))
			for cx in range(x0, x1 + 1):
				for cz in range(z0, z1 + 1):
					var key := Vector2i(cx, cz)
					if not grid.has(key):
						grid[key] = []
					(grid[key] as Array).append(id)
	var juncs := PackedFloat32Array()
	var nodes: Array = roads.get("nodes", [])
	var jr: Array = roads.get("jr", [])
	for n in nodes.size():
		if int(degree.get(n, 0)) >= 3:
			var r := float(jr[n]) if n < jr.size() else 8.0
			juncs.append_array(PackedFloat32Array([float(nodes[n][0]), float(nodes[n][1]), r * 0.9]))
	_state = {"segs": segs, "grid": grid, "edges": edges, "juncs": juncs}


static func street_walls(ring: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := ring.size()
	if _state.is_empty() or n < 3:
		return out
	var lo := ring[0]
	var hi := ring[0]
	var area := 0.0
	var longest := 0.0
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		lo = lo.min(a)
		hi = hi.max(a)
		area += a.cross(b)
		longest = maxf(longest, a.distance_to(b))
	var segs: PackedFloat32Array = _state["segs"]
	var grid: Dictionary = _state["grid"]
	var ids := {}
	for cx in range(floori((lo.x - STREET_FAR) / CELL), floori((hi.x + STREET_FAR) / CELL) + 1):
		for cz in range(floori((lo.y - STREET_FAR) / CELL), floori((hi.y + STREET_FAR) / CELL) + 1):
			for id: int in grid.get(Vector2i(cx, cz), []):
				ids[id] = true
	var side := 1.0 if area >= 0.0 else -1.0
	var best := STREET_FAR
	var gaps := PackedFloat32Array()
	for i in n:
		var a := ring[i]
		var e := ring[(i + 1) % n] - a
		var ln := e.length()
		var gap := INF
		if ln >= maxf(4.0, longest * 0.4):
			var out_dir := Vector2(e.y, -e.x) / ln * side
			var mid := a + e * 0.5
			for id: int in ids:
				var at := Geometry2D.get_closest_point_to_segment(mid, Vector2(segs[id * 6], segs[id * 6 + 1]), Vector2(segs[id * 6 + 2], segs[id * 6 + 3]))
				var d := at.distance_to(mid)
				if d > 0.1 and (at - mid).dot(out_dir) >= d * 0.7:
					gap = minf(gap, d - segs[id * 6 + 4])
		gaps.append(gap)
		if gap < best:
			best = gap
			out.clear()
			out.append(i)
	for i in n:
		if gaps[i] <= STREET_NEAR and i != out[0]:
			out.append(i)
	return out


static func chunk_ctx(origin: Array, size: float) -> Dictionary:
	var st := _state
	if st.is_empty():
		return {}
	var ox := float(origin[0])
	var oz := float(origin[1])
	var segs: PackedFloat32Array = st["segs"]
	var grid: Dictionary = st["grid"]
	var rows := PackedFloat32Array()
	var seen := {}
	var edge_ids := {}
	for cx in range(int(floor((ox - REACH) / CELL)), int(floor((ox + size + REACH) / CELL)) + 1):
		for cz in range(int(floor((oz - REACH) / CELL)), int(floor((oz + size + REACH) / CELL)) + 1):
			for id: int in grid.get(Vector2i(cx, cz), []):
				if seen.has(id):
					continue
				seen[id] = true
				for k in 6:
					rows.append(segs[id * 6 + k])
				edge_ids[int(segs[id * 6 + 5])] = true
	if rows.is_empty():
		return {}
	var all_j: PackedFloat32Array = st["juncs"]
	var juncs := PackedFloat32Array()
	for k in all_j.size() / 3:
		var jx := all_j[k * 3]
		var jz := all_j[k * 3 + 1]
		if jx > ox - 30.0 and jx < ox + size + 30.0 and jz > oz - 30.0 and jz < oz + size + 30.0:
			juncs.append_array(PackedFloat32Array([jx, jz, all_j[k * 3 + 2]]))
	var ids: Array = edge_ids.keys()
	ids.sort()
	var local := {}
	for i in rows.size() / 6:
		var pad := rows[i * 6 + 4] + 7.5
		for gx in range(int(floor((minf(rows[i * 6], rows[i * 6 + 2]) - pad) / LOCAL_CELL)), int(floor((maxf(rows[i * 6], rows[i * 6 + 2]) + pad) / LOCAL_CELL)) + 1):
			for gz in range(int(floor((minf(rows[i * 6 + 1], rows[i * 6 + 3]) - pad) / LOCAL_CELL)), int(floor((maxf(rows[i * 6 + 1], rows[i * 6 + 3]) + pad) / LOCAL_CELL)) + 1):
				var key := Vector2i(gx, gz)
				if not local.has(key):
					local[key] = []
				(local[key] as Array).append(i)
	return {"rows": rows, "grid": local, "juncs": juncs, "edges": ids, "cache": {}, "all_edges": st["edges"], "ox": ox, "oz": oz, "size": size}


static func _near_junction(ctx: Dictionary, x: float, z: float, extra: float) -> bool:
	var j: PackedFloat32Array = ctx["juncs"]
	for k in j.size() / 3:
		var r := j[k * 3 + 2] + extra
		var dx := x - j[k * 3]
		var dz := z - j[k * 3 + 1]
		if dx * dx + dz * dz < r * r:
			return true
	return false


static func lane_params(ctx: Dictionary, x: float, z: float) -> PackedFloat32Array:
	var rows: PackedFloat32Array = ctx["rows"]
	var best := -1
	var best_score := 7.0
	var cand: Array = (ctx["grid"] as Dictionary).get(Vector2i(int(floor(x / LOCAL_CELL)), int(floor(z / LOCAL_CELL))), [])
	for i: int in cand:
		var ax := rows[i * 6]
		var az := rows[i * 6 + 1]
		var ex := rows[i * 6 + 2] - ax
		var ez := rows[i * 6 + 3] - az
		var l2 := ex * ex + ez * ez
		var t := clampf(((x - ax) * ex + (z - az) * ez) / l2, 0.0, 1.0)
		var dx := x - (ax + ex * t)
		var dz := z - (az + ez * t)
		var score := sqrt(dx * dx + dz * dz) - rows[i * 6 + 4]
		if score < best_score:
			best_score = score
			best = i
	if best < 0:
		return PackedFloat32Array()
	var ax := rows[best * 6]
	var az := rows[best * 6 + 1]
	var d := Vector2(rows[best * 6 + 2] - ax, rows[best * 6 + 3] - az).normalized()
	var jn := 1.0 if _near_junction(ctx, x, z, 0.0) else 0.0
	return PackedFloat32Array([ax, az, d.x, d.y, rows[best * 6 + 4], jn])


static func lane_color(prm: PackedFloat32Array, x: float, z: float) -> Color:
	if prm.is_empty():
		return Color(0.0, 0.0, 0.5, 0.0)
	var s := (x - prm[0]) * -prm[3] + (z - prm[1]) * prm[2]
	var ang := atan2(prm[3], prm[2])
	if ang < 0.0:
		ang += PI
	if ang >= PI:
		ang -= PI
	var q := clampi(int(ang / PI * 65535.0), 0, 65535)
	var code := 0.1 + minf(prm[4], 12.0) * 0.03 + (0.5 if prm[5] > 0.5 else 0.0)
	return Color(float(q >> 8) / 255.0, float(q & 255) / 255.0, clampf(s / 32.0 + 0.5, 0.0, 1.0), code)


static func lane_paint(ctx: Dictionary, cols: PackedColorArray, verts: PackedVector3Array, flat: Array, t: int) -> void:
	var ox: float = ctx["ox"]
	var oz: float = ctx["oz"]
	var cx := (float(flat[t * 6]) + float(flat[t * 6 + 2]) + float(flat[t * 6 + 4])) / 3.0 + ox
	var cz := (float(flat[t * 6 + 1]) + float(flat[t * 6 + 3]) + float(flat[t * 6 + 5])) / 3.0 + oz
	var ck := Vector2i(int(floorf(cx * 2.0)), int(floorf(cz * 2.0)))
	var cache: Dictionary = ctx["cache"]
	var prm: PackedFloat32Array
	if cache.has(ck):
		prm = cache[ck]
	else:
		prm = lane_params(ctx, cx, cz)
		cache[ck] = prm
	if prm.is_empty():
		for i in range(cols.size(), verts.size()):
			cols.append(Color(0.0, 0.0, 0.5, 0.0))
		return
	var base := lane_color(prm, prm[0], prm[1])
	var px := prm[0] - ox
	var pz := prm[1] - oz
	for i in range(cols.size(), verts.size()):
		var s := (verts[i].x - px) * -prm[3] + (verts[i].z - pz) * prm[2]
		cols.append(Color(base.r, base.g, clampf(s / 32.0 + 0.5, 0.0, 1.0), base.a))


static func _hash(a: int, b: int) -> float:
	var x := a * 374761393 + b * 668265263
	x = (x ^ (x >> 13)) * 1274126177
	x = x ^ (x >> 16)
	return float(x & 0xFFFFFF) / 16777216.0


static func _flat(data: Dictionary, layer: String) -> Array:
	var layers: Dictionary = data.get("layers", {})
	var flat: Array = layers.get(layer, []) if layers.has(layer) else data.get(layer, [])
	if layer == "curb" and layers.has("sidewalk_end"):
		flat = flat + layers["sidewalk_end"]
	return flat


static func _index(flat: Array) -> Dictionary:
	var grid := {}
	for t in flat.size() / 6:
		var x0 := minf(float(flat[t * 6]), minf(float(flat[t * 6 + 2]), float(flat[t * 6 + 4])))
		var x1 := maxf(float(flat[t * 6]), maxf(float(flat[t * 6 + 2]), float(flat[t * 6 + 4])))
		var z0 := minf(float(flat[t * 6 + 1]), minf(float(flat[t * 6 + 3]), float(flat[t * 6 + 5])))
		var z1 := maxf(float(flat[t * 6 + 1]), maxf(float(flat[t * 6 + 3]), float(flat[t * 6 + 5])))
		for cx in range(int(floor(x0 / TRI_CELL)), int(floor(x1 / TRI_CELL)) + 1):
			for cz in range(int(floor(z0 / TRI_CELL)), int(floor(z1 / TRI_CELL)) + 1):
				var key := Vector2i(cx, cz)
				if not grid.has(key):
					grid[key] = []
				(grid[key] as Array).append(t)
	return {"grid": grid, "flat": flat}


static func inside(idx: Dictionary, p: Vector2) -> bool:
	var flat: Array = idx["flat"]
	for t: int in (idx["grid"] as Dictionary).get(Vector2i(int(floor(p.x / TRI_CELL)), int(floor(p.y / TRI_CELL))), []):
		var a := Vector2(flat[t * 6], flat[t * 6 + 1])
		var b := Vector2(flat[t * 6 + 2], flat[t * 6 + 3])
		var c := Vector2(flat[t * 6 + 4], flat[t * 6 + 5])
		var d := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
		if absf(d) < 1e-9:
			continue
		var u := ((b.y - c.y) * (p.x - c.x) + (c.x - b.x) * (p.y - c.y)) / d
		var v := ((c.y - a.y) * (p.x - c.x) + (a.x - c.x) * (p.y - c.y)) / d
		if u >= -0.001 and v >= -0.001 and u + v <= 1.001:
			return true
	return false


static func _all_inside(idx: Dictionary, pts: Array) -> bool:
	for p: Vector2 in pts:
		if not inside(idx, p):
			return false
	return true


static func _in_building(blds: Array, p: Vector2, pad: float) -> bool:
	for b: Dictionary in blds:
		var ring: Array = b.get("r", [])
		var n := ring.size() / 2
		if n < 3:
			continue
		var poly := PackedVector2Array()
		for i in n:
			poly.append(Vector2(ring[i * 2], ring[i * 2 + 1]))
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
		if pad > 0.0:
			for i in n:
				var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % n])
				if q.distance_to(p) < pad:
					return true
	return false


static func _anchors(pts: Array, seed_a: int, seed_b: int, base: float, spread: float) -> Array:
	var out := []
	var k := 0
	var next := base * _hash(seed_a, seed_b + 7919)
	var walked := 0.0
	for j in pts.size() - 1:
		var a := Vector2(pts[j][0], pts[j][1])
		var b := Vector2(pts[j + 1][0], pts[j + 1][1])
		var len := a.distance_to(b)
		if len < 0.001:
			continue
		var d := (b - a) / len
		while next <= walked + len:
			out.append([a + d * (next - walked), d, k])
			k += 1
			next += base + spread * _hash(seed_a + k * 31, seed_b + 17)
		walked += len
	return out


static func _emit(buf: PackedFloat32Array, wx: float, wz: float, yaw: float, lh: float, ox: float, oz: float) -> void:
	var y := lh
	var n := Vector3.UP
	if Terrain.loaded():
		y += Terrain.height(wx, wz)
		n = Terrain.normal(wx, wz, 2.0)
	var basis := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw)
	var o := Vector3(wx - ox, y, wz - oz)
	buf.append_array(PackedFloat32Array([
		basis.x.x, basis.y.x, basis.z.x, o.x,
		basis.x.y, basis.y.y, basis.z.y, o.y,
		basis.x.z, basis.y.z, basis.z.z, o.z]))


static func _rect(c: Vector2, d: Vector2, hx: float, hz: float) -> Array:
	var p := Vector2(-d.y, d.x)
	return [c, c + d * hx + p * hz, c + d * hx - p * hz, c - d * hx + p * hz, c - d * hx - p * hz]


static func _on_bridge(bridges: Array, p: Vector2) -> bool:
	for b: Array in bridges:
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(float(b[0]), float(b[1])), Vector2(float(b[2]), float(b[3])))
		if q.distance_to(p) < float(b[4]) * 0.5 + 6.0:
			return true
	return false


static func build(data: Dictionary, ctx: Dictionary) -> Dictionary:
	var out := {}
	if ctx.is_empty():
		return out
	var ox: float = ctx["ox"]
	var oz: float = ctx["oz"]
	var size: float = ctx["size"]
	var road := _index(_flat(data, "road"))
	if (road["flat"] as Array).is_empty():
		return out
	var curb := _index(_flat(data, "curb"))
	var walk := _index(_flat(data, "sidewalk"))
	var blds: Array = data.get("buildings", [])
	var all_edges: Array = ctx["all_edges"]
	var bufs: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var lh_road: float = Mats.LAYER_HEIGHT["road"] + LIFT
	var lh_walk: float = Mats.LAYER_HEIGHT["sidewalk"] + LIFT
	var lo := Vector2(ox, oz)
	var hi := lo + Vector2(size, size)
	var bridges: Array = data.get("bridges", [])
	var placed: Array[Vector2] = []
	for eid: int in ctx["edges"]:
		var e: Dictionary = all_edges[eid]
		var w := float(e["w"])
		if w < MIN_DECAL_W:
			continue
		var pts: Array = e["pts"]
		var half := w * 0.5
		var sa := int(roundf(float(pts[0][0]) * 10.0))
		var sb := int(roundf(float(pts[0][1]) * 10.0))
		var nl := clampi(roundi(w / LANE_W), 1, 6)
		for an: Array in _anchors(pts, sa, sb, 40.0, 30.0):
			var d: Vector2 = an[1]
			var n := Vector2(-d.y, d.x)
			var lane := int(_hash(sa + an[2], sb + 3) * float(nl))
			var c: Vector2 = an[0] + n * (-half + (float(lane) + 0.5) * w / float(nl))
			if c.x < lo.x or c.x >= hi.x or c.y < lo.y or c.y >= hi.y:
				continue
			if _near_junction(ctx, c.x, c.y, 1.5) or _too_close(placed, c, 12.0):
				continue
			var loc := c - lo
			if not _all_inside(road, _rect(loc, Vector2.RIGHT, MANHOLE_R * 0.9, MANHOLE_R * 0.9)):
				continue
			if _in_building(blds, loc, 0.0) or _on_bridge(bridges, loc):
				continue
			placed.append(c)
			_emit(bufs[MANHOLE], c.x, c.y, _hash(sa + an[2], sb + 11) * TAU, lh_road, ox, oz)
		for sgn: float in [-1.0, 1.0]:
			var sk := 0 if sgn < 0.0 else 1
			for an: Array in _anchors(pts, sa + 101 * (sk + 1), sb + 53, 25.0, 10.0):
				var d: Vector2 = an[1]
				var n := Vector2(-d.y, d.x) * sgn
				var c: Vector2 = an[0] + n * (half - 0.5)
				if c.x < lo.x or c.x >= hi.x or c.y < lo.y or c.y >= hi.y:
					continue
				if _near_junction(ctx, c.x, c.y, 2.0):
					continue
				var loc := c - lo
				var kerb := inside(curb, loc + n * 0.6) or inside(curb, loc + n * 0.75) or inside(curb, loc + n * 0.9)
				if not kerb or not _all_inside(road, _rect(loc, d, GRATE_HALF.x * 0.95, GRATE_HALF.y * 0.95)):
					continue
				if _too_close(placed, c, 6.0):
					continue
				placed.append(c)
				_emit(bufs[GRATE], c.x, c.y, atan2(-d.y, d.x), lh_road, ox, oz)
			for an: Array in _anchors(pts, sa + 211 * (sk + 1), sb + 97, 60.0, 40.0):
				var d: Vector2 = an[1]
				var n := Vector2(-d.y, d.x) * sgn
				var c: Vector2 = an[0] + n * (half + 1.1)
				if c.x < lo.x or c.x >= hi.x or c.y < lo.y or c.y >= hi.y:
					continue
				var loc := c - lo
				if not _all_inside(walk, _rect(loc, d, COVER_HALF * 0.95, COVER_HALF * 0.95)):
					continue
				if _in_building(blds, loc, 0.5) or _too_close(placed, c, 6.0):
					continue
				placed.append(c)
				_emit(bufs[COVER], c.x, c.y, atan2(-d.y, d.x), lh_walk, ox, oz)
	for k in KINDS:
		if not bufs[k].is_empty():
			out[k] = bufs[k]
	return out


static func _too_close(placed: Array[Vector2], c: Vector2, dist: float) -> bool:
	for p in placed:
		if p.distance_squared_to(c) < dist * dist:
			return true
	return false


static func apply(parent: Node3D, decals: Dictionary) -> void:
	for kind: int in decals:
		var buf: PackedFloat32Array = decals[kind]
		if buf.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh(kind)
		mm.instance_count = buf.size() / 12
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.6
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material


static func mesh(kind: int) -> ArrayMesh:
	if _meshes.is_empty():
		_meshes = [_manhole_mesh(), _grate_mesh(), _cover_mesh()]
	return _meshes[kind]


static func _finish(verts: PackedVector3Array, cols: PackedColorArray) -> ArrayMesh:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _quad(verts: PackedVector3Array, cols: PackedColorArray, a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	for p: Vector2 in [a, b, c, a, c, d]:
		verts.append(Vector3(p.x, 0.0, p.y))
		cols.append(col)


static func _box(verts: PackedVector3Array, cols: PackedColorArray, x0: float, z0: float, x1: float, z1: float, col: Color) -> void:
	_quad(verts, cols, Vector2(x0, z0), Vector2(x0, z1), Vector2(x1, z1), Vector2(x1, z0), col)


static func _manhole_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var iron := Color(0.14, 0.135, 0.13)
	var rings := [
		[0.0, 0.11, 8, 0.0, 0.0],
		[0.11, 0.25, 16, 0.045, 0.0],
		[0.25, 0.36, 24, -0.04, 0.5],
		[0.36, 0.415, 32, 0.03, 0.0],
		[0.415, 0.435, 32, -0.1, 0.0],
		[0.435, MANHOLE_R, 32, 0.04, 0.0],
	]
	for ri in rings.size():
		var ring: Array = rings[ri]
		var r0: float = ring[0]
		var r1: float = ring[1]
		var segs: int = ring[2]
		var contrast: float = ring[3]
		var phase: float = ring[4]
		for i in segs:
			var a0 := TAU * (float(i) + phase) / float(segs)
			var a1 := TAU * (float(i) + 1.0 + phase) / float(segs)
			var wear := (_hash(i * 7 + 3, ri * 11 + 1) - 0.5) * 0.035
			var tone := 0.5 + wear if ri == 4 else 1.0 + wear + (contrast if i % 2 == 0 else 0.0)
			var col := Color(iron.r * tone * 1.02, iron.g * tone, iron.b * tone * 0.97)
			_quad(verts, cols, Vector2(cos(a0), sin(a0)) * r0, Vector2(cos(a0), sin(a0)) * r1, Vector2(cos(a1), sin(a1)) * r1, Vector2(cos(a1), sin(a1)) * r0, col)
	return _finish(verts, cols)


static func _grate_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var hx := GRATE_HALF.x
	var hz := GRATE_HALF.y
	var fr := 0.07
	var frame := Color(0.26, 0.25, 0.23)
	_box(verts, cols, -hx, -hz, hx, -hz + fr, frame)
	_box(verts, cols, -hx, hz - fr, hx, hz, frame)
	_box(verts, cols, -hx, -hz + fr, -hx + fr, hz - fr, frame)
	_box(verts, cols, hx - fr, -hz + fr, hx, hz - fr, frame)
	var bars := 7
	var span := (hx - fr) * 2.0
	for i in bars:
		var x0 := -hx + fr + span * float(i) / float(bars)
		var x1 := -hx + fr + span * float(i + 1) / float(bars)
		_box(verts, cols, x0, -hz + fr, x1, hz - fr, Color(0.05, 0.05, 0.05) if i % 2 == 0 else Color(0.22, 0.21, 0.2))
	return _finish(verts, cols)


static func _cover_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var h := COVER_HALF
	var fr := 0.06
	var frame := Color(0.3, 0.29, 0.27)
	_box(verts, cols, -h, -h, h, -h + fr, frame)
	_box(verts, cols, -h, h - fr, h, h, frame)
	_box(verts, cols, -h, -h + fr, -h + fr, h - fr, frame)
	_box(verts, cols, h - fr, -h + fr, h, h - fr, frame)
	var cell := (h - fr) * 2.0 / 3.0
	for i in 3:
		for j in 3:
			var col := Color(0.2, 0.19, 0.18) if (i + j) % 2 == 0 else Color(0.27, 0.26, 0.24)
			_box(verts, cols, -h + fr + cell * i, -h + fr + cell * j, -h + fr + cell * (i + 1), -h + fr + cell * (j + 1), col)
	return _finish(verts, cols)
