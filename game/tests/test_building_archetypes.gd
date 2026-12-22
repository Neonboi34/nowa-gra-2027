extends SceneTree

var failures := 0

const SHAPES := [
	[0,0,20,0,20,12,0,12],
	[0,0,0,10,14,10,14,0],
	[0,0,18,0,18,6,9,6,9,13,0,13],
	[0,0,1.3,0,1.3,1.7,0,1.7]
]
const BASELINE := [599,3648,925,6486,1868]


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ",label)


func _valid(surface: Array, wall: bool, size: Vector2) -> bool:
	if surface.is_empty():
		return false
	var verts: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = surface[Mesh.ARRAY_TEX_UV]
	var cols: PackedColorArray = surface[Mesh.ARRAY_COLOR]
	if verts.size()%3 != 0 or verts.size()!=normals.size() or uv.size()!=verts.size() or cols.size()!=verts.size():
		return false
	for i in verts.size():
		var p := verts[i]
		var n := normals[i]
		var col := cols[i]
		if not p.is_finite() or not n.is_normalized() or not uv[i].is_finite() or not is_finite(col.r+col.g+col.b+col.a):
			return false
		if wall and not (surface[Mesh.ARRAY_TEX_UV2][i] as Vector2).is_finite():
			return false
		if i%3!=0:
			continue
		var cross := (verts[i+1]-p).cross(verts[i+2]-p)
		if cross.length_squared() < 1e-14 or absf(cross.normalized().dot(n)) < 0.9:
			return false
		if not wall and n.y < -0.01:
			return false
		if wall and size.x>0.0:
			var meta: Vector2 = surface[Mesh.ARRAY_TEX_UV2][i]
			if meta.x >= 0.0 and int(meta.x)%16 < 8:
				var center := (p+verts[i+1]+verts[i+2])/3.0
				if Vector2(center.x-size.x*0.5,center.z-size.y*0.5).dot(Vector2(n.x,n.z)) <= 0.0:
					return false
	return true


func _fixtures() -> void:
	var seen := {}
	var stamps := {}
	for kind: String in ["house","farm","blok","shop","industrial","hall","barn","kamienica","garage","fire_station","community_centre","school","landmark"]:
		for i in 120:
			var b := {"k":kind,"wt":i%5,"st":"vil" if i%3==0 else "town"}
			if kind=="landmark":
				b.lk = "church" if i%2==0 else "station"
			var span := 8.0 if i%7==0 else (48.0 if i%3==0 else 21.0)
			var key := FacadeTypes.choose(kind,b,span,6.0 if i%4==0 else 12.0,26.0 if i%6==0 else 11.0,i,false,"")
			seen[key]=true
	_check(seen.size()>=25,"reachable archetypes %s" % [seen.keys()])
	for type: String in FacadeTypes.TYPES:
		for j in SHAPES.size():
			var ring: Array = SHAPES[j]
			var b := {"k":type,"r":ring,"hs":113+j*7919,"h":12.5 if int(FacadeTypes.TYPES[type][0]) in [1,2,7] else 7.0}
			var arr := ChunkBuilder._building_arrays([b],[0,0])
			var again := ChunkBuilder._building_arrays([b],[0,0])
			var shape := Vector2(20,12) if j==0 else (Vector2(14,10) if j==1 else Vector2.ZERO)
			var label := "%s %d" % [type,j]
			_check(arr==again,"deterministic "+label)
			_check(_valid(arr[0],true,shape),"wall geometry "+label)
			_check(_valid(arr[1],false,shape),"roof geometry "+label)
			_check(arr[2].size()>=ring.size()*3 and arr[2].size()%3==0,"collision "+label)
			for p: Vector3 in arr[2]:
				_check(p.is_finite(),"finite collider "+label)
			if j==0:
				stamps[hash(arr[0][Mesh.ARRAY_VERTEX])]=true
	_check(stamps.size()>=25,"distinct geometry for %d profiles" % stamps.size())
	print("Reached ",seen.size()," profiles, ",stamps.size()," distinct meshes, ",FacadeTypes.TYPES.size()*SHAPES.size()," fixtures")


func _row() -> void:
	var row := []
	var rects: Array[Rect2] = []
	for i in 12:
		var x := 17*i
		row.append({"k":"house","h":6.0,"r":[x,0,x+12,0,x+12,10,x,10],"hs":55})
		rects.append(Rect2(x,0,12,10))
	var types := FacadeTypes.district(row,rects,Vector2.ZERO)
	for i in range(1,row.size()):
		_check(types[i].type!=types[i-1].type,"adjacent houses differ")
	row.reverse()
	rects.reverse()
	types.reverse()
	_check(types==FacadeTypes.district(row,rects,Vector2.ZERO),"stable across input order")
	for kind: String in ["house","shop","kamienica","blok","hall","landmark"]:
		var b := {"k":kind,"hs":234,"h":9.0,"r":SHAPES[0],"enter":1,"door":[7.5,12.0]}
		var mesh: Array = ChunkBuilder._building_arrays([b],[0,0])[0]
		var found := false
		for i in range(0,mesh[0].size(),3):
			var p: Vector3 = mesh[0][i]
			var q: Vector3 = mesh[0][i+1]
			var color: Color = mesh[Mesh.ARRAY_COLOR][i]
			if absf(p.z-12.03)<0.001 and absf((p.x+q.x)*0.5-7.5)<0.001 and color.v<0.15:
				found = true
		_check(found,"recorded dark opening "+kind)


func _budget() -> void:
	var total := 0
	var baseline := 0
	var index := 0
	for xy: Vector2i in [Vector2i(0,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1),Vector2i(5,0)]:
		var path := "res://data/worlds/test/testbed/chunks/c_%d_%d.json.gz" % [xy.x,xy.y]
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_bytes(path).decompress_dynamic(-1,FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
		var arr := ChunkBuilder._building_arrays(data.buildings,data.origin,data.has("hk"))
		var tris := int((arr[0][0].size()+arr[1][0].size())/3)
		if xy==Vector2i(1,1):
			_check(tris<=3*int(BASELINE[index]),"dense town triangle budget")
		total+=tris
		baseline+=int(BASELINE[index])
		index+=1
	_check(total<=3*baseline,"five chunk triangle budget %d over %d" % [total,baseline])
	print("Building triangles ",total," baseline ",baseline)


func _run() -> void:
	_fixtures()
	_row()
	_budget()
	print("PASS building_archetypes" if failures==0 else "FAIL building_archetypes %d" % failures)
	quit(0 if failures==0 else 1)
