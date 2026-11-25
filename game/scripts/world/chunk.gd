class_name WorldChunk
extends Node3D

var key: Vector2i


func apply(built: Dictionary) -> void:
	var ground: Dictionary = built["ground"]
	for layer in ground:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ground[layer])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = Mats.ground(layer)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	var walls: Array = built["walls"]
	if not walls.is_empty():
		var bm := ArrayMesh.new()
		bm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, walls)
		bm.surface_set_material(0, Mats.walls())
		var roofs: Array = built["roofs"]
		if not roofs.is_empty():
			bm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, roofs)
			bm.surface_set_material(1, Mats.roofs())
		var bmi := MeshInstance3D.new()
		bmi.mesh = bm
		add_child(bmi)
	var faces: PackedVector3Array = built["faces"]
	if faces.size() > 0:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)
	var trees: Array = built["trees"]
	for v in 2:
		var list: Array = trees[v]
		if list.is_empty():
			continue
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.orientation = PlaneMesh.FACE_Y
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Mats.tree(v)
		add_child(mmi)
