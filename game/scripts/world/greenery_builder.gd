class_name GreeneryBuilder
extends RefCounted

static var density := 1.0
static var zoom_frac := 1.0

const TILE := 64.0
const TILES := 4
const MS := 1
const MACRO := 4.0
const VIS_END := 190.0
const VIS_FADE := 24.0
const PROBE := 3
const SPLIT_MIN := 100
const FAR_FRAC := 0.4
const TAB_YAW := 64
const TAB_PAL := 128
const PAL_N := 16
const PAL_STRIDE := 48
const HEIGHT_FACTOR := [1.0, 0.55, 0.8, 0.8, 0.83, 0.7, 0.55, 0.8, 1.0, 1.0, 1.0, 1.0]

const TRACK_HALF := 2.3
const TRACK_STEP := 2.0
const BLOCK_LAYERS := ["road", "sidewalk", "rail", "plaza", "gravel", "parking_asphalt", "parking_concrete"]
const FENCE_PROPS := [11, 12, 13, 26, 36, 37]
const BLOCK_PROPS := {
	0: 1.0, 1: 0.4, 2: 0.4, 4: 1.0, 5: 0.5, 6: 0.5, 7: 0.9, 10: 0.9, 15: 0.7, 16: 1.3, 17: 0.4, 18: 0.8, 20: 2.6, 21: 1.4,
	22: 1.3, 25: 1.1, 28: 1.4, 29: 2.2, 30: 1.4, 31: 1.0, 33: 0.5, 38: 0.9, 40: 1.3, 41: 2.6, 42: 1.6, 43: 0.9, 44: 1.4,
	45: 0.7, 46: 1.1, 47: 2.2, 48: 0.7,
}

const PALETTES := {
	GreenMeshes.SHORT: [Color(0.07, 0.22, 0.08), Color(0.14, 0.31, 0.1), Color(0.28, 0.4, 0.14)],
	GreenMeshes.TALL: [Color(0.08, 0.24, 0.07), Color(0.14, 0.32, 0.09), Color(0.22, 0.38, 0.11)],
	GreenMeshes.WEED: [Color(0.1, 0.28, 0.08), Color(0.15, 0.35, 0.09), Color(0.19, 0.38, 0.1)],
	GreenMeshes.FERN: [Color(0.12, 0.3, 0.09), Color(0.17, 0.4, 0.1), Color(0.24, 0.5, 0.14)],
	GreenMeshes.SHRUB: [Color(0.05, 0.2, 0.07), Color(0.1, 0.3, 0.08), Color(0.2, 0.4, 0.1)],
	GreenMeshes.SEDGE: [Color(0.08, 0.26, 0.07), Color(0.15, 0.36, 0.09), Color(0.26, 0.42, 0.12)],
	GreenMeshes.BRAMBLE: [Color(0.12, 0.28, 0.08), Color(0.17, 0.38, 0.09), Color(0.2, 0.42, 0.09)],
	GreenMeshes.SAPLING: [Color(0.1, 0.3, 0.06), Color(0.2, 0.44, 0.08), Color(0.35, 0.52, 0.1)],
	GreenMeshes.THISTLE: [Color(0.1, 0.27, 0.08), Color(0.15, 0.34, 0.1), Color(0.2, 0.38, 0.12)],
	GreenMeshes.MEADOW_DEBRIS: [Color(0.25, 0.15, 0.08), Color(0.34, 0.22, 0.13), Color(0.44, 0.45, 0.41)],
	GreenMeshes.MOSS: [Color(0.04, 0.2, 0.07), Color(0.08, 0.3, 0.08), Color(0.14, 0.4, 0.1)],
}
const MEADOW_DETAIL_CAP := 768
const MEADOW := [2, 3, 0, 1, 4, 6]
const FLOATS := 20

static var _tab := PackedFloat32Array()


static func frac_for_zoom(zoom: float) -> float:
	return lerpf(1.0, FAR_FRAC, smoothstep(1.0, 2.6, zoom))


static func apply_frac(mm: MultiMesh) -> void:
	var want := -1 if zoom_frac >= 0.999 else maxi(1, ceili(float(mm.instance_count) * zoom_frac))
	if mm.visible_instance_count != want:
		mm.visible_instance_count = want


static func active() -> bool:
	return density > 0.0


static func _table() -> PackedFloat32Array:
	if not _tab.is_empty():
		return _tab
	var t := PackedFloat32Array()
	t.resize(TAB_PAL + GreenMeshes.COUNT * PAL_STRIDE)
	for i in TAB_YAW:
		var a := TAU * float(i) / float(TAB_YAW)
		t[i * 2] = cos(a)
		t[i * 2 + 1] = sin(a)
	for ty: int in PALETTES:
		var stops: Array = PALETTES[ty]
		for i in PAL_N:
			var f := float(i) / float(PAL_N - 1) * 2.0
			var c: Color = (stops[0] as Color).lerp(stops[1], f) if f < 1.0 else (stops[1] as Color).lerp(stops[2], f - 1.0)
			var o := TAB_PAL + ty * PAL_STRIDE + i * 3
			t[o] = c.r
			t[o + 1] = c.g
			t[o + 2] = c.b
	_tab = t
	return t


static func build_into(data: Dictionary, splat: Image, origin: Array, out: Dictionary) -> void:
	var built := build(data, splat, origin)
	var src: Dictionary = built["src"]
	built.erase("src")
	out.merge(built)
	out["grass"] = GrassBuilder.pack(data, src, origin)


static func build(data: Dictionary, splat: Image, origin: Array) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var tab := _table()
	var cx := int(data.get("cx", 0))
	var cz := int(data.get("cz", 0))
	var ox := float(origin[0])
	var oz := float(origin[1])
	var size := float(data.get("size", 256.0))
	var mn := int(size * MS)
	var img := splat
	if img.get_format() != Image.FORMAT_RGB8 and img.get_format() != Image.FORMAT_RGBA8:
		img = splat.duplicate()
		img.convert(Image.FORMAT_RGB8)
	var sd := img.get_data()
	var sw := img.get_width()
	var sh := img.get_height()
	var stride := 4 if img.get_format() == Image.FORMAT_RGBA8 else 3
	var smax_x := float(sw - 1)
	var smax_z := float(sh - 1)

	var blk := PackedByteArray()
	blk.resize(mn * mn)
	var bld := PackedByteArray()
	bld.resize(mn * mn)
	var clsm := PackedByteArray()
	clsm.resize(mn * mn)
	var edge := PackedByteArray()
	edge.resize(mn * mn)
	var layers: Dictionary = data.get("layers", {})
	_raster(clsm, mn, _layer(data, layers, "marsh"), 1, 0.0)
	_raster(clsm, mn, _layer(data, layers, "shore"), 2, 0.0)
	_raster(clsm, mn, _layer(data, layers, "flower"), 3, 0.0)
	var prop_blocks: Array = []
	for pr in data.get("props", []):
		var pk := int(pr[3])
		var fx := float(pr[0])
		var fz := float(pr[1])
		if fx < -3.0 or fz < -3.0 or fx >= size + 3.0 or fz >= size + 3.0:
			continue
		if pk in FENCE_PROPS:
			var fd := Vector2(cos(float(pr[2])), -sin(float(pr[2])))
			for fk in 5:
				var off := (float(fk) - 2.0) * 0.6
				_stamp_block(blk, mn, fx + fd.x * off, fz + fd.y * off, 0.3)
			if fx >= 0.0 and fz >= 0.0 and fx < size and fz < size:
				edge[int(fz * MS) * mn + int(fx * MS)] = 1
		elif pk == 27:
			var frad := float(pr[4]) if pr.size() > 4 else 2.0
			_stamp_block(blk, mn, fx, fz, clampf(frad / 2.0, 0.3, 6.0) * 2.3 + 0.6)
		elif BLOCK_PROPS.has(pk):
			_stamp_block(blk, mn, fx, fz, float(BLOCK_PROPS[pk]))
	for tr in data.get("trees", []):
		var tx0 := float(tr[0])
		var tz0 := float(tr[1])
		if tx0 >= 0.0 and tz0 >= 0.0 and tx0 < size and tz0 < size:
			edge[int(tz0 * MS) * mn + int(tx0 * MS)] = 1
	_raster(blk, mn, _layer(data, layers, "water"), 2, 0.3)
	for name: String in BLOCK_LAYERS:
		_raster(blk, mn, _layer(data, layers, name), 1, 0.9)
	_raster(blk, mn, rail_paving(RailNetwork.inst, Vector2(ox, oz), size), 1, 0.6)
	_raster(blk, mn, rail_track(RailNetwork.inst, Vector2(ox, oz), size), 1, 0.5)
	for b: Dictionary in data.get("buildings", []):
		if b.has("t"):
			var bt := PackedFloat32Array(b["t"])
			_raster(blk, mn, bt, 1, 0.8)
			_raster(bld, mn, bt, 1, 0.8)
	var t_mask := Time.get_ticks_usec()

	var dens := clampf(density, 0.25, 1.5)
	var nc_base := clampi(int(round(2.0 * dens)), 1, 3)
	var mt := int(TILE / MACRO)
	var cap := mt * mt * (nc_base + 2) + MEADOW_DETAIL_CAP / (TILES * TILES)
	var nw := FastNoiseLite.new()
	nw.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nw.seed = 4417
	nw.frequency = 0.013
	var ncl := FastNoiseLite.new()
	ncl.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ncl.seed = 2207
	ncl.frequency = 0.085
	var npf := FastNoiseLite.new()
	npf.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	npf.seed = 9931
	npf.frequency = 0.055

	var rng := RandomNumberGenerator.new()
	rng.seed = (cx * 73856093) ^ (cz * 19349663) ^ 0x5bd1e995
	var bufs: Array[PackedFloat32Array] = []
	for t in GreenMeshes.COUNT:
		var pb := PackedFloat32Array()
		pb.resize(cap * FLOATS)
		bufs.append(pb)
	var counts := PackedInt32Array()
	counts.resize(GreenMeshes.COUNT)
	var totals := PackedInt32Array()
	totals.resize(GreenMeshes.COUNT)
	var tiles: Array = []
	var shuffle_rng := RandomNumberGenerator.new()
	shuffle_rng.seed = (cx * 668265263) ^ (cz * 374761393) ^ 0x2545f491
	var pmax := mn - 1 - PROBE
	var patch_rng := RandomNumberGenerator.new()
	patch_rng.seed = hash(Vector2(ox, oz)) ^ 0x34ea9
	var short_t := GreenMeshes.SHORT
	var tall_t := GreenMeshes.TALL
	var weed_t := GreenMeshes.WEED
	var fern_t := GreenMeshes.FERN
	var shrub_t := GreenMeshes.SHRUB
	var sedge_t := GreenMeshes.SEDGE
	var bramble_t := GreenMeshes.BRAMBLE
	var sapling_t := GreenMeshes.SAPLING
	var moss_t := GreenMeshes.MOSS

	for tz in TILES:
		for tx in TILES:
			counts.fill(0)
			var details := 0
			for mz in mt:
				for mx in mt:
					var gx := tx * mt + mx
					var gz := tz * mt + mz
					var mx0 := float(gx) * MACRO
					var mz0 := float(gz) * MACRO
					var mcx := mx0 + MACRO * 0.5
					var mcz := mz0 + MACRO * 0.5
					var c_px := int(mcx)
					var c_pz := int(mcz)
					var bi := clampi(c_pz, PROBE, pmax) * mn + clampi(c_px, PROBE, pmax)
					var pw := blk[bi - PROBE] | blk[bi + PROBE] | blk[bi - PROBE * mn] | blk[bi + PROBE * mn] | blk[bi]
					var near_any := (blk[bi - PROBE] == 1 or blk[bi + PROBE] == 1 or blk[bi - PROBE * mn] == 1 or blk[bi + PROBE * mn] == 1 or blk[bi] == 1)
					var bank := pw >= 2 and (blk[bi - PROBE] == 2 or blk[bi + PROBE] == 2 or blk[bi - PROBE * mn] == 2 or blk[bi + PROBE * mn] == 2)
					var near_wall := (bld[bi - PROBE] | bld[bi + PROBE] | bld[bi - PROBE * mn] | bld[bi + PROBE * mn] | edge[bi - PROBE] | edge[bi + PROBE] | edge[bi - PROBE * mn] | edge[bi + PROBE * mn] | edge[bi] | bld[bi]) != 0
					var has_cls := (clsm[bi - PROBE] | clsm[bi + PROBE] | clsm[bi - PROBE * mn] | clsm[bi + PROBE * mn] | clsm[bi]) != 0
					var s0 := (c_pz * sw + c_px) * stride
					var sa := ((c_pz - 2) * sw + c_px - 2) * stride
					var sb := ((c_pz - 2) * sw + c_px + 1) * stride
					var sc := ((c_pz + 1) * sw + c_px - 2) * stride
					var sdd := ((c_pz + 1) * sw + c_px + 1) * stride
					if c_px < 2 or c_pz < 2 or c_px + 2 >= sw or c_pz + 2 >= sh:
						sa = s0
						sb = s0
						sc = s0
						sdd = s0
					var all_field := sd[s0] > 128 and sd[sa] > 128 and sd[sb] > 128 and sd[sc] > 128 and sd[sdd] > 128 and sd[s0 + 1] <= 128 and sd[s0 + 2] <= 128
					var near := near_any or near_wall or bank
					if all_field and not near and not has_cls:
						continue
					var all_forest := sd[s0 + 1] > 128 and sd[sa + 1] > 128 and sd[sb + 1] > 128 and sd[sc + 1] > 128 and sd[sdd + 1] > 128 and sd[s0 + 2] <= 128
					var all_urban := sd[s0 + 2] > 128 and sd[sa + 2] > 128 and sd[sb + 2] > 128 and sd[sc + 2] > 128 and sd[sdd + 2] > 128
					var nc := nc_base
					if all_urban and not has_cls:
						nc = 2 if near_wall else 1
					elif near or has_cls:
						nc += 2
					var w := 0.5
					var pf := 0.0
					if not all_forest:
						w = smoothstep(-0.12, 0.42, nw.get_noise_2d(ox + mcx, oz + mcz))
						pf = npf.get_noise_2d(ox + mcx, oz + mcz)
					if not (all_field or all_forest or all_urban or has_cls or bank) and c_px < sw and c_pz < sh:
						var budget := MEADOW_DETAIL_CAP / (TILES * TILES) - details
						details += _meadow_patch(bufs, counts, tab, blk, sd, mn, sw, stride,
							Vector2(ox, oz), Vector2(mcx, mcz), w, pf, budget, patch_rng)
					var clump := smoothstep(0.0, 0.45, ncl.get_noise_2d(ox + mcx, oz + mcz))
					var field_edge := not all_field
					var forest_edge := not all_forest
					var wf := fposmod(mx0 * 0.113 + mz0 * 0.071, 1.0)
					var sstep := MACRO / float(nc)
					for sj in nc:
						var r1 := rng.randi()
						var h := (r1 * 1103515245 + 12345) & 0xFFFFFFFF
						var x := mx0 + (0.1 + 0.8 * float(r1 & 255) / 255.0) * MACRO
						var z := mz0 + (float(sj) + 0.1 + 0.8 * float((r1 >> 8) & 255) / 255.0) * sstep
						var mi := int(z * MS) * mn + int(x * MS)
						if blk[mi] != 0:
							continue
						var roll := float((r1 >> 16) & 255) / 255.0
						var yi := (r1 >> 24) & 63
						var k1 := float((h >> 8) & 255) / 255.0
						var k2 := float((h >> 16) & 255) / 255.0
						var k3 := float((h >> 24) & 255) / 255.0
						var k4 := float((h ^ (h >> 13)) & 255) / 255.0
						var cls := 0
						var cl := clsm[mi]
						if cl != 0:
							cls = 3 + cl
						else:
							var so := (mini(int(z), int(smax_z)) * sw + mini(int(x), int(smax_x))) * stride
							if sd[so + 2] > 128:
								cls = 3
							elif sd[so + 1] > 128:
								cls = 2
							elif sd[so] > 128:
								cls = 1
						var big := 1.0 + 0.6 * k1
						if cls == 0:
							var tp := w * 0.55
							if near:
								tp = maxf(tp, 0.5)
							var y := Terrain.height(ox + x, oz + z) - 0.02
							if roll < tp:
								_add(bufs, counts, tab, tall_t, clampf(w * 0.7 + k2 * 0.4, 0.0, 1.0), x, y, z, yi, 0.6 + 0.4 * k1, 0.8 + 0.5 * k2, k4)
							elif k3 < 0.06 + 0.55 * clump + (0.2 if near else 0.0):
								_add(bufs, counts, tab, short_t, k2, x, y, z, yi, 0.65 + 0.7 * k1, 0.6 + 0.8 * k2, k4 * 0.5 + 0.5 * clump * k1)
							if near:
								if k3 < 0.16:
									var wv := wf
									if near_wall and k4 > 0.45:
										wv = 0.8 + 0.19 * k1
									_add(bufs, counts, tab, weed_t, k2, x, y, z, yi + 11, 0.55 + 0.35 * k1, 0.65 + 0.4 * k4, wv)
								elif bank and k3 < 0.7:
									_add(bufs, counts, tab, sedge_t, k2, x, y, z, yi + 5, 0.9 + 0.5 * k1, 0.9 + 0.5 * k4, k4)
								elif bank and k3 < 0.82:
									_add(bufs, counts, tab, sapling_t, k4, x, y, z, yi, 0.8 + 0.5 * k1, 0.8 + 0.5 * k2, 0.7 + 0.3 * k1)
								elif near_wall and k3 < 0.9:
									_add(bufs, counts, tab, shrub_t, k4, x, y, z, yi, 0.7 + 0.5 * k1, 0.7 + 0.5 * k2, k2)
							elif w > 0.5 and k3 > 0.99:
								_add(bufs, counts, tab, sapling_t, k4, x, y, z, yi, 0.8 + 0.5 * k1, 0.8 + 0.5 * k2, k1)
							elif w > 0.5 and k3 > 0.96:
								_add(bufs, counts, tab, shrub_t, k4, x, y, z, yi, 0.8 + 0.7 * k1, 0.7 + 0.6 * k2, k2)
							if pf > 0.1 and k4 < (pf - 0.1) * 1.8:
								_flower(bufs, counts, tab, x, y, z, yi, k1, k2, k3, blk, mn)
						elif cls == 1:
							if (near or field_edge) and roll < 0.85:
								var y1 := Terrain.height(ox + x, oz + z) - 0.02
								if roll < 0.2 + w * 0.5:
									_add(bufs, counts, tab, tall_t, clampf(w * 0.7 + k2 * 0.4, 0.0, 1.0), x, y1, z, yi, 0.8 + 0.5 * k1, 0.8 + 0.5 * k2, k4)
								else:
									_add(bufs, counts, tab, short_t, k2, x, y1, z, yi, big, 0.8 + 0.5 * k2, k4)
								if k3 < 0.1:
									_add(bufs, counts, tab, weed_t, k2, x, y1, z, yi + 11, 0.55 + 0.35 * k1, 0.65 + 0.4 * k4, wf)
								if pf > 0.15 and k4 < 0.3:
									_flower(bufs, counts, tab, x, y1, z, yi, k1, k2, k3, blk, mn)
						elif cls == 2:
							var fe := forest_edge or near_any
							var y2 := Terrain.height(ox + x, oz + z) - 0.02
							if roll < 0.55:
								_add(bufs, counts, tab, fern_t, k3, x, y2, z, yi, 0.65 + 0.45 * k1, 0.7 + 0.5 * k2, k4)
							elif roll < 0.62:
								_add(bufs, counts, tab, shrub_t, k4, x, y2, z, yi, 0.7 + 0.6 * k1, 0.7 + 0.5 * k2, k2)
							elif fe and roll < 0.75:
								_add(bufs, counts, tab, bramble_t, k3, x, y2, z, yi, 0.9 + 0.6 * k1, 0.8 + 0.5 * k2, k4)
							elif fe and roll < 0.85:
								_add(bufs, counts, tab, tall_t, k3 * 0.6, x, y2, z, yi, 0.8 + 0.5 * k1, 0.8 + 0.5 * k2, k4)
							elif not fe and roll < 0.75:
								_add(bufs, counts, tab, moss_t, k3, x, y2, z, yi, 1.0 + 0.6 * k1, 1.0, k4)
						elif cls == 3:
							if near_wall or roll < 0.35:
								var y5 := Terrain.height(ox + x, oz + z) - 0.02
								if roll < 0.6:
									_add(bufs, counts, tab, short_t, k2, x, y5, z, yi, 0.7 + 0.5 * k1, 0.7 + 0.5 * k2, k4)
								if k3 < 0.1:
									_add(bufs, counts, tab, weed_t, k2, x, y5, z, yi + 11, 0.5 + 0.3 * k1, 0.6 + 0.35 * k4, wf)
						elif cls == 4:
							var y6 := Terrain.height(ox + x, oz + z) - 0.02
							if roll < 0.85:
								_add(bufs, counts, tab, sedge_t, k3, x, y6, z, yi, 1.0 + 0.5 * k1, 0.8 + 0.6 * k2, k4)
							else:
								_add(bufs, counts, tab, tall_t, 0.3 + 0.4 * k3, x, y6, z, yi, 0.9 + 0.5 * k1, 0.9 + 0.6 * k2, 0.76 + 0.24 * k4)
						elif cls == 5:
							var y7 := Terrain.height(ox + x, oz + z) - 0.02
							if roll < 0.5:
								_add(bufs, counts, tab, sedge_t, k3, x, y7, z, yi, 0.9 + 0.5 * k1, 0.8 + 0.6 * k2, k4)
							elif roll < 0.92:
								_add(bufs, counts, tab, tall_t, 0.2 + 0.5 * k3, x, y7, z, yi, 0.9 + 0.5 * k1, 0.9 + 0.5 * k2, 0.5 + 0.5 * k4)
						else:
							var y8 := Terrain.height(ox + x, oz + z) - 0.02
							_flower(bufs, counts, tab, x, y8, z, yi, k1, k2, k3, blk, mn)
							if k4 < 0.5:
								_add(bufs, counts, tab, short_t, k2, x, y8, z, yi, 0.8 + 0.4 * k1, 0.7 + 0.4 * k2, k3)
			for t in GreenMeshes.COUNT:
				var n := counts[t]
				if n > 0:
					totals[t] += n
					var nvar: int = GreenMeshes.VARIANTS[t]
					var src_buf := bufs[t]
					var perm := PackedInt32Array()
					perm.resize(n)
					for i in n:
						perm[i] = i
					for i in range(n - 1, 0, -1):
						var j := int(shuffle_rng.randi() % (i + 1))
						var tmp := perm[i]
						perm[i] = perm[j]
						perm[j] = tmp
					var split := nvar > 1 and n >= SPLIT_MIN
					var parts: Array[PackedFloat32Array] = []
					parts.resize(nvar if split else 1)
					for i in perm:
						var o := i * FLOATS
						var vi := clampi(int(src_buf[o + 16]), 0, nvar - 1) if split else 0
						parts[vi].append_array(src_buf.slice(o, o + FLOATS))
					for vi in parts.size():
						if not parts[vi].is_empty():
							tiles.append({"type": t, "variant": vi if split else -1, "tx": tx, "tz": tz, "buf": parts[vi]})
	var total := 0
	for n in totals:
		total += n
	var t_end := Time.get_ticks_usec()
	var src := {"mn": mn, "blk": blk, "cls": clsm, "splat": sd, "sw": sw, "sh": sh, "stride": stride}
	return {"tiles": tiles, "counts": totals, "total": total, "us": t_end - t0, "mask_us": t_mask - t0, "noise_us": t_end - t_mask, "src": src}


static func _meadow_patch(bufs: Array[PackedFloat32Array], counts: PackedInt32Array,
		tab: PackedFloat32Array, blocked: PackedByteArray, splat: PackedByteArray,
		size: int, width: int, stride: int, origin: Vector2, center: Vector2,
		grass: float, flowers: float, budget: int, rng: RandomNumberGenerator) -> int:
	if budget <= 0:
		return 0
	var roll := rng.randf()
	var kind := GreenMeshes.TALL
	var count := 0
	if roll < 0.030:
		kind = GreenMeshes.MEADOW_DEBRIS
		count = 1
	elif flowers > 0.26 and roll < 0.40:
		kind = GreenMeshes.FLOWER if roll > 0.10 else GreenMeshes.THISTLE
		count = 3
	elif grass > 0.57 and roll < 0.59:
		count = 3
	var added := 0
	var hub := center + Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7))
	for i in mini(count, budget):
		var p := hub + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.22, 1.06)
		var cell := Vector2i(p)
		var sample := (cell.y * width + cell.x) * stride
		if blocked[cell.y * size + cell.x] != 0 or splat[sample] > 128 or splat[sample + 1] > 128 or splat[sample + 2] > 128:
			continue
		var y := Terrain.height(origin.x + p.x, origin.y + p.y) - 0.015
		var yaw := rng.randi_range(0, 63)
		var v := rng.randf()
		if kind == GreenMeshes.FLOWER:
			_flower(bufs, counts, tab, p.x, y, p.y, yaw, v, rng.randf(), 0.34, blocked, size)
		elif kind == GreenMeshes.MEADOW_DEBRIS:
			_add(bufs, counts, tab, kind, 0.25 if roll < 0.016 else 0.98, p.x, y, p.y, yaw,
				0.82 + v * 0.5, 0.8 + v * 0.43, 0.1 if roll < 0.016 else 0.9)
		else:
			_add(bufs, counts, tab, kind, 0.75, p.x, y, p.y, yaw, (0.4 if kind == GreenMeshes.THISTLE else 0.62) + v * 0.2,
				(0.8 if kind == GreenMeshes.THISTLE else 1.42) + v * 0.34, v)
		added += 1
	return added


static func _flower(bufs: Array[PackedFloat32Array], counts: PackedInt32Array, tab: PackedFloat32Array, x: float, y: float, z: float, yi: int, k1: float, k2: float, k3: float, blocked: PackedByteArray, side: int) -> void:
	_flower_one(bufs, counts, tab, x, y, z, yi, k1, k2, k3)
	if k2 < 0.6:
		var a := (yi & 63) * 2
		var d := 0.38 + 0.3 * k1
		var px := x + tab[a] * d
		var pz := z + tab[a + 1] * d
		if px < 0.0 or pz < 0.0 or px >= side or pz >= side or blocked[int(pz) * side + int(px)] != 0:
			return
		_flower_one(bufs, counts, tab, px, y, pz, yi + 23, 1.0 - k1, k2, k3)


static func _flower_one(bufs: Array[PackedFloat32Array], counts: PackedInt32Array, tab: PackedFloat32Array, x: float, y: float, z: float, yi: int, k1: float, k2: float, k3: float) -> void:
	var cell := int(floorf(x / 9.0)) * 7919 + int(floorf(z / 9.0)) * 104729
	var ci := (cell ^ (cell >> 7)) & 0x7fffffff
	if k3 > 0.75:
		ci += int(k2 * 6.0)
	var t := GreenMeshes.FLOWER
	var n := counts[t]
	var buf := bufs[t]
	var o := n * FLOATS
	if o >= buf.size():
		return
	var sx := 0.46 + 0.26 * k1
	var yy := yi & 63
	var c := tab[yy * 2] * sx
	var s := tab[yy * 2 + 1] * sx
	buf[o] = c
	buf[o + 2] = s
	buf[o + 3] = x
	buf[o + 5] = (0.62 + 0.36 * k2) * HEIGHT_FACTOR[GreenMeshes.FLOWER]
	buf[o + 7] = y
	buf[o + 8] = -s
	buf[o + 10] = c
	buf[o + 11] = z
	buf[o + 12] = 0.34 + 0.14 * k1
	buf[o + 13] = 0.52 + 0.12 * k2
	buf[o + 14] = 0.2 + 0.06 * k1
	buf[o + 15] = 1.0
	buf[o + 16] = float(int(k3 * 2.99) if k3 <= 0.75 else int(k1 * 2.99))
	buf[o + 17] = (fposmod(x * 13.37 + z * 7.13, 1.0) - 0.5) * 0.9
	buf[o + 18] = 0.88 + 0.24 * fposmod(x * 3.7 + z * 11.3, 1.0)
	buf[o + 19] = float(MEADOW[ci % MEADOW.size()])
	counts[t] = n + 1


static func _add(bufs: Array[PackedFloat32Array], counts: PackedInt32Array, tab: PackedFloat32Array, t: int, k: float, x: float, y: float, z: float, yi: int, sx: float, sy: float, vf: float) -> void:
	var n := counts[t]
	var buf := bufs[t]
	var o := n * FLOATS
	if o >= buf.size():
		return
	var yy := yi & 63
	var c := tab[yy * 2] * sx
	var s := tab[yy * 2 + 1] * sx
	var po := TAB_PAL + t * PAL_STRIDE + int(k * 15.99) * 3
	var nv: int = GreenMeshes.VARIANTS[t]
	var vi := 0
	if t == GreenMeshes.SHORT:
		vi = 0 if vf < 0.1 else (1 if vf < 0.17 else (2 if vf < 0.24 else (3 if vf < 0.52 else (4 if vf < 0.72 else 5))))
	else:
		vi = mini(int(vf * float(nv)), nv - 1)
	buf[o] = c
	buf[o + 2] = s
	buf[o + 3] = x
	buf[o + 5] = sy * float(HEIGHT_FACTOR[t])
	buf[o + 7] = y
	buf[o + 8] = -s
	buf[o + 10] = c
	buf[o + 11] = z
	buf[o + 12] = tab[po]
	buf[o + 13] = tab[po + 1]
	buf[o + 14] = tab[po + 2]
	buf[o + 15] = 1.0
	buf[o + 16] = float(vi)
	buf[o + 17] = (fposmod(x * 13.37 + z * 7.13, 1.0) - 0.5) * 0.9
	buf[o + 18] = 0.88 + 0.24 * fposmod(x * 3.7 + z * 11.3, 1.0)
	buf[o + 19] = -1.0 if t == GreenMeshes.MEADOW_DEBRIS else float(12 + int(fposmod(x * 5.1 + z * 2.3, 1.0) * 2.99)) if t == GreenMeshes.SHORT else 0.0
	counts[t] = n + 1


static func _quad(out: PackedFloat32Array, origin: Vector2, t: Vector2, o: Vector2, a0: float, a1: float, l0: float, l1: float, at: Vector2) -> void:
	var c: Array[Vector2] = []
	for a: float in [a0, a1]:
		for l: float in [l0, l1]:
			c.append(origin + t * a + o * l - at)
	out.append_array(PackedFloat32Array([c[0].x, c[0].y, c[1].x, c[1].y, c[3].x, c[3].y, c[0].x, c[0].y, c[3].x, c[3].y, c[2].x, c[2].y]))


static func rail_track(net: RailNetwork, at: Vector2, size: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if net == null or net.line == null:
		return out
	var area := Rect2(at, Vector2(size, size)).grow(TRACK_HALF + 4.0)
	var line := net.line
	var lanes: Array[Vector2] = [Vector2(0.0, line.length)]
	if line.has_loop:
		lanes.append(Vector2(line.loop_s0, line.loop_s1))
	for lane in lanes.size():
		var s0: float = lanes[lane].x
		var s1: float = lanes[lane].y
		var count := maxi(2, ceili((s1 - s0) / TRACK_STEP) + 1)
		var prev := Vector2.ZERO
		for i in count:
			var p3 := line.lane_pos(lerpf(s0, s1, float(i) / float(count - 1)), lane)
			var cur := Vector2(p3.x, p3.z)
			if i > 0 and (area.has_point(cur) or area.has_point(prev)):
				var d := cur - prev
				var len := d.length()
				if len > 0.01:
					var t := d / len
					_quad(out, prev, t, Vector2(-t.y, t.x), -0.3, len + 0.3, -TRACK_HALF, TRACK_HALF, at)
			prev = cur
	return out


static func rail_paving(net: RailNetwork, at: Vector2, size: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if net == null:
		return out
	var area := Rect2(at, Vector2(size, size))
	for pf: Dictionary in net.platforms:
		if not (pf["box"] as Rect2).grow(24.0).intersects(area):
			continue
		var origin: Vector2 = pf["origin"]
		var t: Vector2 = pf["t"]
		var o: Vector2 = pf["o"]
		var len: float = pf["len"]
		var l0: float = pf["l0"]
		var l1: float = pf["l1"]
		_quad(out, origin, t, o, -RailNetwork.RAMP, len + RailNetwork.RAMP, l0 - 0.5, l1 + 0.5, at)
		if not bool(pf["rear"]):
			continue
		var ra: float = pf["rear_a"]
		var full := bool((net.stations[int(pf["station"])] as Dictionary).get("building", false))
		var reach := RailNetwork.REAR_RAMP + (RailVisuals.REAR_PATH if full else 6.0)
		_quad(out, origin, t, o, ra - RailNetwork.REAR_HALF - 0.3, ra + RailNetwork.REAR_HALF + 0.3, l1, l1 + reach, at)
		if full:
			var pc := l1 + reach + 3.0
			_quad(out, origin, t, o, ra - 5.4, ra + 5.4, pc - 4.4, pc + 4.4, at)
	return out


static func _stamp_block(mask: PackedByteArray, mn: int, x: float, z: float, r: float) -> void:
	var c0 := maxi(int(floorf((x - r) * MS)), 0)
	var c1 := mini(int(floorf((x + r) * MS)), mn - 1)
	var r0 := maxi(int(floorf((z - r) * MS)), 0)
	var r1 := mini(int(floorf((z + r) * MS)), mn - 1)
	for rr in range(r0, r1 + 1):
		for cc in range(c0, c1 + 1):
			mask[rr * mn + cc] = 1


static func _layer(data: Dictionary, layers: Dictionary, name: String) -> PackedFloat32Array:
	var flat: Array = layers.get(name, []) if layers.has(name) else data.get(name, [])
	return PackedFloat32Array(flat)


static func _raster(mask: PackedByteArray, mn: int, flat: PackedFloat32Array, val: int, grow: float) -> void:
	var cnt := flat.size() / 6
	var sc := float(MS)
	var g := grow * sc
	var last := mn - 1
	for t in cnt:
		var i := t * 6
		var ax := flat[i] * sc
		var az := flat[i + 1] * sc
		var bx := flat[i + 2] * sc
		var bz := flat[i + 3] * sc
		var cx := flat[i + 4] * sc
		var cz := flat[i + 5] * sc
		var z0 := minf(az, minf(bz, cz))
		var z1 := maxf(az, maxf(bz, cz))
		var x0 := minf(ax, minf(bx, cx))
		var x1 := maxf(ax, maxf(bx, cx))
		if (x1 - x0 + 2.0 * g) * (z1 - z0 + 2.0 * g) <= 18.0:
			var fc0 := maxi(int(floorf(x0 - g)), 0)
			var fc1 := mini(int(floorf(x1 + g)), last)
			for fr in range(maxi(int(floorf(z0 - g)), 0), mini(int(floorf(z1 + g)), last) + 1):
				var frow := fr * mn
				for fc in range(fc0, fc1 + 1):
					mask[frow + fc] = val
			continue
		var e0z0 := minf(az, bz)
		var e0z1 := maxf(az, bz)
		var e1z0 := minf(bz, cz)
		var e1z1 := maxf(bz, cz)
		var e2z0 := minf(cz, az)
		var e2z1 := maxf(cz, az)
		var e0x0 := ax if az <= bz else bx
		var e1x0 := bx if bz <= cz else cx
		var e2x0 := cx if cz <= az else ax
		var e0s := (bx - ax) / (bz - az) if absf(bz - az) > 1.0e-6 else 0.0
		var e1s := (cx - bx) / (cz - bz) if absf(cz - bz) > 1.0e-6 else 0.0
		var e2s := (ax - cx) / (az - cz) if absf(az - cz) > 1.0e-6 else 0.0
		var r0 := maxi(int(floorf(z0 - g)), 0)
		var r1 := mini(int(floorf(z1 + g)), last)
		for r in range(r0, r1 + 1):
			var za := maxf(float(r) - g, z0)
			var zb := minf(float(r + 1) + g, z1)
			if za > zb:
				continue
			var xmin := 1.0e9
			var xmax := -1.0e9
			var lo := maxf(e0z0, za)
			var hi := minf(e0z1, zb)
			if lo <= hi:
				if e0z1 - e0z0 < 1.0e-6:
					xmin = minf(xmin, minf(ax, bx))
					xmax = maxf(xmax, maxf(ax, bx))
				else:
					var xa := e0x0 + (lo - e0z0) * e0s
					var xb := e0x0 + (hi - e0z0) * e0s
					xmin = minf(xmin, minf(xa, xb))
					xmax = maxf(xmax, maxf(xa, xb))
			lo = maxf(e1z0, za)
			hi = minf(e1z1, zb)
			if lo <= hi:
				if e1z1 - e1z0 < 1.0e-6:
					xmin = minf(xmin, minf(bx, cx))
					xmax = maxf(xmax, maxf(bx, cx))
				else:
					var xc := e1x0 + (lo - e1z0) * e1s
					var xd := e1x0 + (hi - e1z0) * e1s
					xmin = minf(xmin, minf(xc, xd))
					xmax = maxf(xmax, maxf(xc, xd))
			lo = maxf(e2z0, za)
			hi = minf(e2z1, zb)
			if lo <= hi:
				if e2z1 - e2z0 < 1.0e-6:
					xmin = minf(xmin, minf(cx, ax))
					xmax = maxf(xmax, maxf(cx, ax))
				else:
					var xe := e2x0 + (lo - e2z0) * e2s
					var xf := e2x0 + (hi - e2z0) * e2s
					xmin = minf(xmin, minf(xe, xf))
					xmax = maxf(xmax, maxf(xe, xf))
			if xmin > xmax:
				continue
			var c0 := maxi(int(floorf(xmin - g)), 0)
			var c1 := mini(int(floorf(xmax + g)), last)
			var row := r * mn
			for c in range(c0, c1 + 1):
				mask[row + c] = val
