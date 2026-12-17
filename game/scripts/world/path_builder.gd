class_name PathBuilder
extends RefCounted

const D_SLAB := 0
const D_ASPHALT := 1
const D_KOSTKA := 2
const D_STRIPS := 3
const D_GRAVEL := 4
const D_DIRT := 5
const D_TRYLINKA := 6
const G_STEP := 7
const G_PAVER := 8
const G_GRAVEL := 9
const G_WORN := 10
const G_BRICK := 11
const P_ASPHALT := 12
const P_MINERAL := 13
const P_PAVER := 14
const F_DIRT := 15
const F_NEEDLES := 16
const F_TWOTRACK := 17
const F_SAND := 18
const KIND_COUNT := 19

const DRIVE_KINDS := [D_SLAB, D_ASPHALT, D_KOSTKA, D_STRIPS, D_GRAVEL, D_DIRT, D_TRYLINKA]
const GARDEN_KINDS := [G_STEP, G_PAVER, G_GRAVEL, G_WORN, G_BRICK]
const PARK_KINDS := [P_ASPHALT, P_MINERAL, P_PAVER]
const FOREST_KINDS := [F_DIRT, F_NEEDLES, F_TWOTRACK, F_SAND]
const TRACK_KINDS := [D_STRIPS, D_DIRT, F_TWOTRACK]
const MEANDER := {G_STEP: 0.26, G_PAVER: 0.22, G_GRAVEL: 0.26, G_WORN: 0.3, G_BRICK: 0.18, F_DIRT: 0.3, F_NEEDLES: 0.3, F_SAND: 0.3, P_MINERAL: 0.15}

const LIFT := 0.075
const STEP := 2.0
const MARGIN := 0.35
const FLARE_LEN := 3.5
const COLS := 5
const SINK := 0.3
const SINK_DEEP := 0.04
const MAX_RECORDS := 400


static func kind_group(kind: int) -> String:
	if kind <= D_TRYLINKA:
		return "drive"
	if kind <= G_BRICK:
		return "garden"
	if kind <= P_PAVER:
		return "park"
	return "forest"


static func ihash(a: int, b: int = 0, c: int = 0) -> int:
	var x := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	x &= 0xffffffff
	x = ((x >> 16) ^ x) * 0x45d9f3b
	x &= 0xffffffff
	x = ((x >> 16) ^ x) * 0x45d9f3b
	x &= 0xffffffff
	return (x >> 16) ^ x


static func unit(a: int, b: int = 0, c: int = 0) -> float:
	return float(ihash(a, b, c) & 0xffff) / 65535.0


static func record(kind: int, seed: int, width: float, pts: PackedVector2Array, w0: float = -1.0, w1: float = -1.0, tier: int = 2) -> Dictionary:
	return {"k": kind, "s": seed, "w": width, "w0": width if w0 < 0.0 else w0, "w1": width if w1 < 0.0 else w1, "pts": pts, "tier": tier}


static func parse(rows: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Variant in rows:
		if not row is Array:
			continue
		var r: Array = row
		if r.size() < 4 or not r[3] is Array:
			continue
		var flat: Array = r[3]
		if flat.size() < 4:
			continue
		var pts := PackedVector2Array()
		for i in range(0, flat.size() - 1, 2):
			pts.append(Vector2(float(flat[i]), float(flat[i + 1])))
		var kind := clampi(int(r[0]), 0, KIND_COUNT - 1)
		var width := clampf(float(r[2]), 0.4, 8.0)
		out.append(record(kind, int(r[1]), width, pts, float(r[4]) if r.size() > 4 else -1.0, float(r[5]) if r.size() > 5 else -1.0, int(r[6]) if r.size() > 6 else 2))
		if out.size() >= MAX_RECORDS:
			break
	return out


static func door_records(doors: Array, props: Array, existing: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if doors.is_empty():
		return out
	var gates: Array[Vector2] = []
	for pr: Array in props:
		if int(pr[3]) == 11:
			gates.append(Vector2(float(pr[0]), float(pr[1])))
	for d: Array in doors:
		var mid: Vector2 = d[0]
		var nrm: Vector2 = d[1]
		var start := mid + nrm * 0.25
		var goal := mid + nrm * ChunkBuilder.DOOR_STUB
		var best := ChunkBuilder.DOOR_GATE_REACH
		for g in gates:
			var rel := g - start
			var dist := rel.length()
			if dist > 2.0 and dist < best and rel.dot(nrm) > dist * 0.45:
				best = dist
				goal = g
		if start.distance_to(goal) < 1.0:
			continue
		var covered := false
		for rec in existing:
			var pts: PackedVector2Array = rec["pts"]
			if pts[0].distance_to(mid) < 2.0 or pts[pts.size() - 1].distance_to(mid) < 2.0:
				covered = true
				break
		if covered:
			continue
		var h := ihash(roundi(mid.x * 10.0), roundi(mid.y * 10.0), 7)
		var u := float(h & 0xffff) / 65535.0
		var kind := G_STEP
		if u < 0.3:
			kind = G_STEP
		elif u < 0.5:
			kind = G_PAVER
		elif u < 0.65:
			kind = G_GRAVEL
		elif u < 0.8:
			kind = G_WORN
		else:
			kind = G_BRICK
		var width := 0.85 + 0.55 * unit(h, 3)
		out.append(record(kind, h >> 4, width, PackedVector2Array([start, goal]), -1.0, -1.0, 2))
	return out


static func _width_at(rec: Dictionary, s: float, total: float) -> float:
	var w: float = rec["w"]
	var w0: float = rec["w0"]
	var w1: float = rec["w1"]
	var k0 := 1.0 - smoothstep(0.0, FLARE_LEN, s)
	var k1 := 1.0 - smoothstep(0.0, FLARE_LEN, total - s)
	var r := w + (w0 - w) * k0 + (w1 - w) * k1
	var kind: int = rec["k"]
	if kind != P_ASPHALT and kind != P_PAVER and kind != D_KOSTKA and kind != D_SLAB:
		var seed: int = rec["s"]
		var ph := unit(seed, 11) * 40.0
		r *= 1.0 + 0.09 * sin(s * 0.55 + ph) + 0.05 * sin(s * 1.37 + ph * 1.7)
	return r


static func _resample(rec: Dictionary) -> Array:
	var pts: PackedVector2Array = rec["pts"]
	var cum := PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := cum[cum.size() - 1]
	if total < 0.3:
		return [PackedVector2Array(), 0.0]
	var n := maxi(2, int(ceil(total / STEP)) + 1)
	var out := PackedVector2Array()
	var seg := 0
	for i in n:
		var s := total * float(i) / float(n - 1)
		while seg < pts.size() - 2 and cum[seg + 1] < s:
			seg += 1
		var span := maxf(cum[seg + 1] - cum[seg], 0.0001)
		out.append(pts[seg].lerp(pts[seg + 1], clampf((s - cum[seg]) / span, 0.0, 1.0)))
	var kind: int = rec["k"]
	if MEANDER.has(kind) and total > 4.0:
		var amp: float = MEANDER[kind]
		var seed: int = rec["s"]
		var ph1 := unit(seed, 21) * TAU
		var ph2 := unit(seed, 22) * TAU
		var f1 := 0.5 + 0.35 * unit(seed, 23)
		var base := out.duplicate()
		for i in range(1, n - 1):
			var tan := (base[mini(i + 1, n - 1)] - base[maxi(i - 1, 0)]).normalized()
			var nrm := Vector2(-tan.y, tan.x)
			var u := float(i) / float(n - 1)
			var env := sin(PI * u)
			var off := (sin(total * u * f1 + ph1) * 0.65 + sin(total * u * f1 * 2.3 + ph2) * 0.35) * amp * env
			out[i] = base[i] + nrm * off
	return [out, total]


static func build(recs: Array[Dictionary], origin: Array, water_ix: Dictionary) -> Dictionary:
	if recs.is_empty():
		return {}
	var ox: float = origin[0]
	var oz: float = origin[1]
	var terrain := Terrain.loaded()
	var raster := terrain and Terrain.has_water()
	var wlim := Terrain.NO_WATER * 0.5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var block := PackedFloat32Array()
	var summary: Array = []
	for rec in recs:
		var rs := _resample(rec)
		var line: PackedVector2Array = rs[0]
		var total: float = rs[1]
		if line.size() < 2:
			continue
		var kind: int = rec["k"]
		var seed: int = rec["s"]
		var color := Color(float(kind) / 255.0, float(seed & 255) / 255.0, clampf(float(int(rec["tier"])) / 4.0, 0.0, 1.0), 0.0)
		var base_v := verts.size()
		var half_prev := PackedFloat32Array()
		var cross_a: Array[Vector2] = []
		var cross_b: Array[Vector2] = []
		var s := 0.0
		for i in line.size():
			if i > 0:
				s += line[i].distance_to(line[i - 1])
			var tan := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			var nrm := Vector2(-tan.y, tan.x)
			var hw := 0.5 * _width_at(rec, s, total)
			half_prev.append(hw)
			var ext := hw + MARGIN
			var sec_n := Vector3.UP
			if terrain:
				sec_n = Terrain.normal(line[i].x + ox, line[i].y + oz, 2.0)
			for c in COLS:
				var t := ext * (float(c) / float(COLS - 1) * 2.0 - 1.0)
				var p := line[i] + nrm * t
				var wx := p.x + ox
				var wz := p.y + oz
				var y := LIFT
				if terrain:
					var g := Terrain.height(wx, wz)
					y = g + LIFT
					if raster:
						var lv := Terrain.water_level(wx, wz)
						if lv > wlim and lv - g > SINK_DEEP:
							y = g - SINK
					elif not water_ix.is_empty() and Terrain.point_in_index(water_ix, p.x, p.y):
						y = g - SINK
				verts.append(Vector3(p.x, y, p.y))
				normals.append(sec_n)
				uv.append(Vector2(s, t))
				uv2.append(Vector2(hw, total))
				cols.append(color)
			cross_a.append(line[i] + nrm * hw)
			cross_b.append(line[i] - nrm * hw)
		for i in range(line.size() - 1):
			for c in range(COLS - 1):
				var a := base_v + i * COLS + c
				var b := a + COLS
				idx.append_array([a, b, a + 1, a + 1, b, b + 1])
		if TRACK_KINDS.has(kind):
			for side: float in [-1.0, 1.0]:
				for i in range(line.size() - 1):
					var tan0 := (line[i + 1] - line[i]).normalized()
					var nr0 := Vector2(-tan0.y, tan0.x) * side
					var hh0 := _track_off(kind, half_prev[i])
					var hh1 := _track_off(kind, half_prev[i + 1])
					var tw0 := 0.3
					var c0 := line[i] + nr0 * hh0
					var c1 := line[i + 1] + nr0 * hh1
					_quad(block, c0 - nr0 * tw0, c0 + nr0 * tw0, c1 + nr0 * tw0, c1 - nr0 * tw0)
		else:
			for i in range(line.size() - 1):
				_quad(block, cross_a[i], cross_b[i], cross_b[i + 1], cross_a[i + 1])
		summary.append([kind, seed, total])
	if verts.is_empty():
		return {}
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return {"arrays": arr, "block": block, "summary": summary}


static func _track_off(kind: int, hw: float) -> float:
	if kind == D_STRIPS:
		return minf(hw * 0.62, 0.85)
	if kind == F_TWOTRACK:
		return minf(hw * 0.58, 1.1)
	return minf(hw * 0.64, 0.9)


static func _quad(out: PackedFloat32Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for tri: Array in [[a, b, c], [a, c, d]]:
		var p0: Vector2 = tri[0]
		var p1: Vector2 = tri[1]
		var p2: Vector2 = tri[2]
		if (p1 - p0).cross(p2 - p0) < 0.0:
			var sw := p1
			p1 = p2
			p2 = sw
		out.append_array([p0.x, p0.y, p1.x, p1.y, p2.x, p2.y])
