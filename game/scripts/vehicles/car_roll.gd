class_name CarRoll
extends RefCounted

const G := 9.81
const EPS := 0.012
const REST_ANGLE := 1.46
const STAND_ANGLE := -0.16
const STAND_SPEED := 2.6
const STAND_KNOCK := 0.9

var phi := 0.0
var omega := 0.0
var lean := 0.0
var lean_v := 0.0
var pitch := 0.0
var pitch_v := 0.0
var cg_now := 0.55
var wheels_down := 2
var grip_k := 1.0
var tipped := false
var flipped := false

var _pts := PackedVector2Array()
var _wheel := PackedByteArray()
var _rp := PackedVector2Array()
var _i_cg := 0.4
var _cg := 0.55
var _lean_grad := 0.08
var _pitch_grad := 0.035
var _assist := 3.0
var _settling := false
var _settle_to := 0.0
var _static := false
var _lean_offset := 0.0
var rider := false
var spd := 0.0
var _lean_lim := 0.45
var _fall_dir := 0.0
var parked := false
var laid := false
var _half_wb := 0.8


func setup(v: Vehicle) -> void:
	_cg = v.cg_height
	cg_now = _cg
	_static = v.two_wheel
	_lean_offset = v.width * 0.22
	_half_wb = (v.cg_to_front + v.cg_to_rear) * 0.5
	_lean_lim = 0.7 if v.model in ["moto_sport", "moto_old", "junak"] else 0.45
	var sp := VehicleModels.spec(v.model)
	var heavy := v.heavy
	var w := v.width * 0.5
	var t := v.track * 0.5
	var top := v.roof_height
	var sill: float = sp["bottom"] if not v.two_wheel else 0.2
	var belt := clampf(float(sp["belt"]), sill + 0.05, top - 0.05)
	var roof_w := minf(float(sp["roof_w"]), w)
	var raw := [[-t, 0.0, 1], [t, 0.0, 1], [w, sill, 0], [w, belt, 0], [roof_w, top, 0],
		[-roof_w, top, 0], [-w, belt, 0], [-w, sill, 0]]
	for p in raw:
		_pts.append(Vector2(float(p[0]), float(p[1]) - _cg))
		_wheel.append(int(p[2]))
	_rp.resize(_pts.size())
	_i_cg = (4.0 * w * w + top * top) / 12.0
	_lean_grad = deg_to_rad(6.5 if heavy else (3.2 if v.police else 4.2)) * v.quirk_lean
	_pitch_grad = deg_to_rad(2.2 if heavy else 2.6) / sqrt(v.quirk_soft)
	_assist = 0.5 if heavy else 2.0


func reset() -> void:
	phi = 0.0
	omega = 0.0
	lean = 0.0
	lean_v = 0.0
	pitch = 0.0
	pitch_v = 0.0
	cg_now = _cg
	wheels_down = 2
	grip_k = 1.0
	tipped = false
	flipped = false
	_settling = false
	rider = false
	spd = 0.0
	_fall_dir = 0.0
	parked = false
	laid = false


func _rot(p: Vector2, a: float) -> Vector2:
	var c := cos(a)
	var s := sin(a)
	return Vector2(p.x * c + p.y * s, -p.x * s + p.y * c)


func _alpha(pv: Vector2, a_lat: float) -> float:
	return (a_lat * pv.y - G * pv.x) / (_i_cg + pv.length_squared())


func _place(a: float) -> float:
	var low := INF
	for i in _pts.size():
		_rp[i] = _rot(_pts[i], a)
		low = minf(low, _rp[i].y)
	return low


func step(dt: float, a_lat: float, a_long: float, push: float) -> void:
	if _static:
		_two_wheel_step(dt, a_lat)
		var spt := clampf(a_long / G, -1.2, 1.2) * _pitch_grad
		pitch_v += ((spt - pitch) * 80.0 - pitch_v * 10.0) * dt
		pitch = clampf(pitch + pitch_v * dt, -_pitch_grad * 1.8, _pitch_grad * 1.8)
		return
	if phi == 0.0 and omega == 0.0 and push == 0.0 and absf(a_lat) * _cg <= G * _pts[1].x:
		_settling = false
		cg_now = _cg
		wheels_down = 2
		tipped = false
		flipped = false
		grip_k = 1.0
	else:
		_topple(dt, a_lat, push)
	var on := 1.0 if wheels_down == 2 else 0.0
	var lt := clampf(-a_lat / G, -1.3, 1.3) * _lean_grad * on
	lean_v += ((lt - lean) * 70.0 - lean_v * 9.0) * dt
	lean = clampf(lean + lean_v * dt, -_lean_grad * 1.6, _lean_grad * 1.6)
	var pt := clampf(a_long / G, -1.2, 1.2) * _pitch_grad * on
	pitch_v += ((pt - pitch) * 80.0 - pitch_v * 10.0) * dt
	pitch = clampf(pitch + pitch_v * dt, -_pitch_grad * 1.8, _pitch_grad * 1.8)


func _topple(dt: float, a_lat: float, push: float) -> void:
	var low := _place(phi)
	var li := -1
	var ri := -1
	for i in _rp.size():
		if _rp[i].y - low < EPS:
			if li < 0 or _rp[i].x < _rp[li].x:
				li = i
			if ri < 0 or _rp[i].x > _rp[ri].x:
				ri = i
	var face_ok := li != ri and mini(li, ri) % 2 == 0 and maxi(li, ri) == mini(li, ri) + 1
	if face_ok or push != 0.0:
		_settling = false
	var p := push
	if _settling:
		var dd := wrapf(_settle_to - phi, -PI, PI)
		if absf(dd) < 0.03:
			_settling = false
		else:
			p += signf(dd) * 7.0
	var pivot := -1
	if omega > 0.002:
		pivot = ri
	elif omega < -0.002:
		pivot = li
	elif _alpha(_rp[ri], a_lat) + p > 0.0:
		pivot = ri
	elif _alpha(_rp[li], a_lat) + p < 0.0:
		pivot = li
	else:
		omega = 0.0
		if not face_ok:
			_settling = true
			if absf(phi) < 1.2:
				_settle_to = 0.0
			elif absf(phi) > 2.3:
				_settle_to = PI
			else:
				_settle_to = signf(phi) * PI * 0.5
	if pivot >= 0:
		var pv := _rp[pivot]
		var acc := _alpha(pv, a_lat) + p
		if _wheel[pivot] == 1 and li == ri and signf(pv.x) == signf(phi):
			acc -= signf(phi) * _assist
		omega += acc * dt
		omega *= exp(-0.35 * dt)
		var old_r := -pv
		phi = wrapf(phi + omega * dt, -PI, PI)
		_place(phi)
		var hit := -1
		for i in _rp.size():
			if i != pivot and _rp[i].y < _rp[pivot].y - 1e-5 and (hit < 0 or _rp[i].y < _rp[hit].y):
				hit = i
		if hit >= 0:
			var new_r := -_rp[hit]
			var k := (_i_cg + old_r.dot(new_r)) / (_i_cg + new_r.length_squared())
			omega *= clampf(k, -0.3, 1.0) * (0.55 if _wheel[hit] == 1 else 0.82)
			if absf(omega) < 0.05:
				omega = 0.0
	var nl := _place(phi)
	var down := 0
	for i in _rp.size():
		if _wheel[i] == 1 and _rp[i].y - nl < EPS * 2.0:
			down += 1
	cg_now = -nl
	wheels_down = down
	tipped = down == 0
	flipped = absf(phi) > PI * 0.5
	grip_k = 1.0 if down == 2 else (0.55 if down == 1 else 0.0)


func _two_wheel_step(dt: float, a_lat: float) -> void:
	var a := absf(phi)
	if rider or spd > STAND_SPEED * 1.4:
		parked = false
	if parked:
		_fall_dir = 0.0
		omega += ((STAND_ANGLE - phi) * 60.0 - omega * 13.0) * dt
	elif rider:
		laid = false
		_fall_dir = 0.0
		var target := clampf(atan(a_lat / G), -_lean_lim, _lean_lim)
		if spd < 1.5:
			target = lerpf(-0.1, target, smoothstep(0.0, 1.5, spd))
		var k := 100.0
		var c := 16.0
		if a > 0.5:
			k = 26.0
			c = 11.0
		omega += ((target - phi) * k - omega * c) * dt
		if a > 0.5:
			omega = clampf(omega, -1.7, 1.7)
	else:
		if _fall_dir == 0.0:
			_fall_dir = signf(phi) if absf(phi) > 0.005 else (1.0 if (get_hash_seed() & 1) == 0 else -1.0)
		var stable := 0.0 if laid else smoothstep(1.8, 5.0, spd)
		var h := maxf(_cg, 0.3)
		var unstable := G / h * 0.9 * sin(phi) - a_lat / h * cos(phi) * 0.6
		if a < 0.2:
			unstable += _fall_dir * 1.6
		var righting := -phi * 9.0 - omega * 3.5
		omega += lerpf(unstable, righting, stable) * dt
		omega *= exp(-0.45 * dt)
		if signf(omega) == signf(phi) and a > REST_ANGLE - 0.45:
			omega *= exp(-28.0 * smoothstep(REST_ANGLE - 0.45, REST_ANGLE, a) * dt)
	phi += omega * dt
	if absf(phi) >= REST_ANGLE:
		phi = signf(phi) * REST_ANGLE
		if absf(omega) > 0.9 and signf(omega) == signf(phi):
			omega = -omega * 0.16
		else:
			omega = 0.0
	elif not rider and absf(phi) > REST_ANGLE - 0.08:
		omega *= exp(-9.0 * dt)
	a = absf(phi)
	lean = 0.0
	lean_v = 0.0
	wheels_down = 0 if a > 0.9 else 2
	tipped = false
	flipped = false
	cg_now = _lean_offset * sin(a) * smoothstep(0.35, 1.1, a)
	var fade_from := (_lean_lim + 0.1) if rider else 0.5
	grip_k = clampf((0.95 - a) / maxf(0.95 - fade_from, 0.05), 0.0, 1.0)


func get_hash_seed() -> int:
	return int(_cg * 1000.0) + int(_lean_offset * 1000.0)


func crash(dv_lat: float, contact_h: float) -> void:
	if _static:
		var kick := clampf(dv_lat / maxf(_cg, 0.3) * (0.25 if rider else 0.6), -4.0, 4.0)
		omega -= kick
		if absf(kick) > STAND_KNOCK:
			parked = false
		return
	var lever := (contact_h - _cg) * 0.5
	omega += clampf(lever * dv_lat / (_i_cg + 0.3), -4.0, 4.0)


func lay_down(side: float) -> void:
	laid = true
	parked = false
	_fall_dir = side
	omega = side * 2.5


func rest_on_stand() -> void:
	parked = _static and spd < STAND_SPEED and absf(phi) < 0.4


func resting_upright() -> bool:
	if _static:
		return absf(omega) < 0.01 and absf(pitch_v) < 0.002
	return wheels_down == 2 and absf(omega) < 0.002 and absf(lean_v) < 0.002 and absf(pitch_v) < 0.002


func visual_basis() -> Basis:
	return Basis(Vector3(0, 0, 1), -(phi + lean)) * Basis(Vector3(1, 0, 0), pitch)


func visual_origin(b: Basis) -> Vector3:
	if _static:
		return Vector3(0.0, cg_now + _half_wb * absf(sin(pitch)), 0.0)
	return Vector3(0, cg_now, 0) - b * Vector3(0, _cg, 0)
