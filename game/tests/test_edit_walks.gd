extends SceneTree

const DIR := "res://data/worlds/normal/podlasie_south"

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _rnode_mismatch(net: PedNetwork, edges: Array) -> int:
	var bad := 0
	for ei in net.e_a.size():
		var re := net.e_road[ei]
		var rn := net.e_rnode[ei]
		if re < 0 or rn < 0:
			continue
		if re >= edges.size():
			bad += 1
			continue
		var e: Dictionary = edges[re]
		if int(e.get("a", -1)) != rn and int(e.get("b", -1)) != rn:
			bad += 1
	return bad


func _initialize() -> void:
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("roads.json")))
	var region: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("region.json")))
	var edges: Array = base["edges"]
	var plain := PedNetwork.new()
	_check(plain.load_dir(DIR), "walk network loads without edits")
	var e_plain := plain.e_a.size()

	var del_edge := -1
	var split_edge := -1
	for i in edges.size():
		var e: Dictionary = edges[i]
		var pts: Array = e["pts"]
		if String(e["cls"]) != "residential" or pts.size() < 3:
			continue
		var mid := MapEdits.v2(pts[pts.size() / 2])
		var walks_near := 0
		for ei in plain.edges_near(mid, 10.0):
			if plain.e_kind[ei] == PedNetwork.SIDEWALK:
				walks_near += 1
		if walks_near == 0:
			continue
		if del_edge < 0:
			del_edge = i
		elif split_edge < 0 and MapEdits.v2(pts[0]).distance_to(MapEdits.v2(pts[pts.size() - 1])) > 40.0 and MapEdits.v2(pts[0]).distance_to(MapEdits.v2(edges[del_edge]["pts"][0])) > 300.0:
			split_edge = i
			break
	_check(del_edge >= 0 and split_edge >= 0, "found residential edges with sidewalks (%d, %d)" % [del_edge, split_edge])
	if del_edge < 0 or split_edge < 0:
		quit(1)
		return

	var sp: Array = edges[split_edge]["pts"]
	var smid := MapEdits.v2(sp[sp.size() / 2])
	var dir := (MapEdits.v2(sp[sp.size() / 2 + 1]) - smid).normalized()
	var side := Vector2(-dir.y, dir.x)
	var far := smid + side * 70.0
	var ed := MapEdits.new()
	ed.mark_deleted("roads", MapEdits.edge_key(edges[del_edge]["pts"]))
	ed.add_road([[smid.x, smid.y], [far.x, far.y]], 7.0, "residential", 0, "Test")
	var merged := ed.apply_roads(base)
	var ctx := ed.make_ctx(base, merged)
	var edit := {"del_roads": ctx["del_roads"], "keep_roads": ctx["keep_roads"], "base": base, "merged": merged}
	var medges: Array = merged["edges"]
	var ov_idx := -1
	for j in medges.size():
		if medges[j].get("ov", false):
			ov_idx = j
	_check(ov_idx >= 0, "overlay road in merged network")

	var net := PedNetwork.new()
	_check(net.load_dir(DIR, edit), "walk network loads with edits")
	var dels: Array = ctx["del_roads"]
	var keeps: Array = ctx["keep_roads"]
	var along_del := 0
	for ei in e_plain:
		var pts := plain.e_pts[ei]
		if PedNetwork._along(pts, dels) and not PedNetwork._along(pts, keeps):
			along_del += 1
	_check(along_del > 0, "plain network has %d walk edges along the deleted road" % along_del)
	var ov_cross := 0
	var ov_side := 0
	for ei in net.e_a.size():
		if net.e_road[ei] == ov_idx and net.e_kind[ei] == PedNetwork.CROSSING:
			ov_cross += 1
	for ei in net.e_a.size():
		var pts := net.e_pts[ei]
		if net.e_kind[ei] == PedNetwork.SIDEWALK and pts.size() > 2 and MapEdits._near_any(pts[pts.size() / 2], [MapEdits._road_entry(medges[ov_idx])]):
			ov_side += 1
	var kept := e_plain - along_del
	_check(ov_cross == 2, "two crossings over the new road, got %d" % ov_cross)
	_check(ov_side >= 2, "sidewalks along the new road, got %d" % ov_side)
	_check(net.e_a.size() - kept >= 4, "edge count: %d plain, %d dropped, %d added" % [e_plain, along_del, net.e_a.size() - kept])
	var comp_ov := -1
	for ei in net.e_a.size():
		if net.e_road[ei] == ov_idx and net.e_kind[ei] == PedNetwork.CROSSING:
			comp_ov = net.comp[net.e_a[ei]]
			break
	var linked := false
	for ei in kept:
		if net.comp[net.e_a[ei]] == comp_ov:
			linked = true
			break
	_check(linked, "new sidewalks join the existing network")

	var bad_plain := _rnode_mismatch(plain, edges)
	var bad_wrong := _rnode_mismatch(plain, medges)
	var bad_edit := _rnode_mismatch(net, medges)
	_check(bad_edit <= bad_plain, "road refs match the edited network: %d bad (unmapped ids would give %d, base %d)" % [bad_edit, bad_wrong, bad_plain])

	var mm := Minimap.new()
	mm.setup(DIR, region)
	_check(not mm._pieces.is_empty(), "minimap piece loads")
	if mm._pieces.is_empty():
		mm.free()
		quit(1)
		return
	var piece := mm._pieces[0]
	var dp: Array = edges[del_edge]["pts"]
	var dmid := MapEdits.v2(dp[dp.size() / 2])
	var before := piece.tex.get_image()
	_check(mm.apply_road_edits(edit), "minimap painted the edits")
	var after := piece.tex.get_image()
	_check(before != null and after != null, "minimap images available for comparison")
	if before != null and after != null:
		if before.is_compressed():
			before.decompress()
		var dpx := Vector2i(piece._world_to_tex(dmid).floor())
		var npx := Vector2i(piece._world_to_tex(smid.lerp(far, 0.6)).floor())
		_check(Minimap.MapPiece._roadish(before.get_pixelv(dpx)), "deleted road was drawn on the minimap")
		_check(not Minimap.MapPiece._roadish(after.get_pixelv(dpx)) or Minimap.MapPiece._covered(dmid, keeps), "deleted road erased from the minimap")
		_check(Minimap.MapPiece._roadish(after.get_pixelv(npx)), "new road painted on the minimap")
	mm.free()

	print("PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(0 if _fails == 0 else 1)
