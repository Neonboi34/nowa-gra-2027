class_name BuildingVariety
extends RefCounted

const ROOF_TILE := [
	Color(0.58, 0.26, 0.17), Color(0.5, 0.22, 0.15), Color(0.4, 0.27, 0.2), Color(0.2, 0.21, 0.23),
	Color(0.27, 0.27, 0.29), Color(0.72, 0.36, 0.2), Color(0.36, 0.24, 0.18), Color(0.62, 0.3, 0.2),
]
const ROOF_SHEET := [
	Color(0.2, 0.4, 0.26), Color(0.6, 0.2, 0.16), Color(0.62, 0.64, 0.66), Color(0.4, 0.24, 0.18),
	Color(0.2, 0.34, 0.55), Color(0.28, 0.3, 0.32), Color(0.5, 0.17, 0.14),
]
const ROOF_ETERNIT := [Color(0.5, 0.5, 0.49), Color(0.42, 0.42, 0.42), Color(0.58, 0.58, 0.55), Color(0.36, 0.38, 0.36)]
const ROOF_TAR := [Color(0.18, 0.18, 0.19), Color(0.26, 0.26, 0.27), Color(0.12, 0.12, 0.13), Color(0.3, 0.3, 0.28)]
const STRAW := [Color(0.78, 0.66, 0.3), Color(0.7, 0.58, 0.26), Color(0.86, 0.86, 0.82), Color(0.2, 0.3, 0.22)]


static func wear(hs: int, tier: int, type: String) -> int:
	if type in ["restored","estate","longhouse","landmark"]:
		return 0
	var old := 0.34 if tier == 0 or type in ["kamienica","walkup","panel","barn"] else 0.0
	var bits := 4 if type == "kamienica" else 0
	if ChunkBuilder._bh(hs, 620) < 0.23 + old:
		bits |= 1
	if tier < 3 and ChunkBuilder._bh(hs, 621) < 0.09 + old * 0.35:
		bits |= 2
	if tier < 3 and ChunkBuilder._bh(hs, 622) < 0.14 + old:
		bits |= 4
	if ChunkBuilder._bh(hs, 623) < 0.08 + old * 0.6:
		bits |= 8
	return bits


static func tag_roof(acc: ChunkBuilder.BldAcc, start: int, end: int, mat: int) -> void:
	if mat <= 0:
		return
	var a := 0.31 + 0.02 * float(mat)
	for i in range(start, mini(end, acc.rc.size())):
		var c := acc.rc[i]
		if absf(c.a - 1.0) < 0.001:
			acc.rc[i] = Color(c.r, c.g, c.b, a)


static func broken_roof(acc: ChunkBuilder.BldAcc, q: Array[Vector2], eaves: float, ridge: float, ov: float, roof_col: Color, wall_col: Color, seed_a: float, kz: float, ky: float) -> void:
	var c := (q[0] + q[1] + q[2] + q[3]) * 0.25
	var ux := (q[1] - q[0] + q[2] - q[3]).normalized()
	var wx := (q[3] - q[0] + q[2] - q[1]).normalized()
	var hl := ((q[1] - q[0]).length() + (q[2] - q[3]).length()) * 0.25
	var hw := ((q[3] - q[0]).length() + (q[2] - q[1]).length()) * 0.25
	var rise := ridge - eaves
	var yk := eaves + rise * ky
	var zk := hw * kz
	var sl := (rise * ky) / maxf(hw - zk, 0.1)
	var yo := eaves - ov * sl
	var zo := hw + ov
	var xo := hl + ov
	for si in 2:
		var s := 1.0 if si == 0 else -1.0
		var a0 := ChunkBuilder._pt(c, ux, wx, -xo, s * zo, yo)
		var a1 := ChunkBuilder._pt(c, ux, wx, xo, s * zo, yo)
		var k1 := ChunkBuilder._pt(c, ux, wx, xo, s * zk, yk)
		var k0 := ChunkBuilder._pt(c, ux, wx, -xo, s * zk, yk)
		var r1 := ChunkBuilder._pt(c, ux, wx, xo, 0.0, ridge)
		var r0 := ChunkBuilder._pt(c, ux, wx, -xo, 0.0, ridge)
		acc.r_pitch_tri(a0, a1, k1, roof_col, ux, wx)
		acc.r_pitch_tri(a0, k1, k0, roof_col, ux, wx)
		acc.r_pitch_tri(k0, k1, r1, roof_col, ux, wx)
		acc.r_pitch_tri(k0, r1, r0, roof_col, ux, wx)
	var nx := Vector3(ux.x, 0.0, ux.y)
	for ei in 2:
		var e := 1.0 if ei == 0 else -1.0
		var cg := ChunkBuilder._shade(wall_col, 0.9 + 0.1 * e * nx.dot(Vector3(0.6, 0, -0.8)), seed_a)
		var pa := ChunkBuilder._pt(c, ux, wx, e * hl, -hw, eaves)
		var pb := ChunkBuilder._pt(c, ux, wx, e * hl, hw, eaves)
		var pc := ChunkBuilder._pt(c, ux, wx, e * hl, zk, yk)
		var pd := ChunkBuilder._pt(c, ux, wx, e * hl, 0.0, ridge)
		var pe := ChunkBuilder._pt(c, ux, wx, e * hl, -zk, yk)
		acc.w_tri(pa, pb, pc, nx * e, 0.0, 1.0, 1.0, cg, false)
		acc.w_tri(pa, pc, pd, nx * e, 0.0, 1.0, 0.5, cg, false)
		acc.w_tri(pa, pd, pe, nx * e, 0.0, 0.5, 0.0, cg, false)


static func mansard_dormers(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float, eaves: float, ridge: float, kz: float, ky: float) -> void:
	var rise := ridge - eaves
	var cnt := clampi(int(hl * 2.0 / 4.0), 1, 3)
	var gap := hl * 1.5 / float(cnt)
	var zc := hw * (1.0 + kz) * 0.5
	var yc := eaves + rise * ky * ((hw - zc) / maxf(hw * (1.0 - kz), 0.1))
	var glass := Color(0.14, 0.17, 0.21)
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		var out := wx * sg
		var out3 := Vector3(out.x, 0.0, out.y)
		for k in cnt:
			var along := -hl * 0.75 + (float(k) + 0.5) * gap
			var c := cen + ux * along + out * (zc - 0.1)
			if not cx.reserve_roof(c, Vector2(0.55, 0.5)):
				continue
			acc.r_box(c, ux, 0.45, 0.4, yc - 0.3, yc + 0.85, cx.wall_col.lightened(0.05), cx.roof_col)
			var fc := c + out * 0.42
			acc.r_side(fc - ux * 0.26, fc + ux * 0.26, yc - 0.05, yc + 0.7, out3, glass)
			var apex := ChunkBuilder._v3(c + out * 0.05, yc + 1.25)
			var ks: Array[Vector2] = [c - ux * 0.52 - out * 0.46, c + ux * 0.52 - out * 0.46, c + ux * 0.52 + out * 0.5, c - ux * 0.52 + out * 0.5]
			for i in 4:
				acc.r_pitch_tri(ChunkBuilder._v3(ks[i], yc + 0.85), ChunkBuilder._v3(ks[(i + 1) % 4], yc + 0.85), apex, cx.roof_col, ux, wx)


static func panel(acc: ChunkBuilder.BldAcc, p0: Vector2, p1: Vector2, y0: float, y1: float, nrm: Vector3, col: Color, ptype: int, collide: bool = false) -> void:
	var k := acc.kind_id
	var s := acc.style
	var w := acc.wear
	acc.kind_id = 5.0
	acc.style = float(ptype)
	acc.wear = 0.0
	acc.w_quad(p0, p1, y0, y1, nrm, 0.0, 0.999, col, col, true, collide)
	acc.kind_id = k
	acc.style = s
	acc.wear = w


static func _wall(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, a: Vector2, b: Vector2, y0: float, y1: float, out: Vector2) -> void:
	var n3 := Vector3(out.x, 0.0, out.y)
	var shade := 0.9 + 0.1 * n3.dot(Vector3(0.6, 0, -0.8))
	var c := ChunkBuilder._shade(cx.wall_col, shade, cx.seed_a)
	acc.gable_flag = 16.0
	acc.w_quad(a, b, y0, y1, n3, 0.0, a.distance_to(b) / 2.9, c, c, true, true)
	acc.gable_flag = 0.0


static func _free(acc: ChunkBuilder.BldAcc, c: Vector2, ax: Vector2, hx: float, hz: float) -> bool:
	if acc.rects.is_empty():
		return true
	var az := Vector2(-ax.y, ax.x)
	var lo := c - ax * hx - az * hz
	var hi := lo
	for k: Vector2 in [c + ax * hx - az * hz, c + ax * hx + az * hz, c - ax * hx + az * hz]:
		lo = Vector2(minf(lo.x, k.x), minf(lo.y, k.y))
		hi = Vector2(maxf(hi.x, k.x), maxf(hi.y, k.y))
	var r := Rect2(lo, hi - lo).grow(0.9)
	for j in acc.rects.size():
		if j != acc.self_index and acc.rects[j].intersects(r):
			return false
	return true


static func extension(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	if cx.ext_done or not cx.fresh:
		return
	var hs := cx.hs
	if ChunkBuilder._bh(hs, 780) >= 0.24:
		return
	var topmax := cx.wall_top - cx.lo - 0.2
	if topmax < 2.3:
		return
	var kind := int(ChunkBuilder._bh(hs, 781) * 4.0)
	var door_side := signf(cx.door_out.dot(wx))
	var side := -door_side
	if side == 0.0:
		side = 1.0 if ChunkBuilder._bh(hs, 782) < 0.5 else -1.0
	var end_s := 1.0 if ChunkBuilder._bh(hs, 783) < 0.5 else -1.0
	if cx.door_out.dot(ux) * end_s > 0.5:
		end_s = -end_s
	var lo := cx.lo
	var by := cx.base_y
	var wcol := cx.wall_col
	if kind == 0:
		var hx := 2.5
		var hz := minf(1.7, hw - 0.4)
		if hz < 1.2:
			return
		var off := (hw - hz) * (ChunkBuilder._bh(hs, 784) - 0.5) * 1.6
		var o := ux * end_s
		var cc := cen + o * (hl + hx) + wx * off
		if not _free(acc, cc, ux, hx, hz):
			return
		var top := lo + minf(2.7, topmax)
		_wall(acc, cx, cc + o * hx - wx * hz, cc + o * hx + wx * hz, by, top, o)
		_wall(acc, cx, cc - o * hx + wx * hz, cc + o * hx + wx * hz, by, top, wx)
		_wall(acc, cx, cc - o * hx - wx * hz, cc + o * hx - wx * hz, by, top, -wx)
		var gc := ChunkBuilder._shade(ChunkBuilder._pick(ChunkBuilder.DOOR_COLS, hs >> 3), 0.95, 1.0)
		panel(acc, cc + o * (hx + 0.04) - wx * (hz - 0.25), cc + o * (hx + 0.04) + wx * (hz - 0.25), lo, lo + 2.15, Vector3(o.x, 0.0, o.y), gc, 1)
		var rc: Color = ChunkBuilder._pick(ChunkBuilder.ROOF_FLAT, hs >> 3)
		var f0 := cc - o * hx - wx * hz
		var f1 := cc + o * hx - wx * hz
		var f2 := cc + o * hx + wx * hz
		var f3 := cc - o * hx + wx * hz
		acc.r_flat_quad(f0, f1, f2, f3, top, rc)
		acc.r_box(cc, o, hx + 0.1, hz + 0.1, top - 0.02, top + 0.1, ChunkBuilder.CAP_COL, ChunkBuilder.CAP_COL)
		cx.ext_done = true
		return
	var depth := 2.2 if kind != 2 else 2.4
	var hx2 := minf(hl * (0.4 + 0.3 * ChunkBuilder._bh(hs, 785)), 2.6 if kind != 2 else 2.2)
	if hx2 < 1.2:
		return
	var off2 := (hl - hx2) * (ChunkBuilder._bh(hs, 786) - 0.5) * 1.6
	var cc := cen + wx * side * (hw + depth * 0.5) + ux * off2
	if not _free(acc, cc, ux, hx2, depth * 0.5):
		return
	var out := wx * side
	var out3 := Vector3(out.x, 0.0, out.y)
	var yh := lo + minf(2.55, topmax)
	var yl := yh - 0.5
	var wall0 := cen + wx * side * hw
	var a0 := wall0 - ux * hx2
	var a1 := wall0 + ux * hx2
	var b0 := a0 + out * depth
	var b1 := a1 + out * depth
	if kind == 2:
		yl = yh - 0.35
		var plinth := 0.5
		_wall(acc, cx, b0, b1, by, lo + plinth, out)
		_wall(acc, cx, a0, b0, by, lo + plinth, -ux)
		_wall(acc, cx, a1, b1, by, lo + plinth, ux)
		var tint := Color(0.92, 0.92, 0.9) if ChunkBuilder._bh(hs, 787) < 0.6 else Color(0.32, 0.22, 0.15)
		panel(acc, b0, b1, lo + plinth, yl, out3, tint, 3, true)
		panel(acc, a0 + out * 0.04, b0, lo + plinth, yh - 0.17, Vector3(-ux.x, 0.0, -ux.y), tint, 3, true)
		panel(acc, a1 + out * 0.04, b1, lo + plinth, yh - 0.17, Vector3(ux.x, 0.0, ux.y), tint, 3, true)
		for p: Vector2 in [b0, b1]:
			acc.r_box(p, ux, 0.05, 0.05, lo, yl + 0.1, tint, tint)
		var gl := Color(0.5, 0.62, 0.7)
		acc.r_pitch_tri(ChunkBuilder._v3(a0, yh), ChunkBuilder._v3(a1, yh), ChunkBuilder._v3(b1, yl), gl, ux, out)
		acc.r_pitch_tri(ChunkBuilder._v3(a0, yh), ChunkBuilder._v3(b1, yl), ChunkBuilder._v3(b0, yl), gl, ux, out)
		cx.ext_done = true
		return
	var rsrc := cx.roof_col
	var rstart := acc.rv.size()
	acc.r_pitch_tri(ChunkBuilder._v3(a0, yh), ChunkBuilder._v3(a1, yh), ChunkBuilder._v3(b1, yl), rsrc, ux, out)
	acc.r_pitch_tri(ChunkBuilder._v3(a0, yh), ChunkBuilder._v3(b1, yl), ChunkBuilder._v3(b0, yl), rsrc, ux, out)
	tag_roof(acc, rstart, acc.rv.size(), cx.roof_mat)
	if kind == 1:
		for k in 3:
			var p := b0.lerp(b1, float(k) / 2.0)
			var g := acc.ground(p)
			acc.r_box(p, ux, 0.06, 0.06, g - 0.05, yl, ChunkBuilder.IRON_COL, ChunkBuilder.IRON_COL)
	else:
		_wall(acc, cx, b0, b1, by, yl, out)
		var side_col := ChunkBuilder._shade(wcol, 0.9, cx.seed_a)
		for sgn: float in [-1.0, 1.0]:
			var ua := wall0 + ux * (hx2 * sgn)
			var ub := ua + out * depth
			var nn := Vector3(ux.x, 0.0, ux.y) * sgn
			acc.gable_flag = 16.0
			acc.w_tri(ChunkBuilder._v3(ua, by), ChunkBuilder._v3(ub, by), ChunkBuilder._v3(ub, yl), nn, 0.0, 1.0, 1.0, side_col, true)
			acc.w_tri(ChunkBuilder._v3(ua, by), ChunkBuilder._v3(ub, yl), ChunkBuilder._v3(ua, yh), nn, 0.0, 1.0, 0.0, side_col, true)
			acc.gable_flag = 0.0
		var dmid := b0.lerp(b1, 0.3 + 0.4 * ChunkBuilder._bh(hs, 788)) + out * 0.04
		panel(acc, dmid - ux * 0.5, dmid + ux * 0.5, lo, lo + 1.9, out3, ChunkBuilder._pick(ChunkBuilder.DOOR_COLS, hs >> 4), 4)
	cx.ext_done = true


static func chimney(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, c: Vector2, ux: Vector2, y0: float, y1: float, brick: Color, ci: int) -> void:
	var r := ChunkBuilder._bh(cx.hs, 660 + ci)
	if r < 0.28:
		var plaster := cx.wall_col.lerp(Color(0.85, 0.84, 0.8), 0.6)
		acc.r_box(c, ux, 0.28, 0.28, y0, y1, plaster, plaster)
		acc.r_box(c, ux, 0.34, 0.34, y1 - 0.05, y1 + 0.1, ChunkBuilder.CAP_COL, ChunkBuilder.CAP_COL)
	elif r < 0.5:
		var steel := Color(0.55, 0.57, 0.6)
		acc.r_box(c, ux, 0.1, 0.1, y0, y1 + 0.6, steel, steel)
		acc.r_box(c, ux, 0.2, 0.2, y1 + 0.6, y1 + 0.7, ChunkBuilder.IRON_COL, ChunkBuilder.IRON_COL)
	else:
		acc.r_box(c, ux, 0.28, 0.28, y0, y1, brick, brick * 0.7)
		if r > 0.72:
			acc.r_box(c, ux, 0.36, 0.36, y1 - 0.06, y1 + 0.08, ChunkBuilder.CAP_COL, ChunkBuilder.CAP_COL)


static func blok_roof(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	if not cx.fresh or hl < 4.0 or hw < 2.5:
		return
	var hs := cx.hs
	var r := ChunkBuilder._bh(hs, 740)
	var y := cx.wall_top
	if r < 0.3:
		var cnt := 3 + int(ChunkBuilder._bh(hs, 741) * 4.0)
		var z := hw * 0.35 * (ChunkBuilder._bh(hs, 742) * 2.0 - 1.0)
		for k in cnt:
			var c := cen + ux * (hl * 0.7 * (float(k) / float(cnt - 1) * 2.0 - 1.0)) + wx * z
			if cx.reserve_roof(c, Vector2(0.28, 0.28)):
				acc.r_box(c, ux, 0.2, 0.2, y - 0.05, y + 0.85, Color(0.7, 0.7, 0.68), Color(0.3, 0.3, 0.32))
	elif r < 0.5:
		var c := cen + ux * (hl * 0.45 * (ChunkBuilder._bh(hs, 743) * 2.0 - 1.0)) + wx * (hw * 0.3 * (ChunkBuilder._bh(hs, 744) * 2.0 - 1.0))
		if cx.reserve_roof(c, Vector2(1.0, 1.0)):
			for sg: float in [-1.0, 1.0]:
				acc.r_box(c + ux * 0.55 * sg, ux, 0.05, 0.05, y, y + 1.0, ChunkBuilder.IRON_COL, ChunkBuilder.IRON_COL)
			_prism(acc, c, 0.75, y + 1.0, y + 2.3, Color(0.55, 0.6, 0.62), Color(0.4, 0.42, 0.45), 8)
	elif r < 0.65:
		var c := cen + ux * (hl * 0.5 * (ChunkBuilder._bh(hs, 745) * 2.0 - 1.0))
		if cx.reserve_roof(c, Vector2(1.2, 1.2)):
			acc.r_box(c, ux, 0.05, 0.05, y, y + 1.6, ChunkBuilder.IRON_COL, ChunkBuilder.IRON_COL)
			for k in 3:
				var d := ux.rotated(float(k) * 2.1 + ChunkBuilder._bh(hs, 746) * 3.0)
				ChunkBuilder._dish(acc, c + d * 0.2, d, y + 1.0 + 0.3 * float(k), Color(0.82, 0.83, 0.84))


static func _prism(acc: ChunkBuilder.BldAcc, c: Vector2, r: float, y0: float, y1: float, side: Color, top: Color, segs: int) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := c + Vector2(cos(a0), sin(a0)) * r
		var p1 := c + Vector2(cos(a1), sin(a1)) * r
		var m := ((p0 + p1) * 0.5 - c).normalized()
		acc.r_side(p0, p1, y0, y1, Vector3(m.x, 0.0, m.y), side)
		acc.r_vert(ChunkBuilder._v3(c, y1), Vector3.UP, Vector2(0.5, 0.5), top)
		acc.r_vert(ChunkBuilder._v3(p0, y1), Vector3.UP, Vector2(0.5, 0.5), top)
		acc.r_vert(ChunkBuilder._v3(p1, y1), Vector3.UP, Vector2(0.5, 0.5), top)


static func bale(acc: ChunkBuilder.BldAcc, c: Vector2, axis: Vector2, r: float, len: float, y: float, col: Color) -> void:
	var segs := 8
	var az := Vector2(-axis.y, axis.x)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var v0 := az * cos(a0) * r
		var v1 := az * cos(a1) * r
		var h0 := y + sin(a0) * r
		var h1 := y + sin(a1) * r
		var n0 := Vector3(az.x * cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), az.y * cos((a0 + a1) * 0.5)).normalized()
		var p00 := ChunkBuilder._v3(c - axis * len * 0.5 + v0, h0)
		var p01 := ChunkBuilder._v3(c + axis * len * 0.5 + v0, h0)
		var p11 := ChunkBuilder._v3(c + axis * len * 0.5 + v1, h1)
		var p10 := ChunkBuilder._v3(c - axis * len * 0.5 + v1, h1)
		for p in [p00, p01, p11, p00, p11, p10]:
			var q: Vector3 = p
			acc.r_vert(q, n0, Vector2(q.x + q.z, q.y) * 0.3, col)
		var e0 := ChunkBuilder._v3(c + axis * len * 0.5, y)
		var f0 := ChunkBuilder._v3(c - axis * len * 0.5, y)
		var nx := Vector3(axis.x, 0.0, axis.y)
		for p in [e0, p11, p01]:
			acc.r_vert(p, nx, Vector2(0.5, 0.5), col.darkened(0.12))
		for p in [f0, p00, p10]:
			acc.r_vert(p, -nx, Vector2(0.5, 0.5), col.darkened(0.12))


static func barn_extra(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	if not cx.fresh:
		return
	var hs := cx.hs
	var small := hl * hw * 4.0 < 30.0
	if small and ChunkBuilder._bh(hs, 761) < 0.5:
		var s := 1.0 if ChunkBuilder._bh(hs, 762) < 0.5 else -1.0
		var p := cen + wx * s * hw + ux * hl * 0.3
		var out := wx * s
		var out3 := Vector3(out.x, 0.0, out.y)
		panel(acc, p - ux * 0.22 + out * 0.04, p + ux * 0.22 + out * 0.04, cx.lo + 0.35, cx.lo + 0.85, out3, Color(0.2, 0.15, 0.1), 4)
		var g := acc.ground(p + out * 0.9)
		var ramp := p + out * 0.04
		var tip := ramp + out * 0.9
		var y_top := cx.lo + 0.35
		var y_low := g + 0.03
		var plank := Color(0.42, 0.3, 0.2)
		acc.r_pitch_tri(ChunkBuilder._v3(ramp - ux * 0.18, y_top), ChunkBuilder._v3(ramp + ux * 0.18, y_top), ChunkBuilder._v3(tip + ux * 0.18, y_low), plank, ux, out)
		acc.r_pitch_tri(ChunkBuilder._v3(ramp - ux * 0.18, y_top), ChunkBuilder._v3(tip + ux * 0.18, y_low), ChunkBuilder._v3(tip - ux * 0.18, y_low), plank, ux, out)
		return
	if not small and ChunkBuilder._bh(hs, 760) < 0.4:
		var s := 1.0 if ChunkBuilder._bh(hs, 764) < 0.5 else -1.0
		var cnt := 1 + int(ChunkBuilder._bh(hs, 765) * 3.0)
		var col: Color = ChunkBuilder._pick(STRAW, hs >> 5)
		var out := wx * s
		var base := cen + out * (hw + 1.1) - ux * hl * 0.3
		var rr := 0.62
		if not _free(acc, base + ux * float(cnt - 1) * 0.65, ux, float(cnt) * 0.7 + 0.2, 0.8):
			return
		for k in cnt:
			var c := base + ux * float(k) * 1.4
			var g := acc.ground(c)
			bale(acc, c, wx, rr, 1.1, g + rr * 0.95, col)
		if cnt >= 2:
			var c := base + ux * 0.7
			bale(acc, c, wx, rr, 1.1, acc.ground(c) + rr * 2.7, col)


static func flat_clutter(acc: ChunkBuilder.BldAcc, cx: ChunkBuilder.BldCtx, cen: Vector2, ux: Vector2, wx: Vector2, hl: float, hw: float) -> void:
	if hl < 3.0 or hw < 2.6:
		return
	var hs := cx.hs
	var y := cx.wall_top
	var steel := Color(0.62, 0.65, 0.66)
	var dark := Color(0.2, 0.21, 0.23)
	var count := clampi(int(hl * hw / 26.0), 3, 12)
	for k in count:
		var c := cen + ux * ((hl - 1.7) * (ChunkBuilder._bh(hs, 900 + k) * 2.0 - 1.0)) + wx * ((hw - 1.7) * (ChunkBuilder._bh(hs, 930 + k) * 2.0 - 1.0))
		var pick := ChunkBuilder._bh(hs, 960 + k)
		var turn := ux if ChunkBuilder._bh(hs, 990 + k) < 0.6 else wx
		if pick < 0.24:
			if cx.reserve_roof(c, Vector2(0.95, 0.95)):
				acc.r_box(c, turn, 0.85, 0.6, y, y + 0.32, Color(0.8, 0.8, 0.77), Color(0.36, 0.48, 0.56))
				acc.r_box(c, turn, 0.04, 0.6, y + 0.3, y + 0.36, steel, steel)
		elif pick < 0.46:
			if cx.reserve_roof(c, Vector2(0.8, 0.8)):
				acc.r_box(c, turn, 0.62, 0.42, y + 0.18, y + 0.98, ChunkBuilder.AC_COL.darkened(0.08), ChunkBuilder.AC_COL)
				_prism(acc, c, 0.3, y + 0.98, y + 1.03, dark, dark, 8)
				for sg: float in [-1.0, 1.0]:
					acc.r_box(c + turn * 0.5 * sg, turn, 0.05, 0.46, y, y + 0.18, dark, dark)
		elif pick < 0.68:
			if cx.reserve_roof(c, Vector2(0.4, 0.4)):
				_prism(acc, c, 0.17, y, y + 0.72, steel, steel, 6)
				_prism(acc, c, 0.29, y + 0.76, y + 0.9, steel.lightened(0.1), steel.lightened(0.18), 6)
		elif pick < 0.8:
			if cx.reserve_roof(c, Vector2(0.75, 0.75)):
				var brick := FacadeTypes.paint("brick", hs + k)
				acc.r_box(c, turn, 0.62, 0.32, y, y + 1.25, brick, ChunkBuilder.CAP_COL)
				for j in 3:
					acc.r_box(c + turn * (float(j) - 1.0) * 0.38, turn, 0.1, 0.1, y + 1.25, y + 1.5, dark, dark)
		elif pick < 0.9:
			if cx.reserve_roof(c, Vector2(1.5, 1.5)):
				var side := Vector2(-turn.y, turn.x)
				for sg: float in [-1.0, 1.0]:
					acc.r_box(c + turn * 1.3 * sg, turn, 0.04, 0.04, y, y + 1.75, dark, dark)
				acc.r_box(c, turn, 1.3, 0.015, y + 1.66, y + 1.69, dark, dark)
				for j in 4:
					var cloth := FacadeTypes.paint("pastel", hs + k * 3 + j)
					var at := c + turn * (-0.95 + 0.62 * float(j)) + side * 0.01
					acc.r_box(at, turn, 0.24, 0.02, y + 0.85 + 0.2 * float(j % 2), y + 1.66, cloth, cloth)
		else:
			if cx.reserve_roof(c, Vector2(1.0, 1.0)):
				acc.r_box(c, turn, 0.95, 0.1, y, y + 0.05, Color(0.55, 0.4, 0.26), Color(0.62, 0.46, 0.3))
				acc.r_box(c + Vector2(-turn.y, turn.x) * 0.5, turn, 0.5, 0.22, y + 0.18, y + 0.26, Color(0.75, 0.33, 0.25), Color(0.86, 0.42, 0.3))
