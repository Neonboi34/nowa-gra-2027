class_name TwoWheelMesh
extends RefCounted

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _k := 1.0


func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color, normal: Vector3) -> void:
	VehicleBody._tri(_v, _n, _c, a * _k, b * _k, c * _k, color, normal)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, normal: Vector3) -> void:
	_tri(a, b, c, color, normal)
	_tri(a, c, d, color, normal)


func _tube(a: Vector3, b: Vector3, r: float, role: String, sides := 10, caps := false) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var col := VehicleBody.role_color(role, 1.0, 0.0)
	var p := u
	for i in sides:
		var q := u.rotated(axis, TAU * (i + 1) / sides)
		_quad(a + p, a + q, b + q, b + p, col, p + q)
		if caps:
			_tri(a, a + p, a + q, col, -axis)
			_tri(b, b + p, b + q, col, axis)
		p = q


func _shell(sections: Array, role: String) -> void:
	var col := VehicleBody.role_color(role, 1.0, 0.0)
	var prev := PackedVector3Array()
	for i in sections.size():
		var s: Array = sections[i]
		var center := Vector3(0, (float(s[2]) + float(s[3])) * 0.5, s[0])
		var ring := PackedVector3Array()
		for j in 8:
			var a := TAU * (j + 0.5) / 8.0
			ring.append(center + Vector3(cos(a) * float(s[1]), sin(a) * (float(s[3]) - center.y), 0) / cos(PI / 8))
		for j in 8:
			var h := (j + 1) % 8
			if i > 0:
				_quad(prev[j], ring[j], ring[h], prev[h], col, ring[j] + ring[h] - center * 2)
			if i == 0 or i == sections.size() - 1:
				_tri(center, ring[j], ring[h], col, Vector3.FORWARD if i == 0 else Vector3.BACK)
		prev = ring


func _guard(z: float, r: float, w: float, start: float, finish: float, role: String) -> void:
	var col := VehicleBody.role_color(role, 1.0, 0.0)
	var prev := PackedVector3Array()
	for i in 9:
		var a := lerpf(start, finish, i / 8.0)
		var out := Vector3(0, cos(a), sin(a))
		var p := Vector3(0, r, z) + out * (r + 0.026)
		var edge := PackedVector3Array([p - Vector3.RIGHT * w - out * 0.032, p - Vector3.RIGHT * w * 0.72, p + Vector3.RIGHT * w * 0.72, p + Vector3.RIGHT * w - out * 0.032])
		if i > 0:
			for j in 3:
				_quad(prev[j], prev[j + 1], edge[j + 1], edge[j], col, out + Vector3.RIGHT * (j - 1))
		prev = edge


func body(sp: Dictionary, blocks: Array, variant: int) -> ArrayMesh:
	for b: Dictionary in blocks:
		VehicleBody._block(b, _v, _n, _c)
	var ride: Dictionary = sp["ride"]
	_k = sp["visual_scale"]
	var bars: Array = ride["bars"]
	var stem := Vector3(0, bars[0], ride["stem"]) / _k
	_tube(stem, Vector3(0, bars[0], bars[1]) / _k, 0.02, "trim")
	if ride["kind"] == "moto":
		var feet: Array = ride["feet"]
		var peg := Vector3(0, feet[0], feet[1]) / _k - Vector3.UP * 0.021
		_tube(peg - Vector3.RIGHT * 0.246, peg + Vector3.RIGHT * 0.246, 0.021, "dark", 6, true)
	var id: String = sp["id"]
	if id == "bicycle":
		_bicycle(variant, stem)
	else:
		_motor(id, stem)
	return VehicleBody._surface(_v, _n, _c)


func _bicycle(variant: int, stem: Vector3) -> void:
	var bb := Vector3(0, 0.295, 0.115)
	var collar := Vector3(0, 0.76, 0.206)
	var head := Vector3(0, 0.86, -0.407)
	var crown := Vector3(0, 0.72, -0.443)
	_tube(Vector3(-0.049, 0.34, -0.55), Vector3(0.049, 0.34, -0.55), 0.014, "chrome", 5, true)
	_tube(bb, collar, 0.026, "paint")
	_tube(collar, Vector3(0, 0.887, 0.235), 0.018, "chrome")
	_tube(bb, crown, 0.03, "paint")
	_tube(bb.lerp(collar, 0.28) if variant == 3 else collar, head, 0.021, "paint")
	_tube(crown, head, 0.035, "paint", 7)
	_tube(crown - Vector3.RIGHT * 0.045, crown + Vector3.RIGHT * 0.045, 0.023, "paint", 5, true)
	_tube(head, stem, 0.019, "chrome")
	_tube(Vector3(0, 0.81, 0.35), Vector3(0, 0.879, 0.24), 0.014, "trim")
	_shell([[0.075, 0.023, 0.88, 0.9], [0.2, 0.052, 0.87, 0.91], [0.24, 0.065, 0.872, 0.91]], "dark")
	_guard(-0.55, 0.34, 0.036, -0.68, 1.14, "trim")
	_guard(0.55, 0.34, 0.036, -1.02, 1.15, "trim")
	_tube(Vector3(0.058, 0.295, 0.115), Vector3(0.074, 0.295, 0.115), 0.093, "chrome", 12, true)
	_tube(Vector3(0.074, 0.295, 0.115), Vector3(0.077, 0.295, 0.115), 0.072, "trim", 10, true)
	_tube(Vector3(-0.09, 0.295, 0.115), Vector3(0.09, 0.295, 0.115), 0.029, "trim")
	for s: float in [-1.0, 1.0]:
		var rear := Vector3(s * 0.043, 0.34, 0.55)
		_tube(rear, Vector3(s * 0.031, 0.554, 0.832), 0.007, "chrome", 4)
		_tube(rear, collar, 0.014, "paint")
		_tube(rear, bb, 0.016, "paint")
		_tube(Vector3(s * 0.043, 0.34, -0.55), crown + Vector3.RIGHT * s * 0.032, 0.018, "paint")
		_tube(Vector3(0.066, 0.295 + s * 0.09, 0.115), Vector3(0.042, 0.34 + s * 0.036, 0.55), 0.006, "trim", 4)
		if variant == 2:
			_tube(rear, Vector3(s * 0.062, 0.73, 0.75), 0.009, "chrome", 4)
			_tube(collar, Vector3(s * 0.062, 0.73, 0.46), 0.009, "chrome", 4)
		if variant == 1:
			_tube(stem, Vector3(s * 0.1, 0.92, -0.48), 0.009, "chrome", 4)


func _motor(id: String, stem: Vector3) -> void:
	if id == "junak":
		# Open tubular pillion rack, behind the saddle.
		for side: float in [-1.0, 1.0]:
			_tube(Vector3(side*0.119, 0.544, 0.601), Vector3(side*0.119, 0.798, 0.924), 0.015, "chrome")
			_tube(Vector3(side*0.119, 0.743, 0.604), Vector3(side*0.119, 0.798, 0.924), 0.014, "chrome")
		for i in 4:
			var anchor := Vector3(0, 0.765+i*0.011, 0.737+i*0.061)
			_tube(anchor-Vector3.RIGHT*0.119, anchor+Vector3.RIGHT*0.119, 0.012, "chrome")
	elif id == "moto_old":
		_shell([[-0.676, 0.18, 0.902, 0.927], [-0.613, 0.244, 0.92, 1.064], [-0.559, 0.202, 1.052, 1.127]], "glass")
		for side: float in [-1.0, 1.0]:
			_tube(Vector3(side*0.052, 0.835, -0.643), Vector3(side*0.197, 1.12, -0.566), 0.011, "chrome")
	var scooter := id == "scooter"
	var sport := id == "moto_sport"
	var front := Vector3(0, 0.275, -0.65) if scooter else Vector3(0, 0.30, -0.72) if sport else Vector3(0, 0.31, -0.7)
	var rear := Vector3(0, 0.275, 0.65) if scooter else Vector3(0, 0.31, 0.68)
	_guard(front.z, front.y, 0.083, -0.87, 1.04, "paint")
	_guard(rear.z, rear.y, 0.108, -0.95, 1.1, "trim" if sport else "paint")
	for s: float in [-1.0, 1.0]:
		var fork := front + Vector3.RIGHT * s * 0.078
		var top := stem + Vector3.RIGHT * s * 0.078
		_tube(fork.lerp(top, 0.32), Vector3(s * 0.072, front.y * 1.99, front.z), 0.014, "trim", 4)
		_tube(fork, top, 0.023, "chrome", 6)
		_tube(fork, fork.lerp(top, 0.46), 0.036, "trim", 6)
		_tube(rear + Vector3.RIGHT * 0.113 * s, Vector3(0.11 * s, 0.34, 0.08), 0.037, "trim", 5)
		if not scooter:
			_tube(Vector3(0.116 * s, 0.31, 0.65), Vector3(0.102 * s, 0.72, 0.4), 0.032, "chrome")
			_tube(Vector3(0.078 * s, stem.y - 0.032, stem.z), Vector3(s*(0.26 if sport else 0.3), 0.98 if sport else 1.09, -0.4 if sport else -0.43), 0.013, "trim", 4)
	_tube(front - Vector3.RIGHT * 0.096, front + Vector3.RIGHT * 0.096, 0.026, "chrome", 5, true)
	_tube(rear - Vector3.RIGHT * 0.126, rear + Vector3.RIGHT * 0.126, 0.026, "chrome", 5, true)
	_tube(stem - Vector3.RIGHT * 0.11, stem + Vector3.RIGHT * 0.11, 0.03, "trim", 6, true)
	_tube(Vector3(0.124, 0.245, 0.22), Vector3(0.18, 0.38, 0.84), 0.063, "chrome", 8, true)
	_tube(Vector3(0.18, 0.38, 0.84), Vector3(0.181, 0.389, 0.875), 0.046, "dark", 8, true)
	if scooter:
		_shell([[-0.58, 0.105, 0.61, 0.77], [-0.49, 0.205, 0.375, 0.88], [-0.37, 0.22, 0.19, 0.8], [-0.29, 0.19, 0.18, 0.33]], "paint")
		_shell([[-0.42, 0.178, 0.18, 0.232], [0.12, 0.21, 0.16, 0.235], [0.29, 0.15, 0.215, 0.36]], "trim")
		_shell([[0.025, 0.105, 0.225, 0.55], [0.15, 0.19, 0.205, 0.662], [0.455, 0.234, 0.305, 0.665], [0.75, 0.196, 0.39, 0.645], [0.84, 0.091, 0.485, 0.567]], "paint")
		_shell([[-0.615, 0.086, 0.88, 0.961], [-0.48, 0.166, 0.81, 0.985], [-0.375, 0.098, 0.908, 0.98]], "paint")
		_shell([[-0.465, 0.081, 0.885, 0.965], [-0.355, 0.093, 0.888, 0.992], [-0.294, 0.057, 0.917, 0.974]], "trim")
		_tube(Vector3(-0.142, 0.28, 0.26), Vector3(-0.142, 0.28, 0.67), 0.08, "trim", 7, true)
		return
	_shell([[-0.46, 0.085, 0.68, 0.82], [-0.31, 0.178, 0.625, 0.945], [-0.105, 0.186, 0.65, 0.935], [0.035, 0.134, 0.684, 0.815], [0.135, 0.104, 0.705, 0.775]], "paint")
	_tube(Vector3(0, 0.924, -0.2), Vector3(0, 0.948, -0.2), 0.049, "chrome", 8, true)
	_shell([[-0.32, 0.107, 0.33, 0.625], [-0.15, 0.148, 0.225, 0.685], [0.14, 0.142, 0.255, 0.69], [0.32, 0.097, 0.442, 0.742]], "trim")
	_tube(Vector3(-0.166, 0.382, 0.025), Vector3(0.166, 0.382, 0.025), 0.117, "#575a60", 10, true)
	_tube(Vector3(0.08, 0.44, -0.26), Vector3(0.135, 0.202, -0.185), 0.033, "chrome", 6)
	_tube(Vector3(0.135, 0.202, -0.185), Vector3(0.124, 0.245, 0.22), 0.033, "chrome", 6)
	if sport:
		_shell([[-0.83, 0.08, 0.737, 0.82], [-0.62, 0.201, 0.655, 0.92], [-0.39, 0.209, 0.339, 0.887], [-0.225, 0.19, 0.206, 0.72], [0.06, 0.17, 0.197, 0.31]], "paint")
		_shell([[-0.74, 0.095, 0.823, 0.866], [-0.52, 0.149, 0.876, 1.07], [-0.45, 0.12, 0.917, 1.093]], "glass")
		_shell([[0.14, 0.105, 0.58, 0.743], [0.41, 0.163, 0.657, 0.799], [0.62, 0.129, 0.743, 0.878], [0.918, 0.061, 0.812, 0.857]], "paint")
		_shell([[0.405, 0.126, 0.753, 0.8], [0.57, 0.116, 0.824, 0.89], [0.76, 0.093, 0.853, 0.899]], "dark")
	else:
		_shell([[0.02, 0.125, 0.528, 0.71], [0.31, 0.143, 0.49, 0.712], [0.794, 0.087, 0.67, 0.729]], "paint")
		for i in 3:
			var y := 0.5 + i * 0.055
			_tube(Vector3(0, y, -0.149), Vector3(0, y + 0.016, -0.149), 0.166, "#858589", 8, true)
		_tube(Vector3(0, 0.824, -0.55), Vector3(0, 0.824, -0.465), 0.039, "trim")
		_tube(Vector3(0, 0.824, -0.705), Vector3(0, 0.824, -0.733), 0.075, "light", 10, true)


func bars(half: float, scale_factor: float) -> ArrayMesh:
	_k = scale_factor
	for s: float in [-1.0, 1.0]:
		var inner := Vector3(s * (half - 0.061), 0, 0)
		var bend := Vector3(s * 0.095, -0.021, -0.042)
		_tube(Vector3.ZERO, bend, 0.017, "chrome", 5)
		_tube(bend, inner, 0.016, "chrome", 5)
		_tube(inner, Vector3(s * (half + 0.057), 0, 0), 0.023, "dark", 6, true)
		_tube(inner, Vector3(s * (half + 0.035), 0, -0.052), 0.009, "chrome", 4)
	return VehicleBody._surface(_v, _n, _c)


func wheel(r: float, w: float, pedal: bool) -> ArrayMesh:
	var segments := 32
	var rim := r * (0.887 if pedal else 0.713)
	var inner := rim - r * 0.066
	var half := w * 0.5
	var metal := Color("#afb6bf")
	for i in segments:
		var a := TAU * i / segments
		var b := TAU * (i + 1) / segments
		var u := Vector3(0, cos(a), sin(a))
		var v := Vector3(0, cos(b), sin(b))
		var x := Vector3.RIGHT * half
		_quad(u * r - x, v * r - x, v * r + x, u * r + x, Color("#17171b"), u + v)
		_quad(u * inner - x, v * inner - x, v * inner + x, u * inner + x, metal, -u - v)
		for s: float in [-1.0, 1.0]:
			var d := x * s
			_quad(u * r + d, v * r + d, v * rim + d, u * rim + d, Color("#292930"), d)
			_quad(u * rim + d, v * rim + d, v * inner + d, u * inner + d, metal, d)
		if i % (2 if pedal else 4) == 0:
			_tube(Vector3.ZERO, u * inner, 0.0055 if pedal else 0.021, "#a9afb8", 5 if pedal else 7)
	var hub := Vector3.RIGHT * (half + 0.012)
	_tube(-hub, hub, r * (0.093 if pedal else 0.31), "#595d66", 8, true)
	return VehicleBody._surface(_v, _n, _c)
