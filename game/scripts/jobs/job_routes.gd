class_name JobRoutes
extends RefCounted

var streamer: WorldStreamer
var net: RoadNetwork
var rng := RandomNumberGenerator.new()


func pick(origin: Vector2, minimum: float, maximum: float, roadside: bool = false) -> Dictionary:
	var road := streamer.nearest_road(Terrain.at2(origin), 25.0)
	if road.is_empty() or not net.is_drivable(int(road["index"])):
		return {}
	var first := int(road["index"]) * 2
	var distances: Dictionary = {}
	var queue: Array[int] = []
	for lane in [first, first + 1]:
		if net.lane_allowed(lane):
			var points := net.lane_points(lane)
			distances[lane] = -_along(points, road["point"])
			queue.append(lane)
	var index := 0
	while index < queue.size() and index < 1500:
		var lane := queue[index]
		index += 1
		var distance := float(distances[lane]) + net.edge_len[lane >> 1]
		if distance >= maximum:
			continue
		for next: int in net.continuations(lane):
			if distance < float(distances.get(next, INF)):
				distances[next] = distance
				queue.append(next)

	var lanes := distances.keys()
	for i in range(lanes.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var other: int = lanes[j]
		lanes[j] = lanes[i]
		lanes[i] = other
	for lane: int in lanes:
		if net.is_roundabout(lane >> 1) or net.rank_of(lane >> 1) < 2:
			continue
		var points := net.lane_points(lane)
		var length := RoadNetwork.line_length(points)
		var offset := float(distances[lane])
		var low := maxf(3.0, minimum - offset)
		var high := minf(length - 3.0, maximum - offset)
		if low > high:
			continue
		var along := rng.randf_range(low, high)
		var sample_point := _sample(points, along)
		var stop := sample_point[0]
		if stop.distance_to(origin) < minimum * 0.45 or not _dry_map(stop):
			continue
		var guest := stop
		if roadside:
			var dir := sample_point[1]
			var half_width := float(net.edges[lane >> 1]["w"]) * 0.5
			guest += Vector2(-dir.y, dir.x) * (half_width - net.lane_offset(lane) + 0.65)
			if not _dry_map(guest):
				continue
		return {"stop": stop, "guest": guest, "distance": offset + along}
	return {}


func _dry_map(p: Vector2) -> bool:
	if not streamer.bounds.has_point(p):
		return false
	if streamer.world_pieces != null and streamer.world_pieces.owner(p) < 0:
		return false
	var key := Vector2i(floori(p.x / streamer.chunk_size), floori(p.y / streamer.chunk_size))
	return (FileAccess.file_exists(streamer.chunk_path(key)) and Terrain.water_depth(p.x, p.y) <= 0.0
		and Terrain.in_water_polygon(p.x, p.y) != 1)


static func _along(points: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	var distance := 0.0
	var offset := 0.0
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var error := p.distance_squared_to(q)
		if error < best:
			best = error
			offset = distance + a.distance_to(q)
		distance += a.distance_to(b)
	return offset


static func _sample(points: PackedVector2Array, distance: float) -> PackedVector2Array:
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var length := a.distance_to(b)
		if length > 0.0 and distance <= length:
			var dir := (b - a) / length
			return PackedVector2Array([a + dir * distance, dir])
		distance -= length
	return PackedVector2Array([points[-1], (points[-1] - points[-2]).normalized()])
