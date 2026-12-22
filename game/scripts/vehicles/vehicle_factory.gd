class_name VehicleFactory
extends RefCounted


static func prewarm() -> float:
	var t0 := Time.get_ticks_usec()
	VehicleBody.material()
	for id in VehicleModels.ids():
		var sp := VehicleModels.spec(id)
		var livs: Array = [""]
		livs.append_array(sp["liv"])
		var n: int = sp["opts"].size()
		for lv in livs:
			for o in n + 1:
				if VehicleModels.compatible_variant(sp, lv, o) == o:
					VehicleBody.entry_meshes(id, lv, o)
	return float(Time.get_ticks_usec() - t0) / 1000.0


static func warm_parts(host: Node) -> float:
	var t0 := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for id: String in VehicleModels.ids():
		var spec := VehicleModels.spec(id)
		var seated := VehicleBody.entry_meshes(id, "", 0).has("lenses")
		var looks: Array = [""]
		if not seated:
			looks.append_array(spec["liv"])
		for livery: String in looks:
			for opt in (1 if seated else spec["opts"].size() + 1):
				if VehicleModels.compatible_variant(spec, livery, opt) != opt:
					continue
				var v := make(id, rng, livery, Color(0, 0, 0, 0), opt)
				v.freeze = true
				v.process_mode = Node.PROCESS_MODE_DISABLED
				host.add_child(v)
				v.free()
	for rim: ArrayMesh in CarParts.plain_wheels():
		for style in [1, 2, 3]:
			VehicleBody.styled_wheel(rim, style)
	return float(Time.get_ticks_usec() - t0) / 1000.0


static func _apply(v: Vehicle, id: String, s: Dictionary) -> void:
	v.model = id
	v.kind = s["kind"]
	v.length = s["L"]
	v.width = s["W"]
	v.body_height = s["body_h"]
	v.roof_height = s["roof"]
	v.track = s["track"]
	v.cg_to_front = s["cgf"]
	v.cg_to_rear = s["cgr"]
	v.cg_height = s["cgh"]
	v.wheel_radius = s["wr"]
	v.bottom = s["bottom"]
	var p: Dictionary = s["phys"]
	for k in p:
		v.set(k, p[k])
	v.ai_vmax = s["ai_vmax"]
	v.engine_cyl = s["engine"]["cyl"]
	v.engine_sound = s["engine"]["sound"]
	v.engine_tune = s["engine"].get("tune", {})
	v.uses_fuel = s["uses_fuel"]
	v.two_wheel = s["two_wheel"]
	v.heavy = s["heavy"]
	v.stiff_k = s["stiff_k"]
	v.part_hp_k = s["part_hp_k"]
	v.crash_k = s["crash_k"]
	v.beam_width = s["beam"][0]
	v.beam_reach = s["beam"][1]


static func make(model_id: String, rng: RandomNumberGenerator, livery := "", color := Color(0, 0, 0, 0), opt := -1) -> Vehicle:
	var s := VehicleModels.spec(model_id)
	var v := Vehicle.new()
	_apply(v, model_id, s)
	var lv := VehicleModels.livery(livery)
	v.livery = livery
	if color.a > 0.0:
		v.body_color = color
	elif lv.has("paint"):
		v.body_color = lv["paint"]
	else:
		v.body_color = VehicleModels.pick_color(s, rng)
	v.paint2 = VehicleModels.pick_paint2(s, rng, livery)
	v.wear = VehicleModels.pick_wear(s, rng)
	if lv.has("paint"):
		v.wear = Vector4(v.wear.x * 0.4, 0.0, 0.0, v.wear.w)
	v.variant = VehicleModels.pick_opt(s, rng) if opt < 0 else opt
	v.variant = VehicleModels.compatible_variant(s, livery, v.variant)
	if v.variant > 0:
		var option: String = s["opts"][v.variant - 1]["name"]
		if option == "salvage":
			v.paint2 = Color("#9e3024") if v.body_color.b > v.body_color.r else Color("#386187")
		elif option == "twotone" and model_id != "sedan" and v.body_color.v < 0.55:
			v.paint2 = Color("#ede3cd")
	if s["cat"] in ["car", "van"]:
		v.ready.connect(_fit_arches.bind(v, s["axles"]), CONNECT_ONE_SHOT)
	if s["cat"] in ["car", "van"] and model_id != "ute68" and not VehicleBody.COACHWORK.has(model_id):
		var roll := v.wear.w * 0.01
		var style := 1 if roll < 0.2 else (2 if roll < 0.4 else (3 if roll < 0.6 else 0))
		if style != 0:
			v.ready.connect(_dress_wheels.bind(v, style), CONNECT_ONE_SHOT)
	v.police = lv.get("police", false)
	return v


static func _fit_arches(v: Vehicle, axles: Array) -> void:
	var front: Dictionary = axles[0]
	var cut := Vector4(front["z"], axles[1]["z"], front["r"], float(front["x"]) - float(front["w"])*0.53)
	for part: MeshInstance3D in [v.body_node(), v._door, v._passenger_door]:
		if part:
			part.set_instance_shader_parameter("visual_arch", cut)


static func _dress_wheels(v: Vehicle, style: int) -> void:
	var replacements := {}
	for part: Dictionary in v.parts.parts:
		if part["kind"] == CarParts.WHEEL:
			var node := part["node"] as MeshInstance3D
			replacements[node.mesh] = VehicleBody.styled_wheel(node.mesh as ArrayMesh, style)
			node.mesh = replacements[node.mesh]
	v.parts.child_entered_tree.connect(_restore_rim.bind(replacements))


static func _restore_rim(child: Node, replacements: Dictionary) -> void:
	if child is MeshInstance3D and replacements.has(child.mesh):
		child.mesh = replacements[child.mesh]


static func car(color: Color, variant: int = 0) -> Vehicle:
	if variant == 2:
		return police_car("sedan")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return make("wagon" if variant == 1 else "sedan", rng, "", color)


static func police_car(model: String = "") -> Vehicle:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var id := model
	if id == "":
		var r := rng.randf()
		id = "sedan" if r < 0.5 else ("wagon" if r < 0.75 else ("suv" if r < 0.9 else "van_small"))
	if model == "" and rng.randf() < 0.15:
		id = "cross"
	var v := make(id, rng, "patrol" if id == "cross" else "police", Color(0, 0, 0, 0), 0)
	v.max_hp = 850.0
	v.peak_torque *= 4.0 / 3.0
	v.tire_mu += 0.08
	v.brake_torque_force += 2000.0
	return v


static func city_bus(color: Color) -> Vehicle:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return make("bus", rng, "", color, 0)
