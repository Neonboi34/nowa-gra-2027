class_name WorldPieces
extends RefCounted

const SNAP := 1.5

var pieces: Array[Dictionary] = []
var spawn: Dictionary
var chunk_dirs: Dictionary = {}
var chunk_size := 0.0
var region: Dictionary = {}
var roads := {"nodes": [], "edges": [], "jr": [], "signals": [], "parking": [], "islands": []}
var _road_by_shape: Dictionary = {}


func load_manifest(dir: String) -> bool:
	var manifest := read_json(dir.path_join("world.json"))
	for entry: Dictionary in manifest.get("pieces", []):
		var name: String = entry["region"]
		var path := dir.path_join(name)
		var info := read_json(path.path_join("region.json"))
		if info.is_empty() or not entry.has("own"):
			return false
		var size := float(info["chunk_size"])
		if size <= 0.0 or (chunk_size != 0.0 and chunk_size != size):
			return false
		chunk_size = size
		var piece := {"dir": path, "info": info, "own": rect(entry["own"])}
		pieces.append(piece)
		if name == manifest.get("spawn_region"):
			spawn = piece
	return not spawn.is_empty()


func assemble() -> void:
	region = (spawn["info"] as Dictionary).duplicate()
	var bounds: Rect2 = pieces[0]["own"]
	var chunks: Array = []
	for piece in pieces:
		var own: Rect2 = piece["own"]
		bounds = bounds.merge(own)
		for c: Array in piece["info"]["chunks"]:
			var key := Vector2i(int(c[0]), int(c[1]))
			if not chunk_dirs.has(key) and own.has_point((Vector2(key) + Vector2(0.5, 0.5)) * chunk_size):
				chunk_dirs[key] = piece["dir"]
				chunks.append(c)
		piece["roads"] = read_json((piece["dir"] as String).path_join("roads.json"))
	region["chunks"] = chunks
	region["bounds"] = [bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y]
	region["boundary"] = [bounds.position.x, bounds.position.y, bounds.end.x, bounds.position.y,
		bounds.end.x, bounds.end.y, bounds.position.x, bounds.end.y, bounds.position.x, bounds.position.y]
	for field in ["places", "bus_routes", "bus_stops", "stations", "landmarks"]:
		var entries: Array = []
		var seen := {}
		_append_entries(spawn, field, entries, seen)
		for piece in pieces:
			if piece != spawn:
				_append_entries(piece, field, entries, seen)
		region[field] = entries
	_merge_roads()


static func _append_entries(piece: Dictionary, field: String, entries: Array, seen: Dictionary) -> void:
	for entry: Dictionary in piece["info"].get(field, []):
		var pos: Array = entry.get("pos", [])
		if pos.is_empty() and not (entry.get("pts", []) as Array).is_empty():
			pos = entry["pts"][0]
		var key := JSON.stringify([entry.get("name", ""), pos])
		if pos.is_empty() or not seen.has(key):
			entries.append(entry)
			seen[key] = true


func owner(pos: Vector2) -> int:
	for i in pieces.size():
		if (pieces[i]["own"] as Rect2).has_point(pos):
			return i
	return -1


func _merge_roads() -> void:
	var graph := NodeMerge.new(self)
	roads["nodes"] = graph.nodes
	for i in pieces.size():
		var source: Dictionary = pieces[i]["roads"]
		graph.add_owned(source.get("nodes", []), i)
		pieces[i]["road_edges"] = {}
	for i in pieces.size():
		var piece := pieces[i]
		var source: Dictionary = piece["roads"]
		var nodes: Array = source.get("nodes", [])
		var edges: Array = source.get("edges", [])
		var ids := graph.maps[i]
		for j in edges.size():
			var edge: Dictionary = edges[j]
			var points := MapEdits._pack(edge["pts"])
			if owner(midpoint(points)) != i:
				continue
			var a := graph.map_node(nodes, int(edge["a"]), i)
			var b := graph.map_node(nodes, int(edge["b"]), i)
			var merged := edge.duplicate(true)
			merged["a"] = a
			merged["b"] = b
			merged["pts"][0] = graph.nodes[a]
			merged["pts"][-1] = graph.nodes[b]
			for taper: Array in merged.get("taper", []):
				taper[0] = ids.get(int(taper[0]), -1)
			var index: int = (roads["edges"] as Array).size()
			piece["road_edges"][j] = index
			_road_by_shape[MapEdits.edge_key(edge["pts"])] = index
			roads["edges"].append(merged)
		for signal_data: Dictionary in source.get("signals", []):
			if owner(MapEdits.v2(signal_data["pos"])) != i:
				continue
			var members: Array = []
			for node in signal_data["nodes"]:
				var mapped := int(ids.get(int(node), -1))
				if mapped >= 0 and not members.has(mapped):
					members.append(mapped)
			if not members.is_empty():
				var merged := signal_data.duplicate()
				merged["nodes"] = members
				roads["signals"].append(merged)
		for field in ["parking", "islands"]:
			for record: Array in source.get(field, []):
				if owner(MapEdits.v2(record)) == i:
					roads[field].append(record)
		var radii: Array = source.get("jr", [])
		var merged_radii: Array = roads["jr"]
		merged_radii.resize(graph.nodes.size())
		for node: int in ids:
			var mapped: int = ids[node]
			var radius := float(radii[node]) if node < radii.size() else 0.0
			var prior: Variant = merged_radii[mapped]
			merged_radii[mapped] = maxf(radius, float(prior) if prior != null else 0.0)


func merge_walks() -> Dictionary:
	var graph := NodeMerge.new(self)
	var sources: Array[Dictionary] = []
	for i in pieces.size():
		var data := PedNetwork.read_walks(pieces[i]["dir"])
		var flat: Array = data.get("nodes", [])
		var nodes: Array = []
		for n in range(0, flat.size(), 2):
			nodes.append([flat[n], flat[n + 1]])
		sources.append({"nodes": nodes, "edges": data.get("edges", [])})
		graph.add_owned(nodes, i)
	var edges: Array = []
	for i in sources.size():
		var piece := pieces[i]
		var nodes: Array = sources[i]["nodes"]
		for edge: Array in sources[i]["edges"]:
			var flat: Array = edge[4]
			var points := PackedVector2Array()
			for n in range(0, flat.size(), 2):
				points.append(Vector2(flat[n], flat[n + 1]))
			if owner(midpoint(points)) != i:
				continue
			var merged := edge.duplicate()
			var a := graph.map_node(nodes, int(edge[0]), i)
			var b := graph.map_node(nodes, int(edge[1]), i)
			merged[0] = a
			merged[1] = b
			flat[0] = graph.nodes[a][0]
			flat[1] = graph.nodes[a][1]
			flat[-2] = graph.nodes[b][0]
			flat[-1] = graph.nodes[b][1]
			if merged.size() >= 8:
				var road := _walk_road(piece, int(edge[5]))
				merged[5] = road
				merged[6] = _walk_road_node(piece, int(edge[6]), road)
			edges.append(merged)
	var flat_nodes: Array = []
	for node: Array in graph.nodes:
		flat_nodes.append_array(node)
	return {"nodes": flat_nodes, "edges": edges}


func _walk_road(piece: Dictionary, local: int) -> int:
	var edges: Array = piece["roads"].get("edges", [])
	if local < 0 or local >= edges.size():
		return -1
	if piece["road_edges"].has(local):
		return piece["road_edges"][local]
	return _road_by_shape.get(MapEdits.edge_key(edges[local]["pts"]), -1)


func _walk_road_node(piece: Dictionary, local: int, road: int) -> int:
	if road < 0 or local < 0:
		return -1
	var source: Array = piece["roads"].get("nodes", [])
	if local >= source.size():
		return -1
	var edge: Dictionary = roads["edges"][road]
	var point := MapEdits.v2(source[local])
	for id: int in [int(edge["a"]), int(edge["b"])]:
		if point.distance_squared_to(MapEdits.v2(roads["nodes"][id])) <= SNAP * SNAP:
			return id
	return -1


static func midpoint(points: PackedVector2Array) -> Vector2:
	var left := RoadNetwork.line_length(points) * 0.5
	for i in points.size() - 1:
		var length := points[i].distance_to(points[i + 1])
		if left <= length and length > 0.0:
			return points[i].lerp(points[i + 1], left / length)
		left -= length
	return points[-1]


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func rect(bb: Array) -> Rect2:
	var start := MapEdits.v2(bb)
	return Rect2(start, Vector2(bb[2], bb[3]) - start)


class NodeMerge:
	var world: WorldPieces
	var nodes: Array = []
	var maps: Array[Dictionary] = []
	var sources: Array[Dictionary] = []
	var grid: Dictionary = {}

	func _init(world_pieces: WorldPieces) -> void:
		world = world_pieces

	func add_owned(positions: Array, piece: int) -> void:
		maps.append({})
		for i in positions.size():
			if world.owner(MapEdits.v2(positions[i])) == piece:
				map_node(positions, i, piece)

	func map_node(positions: Array, local: int, piece: int) -> int:
		var ids := maps[piece]
		if ids.has(local):
			return ids[local]
		var p := MapEdits.v2(positions[local])
		var cell := Vector2i((p / SNAP).floor())
		var own: Rect2 = world.pieces[piece]["own"]
		var closest := -1
		var limit := SNAP * SNAP
		for x in range(-1, 2):
			for z in range(-1, 2):
				for id: int in grid.get(cell + Vector2i(x, z), []):
					var q := MapEdits.v2(nodes[id])
					var distance := p.distance_squared_to(q)
					if distance > limit or sources[id].has(piece) or not _near_rect(own, q):
						continue
					for other: int in sources[id]:
						if _near_rect(world.pieces[other]["own"], p):
							closest = id
							limit = distance
							break
		if closest < 0:
			closest = nodes.size()
			nodes.append(positions[local])
			sources.append({})
			if not grid.has(cell):
				grid[cell] = []
			grid[cell].append(closest)
		sources[closest][piece] = true
		ids[local] = closest
		return closest

	static func _near_rect(rectangle: Rect2, point: Vector2) -> bool:
		return point.distance_squared_to(point.clamp(rectangle.position, rectangle.end)) <= SNAP * SNAP
