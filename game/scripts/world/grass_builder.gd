class_name GrassBuilder
extends RefCounted

const CELL := 16.0
const FLOATS := 20
const DENSITY := [0.0, 2.4, 4.6, 8.0]
const RADIUS := [0.0, 30.0, 48.0, 68.0]
const NEAR_FRACTION := 0.28
const TIERS := [0.25, 0.5, 1.0]
const MAX_REACH_SCALE := 1.3
const FAR_NEAR_FRACTION := 0.08
const FAR_DENSITY := 0.55
const ZOOM_FROM := 0.8
const ZOOM_TO := 2.6

const KIND_GRASS := 0.0
const KIND_LAWN := 1.0
const KIND_REED := 2.0


static func pack(data: Dictionary, src: Dictionary, origin: Array) -> Dictionary:
	var mn: int = src["mn"]
	var crop := PackedByteArray()
	crop.resize(mn * mn)
	for strip: Array in data.get("crops", []):
		GreeneryBuilder._raster(crop, mn, PackedFloat32Array(strip.slice(2)), 1, 0.0)
	return {
		"ox": float(origin[0]),
		"oz": float(origin[1]),
		"mn": mn,
		"blk": src["blk"],
		"cls": src["cls"],
		"crop": crop,
		"splat": src["splat"],
		"sw": src["sw"],
		"sh": src["sh"],
		"stride": src["stride"],
	}


static func thin_at(dist: float, quality: int, reach_scale: float = 1.0, near_fraction: float = NEAR_FRACTION, density: float = 1.0) -> float:
	var base: float = RADIUS[quality]
	if base <= 0.0:
		return 0.0
	return (1.0 - smoothstep(base * near_fraction, base * reach_scale, dist)) * density


static func reach_scale_for(zoom: float) -> float:
	return lerpf(1.0, MAX_REACH_SCALE, smoothstep(ZOOM_FROM, ZOOM_TO, zoom))


static func near_fraction_for(zoom: float) -> float:
	return lerpf(NEAR_FRACTION, FAR_NEAR_FRACTION, smoothstep(ZOOM_FROM, ZOOM_TO, zoom))


static func density_for(zoom: float) -> float:
	return lerpf(1.0, FAR_DENSITY, smoothstep(ZOOM_FROM, ZOOM_TO, zoom))


static func cells_per_side(field: Dictionary) -> int:
	return int(ceil(float(field["mn"]) / CELL))


static func tier_for(thin: float) -> int:
	for i in TIERS.size():
		if thin <= float(TIERS[i]):
			return i
	return TIERS.size() - 1


static func visible_count(ranks: PackedFloat32Array, thin: float) -> int:
	if thin <= 0.0:
		return 0
	if thin >= 1.0:
		return ranks.size()
	return ranks.bsearch(thin)


static func generate(field: Dictionary, ci: int, cj: int, quality: int, tier: int) -> Dictionary:
	var out := {"buf": PackedFloat32Array(), "ranks": PackedFloat32Array(), "count": 0}
	if quality <= 0:
		return out
	var mn: int = field["mn"]
	var ox: float = field["ox"]
	var oz: float = field["oz"]
	var blk: PackedByteArray = field["blk"]
	var cls: PackedByteArray = field["cls"]
	var crop: PackedByteArray = field["crop"]
	var splat: PackedByteArray = field["splat"]
	var sw: int = field["sw"]
	var sh: int = field["sh"]
	var stride: int = field["stride"]
	var x0 := float(ci) * CELL
	var z0 := float(cj) * CELL
	var full := int(CELL * CELL * float(DENSITY[quality]))
	var tries := int(ceil(float(full) * float(TIERS[tier])))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(int(floor(ox)), int(floor(oz)), ci * 64 + cj)) ^ 0x6a09e667
	var n_tone := FastNoiseLite.new()
	n_tone.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_tone.seed = 5521
	n_tone.frequency = 0.021
	var n_dry := FastNoiseLite.new()
	n_dry.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_dry.seed = 8803
	n_dry.frequency = 0.0105
	var n_tall := FastNoiseLite.new()
	n_tall.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_tall.seed = 3109
	n_tall.frequency = 0.035
	var buf := PackedFloat32Array()
	buf.resize(tries * FLOATS)
	var ranks := PackedFloat32Array()
	ranks.resize(tries)
	var count := 0
	var last := mn - 1
	var inv_full := 1.0 / float(maxi(full, 1))
	for i in tries:
		var lx := x0 + rng.randf() * CELL
		var lz := z0 + rng.randf() * CELL
		var r1 := rng.randf()
		var r2 := rng.randf()
		var r3 := rng.randf()
		var r4 := rng.randf()
		if lx >= float(mn) or lz >= float(mn):
			continue
		var xi := mini(int(lx), last)
		var zi := mini(int(lz), last)
		var mi := zi * mn + xi
		if blk[mi] != 0 or crop[mi] != 0:
			continue
		var so := (mini(zi, sh - 1) * sw + mini(xi, sw - 1)) * stride
		var cl := cls[mi]
		var wx := ox + lx
		var wz := oz + lz
		var tall_n := n_tall.get_noise_2d(wx, wz)
		var dens := 1.0
		var h_lo := 0.4
		var h_hi := 0.75
		var kind := KIND_GRASS
		if cl == 1:
			dens = 1.0
			h_lo = 1.1
			h_hi = 2.1
			kind = KIND_REED
		elif cl == 2:
			dens = 0.95
			h_lo = 0.55
			h_hi = 1.0
		elif splat[so + 1] > 128 and splat[so + 2] <= 128:
			dens = 0.3
			h_lo = 0.2
			h_hi = 0.38
		elif splat[so + 2] > 128:
			dens = 0.9
			h_lo = 0.1
			h_hi = 0.2 + 0.2 * smoothstep(0.2, 0.6, tall_n)
			kind = KIND_LAWN
		elif splat[so] > 128:
			dens = 0.85
			h_lo = 0.3
			h_hi = 0.6
		else:
			dens = 1.0 - 0.45 * smoothstep(-0.2, -0.5, tall_n)
			h_lo = 0.38 + 0.12 * smoothstep(0.0, 0.6, tall_n)
			h_hi = 0.7 + 0.35 * smoothstep(0.0, 0.7, tall_n)
		if kind != KIND_REED:
			var near_road := (blk[zi * mn + clampi(xi - 2, 0, last)] == 1 or blk[zi * mn + clampi(xi + 2, 0, last)] == 1
				or blk[clampi(zi - 2, 0, last) * mn + xi] == 1 or blk[clampi(zi + 2, 0, last) * mn + xi] == 1)
			if near_road:
				dens *= 0.6
				h_hi *= 0.7
				h_lo *= 0.7
		if r3 > dens:
			continue
		var o := count * FLOATS
		var yaw := r1 * TAU
		var c := cos(yaw)
		var s := sin(yaw)
		var sx := 0.85 + 0.5 * r2
		var sy := lerpf(h_lo, h_hi, r4)
		if kind == KIND_REED:
			sx *= 0.8
		var tone := n_tone.get_noise_2d(wx, wz)
		var dry := smoothstep(0.15, 0.7, n_dry.get_noise_2d(wx, wz)) * (0.35 if kind != KIND_GRASS else 0.85)
		dry = clampf(dry + (r2 - 0.5) * 0.25, 0.0, 1.0)
		var shade := 0.88 + 0.24 * (tone * 0.5 + 0.5)
		var gy := Terrain.height(wx, wz) - 0.03
		buf[o] = c * sx
		buf[o + 1] = 0.0
		buf[o + 2] = s * sx
		buf[o + 3] = lx - x0
		buf[o + 4] = 0.0
		buf[o + 5] = sy
		buf[o + 6] = 0.0
		buf[o + 7] = gy
		buf[o + 8] = -s * sx
		buf[o + 9] = 0.0
		buf[o + 10] = c * sx
		buf[o + 11] = lz - z0
		var g := lerpf(0.31, 0.43, r1 * 0.5 + 0.5 * (tone * 0.5 + 0.5))
		buf[o + 12] = lerpf(0.14, 0.26, r4) * shade
		buf[o + 13] = g * shade
		buf[o + 14] = lerpf(0.07, 0.14, r2) * shade
		buf[o + 15] = dry
		buf[o + 16] = float(i) * inv_full
		buf[o + 17] = r3 / maxf(dens, 0.01)
		buf[o + 18] = (r1 - 0.5) * 2.0
		buf[o + 19] = kind
		ranks[count] = float(i) * inv_full
		count += 1
	out["buf"] = buf.slice(0, count * FLOATS)
	out["ranks"] = ranks.slice(0, count)
	out["count"] = count
	return out
