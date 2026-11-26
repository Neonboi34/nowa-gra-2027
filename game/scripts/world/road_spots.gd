class_name RoadSpots
extends RefCounted


static func find(streamer: WorldStreamer, rng: RandomNumberGenerator, c: Vector2, r0: float, r1: float, edge_off := 1.3) -> Dictionary:
	for attempt in 24:
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(r0, r1)
		var rd := streamer.nearest_road(Vector3(p.x, 0, p.y), 30.0)
		if rd.is_empty():
			continue
		var q: Vector2 = rd["point"]
		var dir: Vector2 = rd["dir"]
		var side := Vector2(-dir.y, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)
		var w: float = float(rd["edge"]["w"]) * 0.5 + edge_off
		return {"pos": q + side * w, "dir": dir, "road": q}
	return {"pos": c, "dir": Vector2(0, -1), "road": c}


static func center(streamer: WorldStreamer, name_s: String) -> Dictionary:
	for c in streamer.region.get("centers", []):
		if String(c["name"]) == name_s:
			return c
	return {}


static func ring(color: Color, radius: float, label: String) -> Node3D:
	var root := Node3D.new()
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.05
	cm.radial_segments = 32
	cm.rings = 1
	disc.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color, 0.32)
	disc.material_override = m
	disc.position = Vector3(0, 0.06, 0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(disc)
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = radius * 0.92
	bm.bottom_radius = radius
	bm.height = 2.2
	bm.radial_segments = 32
	bm.rings = 1
	bm.cap_top = false
	bm.cap_bottom = false
	beam.mesh = bm
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.cull_mode = BaseMaterial3D.CULL_DISABLED
	mb.albedo_color = Color(color, 0.16)
	beam.material_override = mb
	beam.position = Vector3(0, 1.1, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	if not label.is_empty():
		var lb := Label3D.new()
		lb.text = label
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.pixel_size = 0.012
		lb.font_size = 48
		lb.outline_size = 12
		lb.modulate = color.lightened(0.25)
		lb.position = Vector3(0, 3.2, -0.8)
		lb.no_depth_test = true
		Hud.tag_label(lb)
		root.add_child(lb)
	return root
