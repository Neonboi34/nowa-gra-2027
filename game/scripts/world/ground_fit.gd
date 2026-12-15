class_name GroundFit
extends RefCounted

const MAX_DROP := 3.0
const EDGE_STEP := 2.0
const GRID_STEP := 4.0
const PLINTH_BUILDING := 0.25
const PLINTH_SMALL := 0.12
const PLINTH_TALL := 0.4
const SMALL_AREA := 36.0
const STEP_RISE := 0.17
const STEP_MIN := 0.3


static func plinth_for(kind: String, area: float) -> float:
	match kind:
		"barn":
			return PLINTH_SMALL
		"kamienica", "landmark":
			return PLINTH_TALL
	if absf(area) < SMALL_AREA:
		return PLINTH_SMALL
	return PLINTH_BUILDING


static func footprint(pts: PackedVector2Array, ox: float, oz: float) -> Dictionary:
	var n := pts.size()
	var lo := INF
	var hi := -INF
	var sum := 0.0
	var count := 0
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	var samples := PackedVector3Array()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		mn = mn.min(a)
		mx = mx.max(a)
		var steps := maxi(1, ceili(a.distance_to(b) / EDGE_STEP))
		for k in steps:
			var p := a.lerp(b, float(k) / float(steps))
			samples.append(Vector3(p.x, 0.0, p.y))
	if mx.x - mn.x > GRID_STEP and mx.y - mn.y > GRID_STEP:
		var x := mn.x + GRID_STEP * 0.5
		while x < mx.x:
			var z := mn.y + GRID_STEP * 0.5
			while z < mx.y:
				var p := Vector2(x, z)
				if Geometry2D.is_point_in_polygon(p, pts):
					samples.append(Vector3(x, 0.0, z))
				z += GRID_STEP
			x += GRID_STEP
	var c := (mn + mx) * 0.5
	var heights := PackedFloat32Array()
	heights.resize(samples.size())
	for i in samples.size():
		var s := samples[i]
		var g := Terrain.height(s.x + ox, s.z + oz)
		heights[i] = g
		lo = minf(lo, g)
		hi = maxf(hi, g)
		sum += g
		count += 1
	var mean := sum / float(maxi(count, 1))
	var gx := 0.0
	var gz := 0.0
	var vx := 0.0
	var vz := 0.0
	for i in samples.size():
		var dx := samples[i].x - c.x
		var dz := samples[i].z - c.y
		var dh := heights[i] - mean
		gx += dx * dh
		gz += dz * dh
		vx += dx * dx
		vz += dz * dz
	var grad := Vector2(gx / maxf(vx, 0.001), gz / maxf(vz, 0.001))
	var down := -grad.normalized() if grad.length_squared() > 1e-8 else Vector2.ZERO
	return {"lo": lo, "hi": hi, "mean": mean, "drop": hi - lo, "down": down}


static func floor_level(stats: Dictionary, plinth: float) -> float:
	if float(stats["drop"]) > MAX_DROP:
		return float(stats["lo"]) + MAX_DROP + plinth
	return float(stats["hi"]) + plinth


static func sink(radius: float, slope: float) -> float:
	if slope < 0.02:
		return 0.0
	return radius * slope + 0.05


static func slope_mag(x: float, z: float) -> float:
	return Terrain.slope(x, z, 1.0).length()


static func rect_range(cx: float, cz: float, yaw: float, hx: float, hz: float, ox: float, oz: float) -> Vector2:
	var c := cos(yaw)
	var s := sin(yaw)
	var ex := Vector2(c, -s)
	var ez := Vector2(s, c)
	var lo := INF
	var hi := -INF
	for ix in 3:
		for iz in 3:
			var p := Vector2(cx, cz) + ex * (hx * float(ix - 1)) + ez * (hz * float(iz - 1))
			var g := Terrain.height(p.x + ox, p.y + oz)
			lo = minf(lo, g)
			hi = maxf(hi, g)
	return Vector2(lo, hi)


static func rect_low(cx: float, cz: float, yaw: float, hx: float, hz: float, ox: float, oz: float) -> float:
	return rect_range(cx, cz, yaw, hx, hz, ox, oz).x


static func disc_range(cx: float, cz: float, r: float, ox: float, oz: float) -> Vector2:
	var lo := Terrain.height(cx + ox, cz + oz)
	var hi := lo
	for k in 6:
		var a := TAU * float(k) / 6.0
		var g := Terrain.height(cx + cos(a) * r + ox, cz + sin(a) * r + oz)
		lo = minf(lo, g)
		hi = maxf(hi, g)
	return Vector2(lo, hi)
