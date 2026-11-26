class_name CarRoll
extends RefCounted

const G := 9.81
const EPS := 0.012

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


func setup(v: Vehicle) -> void:
	_cg = v.cg_height
	cg_now = _cg
	var bus := v.kind == "bus"
	var w := v.width * 0.5
	var t := v.track * 0.5
	var top := v.roof_height
	var sill := v.wheel_radius * (0.6 if bus else 0.85)
	var belt := lerpf(sill, top, 0.42 if bus else 0.56)
	var roof_w := w * (0.92 if bus else 0.72)
	var raw := [[-t, 0.0, 1], [t, 0.0, 1], [w, sill, 0], [w, belt, 0], [roof_w, top, 0],
		[-roof_w, top, 0], [-w, belt, 0], [-w, sill, 0]]
	for p in raw:
		_pts.append(Vector2(float(p[0]), float(p[1]) - _cg))
		_wheel.append(int(p[2]))
	_rp.resize(_pts.size())
	_i_cg = (4.0 * w * w + top * top) / 12.0
	_lean_grad = deg_to_rad(6.5 if bus else (3.2 if v.police else 4.2))
	_pitch_grad = deg_to_rad(2.2 if bus else 2.6)
	_assist = 0.5 if bus else 2.0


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
	var on := 1.0 if down == 2 else 0.0
	var lt := clampf(-a_lat / G, -1.3, 1.3) * _lean_grad * on
	lean_v += ((lt - lean) * 70.0 - lean_v * 9.0) * dt
	lean = clampf(lean + lean_v * dt, -_lean_grad * 1.6, _lean_grad * 1.6)
	var pt := clampf(a_long / G, -1.2, 1.2) * _pitch_grad * on
	pitch_v += ((pt - pitch) * 80.0 - pitch_v * 10.0) * dt
	pitch = clampf(pitch + pitch_v * dt, -_pitch_grad * 1.8, _pitch_grad * 1.8)


func crash(dv_lat: float, contact_h: float) -> void:
	var lever := (contact_h - _cg) * 0.5
	omega += clampf(lever * dv_lat / (_i_cg + 0.3), -4.0, 4.0)


func resting_upright() -> bool:
	return wheels_down == 2 and absf(omega) < 0.002 and absf(lean_v) < 0.002 and absf(pitch_v) < 0.002


func visual_basis() -> Basis:
	return Basis(Vector3(0, 0, 1), -(phi + lean)) * Basis(Vector3(1, 0, 0), pitch)


func visual_origin(b: Basis) -> Vector3:
	return Vector3(0, cg_now, 0) - b * Vector3(0, _cg, 0)
