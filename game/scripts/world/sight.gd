class_name Sight
extends RefCounted

const RAYS := 360
const CELL := 16.0
const CELLS := 16
const CHUNK := 256.0
const MARGIN := 1.0
const MIN_AREA := 0.5
const SPILL := 8.0
const CAM_MARGIN := 2.5
const CAM_APPROACH := 6.0
const CAM_ROOF_PAD := 5.0
const CELL_SLOPE := 8.0
const INV_STEP := float(RAYS) / TAU

static var chunks: Dictionary = {}
static var by_uid: Dictionary = {}
static var version := 0
static var active := false
static var eye_inside := false
static var eye := Vector2.ZERO
static var radius := 60.0
static var reach := 60.0
static var cull_cells := true
static var fan := PackedFloat32Array()
static var fan_hit := PackedInt64Array()
static var seen: Dictionary = {}
static var cs := PackedFloat32Array()
static var sn := PackedFloat32Array()
static var _uid := 0
static var _stamp := 0
static var _high: Array[Array] = []
static var _high_home := Vector2i.MAX
static var _high_version := -1


static func ensure() -> void:
	if cs.size() == RAYS:
		return
	cs.resize(RAYS)
	sn.resize(RAYS)
	fan.resize(RAYS)
	fan_hit.resize(RAYS)
	for i in RAYS:
		var a := -PI + float(i) * TAU / float(RAYS)
		cs[i] = cos(a)
		sn[i] = sin(a)


static func build_index(blds: Array, origin: Array) -> Dictionary:
	if blds.is_empty():
		return {}
	var ox := float(origin[0])
	var oz := float(origin[1])
	var rings: Array = []
	var edges := PackedFloat32Array()
	var eb := PackedInt32Array()
	var sv := PackedVector2Array()
	var su := PackedVector2Array()
	var sc := PackedColorArray()
	var si := PackedInt32Array()
	var cells: Array = []
	var rcells: Array = []
	var hts := PackedFloat32Array()
	var spill := PackedInt32Array()
	var towers: Array = []
	for i in CELLS * CELLS:
		cells.append(PackedInt32Array())
		rcells.append(PackedInt32Array())
	for b: Dictionary in blds:
		var flat: Array = b["r"]
		var n := flat.size() / 2
		if n < 3:
			continue
		var loc := PackedVector2Array()
		loc.resize(n)
		var area := 0.0
		for i in n:
			loc[i] = Vector2(float(flat[i * 2]), float(flat[i * 2 + 1]))
		for i in n:
			var a := loc[i]
			var c := loc[(i + 1) % n]
			area += a.x * c.y - c.x * a.y
		if absf(area) < MIN_AREA * 2.0:
			continue
		if area < 0.0:
			loc.reverse()
		var bid := rings.size()
		var world := PackedVector2Array()
		world.resize(n)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for i in n:
			var p := loc[i]
			world[i] = Vector2(p.x + ox, p.y + oz)
			lo = lo.min(p)
			hi = hi.max(p)
		rings.append(world)
		hts.append(ChunkBuilder.visual_height(float(b.get("h", 6.0)), String(b.get("k", ""))))
		_add_cells(rcells, bid, lo, hi)
		if lo.x < 0.0 or lo.y < 0.0 or hi.x > CHUNK or hi.y > CHUNK:
			spill.append(bid)
		var tw: Array = b.get("tw", [])
		if tw.size() >= 3:
			var side := maxf(float(tw[2]), 2.0) + 0.4
			var h := hts[bid]
			var mast := float(b.get("hx", 0.0))
			var rise := maxf(h + 2.5, mast - side * 2.0) if mast > h + 1.0 else h * 1.8
			towers.append([Vector2(float(tw[0]) + ox, float(tw[1]) + oz), side * 0.75, rise + side * 2.4])
		for i in n:
			var a := loc[i]
			var c := loc[(i + 1) % n]
			if a.distance_squared_to(c) < 0.0001:
				continue
			var ei := eb.size()
			edges.append(a.x)
			edges.append(a.y)
			edges.append(c.x - a.x)
			edges.append(c.y - a.y)
			eb.append(bid)
			_add_cells(cells, ei, a.min(c), a.max(c))
			var sb := sv.size()
			var nrm := Vector2(c.y - a.y, a.x - c.x).normalized()
			sv.append(a)
			sv.append(c)
			sv.append(c)
			sv.append(a)
			for _k in 4:
				su.append(nrm)
			sc.append(Color(0, 0, 0, 1))
			sc.append(Color(0, 0, 0, 1))
			sc.append(Color(1, 1, 1, 1))
			sc.append(Color(1, 1, 1, 1))
			si.append_array(PackedInt32Array([sb, sb + 1, sb + 2, sb, sb + 2, sb + 3]))
	if rings.is_empty():
		return {}
	var stamp := PackedInt32Array()
	stamp.resize(eb.size())
	var shadow: Array = []
	shadow.resize(Mesh.ARRAY_MAX)
	shadow[Mesh.ARRAY_VERTEX] = sv
	shadow[Mesh.ARRAY_TEX_UV] = su
	shadow[Mesh.ARRAY_COLOR] = sc
	shadow[Mesh.ARRAY_INDEX] = si
	return {"rings": rings, "edges": edges, "eb": eb, "cells": cells, "rcells": rcells, "hts": hts, "stamp": stamp, "org": Vector2(ox, oz), "shadow": shadow, "spill": spill, "towers": towers}


static func _add_cells(grid: Array, id: int, lo: Vector2, hi: Vector2) -> void:
	var gx0 := clampi(floori(lo.x / CELL), 0, CELLS - 1)
	var gx1 := clampi(floori(hi.x / CELL), 0, CELLS - 1)
	var gz0 := clampi(floori(lo.y / CELL), 0, CELLS - 1)
	var gz1 := clampi(floori(hi.y / CELL), 0, CELLS - 1)
	for gz in range(gz0, gz1 + 1):
		for gx in range(gx0, gx1 + 1):
			var k := gz * CELLS + gx
			var l: PackedInt32Array = grid[k]
			l.append(id)
			grid[k] = l


static func register(key: Vector2i, owner_id: int, index: Dictionary) -> void:
	if index.is_empty():
		return
	var old: Dictionary = chunks.get(key, {})
	if not old.is_empty():
		by_uid.erase(old["uid"])
	_uid += 1
	index["uid"] = _uid
	index["owner"] = owner_id
	chunks[key] = index
	by_uid[_uid] = index
	version += 1


static func unregister(key: Vector2i, owner_id: int) -> void:
	var e: Dictionary = chunks.get(key, {})
	if not e.is_empty() and int(e["owner"]) == owner_id:
		by_uid.erase(e["uid"])
		chunks.erase(key)
		version += 1


static func clear() -> void:
	chunks.clear()
	by_uid.clear()
	seen.clear()
	active = false
	version += 1


static func near_building(p: Vector2, radius: float) -> bool:
	var pad := Vector2.ONE * radius
	var low := ((p - pad) / CELL).floor()
	var high := ((p + pad) / CELL).floor()
	var r2 := radius * radius
	for x in range(int(low.x), int(high.x) + 1):
		for z in range(int(low.y), int(high.y) + 1):
			var chunk: Dictionary = chunks.get(Vector2i(x >> 4, z >> 4), {})
			if chunk.is_empty():
				continue
			var local := p - (chunk["org"] as Vector2)
			var edges: PackedFloat32Array = chunk["edges"]
			for ei: int in chunk["cells"][(z & 15) * CELLS + (x & 15)]:
				var i := ei * 4
				var a := Vector2(edges[i], edges[i + 1])
				var b := a + Vector2(edges[i + 2], edges[i + 3])
				if local.distance_squared_to(Geometry2D.get_closest_point_to_segment(local, a, b)) <= r2:
					return true
	return false


static func density(p: Vector2, radius: float) -> float:
	var span := int(ceil(radius / CELL))
	var base := (p / CELL).floor()
	var total := 0.0
	var score := 0.0
	var r2 := radius * radius
	for dx in range(-span, span + 1):
		for dz in range(-span, span + 1):
			var cx := int(base.x) + dx
			var cz := int(base.y) + dz
			var centre := Vector2((float(cx) + 0.5) * CELL, (float(cz) + 0.5) * CELL)
			if centre.distance_squared_to(p) > r2:
				continue
			total += 1.0
			var chunk: Dictionary = chunks.get(Vector2i(cx >> 4, cz >> 4), {})
			if chunk.is_empty():
				continue
			var list: PackedInt32Array = (chunk["rcells"] as Array)[(cz & 15) * CELLS + (cx & 15)]
			if list.is_empty():
				continue
			var hts: PackedFloat32Array = chunk.get("hts", PackedFloat32Array())
			var top := 6.0
			for id in list:
				if id < hts.size():
					top = maxf(top, hts[id])
			score += 0.5 + 0.5 * clampf(top / 18.0, 0.0, 1.0)
	return score / maxf(total, 1.0)


static func camera_lift(eye_pos: Vector3, anticipate := true) -> float:
	var p := Vector2(eye_pos.x, eye_pos.z)
	var pad := Vector2.ONE * CAM_APPROACH
	var low := ((p - pad) / CELL).floor()
	var high := ((p + pad) / CELL).floor()
	var lift := 0.0
	for x in range(int(low.x), int(high.x) + 1):
		for z in range(int(low.y), int(high.y) + 1):
			var chunk: Dictionary = chunks.get(Vector2i(x >> 4, z >> 4), {})
			if chunk.is_empty():
				continue
			var ids: PackedInt32Array = chunk["rcells"][(z & 15) * CELLS + (x & 15)]
			if ids.is_empty():
				continue
			var tops := _tops(chunk)
			for id in ids:
				if tops[id] - eye_pos.y > lift:
					lift = _ring_lift(chunk["rings"][id], tops[id] - eye_pos.y, p, anticipate, lift)
	var home := Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK))
	if home != _high_home or version != _high_version:
		_gather_high(home)
	for item: Array in _high:
		var raise_by := float(item[0]) - eye_pos.y
		if raise_by <= lift:
			break
		if item[1] is Vector2:
			var distance := maxf(p.distance_to(item[1]) - float(item[2]), 0.0)
			lift = maxf(lift, _faded(raise_by, distance, anticipate))
		elif (item[2] as Rect2).has_point(p):
			lift = _ring_lift(item[1], raise_by, p, anticipate, lift)
	return lift


static func _tops(chunk: Dictionary) -> PackedFloat64Array:
	var tops: PackedFloat64Array = chunk.get("tops", PackedFloat64Array())
	var rings: Array = chunk["rings"]
	if tops.size() == rings.size():
		return tops
	var hts: PackedFloat32Array = chunk["hts"]
	for i in rings.size():
		var at: Vector2 = rings[i][0]
		tops.append(Terrain.height(at.x, at.y) + hts[i] + CAM_ROOF_PAD)
	chunk["tops"] = tops
	return tops


static func _gather_high(home: Vector2i) -> void:
	_high_home = home
	_high_version = version
	_high.clear()
	for x in range(home.x - 1, home.x + 2):
		for z in range(home.y - 1, home.y + 2):
			var chunk: Dictionary = chunks.get(Vector2i(x, z), {})
			if chunk.is_empty():
				continue
			var tops := _tops(chunk)
			for id: int in chunk.get("spill", PackedInt32Array()):
				var ring: PackedVector2Array = chunk["rings"][id]
				var box := Rect2(ring[0], Vector2.ZERO)
				for q in ring:
					box = box.expand(q)
				_high.append([tops[id], ring, box.grow(CAM_APPROACH + 0.01)])
			for tower: Array in chunk.get("towers", []):
				var at: Vector2 = tower[0]
				_high.append([Terrain.height(at.x, at.y) + float(tower[2]) + CAM_ROOF_PAD, at, tower[1]])
	_high.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])


static func _ring_lift(ring: PackedVector2Array, raise_by: float, p: Vector2, anticipate: bool, lift: float) -> float:
	var distance := CAM_APPROACH
	if Geometry2D.is_point_in_polygon(p, ring):
		distance = 0.0
	else:
		for i in ring.size():
			var q := Geometry2D.get_closest_point_to_segment(p, ring[i - 1], ring[i])
			distance = minf(distance, p.distance_to(q))
	return maxf(lift, _faded(raise_by, distance, anticipate))


static func _faded(raise_by: float, distance: float, anticipate: bool) -> float:
	if not anticipate and distance > CAM_MARGIN:
		return 0.0
	return raise_by * (1.0 - smoothstep(CAM_MARGIN, CAM_APPROACH, distance))


static func height_at(p: Vector2) -> float:
	var ent: Dictionary = chunks.get(Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK)), {})
	if ent.is_empty():
		return 0.0
	var org: Vector2 = ent["org"]
	var gx := clampi(floori((p.x - org.x) / CELL), 0, CELLS - 1)
	var gz := clampi(floori((p.y - org.y) / CELL), 0, CELLS - 1)
	var list: PackedInt32Array = (ent["rcells"] as Array)[gz * CELLS + gx]
	if list.is_empty():
		return 0.0
	var rings: Array = ent["rings"]
	var hts: PackedFloat32Array = ent["hts"]
	var best := 0.0
	for bid in list:
		if bid < hts.size() and hts[bid] > best and Geometry2D.is_point_in_polygon(p, rings[bid]):
			best = hts[bid]
	return best


static func first_roof(from: Vector2, span: Vector2, y0: float, y1: float, steps: int) -> int:
	var cell := Vector2i.MAX
	var list := PackedInt32Array()
	var rings: Array = []
	var hts := PackedFloat32Array()
	var clear_y := -INF
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var x := from.x + span.x * t
		var z := from.y + span.y * t
		var at := Vector2i(floori(x / CELL), floori(z / CELL))
		if at != cell:
			cell = at
			clear_y = -INF
			var chunk: Dictionary = chunks.get(Vector2i(at.x >> 4, at.y >> 4), {})
			if not chunk.is_empty():
				list = chunk["rcells"][(at.y & 15) * CELLS + (at.x & 15)]
				if not list.is_empty():
					rings = chunk["rings"]
					hts = chunk["hts"]
					var tall := 0.0
					for bid in list:
						tall = maxf(tall, hts[bid])
					clear_y = Terrain.height(x, z) + tall + 1.0 + CELL_SLOPE
		var y := lerpf(y0, y1, t)
		if y >= clear_y:
			continue
		var ground := Terrain.height(x, z) + 1.0
		var p := Vector2(x, z)
		for bid in list:
			if ground + hts[bid] > y and Geometry2D.is_point_in_polygon(p, rings[bid]):
				return i
	return -1


static func inside_building(p: Vector2) -> bool:
	var ent: Dictionary = chunks.get(Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK)), {})
	if ent.is_empty():
		return false
	var org: Vector2 = ent["org"]
	var gx := clampi(floori((p.x - org.x) / CELL), 0, CELLS - 1)
	var gz := clampi(floori((p.y - org.y) / CELL), 0, CELLS - 1)
	var list: PackedInt32Array = (ent["rcells"] as Array)[gz * CELLS + gx]
	var rings: Array = ent["rings"]
	for bid in list:
		if Geometry2D.is_point_in_polygon(p, rings[bid]):
			return true
	return false


static func eject(p: Vector2, margin := 0.5) -> Vector2:
	var ent: Dictionary = chunks.get(Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK)), {})
	if ent.is_empty():
		return p
	var org: Vector2 = ent["org"]
	var gx := clampi(floori((p.x - org.x) / CELL), 0, CELLS - 1)
	var gz := clampi(floori((p.y - org.y) / CELL), 0, CELLS - 1)
	var list: PackedInt32Array = (ent["rcells"] as Array)[gz * CELLS + gx]
	var rings: Array = ent["rings"]
	for bid in list:
		var ring: PackedVector2Array = rings[bid]
		if not Geometry2D.is_point_in_polygon(p, ring):
			continue
		var best := p
		var best_d := INF
		var n := ring.size()
		for i in n:
			var q := Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % n])
			var d := p.distance_squared_to(q)
			if d < best_d:
				best_d = d
				best = q
		var out := best - p
		if out.length_squared() < 0.000001:
			return p
		return best + out.normalized() * margin
	return p


static func clear_at(p: Vector2, radius: float) -> bool:
	return not inside_building(p) and not near_building(p, radius)


static func compute(e: Vector2, r: float, reach_r := -1.0) -> void:
	ensure()
	eye = e
	radius = r
	reach = maxf(reach_r, r)
	active = true
	fan.fill(r)
	fan_hit.fill(-1)
	seen.clear()
	eye_inside = inside_building(e)
	if eye_inside:
		return
	var rr := r * r
	_stamp += 1
	var stamp_id := _stamp
	var ecx := floori(e.x / CELL)
	var ecz := floori(e.y / CELL)
	var rmax := ceili(r / CELL) + 1
	var ckx := 1 << 40
	var ckz := 0
	var ent: Dictionary = {}
	var edges := PackedFloat32Array()
	var cells: Array = []
	var stamps := PackedInt32Array()
	var base := 0
	var bx := 0.0
	var bz := 0.0
	for ring in range(0, rmax + 1):
		if ring >= 2 and ring % 2 == 0 and _fan_max() <= float(ring - 1) * CELL - SPILL:
			break
		for n in ring * 8 if ring > 0 else 1:
			var ox := 0
			var oz := 0
			if ring > 0:
				var side := n / (ring * 2)
				var pos := n % (ring * 2)
				if side == 0:
					ox = -ring + pos
					oz = -ring
				elif side == 1:
					ox = ring
					oz = -ring + pos
				elif side == 2:
					ox = ring - pos
					oz = ring
				else:
					ox = -ring
					oz = ring - pos
			var gx := ecx + ox
			var gz := ecz + oz
			var cx0 := float(gx) * CELL - e.x
			var cz0 := float(gz) * CELL - e.y
			var nx := clampf(0.0, cx0, cx0 + CELL)
			var nz := clampf(0.0, cz0, cz0 + CELL)
			if nx * nx + nz * nz > rr:
				continue
			var kx := gx >> 4
			var kz := gz >> 4
			if kx != ckx or kz != ckz:
				ckx = kx
				ckz = kz
				ent = chunks.get(Vector2i(kx, kz), {})
				if not ent.is_empty():
					var org: Vector2 = ent["org"]
					edges = ent["edges"]
					cells = ent["cells"]
					stamps = ent["stamp"]
					base = int(ent["uid"]) << 20
					bx = org.x - e.x
					bz = org.y - e.y
			if ent.is_empty():
				continue
			var list: PackedInt32Array = cells[(gz & 15) * CELLS + (gx & 15)]
			if not list.is_empty():
				if cull_cells and ring >= 2 and _cell_hidden(cx0, cz0, sqrt(nx * nx + nz * nz)):
					continue
				_scan(list, edges, stamps, base, bx, bz, rr, stamp_id)
	for i in RAYS:
		var h := fan_hit[i]
		if h < 0:
			continue
		var uid := int(h >> 20)
		var ent2: Dictionary = by_uid.get(uid, {})
		if ent2.is_empty():
			continue
		var bid := int((ent2["eb"] as PackedInt32Array)[int(h & 0xFFFFF)])
		var skey := (uid << 20) | bid
		if not seen.has(skey):
			seen[skey] = (ent2["rings"] as Array)[bid]


static func _cell_hidden(cx0: float, cz0: float, nd: float) -> bool:
	var ccx := cx0 + CELL * 0.5
	var ccz := cz0 + CELL * 0.5
	var f := (atan2(ccz, ccx) + PI) * INV_STEP
	var w := asin(minf(1.0, CELL * 0.7072 / sqrt(ccx * ccx + ccz * ccz))) * INV_STEP
	for i in range(floori(f - w) - 1, ceili(f + w) + 2):
		if fan[posmod(i, RAYS)] > nd:
			return false
	return true


static func _fan_max() -> float:
	var m := 0.0
	for v in fan:
		if v > m:
			m = v
	return m


static func _scan(list: PackedInt32Array, edges: PackedFloat32Array, stamps: PackedInt32Array, base: int, bx: float, bz: float, rr: float, stamp_id: int) -> void:
	var fn := fan
	var fh := fan_hit
	var c := cs
	var s := sn
	for ei in list:
		if stamps[ei] == stamp_id:
			continue
		stamps[ei] = stamp_id
		var o := ei * 4
		var px := edges[o] + bx
		var pz := edges[o + 1] + bz
		var ex := edges[o + 2]
		var ez := edges[o + 3]
		var numc := px * ez - pz * ex
		if numc >= -0.00001:
			continue
		if numc * numc > rr * (ex * ex + ez * ez):
			continue
		var fq := (atan2(pz + ez, px + ex) + PI) * INV_STEP
		var d := (atan2(pz, px) + PI) * INV_STEP - fq
		if d < 0.0:
			d += float(RAYS)
		var i0 := ceili(fq)
		var cnt := floori(fq + d) - i0 + 1
		if cnt <= 0:
			continue
		var idx := i0 % RAYS
		var code := base + ei
		for _j in cnt:
			var den := c[idx] * ez - s[idx] * ex
			if den < -0.000000001:
				var t := numc / den
				if t < fn[idx]:
					fn[idx] = t
					fh[idx] = code
			idx += 1
			if idx == RAYS:
				idx = 0


static func is_visible(p: Vector3) -> bool:
	if not active:
		return true
	var dx := p.x - eye.x
	var dz := p.z - eye.y
	var d2 := dx * dx + dz * dz
	if d2 < 2.25:
		return true
	if d2 > reach * reach:
		return false
	var f := (atan2(dz, dx) + PI) * INV_STEP
	var i0 := int(f) % RAYS
	var i1 := (i0 + 1) % RAYS
	var m := maxf(fan[i0], fan[i1])
	if m >= radius - 0.001:
		return true
	return sqrt(d2) <= m + MARGIN
