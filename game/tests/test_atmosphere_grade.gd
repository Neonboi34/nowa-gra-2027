extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _scalar(g: Array, i: int) -> float:
	var v: Variant = g[i]
	if v is Color:
		return (v as Color).get_luminance()
	return float(v)


func _run() -> void:
	var count := AtmosphereGrade.KEYS[0].size()
	var max_step := PackedFloat32Array()
	max_step.resize(count)
	var prev := AtmosphereGrade.sample(0.0)
	var min_dawn_amb := 99.0
	var wrap_ok := true
	for i in range(1, 2401):
		var h := i * 0.01
		var cur := AtmosphereGrade.sample(h)
		for j in range(1, count):
			max_step[j] = maxf(max_step[j], absf(_scalar(cur, j) - _scalar(prev, j)))
		if h >= 5.5 and h <= 8.0:
			var amb: Color = cur[AtmosphereGrade.K.AMB_COLOR]
			min_dawn_amb = minf(min_dawn_amb, amb.get_luminance() * float(cur[AtmosphereGrade.K.AMB_ENERGY]))
		prev = cur
	var smooth := true
	for j in range(1, count):
		if max_step[j] > 0.06:
			smooth = false
			print("jump in channel ", j, " ", max_step[j])
	var a := AtmosphereGrade.sample(23.999)
	var b := AtmosphereGrade.sample(0.0)
	for j in range(1, count):
		if absf(_scalar(a, j) - _scalar(b, j)) > 0.02:
			wrap_ok = false
	_check(smooth, "grade channels have no jumps over 24 h")
	_check(wrap_ok, "grade wraps at midnight")
	_check(min_dawn_amb >= 0.1, "dawn ambient floor %.3f >= 0.1" % min_dawn_amb)
	var noon := AtmosphereGrade.sample(12.0)
	var night := AtmosphereGrade.sample(2.0)
	_check(float(noon[AtmosphereGrade.K.SUN_ENERGY]) > 1.0 and float(night[AtmosphereGrade.K.SUN_ENERGY]) == 0.0, "sun on at noon, off at night")
	var rural_deep := AtmosphereGrade.place_glow(AtmosphereGrade.sample(2.0), AtmosphereGrade.night_depth(2.0), 0.0)
	var city_deep := AtmosphereGrade.place_glow(AtmosphereGrade.sample(2.0), AtmosphereGrade.night_depth(2.0), 1.0)
	var city_dusk := AtmosphereGrade.place_glow(AtmosphereGrade.sample(22.0), AtmosphereGrade.night_depth(22.0), 1.0)
	var rl := (rural_deep[AtmosphereGrade.K.AMB_COLOR] as Color).get_luminance() * float(rural_deep[AtmosphereGrade.K.AMB_ENERGY])
	var cl := (city_deep[AtmosphereGrade.K.AMB_COLOR] as Color).get_luminance() * float(city_deep[AtmosphereGrade.K.AMB_ENERGY])
	var dl := (city_dusk[AtmosphereGrade.K.AMB_COLOR] as Color).get_luminance() * float(city_dusk[AtmosphereGrade.K.AMB_ENERGY])
	_check(rl >= 0.04, "rural deep night ambient floor %.3f >= 0.04" % rl)
	_check(cl > rl * 1.5, "city night ambient %.3f well above rural %.3f" % [cl, rl])
	_check(dl > 0.0 and AtmosphereGrade.night_depth(2.0) > 0.99 and AtmosphereGrade.night_depth(22.0) < 0.3 and AtmosphereGrade.night_depth(12.0) == 0.0, "night depth peaks at 2h")
	var a22 := AtmosphereGrade.sample(22.0)
	var a02 := AtmosphereGrade.sample(2.0)
	var a0430 := AtmosphereGrade.sample(4.5)
	_check(float(a02[AtmosphereGrade.K.AMB_ENERGY]) < float(a22[AtmosphereGrade.K.AMB_ENERGY]) and float(a0430[AtmosphereGrade.K.AMB_ENERGY]) > float(a02[AtmosphereGrade.K.AMB_ENERGY]), "night deepens to 2h then pre-dawn lifts")
	var sunset := AtmosphereGrade.sample(18.3)
	var sc: Color = sunset[AtmosphereGrade.K.SUN_COLOR]
	_check(sc.r > sc.g and sc.g > sc.b and AtmosphereGrade.sun_warm(18.3) > 0.95 and AtmosphereGrade.sun_warm(12.0) == 0.0, "sunset sun is warm")
	_check(AtmosphereGrade.sun_pitch(19.5, -0.1) < AtmosphereGrade.sun_pitch(18.0, 0.0), "sun sinks through sunset")
	var atmo := Atmosphere.new()
	root.add_child(atmo)
	var applied := true
	for hh in [3.0, 6.5, 12.0, 18.0, 22.0]:
		Atmosphere.hour = hh
		atmo.raining = hh == 12.0
		Atmosphere.rain = 1.0 if atmo.raining else 0.0
		atmo._apply(0.0)
		if atmo.env.ambient_light_energy <= 0.0 or atmo.env.fog_density <= 0.0:
			applied = false
	_check(applied, "atmosphere applies the grade at sample hours")
	print("failures ", failures)
	quit(1 if failures > 0 else 0)
