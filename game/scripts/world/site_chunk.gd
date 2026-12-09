class_name SiteChunk
extends RefCounted


static func build(data: Dictionary, origin: Array) -> Dictionary:
	var records: Array = data.get("sites", [])
	var walls: Array = []
	for row: Array in data.get("site_walls", []):
		if row.size() != 8:
			continue
		var start := _on_ground(float(row[0]), float(row[1]), origin)
		var end := _on_ground(float(row[2]), float(row[3]), origin)
		var offset := float(row[4])
		walls.append([start + Vector3.UP * offset, end + Vector3.UP * offset, float(row[5]), row[6], int(row[7])])
	if records.is_empty() and walls.is_empty():
		return {}
	var elevations := PackedFloat64Array()
	for row: Array in records:
		elevations.append(_on_ground(float(row[0]), float(row[1]), origin).y if row.size() == 5 else 0.0)
	var seed := hash(Vector2i(int(data["cx"]), int(data["cz"])))
	var built := SiteBuilder.build(records, seed, elevations, data.get("site_scales", []), walls)
	built["mesh"] = SiteBuilder.prepare_mesh(built)
	return built


static func _on_ground(x: float, z: float, origin: Array) -> Vector3:
	return Vector3(x, Terrain.height(x + float(origin[0]), z + float(origin[1])), z)
