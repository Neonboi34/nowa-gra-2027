extends SceneTree

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("ok   ", what)
	else:
		print("FAIL ", what)
		_fails += 1


func _data(buildings: Array, props: Array, trees: Array, hk: Array) -> Dictionary:
	var d := {"cx": 0, "cz": 0, "origin": [0.0, 0.0], "size": 256.0, "layers": {}, "buildings": buildings, "props": props, "trees": trees}
	if not hk.is_empty():
		d["hk"] = hk
	return d


func _summary(props: Dictionary) -> Dictionary:
	var out := {}
	for k in props.keys():
		if not (k is int):
			continue
		var arr: PackedFloat32Array = props[k]
		if arr.size() % 16 != 0:
			continue
		var tints: Array = []
		for i in arr.size() / 16:
			tints.append("%.4f/%.4f/%.4f" % [arr[i * 16 + 12], arr[i * 16 + 13], arr[i * 16 + 14]])
		tints.sort()
		out[k] = tints
	return out


func _tree_summary(trees: Dictionary) -> Array:
	var out: Array = []
	for key in [TreeMeshes.BLOB, TreeMeshes.CONIFER, TreeMeshes.TRUNK]:
		var arr: PackedFloat32Array = trees.get(key, PackedFloat32Array())
		var tints: Array = []
		for i in arr.size() / 16:
			tints.append("%.4f/%.4f/%.4f" % [arr[i * 16 + 12], arr[i * 16 + 13], arr[i * 16 + 14]])
		tints.sort()
		out.append(tints)
	return out


func _init() -> void:
	var dx := 23.7
	var dz := 41.3
	var props := []
	var moved := []
	var hk := []
	var n := 0
	for i in 40:
		var x := 8.0 + float(i) * 3.1
		var z := 20.0 + float(i % 7) * 4.3
		var kind := 12
		if i % 5 == 0:
			kind = 13
		if i % 11 == 0:
			kind = 11
		if i % 9 == 0:
			kind = 3
		props.append([snappedf(x, 0.01), snappedf(z, 0.01), 0.3, kind])
		var nx := snappedf(x + dx, 0.01)
		var nz := snappedf(z + dz, 0.01)
		moved.append([nx, nz, 0.3, kind])
		hk.append([nx, nz, snappedf(x, 0.01), snappedf(z, 0.01)])
		n += 1
	var trees := []
	var trees_moved := []
	var thk := []
	for i in 12:
		var x := 30.0 + float(i) * 6.7
		var z := 90.0 + float(i % 3) * 5.1
		trees.append([snappedf(x, 0.01), snappedf(z, 0.01), 2.4, i % 2])
		var nx := snappedf(x + dx, 0.01)
		var nz := snappedf(z + dz, 0.01)
		trees_moved.append([nx, nz, 2.4, i % 2])
		thk.append([nx, nz, snappedf(x, 0.01), snappedf(z, 0.01)])

	var a := ChunkBuilder.build(_data([], props, trees, []))
	var b_plain := ChunkBuilder.build(_data([], moved, trees_moved, []))
	var b_pinned := ChunkBuilder.build(_data([], moved, trees_moved, hk + thk))
	var sa := _summary(a["props"])
	var sp := _summary(b_pinned["props"])
	var sn := _summary(b_plain["props"])
	_check(sa.size() > 0, "props produce instances")
	_check(JSON.stringify(sa) == JSON.stringify(sp), "pinned props keep every tint and variant after translation")
	_check(JSON.stringify(sa) != JSON.stringify(sn), "without hash keys the translated props change look")
	var ta := _tree_summary(a["trees"])
	var tp := _tree_summary(b_pinned["trees"])
	var tn := _tree_summary(b_plain["trees"])
	_check(JSON.stringify(ta) == JSON.stringify(tp), "pinned trees keep their look after translation")
	_check(JSON.stringify(ta) != JSON.stringify(tn), "without hash keys the translated trees change look")

	var ring := [12.4, 33.7, 21.4, 33.7, 21.4, 44.2, 12.4, 44.2]
	var tri := [ring[0], ring[1], ring[2], ring[3], ring[4], ring[5], ring[0], ring[1], ring[4], ring[5], ring[6], ring[7]]
	var hs_old := int(float(ring[0]) * 13.0) * 31 + int(float(ring[1]) * 7.0)
	var ring2 := []
	var tri2 := []
	for i in ring.size():
		ring2.append(ring[i] + (dx if i % 2 == 0 else dz))
	for i in tri.size():
		tri2.append(tri[i] + (dx if i % 2 == 0 else dz))
	var kinds := ["house", "kamienica", "shop", "hall"]
	for kind in kinds:
		var ba := ChunkBuilder.build(_data([{"r": ring, "t": tri, "h": 7.0, "k": kind}], [], [], []))
		var bp := ChunkBuilder.build(_data([{"r": ring2, "t": tri2, "h": 7.0, "k": kind, "hs": hs_old}], [], [], []))
		var ca: PackedColorArray = ba["walls"][Mesh.ARRAY_COLOR]
		var cp: PackedColorArray = bp["walls"][Mesh.ARRAY_COLOR]
		var same := ca.size() > 0 and ca.size() == cp.size()
		for i in mini(ca.size(), cp.size()):
			if not ca[i].is_equal_approx(cp[i]):
				same = false
				break
		_check(same, "building %s with hs keeps its look after translation" % kind)
	var seen := {}
	var varied := false
	for k in range(20):
		var bx := ChunkBuilder.build(_data([{"r": ring2, "t": tri2, "h": 7.0, "k": "house", "hs": k * 977}], [], [], []))
		var cc: PackedColorArray = bx["walls"][Mesh.ARRAY_COLOR]
		seen[str(cc[0])] = true
		if seen.size() > 1:
			varied = true
	_check(varied, "hs changes the house look")
	print("ALL OK" if _fails == 0 else "FAILED: %d" % _fails)
	quit(1 if _fails > 0 else 0)
