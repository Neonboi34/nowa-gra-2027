class_name AircraftFlight
extends RefCounted

const G := 9.81
const CL_SLOPE := 0.095
const A0 := 2.0
const A_STALL := 15.0
const CL_MAX := 1.615
const V_STALL := 24.0
const V_ROTATE := 30.0
const K_LIFT := G / (V_STALL * V_STALL * CL_MAX)
const C_D0 := 0.0004
const C_DI := 0.0006
const C_STALL := 0.0016
const T0 := 4.0
const V_PROP := 105.0
const A_TRIM := 2.5
const A_PULL := 17.0
const A_PUSH := -9.0
const G_POS := 3.0
const G_NEG := 1.6
const CEILING := 600.0
const V_MAX := 95.0
const K_W := 45.0
const D_W := 7.4
const K_H := 90.0
const D_H := 12.0
const IXX := 9.6
const IYY := 11.6
const IZZ := 19.4

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var basis := Basis.IDENTITY
var w_b := Vector3.ZERO
var wind := Vector3.ZERO
var ground := Callable()

var engine := 0.0
var throttle := 0.0
var pitch_in := 0.0
var roll_in := 0.0
var steer_in := 0.0
var brake_in := 0.0
var wrecked := false
var engine_on := true

var grip := 1.0
var crr := 0.02

var airspeed := 0.0
var alpha := 0.0
var beta := 0.0
var stalled := false
var stall_warn := false
var buffet := 0.0
var bank := 0.0
var pitch := 0.0
var wheel_contact := [false, false, false]
var nose_contact := false
var impact_wheel := 0.0
var impact_hull := 0.0
var scrape := 0.0
var lift_g := 0.0

var wheel_pts: Array[Vector3] = []
var wheel_rad: Array[float] = []
var hull_pts: Array[Vector3] = []

var _hull_prev: Array[bool] = []
var _wheel_prev: Array[bool] = [false, false, false]
var _t := 0.0
var _steer_a := 0.0
var _gear_acc := Vector3.ZERO


func _init() -> void:
	var s := AircraftMesh.S
	wheel_pts = [AircraftMesh.P(0.0, AircraftMesh.NOSE_WHEEL.y, AircraftMesh.NOSE_WHEEL.z),
		AircraftMesh.P(-AircraftMesh.MAIN_WHEEL.x, AircraftMesh.MAIN_WHEEL.y, AircraftMesh.MAIN_WHEEL.z),
		AircraftMesh.P(AircraftMesh.MAIN_WHEEL.x, AircraftMesh.MAIN_WHEEL.y, AircraftMesh.MAIN_WHEEL.z)]
	wheel_rad = [AircraftMesh.NOSE_R * s, AircraftMesh.MAIN_R * s, AircraftMesh.MAIN_R * s]
	var py := AircraftMesh.PROP_Y
	hull_pts = [AircraftMesh.P(0.0, py - AircraftMesh.PROP_R, AircraftMesh.PROP_Z), AircraftMesh.P(0.0, py + AircraftMesh.PROP_R, AircraftMesh.PROP_Z),
		AircraftMesh.P(0.0, 0.9, 0.2), AircraftMesh.P(0.0, 1.3, 5.0), AircraftMesh.P(-5.5, 2.25, 0.0), AircraftMesh.P(5.5, 2.25, 0.0),
		AircraftMesh.P(0.0, 2.2, -0.5), AircraftMesh.P(-1.7, 1.4, 4.5), AircraftMesh.P(1.7, 1.4, 4.5), AircraftMesh.P(0.0, 1.0, -2.3)]
	_hull_prev.resize(hull_pts.size())
	_hull_prev.fill(false)
	ground = func(_x: float, _z: float) -> float: return 0.0


static func cl_of(a_deg: float) -> float:
	if a_deg >= A_STALL:
		return maxf(CL_MAX - (a_deg - A_STALL) * 0.1, 0.7)
	return maxf(CL_SLOPE * (a_deg + A0), -1.0)


static func stall_speed_1g() -> float:
	return sqrt(G / (K_LIFT * CL_MAX))


func agl() -> float:
	var cg := -AircraftMesh.P(0.0, 0.0, 0.0).y
	return pos.y - cg - float(ground.call(pos.x, pos.z))


func forward() -> Vector3:
	return -basis.z


func is_grounded() -> bool:
	return wheel_contact[0] or wheel_contact[1] or wheel_contact[2]


func main_down() -> bool:
	return wheel_contact[1] or wheel_contact[2]


func ground_speed() -> float:
	return Vector2(vel.x, vel.z).length()


func step(dt: float) -> void:
	accelerate(dt)
	advance(dt)


func advance(dt: float) -> void:
	pos += vel * dt
	var wv := basis * w_b
	var wl := wv.length()
	if wl > 1e-6:
		basis = (Basis(wv / wl, wl * dt) * basis).orthonormalized()


func accelerate(dt: float) -> void:
	_t += dt
	var fwd := -basis.z
	var up := basis.y
	var rgt := basis.x
	bank = atan2(-rgt.y, up.y)
	pitch = asin(clampf(fwd.y, -1.0, 1.0))
	var alt := agl()
	var target := throttle if (engine_on and not wrecked) else 0.0
	engine = lerpf(engine, target, 1.0 - exp(-2.2 * dt))
	var rel := vel - wind
	var v_air := rel.length()
	airspeed = v_air
	var vf := rel.dot(fwd)
	if v_air > 2.0 and vf > 1.0:
		alpha = atan2(-rel.dot(up), maxf(vf, 0.001))
		beta = atan2(rel.dot(rgt), maxf(vf, 0.001))
	else:
		alpha = 0.0
		beta = 0.0
	var a_deg := rad_to_deg(alpha)
	if a_deg > A_STALL and v_air > 4.0:
		stalled = true
	elif a_deg < A_STALL - 4.0 or v_air <= 4.0:
		stalled = false
	var grounded := is_grounded()
	stall_warn = not grounded and v_air > 4.0 and (a_deg > A_STALL - 3.5 or stalled)
	var cl := cl_of(a_deg)
	if stalled:
		cl = minf(cl, 0.8)
	var acc := Vector3(0.0, -G, 0.0)
	var ceiling_k := clampf((CEILING - alt) / 40.0, 0.0, 1.0)
	if v_air > 1.0:
		var rel_n := rel / v_air
		var ld := up - rel_n * up.dot(rel_n)
		if ld.length_squared() > 1e-4 and not wrecked and vf > 1.0:
			ld = ld.normalized()
			var lift := K_LIFT * v_air * v_air * cl * (1.0 + 0.2 * clampf(1.0 - alt / 6.0, 0.0, 1.0))
			lift_g = lift / G
			acc += ld * lift
		var drag := C_D0 * v_air * v_air + C_DI * cl * cl * v_air * v_air
		if stalled:
			drag += C_STALL * v_air * v_air
		if wrecked:
			drag += C_STALL * v_air * v_air * 3.0
		acc -= rel_n * drag
		var side := rel.dot(rgt)
		acc -= rgt * side * absf(side) * 0.0016
	else:
		lift_g = 0.0
	acc += fwd * (T0 * engine * maxf(1.0 - v_air / V_PROP, 0.0) * ceiling_k)
	var wash := 11.0 * engine
	var auth := clampf(sqrt(v_air * v_air + wash * wash) / 26.0, 0.0, 1.0)
	var auth_roll := clampf(v_air / 22.0, 0.0, 1.0)
	var q_cmd := 0.0
	var p_cmd := 0.0
	var r_cmd := 0.0
	if not wrecked:
		var phi := bank
		var comp := (cl_of(A_TRIM) / maxf(cos(phi), 0.5) / CL_SLOPE - A0 - A_TRIM) * 1.5
		var a_tgt := A_TRIM + comp
		if pitch_in >= 0.0:
			a_tgt += pitch_in * (A_PULL - A_TRIM)
		else:
			a_tgt += pitch_in * (A_TRIM - A_PUSH)
		if v_air > 18.0:
			var q2 := K_LIFT * v_air * v_air
			var a_hi := (G * G_POS / q2) / CL_SLOPE - A0
			var a_lo := (-G * G_NEG / q2) / CL_SLOPE - A0
			a_tgt = clampf(a_tgt, minf(a_lo, A_TRIM), maxf(a_hi, A_TRIM + comp))
		var q_auth := auth
		if stalled:
			a_tgt = minf(a_tgt, A_STALL - 10.0)
			q_auth *= 0.75
		if v_air > 10.0 or grounded:
			q_cmd = clampf((a_tgt - a_deg) * 0.08, -1.2, 1.2) * q_auth
			if stalled and v_air < V_STALL:
				q_cmd -= 0.35
		else:
			q_cmd = clampf((deg_to_rad(-38.0) - pitch) * 1.2, -1.0, 1.0)
		var phi_t := roll_in * 0.82
		if grounded and main_down():
			phi_t = 0.0
		if stalled:
			phi_t *= 0.4
			buffet = 1.0
		p_cmd = clampf((phi_t - phi) * 3.2, -1.7, 1.7) * auth_roll
		if not grounded:
			r_cmd = -clampf(beta * 4.0, -1.2, 1.2) * clampf(v_air / 14.0, 0.0, 1.0)
	if not stalled:
		var near := clampf((a_deg - (A_STALL - 6.0)) / 6.0, 0.0, 1.0) if not grounded and v_air > 8.0 else 0.0
		buffet = lerpf(buffet, near * 0.55, 1.0 - exp(-6.0 * dt))
	var k_rate := 6.0 * maxf(auth, 0.15)
	w_b.x += (q_cmd - w_b.x) * (1.0 - exp(-k_rate * dt))
	w_b.y += (r_cmd - w_b.y) * (1.0 - exp(-5.0 * maxf(auth_roll, 0.15) * dt))
	w_b.z += (-p_cmd - w_b.z) * (1.0 - exp(-6.0 * maxf(auth_roll, 0.15) * dt))
	if buffet > 0.05 and not grounded:
		w_b.z += sin(_t * 17.0) * buffet * 0.9 * dt * 4.0
		w_b.x += sin(_t * 23.0 + 1.3) * buffet * 0.6 * dt * 3.0
	var torque_b := _gear(dt)
	w_b += torque_b * dt
	vel += (acc + _gear_acc) * dt
	if alt > CEILING:
		vel.y = minf(vel.y, 0.0)
	var sp := vel.length()
	if sp > V_MAX:
		vel *= V_MAX / sp


func _gear(dt: float) -> Vector3:
	var torque_world := Vector3.ZERO
	_gear_acc = Vector3.ZERO
	var wv := basis * w_b
	var fwd_h := Vector3(-basis.z.x, 0.0, -basis.z.z)
	if fwd_h.length_squared() < 1e-4:
		fwd_h = Vector3(-basis.y.x, 0.0, -basis.y.z)
	fwd_h = fwd_h.normalized()
	var gspd := Vector2(vel.x, vel.z).length()
	_steer_a = steer_in * 0.55 / (1.0 + gspd / 16.0)
	var n_total := wheel_pts.size() + hull_pts.size()
	for i in n_total:
		var is_wheel := i < wheel_pts.size()
		var local: Vector3 = wheel_pts[i] if is_wheel else hull_pts[i - wheel_pts.size()]
		var radius: float = wheel_rad[i] if is_wheel else 0.0
		var rel := basis * local
		var wp := pos + rel
		var gy := float(ground.call(wp.x, wp.z))
		var depth := gy - (wp.y - radius)
		var was: bool = _wheel_prev[i] if is_wheel else _hull_prev[i - wheel_pts.size()]
		if is_wheel:
			wheel_contact[i] = depth > 0.0
		if depth <= 0.0:
			if is_wheel:
				_wheel_prev[i] = false
			else:
				_hull_prev[i - wheel_pts.size()] = false
			continue
		var pv := vel + wv.cross(rel)
		var vn := pv.y
		if not was and vn < 0.0:
			if is_wheel:
				impact_wheel = maxf(impact_wheel, -vn)
			else:
				impact_hull = maxf(impact_hull, -vn)
		if is_wheel:
			_wheel_prev[i] = true
		else:
			_hull_prev[i - wheel_pts.size()] = true
		var mk := 0.34 if is_wheel else 0.5
		var a_n := 0.0
		if is_wheel:
			a_n = K_W * minf(depth, 0.55) - D_W * vn
			if depth > 0.35:
				a_n += 60.0 * (depth - 0.35)
		else:
			a_n = K_H * minf(depth, 0.6) - D_H * vn
		a_n = clampf(a_n, 0.0, 160.0)
		var share := mk * a_n
		var f := Vector3(0.0, share, 0.0)
		var pvh := Vector3(pv.x, 0.0, pv.z)
		if is_wheel:
			var hd := fwd_h
			if i == 0:
				hd = fwd_h.rotated(Vector3.UP, -_steer_a)
			var rh := hd.cross(Vector3.UP)
			var v_long := pvh.dot(hd)
			var v_lat := pvh.dot(rh)
			var f_lat := -clampf(v_lat * mk * 0.45 / dt, -grip * share, grip * share)
			var cap := (crr + (brake_in * 0.62 if i > 0 else 0.0)) * share
			var f_long := -clampf(v_long * mk * 0.45 / dt, -cap, cap)
			f += hd * f_long + rh * f_lat
		else:
			var cap_h := 0.6 * share
			var fh := -pvh * mk * 0.45 / dt
			if fh.length() > cap_h:
				fh = fh.normalized() * cap_h
			f += fh
			scrape += pvh.length() * share * dt * 0.0006
		_gear_acc += f
		torque_world += rel.cross(f)
	var tb := basis.inverse() * torque_world
	return Vector3(tb.x / IXX, tb.y / IYY, tb.z / IZZ)


func reset_contacts() -> void:
	impact_wheel = 0.0
	impact_hull = 0.0
	scrape = 0.0
