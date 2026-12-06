extends SceneTree

const DIR := "res://data/worlds/normal/podlasie_south"

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _load_chunk(k: Vector2i) -> Dictionary:
	var path := DIR.path_join("chunks/c_%d_%d.json.gz" % [k.x, k.y])
	if not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP).get_string_from_utf8()
	var data: Variant = JSON.parse_string(txt)
	return data if data is Dictionary else {}


func _init() -> void:
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("roads.json")))
	var edges: Array = base["edges"]
	var n0: int = (base["nodes"] as Array).size()
	var e0 := edges.size()

	var empty := MapEdits.new()
	var same := empty.apply_roads(base)
	_check((same["nodes"] as Array).size() == n0 and (same["edges"] as Array).size() == e0, "empty edits keep roads")

	var node_edge := -1
	var split_edge := -1
	var del_edge := -1
	for i in edges.size():
		var pts: Array = edges[i]["pts"]
		if pts.size() >= 3 and String(edges[i]["cls"]) == "residential":
			if node_edge < 0:
				node_edge = i
			elif split_edge < 0 and MapEdits.v2(pts[0]).distance_to(MapEdits.v2(pts[pts.size() - 1])) > 30.0:
				split_edge = i
			elif del_edge < 0:
				del_edge = i
				break
	var nidx: int = edges[node_edge]["a"]
	var npos := MapEdits.v2(base["nodes"][nidx])
	var sp: Array = edges[split_edge]["pts"]
	var smid := MapEdits.v2(sp[0]).lerp(MapEdits.v2(sp[1]), 0.5)
	if MapEdits.v2(sp[0]).distance_to(MapEdits.v2(sp[1])) < 5.0:
		smid = MapEdits.v2(sp[1])
	var a_pos := npos + Vector2(0.3, 0.2)
	var ed := MapEdits.new()
	ed.add_road([[a_pos.x, a_pos.y], [(a_pos.x + smid.x) * 0.5 + 5.0, (a_pos.y + smid.y) * 0.5], [smid.x, smid.y]], 7.0, "residential", 0, "Test")
	ed.mark_deleted("roads", MapEdits.edge_key(edges[del_edge]["pts"]))
	var merged := ed.apply_roads(base)
	var mnodes: Array = merged["nodes"]
	var medges: Array = merged["edges"]
	_check((base["nodes"] as Array).size() == n0 and edges.size() == e0, "base untouched")
	_check(mnodes.size() == n0 + 1, "one new node (split), got %d vs %d" % [mnodes.size(), n0 + 1])
	_check(medges.size() == e0 - 1 + 1 + 1, "edge count, got %d vs %d" % [medges.size(), e0 + 1])
	var same_nodes := true
	for i in n0:
		if mnodes[i][0] != base["nodes"][i][0] or mnodes[i][1] != base["nodes"][i][1]:
			same_nodes = false
			break
	_check(same_nodes, "old node indices unchanged")
	var ov: Dictionary = {}
	var baked := 0
	for e in medges:
		if e.get("ov", false):
			ov = e
		if e.get("baked", false):
			baked += 1
	_check(not ov.is_empty() and int(ov["a"]) == nidx, "overlay starts on existing node")
	_check(not ov.is_empty() and int(ov["b"]) == n0, "overlay ends on split node")
	_check(baked == 2, "split produced two baked pieces")
	_check((merged["jr"] as Array).size() == mnodes.size(), "jr matches nodes")

	var rt := JSON.parse_string(JSON.stringify(ed.to_dict(), "\t")) as Dictionary
	var ed2 := MapEdits.new()
	ed2.from_dict(rt)
	_check(JSON.stringify(ed2.to_dict()) == JSON.stringify(ed.to_dict()), "to_dict/from_dict round trip")
	var snap := ed.snapshot()
	ed.add_prop(1.0, 2.0, 0.0, "bench", 1.0)
	ed.restore(snap)
	_check(ed.items("props").is_empty(), "snapshot/restore")

	var k := Vector2i(51, 0)
	var chunk := _load_chunk(k)
	_check(not chunk.is_empty(), "chunk loaded")
	var props0: int = (chunk["props"] as Array).size()
	var bld0: int = (chunk["buildings"] as Array).size()
	var trees0: int = (chunk["trees"] as Array).size()
	var first: Array = chunk["props"][0]
	var ew := MapEdits.new()
	var org := Vector2(k) * MapEdits.CHUNK
	ew.add_building([[org.x + 100, org.y + 100], [org.x + 110, org.y + 100], [org.x + 110, org.y + 112], [org.x + 100, org.y + 112]], 9.0, "house")
	ew.add_prop(org.x + 60.0, org.y + 60.0, 0.5, "bench", 1.0)
	ew.add_prop(org.x + 62.0, org.y + 60.0, 0.0, "tree", 2.5)
	ew.mark_deleted("props", MapEdits.prop_key(k, float(first[0]), float(first[1]), "p%d" % int(first[3])))
	ew.add_road([[org.x + 20.0, org.y + 200.0], [org.x + 120.0, org.y + 200.0]], 7.0, "residential", 0, "")
	var ctx := ew.make_ctx(base, ew.apply_roads(base))
	var untouched := MapEdits.patch_chunk(k, chunk, empty.make_ctx(base, base))
	_check(is_same(untouched, chunk), "patch with no edits returns data untouched")
	var patched := MapEdits.patch_chunk(k, chunk, ctx)
	_check((patched["buildings"] as Array).size() == bld0 + 1, "building added")
	_check((patched["props"] as Array).size() == props0, "prop added and OSM prop deleted")
	_check((patched["trees"] as Array).size() == trees0 + 1, "tree added")
	var nb: Dictionary = (patched["buildings"] as Array).back()
	_check((nb["r"] as Array).size() == 8 and (nb["t"] as Array).size() == 12, "building ring and triangles")
	var pl: Dictionary = patched["layers"]
	var road_before: int = (chunk["layers"]["road"] as Array).size()
	_check((pl["road"] as Array).size() > road_before and (pl["road"] as Array).size() % 6 == 0, "road surface generated")
	_check((pl.get("sidewalk", []) as Array).size() > 0 and (pl.get("marks", []) as Array).size() > 0, "sidewalk and marks generated")
	_check((chunk["props"] as Array).size() == props0, "source chunk not mutated")
	_check((ctx["chunks"] as Array).has(k), "ctx lists content chunk")

	var dk := MapEdits.chunk_of(MapEdits.v2(edges[del_edge]["pts"][0]))
	var dchunk := _load_chunk(dk)
	if not dchunk.is_empty():
		var ed3 := MapEdits.new()
		ed3.mark_deleted("roads", MapEdits.edge_key(edges[del_edge]["pts"]))
		var ctx3 := ed3.make_ctx(base, ed3.apply_roads(base))
		var p3 := MapEdits.patch_chunk(dk, dchunk, ctx3)
		var before: int = (dchunk["layers"].get("road", []) as Array).size()
		var after: int = (p3["layers"].get("road", []) as Array).size()
		_check(after < before, "deleted road removes surface triangles (%d -> %d)" % [before, after])

	print("PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
