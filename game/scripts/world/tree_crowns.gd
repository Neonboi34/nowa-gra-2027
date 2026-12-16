class_name TreeCrowns
extends RefCounted

const STRIDE := 5
const SHRINK := 0.85

static var chunks: Dictionary = {}


static func register(owner_id: int, origin: Vector2, data: PackedFloat32Array) -> void:
	if data.is_empty():
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in range(0, data.size(), STRIDE):
		lo = Vector2(minf(lo.x, data[i] - data[i + 3]), minf(lo.y, data[i + 1] - data[i + 3]))
		hi = Vector2(maxf(hi.x, data[i] + data[i + 3]), maxf(hi.y, data[i + 1] + data[i + 3]))
	chunks[owner_id] = {"origin": origin, "data": data, "rect": Rect2(origin + lo, hi - lo)}


static func unregister(owner_id: int) -> void:
	chunks.erase(owner_id)


static func clear() -> void:
	chunks.clear()


static func collect(center: Vector2, radius: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var area := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	for id: int in chunks:
		var c: Dictionary = chunks[id]
		if not area.intersects(c["rect"]):
			continue
		var o: Vector2 = c["origin"]
		var d: PackedFloat32Array = c["data"]
		for i in range(0, d.size(), STRIDE):
			var x := o.x + d[i]
			var z := o.y + d[i + 1]
			if absf(x - center.x) > radius or absf(z - center.y) > radius:
				continue
			out.append_array(PackedFloat32Array([x, z, d[i + 2], d[i + 3], d[i + 4]]))
	return out
