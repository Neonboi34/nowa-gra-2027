class_name MapEdits
extends RefCounted

const VERSION := 1
const CHUNK := 256.0
const PROP_KINDS := {
	"bench": 0, "street_lamp": 1, "park_lamp": 2, "bush": 3, "flower_bed": 4,
	"bin": 5, "litter": 6, "rock": 7, "tuft": 8, "wildflowers": 9,
	"grave": 10, "gate": 11, "fence": 12, "wall": 13, "grass": 14, "trash_bag": 15, "container": 16, "hydrant": 17,
	"shrine": 18, "carpet_beater": 19, "playground": 20, "hay_bale": 21, "woodpile": 22, "power_pole": 23,
	"sign": 24, "pallet": 25,
	"garage_brick": 50, "garage_tin": 51, "garage_double": 52, "decor_slot": 53,
}
const TREE_KINDS := {"tree": 0, "tree_alt": 1}
const URBAN := ["residential", "tertiary", "secondary", "primary", "unclassified"]
const SNAP_NODE := 0.75
const SNAP_EDGE := 1.0
const SPLIT_MARGIN := 2.0
const NEW_JR := 6.0
const PIECE := 4.0
const EDGE_GRID := 32.0
const NODE_GRID := 8.0
const STRIP_REACH := 3.5
const SIDEWALK_W := 2.5
const CURB_W := 0.25
const GROUPS := ["roads", "buildings", "props", "markers"]

var d: Dictionary = {}
var region_dir := ""
var last_path := ""


func _init() -> void:
	d = empty_dict()


static func empty_dict() -> Dictionary:
	return {
		"version": VERSION,
		"roads": {"del": [], "add": []},
		"buildings": {"del": [], "add": []},
		"props": {"del": [], "add": []},
		"markers": [],
		"next_id": 1,
	}


static func load_for(dir: String) -> MapEdits:
	var e := MapEdits.new()
	e.region_dir = dir
	var res_path := dir.path_join("edits.json")
	var usr := e.user_path()
	var order := [res_path, usr] if OS.has_feature("editor") else [usr, res_path]
	for p in order:
		if FileAccess.file_exists(p):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if parsed is Dictionary:
				e.from_dict(parsed)
				e.last_path = p
				break
	return e


func user_path() -> String:
	return "user://edits/%s/%s/edits.json" % [region_dir.get_base_dir().get_file(), region_dir.get_file()]


func save_path() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path(region_dir.path_join("edits.json"))
	return user_path()


func save() -> bool:
	var path := save_path()
	if not OS.has_feature("editor"):
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t") + "\n")
	f.close()
	last_path = path
	return true


static func _arr(v: Variant) -> Array:
	return (v as Array).duplicate(true) if v is Array else []


func from_dict(src: Dictionary) -> void:
	d = empty_dict()
	for g in ["roads", "buildings", "props"]:
		var sg: Dictionary = src.get(g, {}) if src.get(g) is Dictionary else {}
		d[g] = {"del": _arr(sg.get("del")), "add": _arr(sg.get("add"))}
	for r in d["roads"]["add"]:
		r["ow"] = int(r.get("ow", 0))
	d["markers"] = _arr(src.get("markers"))
	d["next_id"] = int(src.get("next_id", 1))


func to_dict() -> Dictionary:
	var out := d.duplicate(true)
	out["version"] = VERSION
	return out


func snapshot() -> Dictionary:
	return d.duplicate(true)


func restore(snap: Dictionary) -> void:
	from_dict(snap)


func new_id(prefix: String) -> String:
	var n := int(d["next_id"])
	d["next_id"] = n + 1
	return "%s%d" % [prefix, n]


func is_empty() -> bool:
	for g in ["roads", "buildings", "props"]:
		if not (d[g]["del"] as Array).is_empty() or not (d[g]["add"] as Array).is_empty():
			return false
	return (d["markers"] as Array).is_empty()


func items(group: String) -> Array:
	if group == "markers":
		return d["markers"]
	return d[group]["add"]


func find(group: String, id: String) -> Dictionary:
	for it in items(group):
		if it["id"] == id:
			return it
	return {}


func remove(group: String, id: String) -> bool:
	var list := items(group)
	for i in list.size():
		if list[i]["id"] == id:
			list.remove_at(i)
			return true
	return false


func mark_deleted(group: String, key: String) -> void:
	var list: Array = d[group]["del"]
	if not list.has(key):
		list.append(key)


func is_deleted(group: String, key: String) -> bool:
	return (d[group]["del"] as Array).has(key)


func add_road(pts: Array, w: float, cls: String, ow: int, road_name: String) -> String:
	var id := new_id("r")
	items("roads").append({"id": id, "pts": pts, "w": w, "cls": cls, "ow": ow, "name": road_name})
	return id


func add_building(ring: Array, h: float, kind: String) -> String:
	var id := new_id("b")
	items("buildings").append({"id": id, "ring": ring, "h": h, "k": kind})
	return id


func add_prop(x: float, z: float, yaw: float, kind: String, s: float) -> String:
	var id := new_id("p")
	items("props").append({"id": id, "x": x, "z": z, "yaw": yaw, "kind": kind, "s": s})
	return id


func add_marker(type: String, marker_name: String, x: float, z: float, yaw: float) -> String:
	if type == "player_spawn":
		var list := items("markers")
		for i in range(list.size() - 1, -1, -1):
			if list[i]["type"] == "player_spawn":
				list.remove_at(i)
	var id := new_id("m")
	items("markers").append({"id": id, "type": type, "name": marker_name, "x": x, "z": z, "yaw": yaw})
	return id


func spawn_point() -> Array:
	for m in d["markers"]:
		if m["type"] == "player_spawn":
			return [float(m["x"]), float(m["z"])]
	return []


static func v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func chunk_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / CHUNK)), int(floor(p.y / CHUNK)))


static func chunks_in_rect(r: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a := chunk_of(r.position)
	var b := chunk_of(r.end)
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			out.append(Vector2i(x, z))
	return out


static func chunks_for_points(pts: Array, grow: float) -> Array[Vector2i]:
	if pts.is_empty():
		return []
	var first := v2(pts[0])
	var r := Rect2(first, Vector2.ZERO)
	for p in pts:
		r = r.expand(v2(p))
	return chunks_in_rect(r.grow(grow))


static func empty_chunk(k: Vector2i) -> Dictionary:
	return {"cx": k.x, "cz": k.y, "origin": [float(k.x) * CHUNK, float(k.y) * CHUNK], "size": CHUNK,
		"layers": {}, "buildings": [], "props": [], "trees": []}


static func edge_key(pts: Array) -> String:
	var a := Vector2(snappedf(float(pts[0][0]), 0.5), snappedf(float(pts[0][1]), 0.5))
	var last: Array = pts[pts.size() - 1]
	var b := Vector2(snappedf(float(last[0]), 0.5), snappedf(float(last[1]), 0.5))
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var t := a
		a = b
		b = t
	return "%.1f,%.1f|%.1f,%.1f|%d" % [a.x, a.y, b.x, b.y, pts.size()]


static func building_key(k: Vector2i, ring: Array) -> String:
	var n := ring.size() / 2
	var c := Vector2.ZERO
	for i in n:
		c += Vector2(float(ring[i * 2]), float(ring[i * 2 + 1]))
	if n > 0:
		c /= float(n)
	c += Vector2(k) * CHUNK
	return "%d,%d|%.1f,%.1f" % [k.x, k.y, snappedf(c.x, 0.5), snappedf(c.y, 0.5)]


static func prop_key(k: Vector2i, x: float, z: float, tag: String) -> String:
	var wx := x + float(k.x) * CHUNK
	var wz := z + float(k.y) * CHUNK
	return "%d,%d|%.1f,%.1f|%s" % [k.x, k.y, snappedf(wx, 0.1), snappedf(wz, 0.1), tag]


static func _cell(p: Vector2, s: float) -> Vector2i:
	return Vector2i(int(floor(p.x / s)), int(floor(p.y / s)))


static func _grid_add(grid: Dictionary, idx: int, pts: Array) -> void:
	var seen := {}
	for p in pts:
		var c := _cell(v2(p), EDGE_GRID)
		if not seen.has(c):
			seen[c] = true
			if not grid.has(c):
				grid[c] = []
			grid[c].append(idx)


func apply_roads(base: Dictionary) -> Dictionary:
	var out := base.duplicate()
	var del_keys: Array = d["roads"]["del"]
	var add: Array = d["roads"]["add"]
	if del_keys.is_empty() and add.is_empty():
		return out
	var del_set := {}
	for k in del_keys:
		del_set[k] = true
	var nodes: Array = (base.get("nodes", []) as Array).duplicate()
	var jr: Array = (base.get("jr", []) as Array).duplicate()
	while jr.size() < nodes.size():
		jr.append(0.0)
	var edges: Array = []
	var grid := {}
	for e in base.get("edges", []):
		if del_set.has(edge_key(e["pts"])):
			continue
		_grid_add(grid, edges.size(), e["pts"])
		edges.append(e)
	var ngrid := {}
	if not add.is_empty():
		for i in nodes.size():
			_ngrid_add(ngrid, i, v2(nodes[i]))
	var ctx := {"nodes": nodes, "jr": jr, "edges": edges, "grid": grid, "ngrid": ngrid}
	for item in add:
		_add_overlay_edge(item, ctx)
	out["nodes"] = nodes
	out["jr"] = jr
	out["edges"] = edges
	return out


static func _ngrid_add(ngrid: Dictionary, idx: int, p: Vector2) -> void:
	var c := _cell(p, NODE_GRID)
	if not ngrid.has(c):
		ngrid[c] = []
	ngrid[c].append(idx)


static func _add_overlay_edge(item: Dictionary, ctx: Dictionary) -> void:
	var src: Array = item["pts"]
	if src.size() < 2:
		return
	var s := _resolve(v2(src[0]), ctx)
	var t := _resolve(v2(src[src.size() - 1]), ctx)
	if s[0] == t[0] and src.size() < 3:
		return
	var pts: Array = []
	for p in src:
		pts.append([float(p[0]), float(p[1])])
	var sp: Vector2 = s[1]
	var tp: Vector2 = t[1]
	pts[0] = [sp.x, sp.y]
	pts[pts.size() - 1] = [tp.x, tp.y]
	var edges: Array = ctx["edges"]
	_grid_add(ctx["grid"], edges.size(), pts)
	edges.append({"a": s[0], "b": t[0], "w": float(item.get("w", 7.0)), "cls": String(item.get("cls", "residential")),
		"name": String(item.get("name", "")), "ow": int(item.get("ow", 0)), "pts": pts, "ov": true, "id": String(item.get("id", ""))})


static func _resolve(p: Vector2, ctx: Dictionary) -> Array:
	var nodes: Array = ctx["nodes"]
	var ngrid: Dictionary = ctx["ngrid"]
	var nc := _cell(p, NODE_GRID)
	var best := -1
	var bd := SNAP_NODE
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i in ngrid.get(nc + Vector2i(dx, dz), []):
				var dist := v2(nodes[i]).distance_to(p)
				if dist <= bd:
					bd = dist
					best = i
	if best >= 0:
		return [best, v2(nodes[best])]
	var edges: Array = ctx["edges"]
	var grid: Dictionary = ctx["grid"]
	var gc := _cell(p, EDGE_GRID)
	var seen := {}
	var eb := -1
	var ebd := SNAP_EDGE
	var eq := Vector2.ZERO
	var eseg := 0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for ei in grid.get(gc + Vector2i(dx, dz), []):
				if seen.has(ei):
					continue
				seen[ei] = true
				var pts: Array = edges[ei]["pts"]
				for j in pts.size() - 1:
					var q := Geometry2D.get_closest_point_to_segment(p, v2(pts[j]), v2(pts[j + 1]))
					var dist := q.distance_to(p)
					if dist < ebd:
						ebd = dist
						eb = ei
						eq = q
						eseg = j
	if eb >= 0:
		var e: Dictionary = edges[eb]
		var pts: Array = e["pts"]
		if eq.distance_to(v2(pts[0])) > SPLIT_MARGIN and eq.distance_to(v2(pts[pts.size() - 1])) > SPLIT_MARGIN:
			var jr: Array = ctx["jr"]
			var n_idx := nodes.size()
			nodes.append([eq.x, eq.y])
			jr.append(NEW_JR)
			_ngrid_add(ngrid, n_idx, eq)
			var p1: Array = []
			var p2: Array = [[eq.x, eq.y]]
			for j in pts.size():
				if j <= eseg:
					p1.append(pts[j])
				else:
					p2.append(pts[j])
			p1.append([eq.x, eq.y])
			var e1 := e.duplicate()
			var e2 := e.duplicate()
			e1["pts"] = p1
			e1["b"] = n_idx
			e2["pts"] = p2
			e2["a"] = n_idx
			if not e.get("ov", false):
				var sk: String = e.get("src_key", edge_key(pts))
				e1["baked"] = true
				e2["baked"] = true
				e1["src_key"] = sk
				e2["src_key"] = sk
			edges[eb] = e1
			_grid_add(grid, edges.size(), p2)
			edges.append(e2)
			return [n_idx, eq]
	var n_new := nodes.size()
	nodes.append([p.x, p.y])
	(ctx["jr"] as Array).append(NEW_JR)
	_ngrid_add(ngrid, n_new, p)
	return [n_new, p]


static func _poly_box(pts: PackedVector2Array, grow: float) -> Rect2:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r.grow(grow)


static func _pack(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(v2(p))
	return out


static func _road_entry(e: Dictionary) -> Dictionary:
	var pts := _pack(e["pts"])
	var w := float(e["w"])
	return {"pts": pts, "w": w, "box": _poly_box(pts, w * 0.5 + STRIP_REACH), "cls": e["cls"]}


func make_ctx(base: Dictionary, merged: Dictionary) -> Dictionary:
	var ctx := {"empty": is_empty()}
	if ctx["empty"]:
		return ctx
	var chunks := {}
	var del_b := {}
	for k in d["buildings"]["del"]:
		del_b[k] = true
	var del_p := {}
	for k in d["props"]["del"]:
		del_p[k] = true
	ctx["del_b"] = del_b
	ctx["del_p"] = del_p
	var add_b := {}
	for b in d["buildings"]["add"]:
		var ring := _pack(b["ring"])
		if ring.size() < 3:
			continue
		var area := 0.0
		for i in ring.size():
			var a := ring[i]
			var c := ring[(i + 1) % ring.size()]
			area += a.x * c.y - c.x * a.y
		if area < 0.0:
			ring.reverse()
		var idx := Geometry2D.triangulate_polygon(ring)
		if idx.is_empty():
			continue
		var cen := Vector2.ZERO
		for p in ring:
			cen += p
		cen /= float(ring.size())
		var k := chunk_of(cen)
		var org := Vector2(k) * CHUNK
		var r: Array = []
		for p in ring:
			r.append(snappedf(p.x - org.x, 0.01))
			r.append(snappedf(p.y - org.y, 0.01))
		var t: Array = []
		for i in idx:
			t.append(snappedf(ring[i].x - org.x, 0.01))
			t.append(snappedf(ring[i].y - org.y, 0.01))
		if not add_b.has(k):
			add_b[k] = []
		add_b[k].append({"r": r, "t": t, "h": float(b["h"]), "k": String(b["k"])})
		chunks[k] = true
	ctx["add_b"] = add_b
	var add_p := {}
	var add_t := {}
	for p in d["props"]["add"]:
		var pos := Vector2(float(p["x"]), float(p["z"]))
		var k := chunk_of(pos)
		var l := pos - Vector2(k) * CHUNK
		var kind: String = p["kind"]
		if TREE_KINDS.has(kind):
			if not add_t.has(k):
				add_t[k] = []
			add_t[k].append([l.x, l.y, float(p.get("s", 2.5)), TREE_KINDS[kind]])
		elif PROP_KINDS.has(kind):
			if not add_p.has(k):
				add_p[k] = []
			add_p[k].append([l.x, l.y, float(p.get("yaw", 0.0)), PROP_KINDS[kind]])
		else:
			continue
		chunks[k] = true
	ctx["add_p"] = add_p
	ctx["add_t"] = add_t
	var del_set := {}
	for k in d["roads"]["del"]:
		del_set[k] = true
	var del_roads: Array = []
	if not del_set.is_empty():
		for e in base.get("edges", []):
			if del_set.has(edge_key(e["pts"])):
				del_roads.append(_road_entry(e))
	ctx["del_roads"] = del_roads
	var keep_roads: Array = []
	var buckets := {}
	for e in merged.get("edges", []):
		if e.get("ov", false):
			_road_geom(e, buckets)
		elif not del_roads.is_empty():
			keep_roads.append(_road_entry(e))
	ctx["keep_roads"] = keep_roads
	ctx["road_tris"] = buckets
	for k in buckets:
		chunks[k] = true
	var keys: Array[Vector2i] = []
	for k in chunks:
		keys.append(k)
	ctx["chunks"] = keys
	return ctx


static func _bucket(buckets: Dictionary, c: Vector2, layer: String) -> Array:
	var k := chunk_of(c)
	if not buckets.has(k):
		buckets[k] = {}
	var b: Dictionary = buckets[k]
	if not b.has(layer):
		b[layer] = []
	return b[layer]


static func _tri(out: Array, a: Vector2, b: Vector2, c: Vector2, org: Vector2) -> void:
	out.append(snappedf(a.x - org.x, 0.01))
	out.append(snappedf(a.y - org.y, 0.01))
	out.append(snappedf(b.x - org.x, 0.01))
	out.append(snappedf(b.y - org.y, 0.01))
	out.append(snappedf(c.x - org.x, 0.01))
	out.append(snappedf(c.y - org.y, 0.01))


static func _quad(buckets: Dictionary, layer: String, p00: Vector2, p01: Vector2, p11: Vector2, p10: Vector2) -> void:
	var c := (p00 + p01 + p11 + p10) * 0.25
	var out := _bucket(buckets, c, layer)
	var org := Vector2(chunk_of(c)) * CHUNK
	_tri(out, p00, p10, p11, org)
	_tri(out, p00, p11, p01, org)


static func _resample(pts: PackedVector2Array) -> Array:
	var rp := PackedVector2Array()
	var rn := PackedVector2Array()
	var seg_n: Array[Vector2] = []
	for i in pts.size() - 1:
		var dv := pts[i + 1] - pts[i]
		seg_n.append(Vector2(-dv.y, dv.x).normalized() if dv.length() > 0.001 else Vector2.ZERO)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ln := a.distance_to(b)
		if ln < 0.01:
			continue
		var n := maxi(1, int(ceil(ln / PIECE)))
		for j in n:
			rp.append(a.lerp(b, float(j) / float(n)))
			if j > 0 or i == 0 or rp.size() == 1:
				rn.append(seg_n[i])
			else:
				var m := seg_n[i - 1] + seg_n[i]
				if m.length() < 0.2:
					rn.append(seg_n[i])
				else:
					var mn := m.normalized()
					rn.append(mn / maxf(mn.dot(seg_n[i]), 0.5))
	rp.append(pts[pts.size() - 1])
	rn.append(seg_n[seg_n.size() - 1])
	return [rp, rn]


static func _strip(buckets: Dictionary, layer: String, rp: PackedVector2Array, rn: PackedVector2Array, o0: float, o1: float) -> void:
	for i in rp.size() - 1:
		_quad(buckets, layer, rp[i] + rn[i] * o0, rp[i + 1] + rn[i + 1] * o0, rp[i + 1] + rn[i + 1] * o1, rp[i] + rn[i] * o1)


static func _road_geom(e: Dictionary, buckets: Dictionary) -> void:
	var pts := _pack(e["pts"])
	if pts.size() < 2:
		return
	var w := float(e["w"])
	var half := w * 0.5
	var res := _resample(pts)
	var rp: PackedVector2Array = res[0]
	var rn: PackedVector2Array = res[1]
	if rp.size() < 2:
		return
	_strip(buckets, "road", rp, rn, -half, half)
	if String(e["cls"]) in URBAN:
		_strip(buckets, "curb", rp, rn, half, half + CURB_W)
		_strip(buckets, "curb", rp, rn, -half - CURB_W, -half)
		_strip(buckets, "sidewalk", rp, rn, half + CURB_W, half + SIDEWALK_W)
		_strip(buckets, "sidewalk", rp, rn, -half - SIDEWALK_W, -half - CURB_W)
	if w >= 6.0:
		_dashes(buckets, rp)
	for p in [rp[0], rp[rp.size() - 1]]:
		_cap(buckets, p, half)


static func _dashes(buckets: Dictionary, rp: PackedVector2Array) -> void:
	var cum := PackedFloat32Array([0.0])
	for i in rp.size() - 1:
		cum.append(cum[i] + rp[i].distance_to(rp[i + 1]))
	var total := cum[cum.size() - 1]
	var t := 1.5
	while t + 3.0 <= total - 1.5:
		var a := _at(rp, cum, t)
		var b := _at(rp, cum, t + 3.0)
		var dv := b - a
		if dv.length() > 0.1:
			var n := Vector2(-dv.y, dv.x).normalized() * 0.075
			_quad(buckets, "marks", a - n, b - n, b + n, a + n)
		t += 6.0


static func _at(rp: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Vector2:
	for i in rp.size() - 1:
		if s <= cum[i + 1]:
			var seg := cum[i + 1] - cum[i]
			return rp[i].lerp(rp[i + 1], (s - cum[i]) / seg if seg > 0.0001 else 0.0)
	return rp[rp.size() - 1]


static func _cap(buckets: Dictionary, c: Vector2, r: float) -> void:
	var out := _bucket(buckets, c, "road")
	var org := Vector2(chunk_of(c)) * CHUNK
	var n := 12
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		_tri(out, c, c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r, org)


static func _near_any(c: Vector2, list: Array) -> bool:
	for r in list:
		if not (r["box"] as Rect2).has_point(c):
			continue
		var pts: PackedVector2Array = r["pts"]
		var lim: float = float(r["w"]) * 0.5 + STRIP_REACH
		for j in pts.size() - 1:
			if Geometry2D.get_closest_point_to_segment(c, pts[j], pts[j + 1]).distance_to(c) <= lim:
				return true
	return false


static func _strip_roads(layers: Dictionary, org: Vector2, del_roads: Array, keep_roads: Array) -> void:
	var rect := Rect2(org, Vector2(CHUNK, CHUNK)).grow(40.0)
	var dels := []
	for r in del_roads:
		if (r["box"] as Rect2).intersects(rect):
			dels.append(r)
	if dels.is_empty():
		return
	var keeps := []
	for r in keep_roads:
		if (r["box"] as Rect2).intersects(rect):
			keeps.append(r)
	for layer in ["road", "sidewalk", "curb", "marks"]:
		var flat: Array = layers.get(layer, [])
		if flat.is_empty():
			continue
		var out: Array = []
		for t in flat.size() / 6:
			var c := Vector2((float(flat[t * 6]) + float(flat[t * 6 + 2]) + float(flat[t * 6 + 4])) / 3.0 + org.x,
				(float(flat[t * 6 + 1]) + float(flat[t * 6 + 3]) + float(flat[t * 6 + 5])) / 3.0 + org.y)
			if _near_any(c, dels) and not _near_any(c, keeps):
				continue
			out.append_array(flat.slice(t * 6, t * 6 + 6))
		layers[layer] = out


static func patch_chunk(k: Vector2i, data: Dictionary, ctx: Dictionary) -> Dictionary:
	if ctx.get("empty", true):
		return data
	var out := data.duplicate()
	var org := Vector2(k) * CHUNK
	var layers: Dictionary = (data.get("layers", {}) as Dictionary).duplicate()
	out["layers"] = layers
	var del_roads: Array = ctx.get("del_roads", [])
	if not del_roads.is_empty():
		_strip_roads(layers, org, del_roads, ctx.get("keep_roads", []))
	var rt: Dictionary = ctx.get("road_tris", {})
	if rt.has(k):
		for layer in rt[k]:
			layers[layer] = (layers.get(layer, []) as Array) + (rt[k][layer] as Array)
	var del_b: Dictionary = ctx.get("del_b", {})
	var blds: Array = []
	for b in data.get("buildings", []):
		if not del_b.is_empty() and del_b.has(building_key(k, b["r"])):
			continue
		blds.append(b)
	blds.append_array((ctx.get("add_b", {}) as Dictionary).get(k, []))
	out["buildings"] = blds
	var del_p: Dictionary = ctx.get("del_p", {})
	var props: Array = []
	for p in data.get("props", []):
		if not del_p.is_empty() and del_p.has(prop_key(k, float(p[0]), float(p[1]), "p%d" % int(p[3]))):
			continue
		props.append(p)
	props.append_array((ctx.get("add_p", {}) as Dictionary).get(k, []))
	out["props"] = props
	var trees: Array = []
	for t in data.get("trees", []):
		if not del_p.is_empty() and del_p.has(prop_key(k, float(t[0]), float(t[1]), "t%d" % int(t[3]))):
			continue
		trees.append(t)
	trees.append_array((ctx.get("add_t", {}) as Dictionary).get(k, []))
	out["trees"] = trees
	return out
