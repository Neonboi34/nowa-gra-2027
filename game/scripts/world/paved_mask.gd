class_name PavedMask
extends RefCounted

const OPEN := 0
const PAVED := 1
const WET := 2
const TAKEN := 3
const EDGE := 0.4


static func build(gdata: Dictionary, origin: Array) -> PackedByteArray:
	var size := float(gdata.get("size", 256.0))
	var mn := int(size)
	var mask := PackedByteArray()
	mask.resize(mn * mn)
	var layers: Dictionary = gdata.get("layers", {})
	for tr: Array in gdata.get("trees", []):
		_stamp(mask, mn, float(tr[0]), float(tr[1]), 0.8, TAKEN)
	for pr: Array in gdata.get("props", []):
		var kind := int(pr[3])
		if kind in GreeneryBuilder.FENCE_PROPS:
			var dir := Vector2(cos(float(pr[2])), -sin(float(pr[2])))
			for k in 5:
				var p := Vector2(float(pr[0]), float(pr[1])) + dir * ((k - 2) * 0.6)
				_stamp(mask, mn, p.x, p.y, 0.3, TAKEN)
		else:
			_stamp(mask, mn, float(pr[0]), float(pr[1]), float(GreeneryBuilder.BLOCK_PROPS.get(kind, 0.6)), TAKEN)
	GreeneryBuilder._raster(mask, mn, GreeneryBuilder._layer(gdata, layers, "water"), WET, EDGE)
	GreeneryBuilder._raster(mask, mn, GreeneryBuilder._layer(gdata, layers, "shore"), WET, 0.0)
	for name: String in GreeneryBuilder.BLOCK_LAYERS:
		GreeneryBuilder._raster(mask, mn, GreeneryBuilder._layer(gdata, layers, name), PAVED, EDGE)
	var at := Vector2(float(origin[0]), float(origin[1]))
	GreeneryBuilder._raster(mask, mn, GreeneryBuilder.rail_paving(RailNetwork.inst, at, size), PAVED, 1.5)
	GreeneryBuilder._raster(mask, mn, GreeneryBuilder.rail_track(RailNetwork.inst, at, size), PAVED, 2.0)
	return mask


static func _stamp(mask: PackedByteArray, mn: int, x: float, z: float, r: float, value: int) -> void:
	for row in range(maxi(floori(z - r), 0), mini(floori(z + r), mn - 1) + 1):
		for col in range(maxi(floori(x - r), 0), mini(floori(x + r), mn - 1) + 1):
			mask[row * mn + col] = value


static func open(streamer: WorldStreamer, p: Vector2, r: float) -> bool:
	var steps := maxi(1, ceili(r))
	for ix in range(-steps, steps + 1):
		for iz in range(-steps, steps + 1):
			var q := p + Vector2(ix, iz) * (r / steps)
			if q.distance_squared_to(p) > r * r + 0.01:
				continue
			var chunk := streamer.chunk_at(Vector3(q.x, 0.0, q.y))
			if chunk == null or chunk.paved_at(q.x, q.y) != OPEN:
				return false
	return true
