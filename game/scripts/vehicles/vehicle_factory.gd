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
				VehicleBody.entry_meshes(id, lv, o)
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
	v.police = lv.get("police", false)
	return v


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
	var v := make(id, rng, "police", Color(0, 0, 0, 0), 0)
	v.max_hp = 850.0
	v.peak_torque *= 4.0 / 3.0
	v.tire_mu += 0.08
	v.brake_torque_force += 2000.0
	return v


static func city_bus(color: Color) -> Vehicle:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return make("bus", rng, "", color, 0)
