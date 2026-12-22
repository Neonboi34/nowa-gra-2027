extends RefCounted

var active := false
var airborne := false
var landing_speed := 0.0
var angles := Vector2.ZERO
var rates := Vector2.ZERO
var vy := 0.0
var heave := 0.0
var heave_speed := 0.0
var support := 0.0
var slope := Vector2.ZERO
var _road_v := 0.0
var _landed := 0.0
var axle_grip := Vector2.ONE
var _last := Vector3.ZERO


func step(car: Vehicle, pose: Transform3D, speed: float, center: float, dt: float) -> float:
	landing_speed = 0.0
	var p := pose.origin
	var front := p - pose.basis.z * car.cg_to_front
	var rear := p + pose.basis.z * car.cg_to_rear
	var side := pose.basis.x * (0.5 * car.track)
	var ref := p.y if airborne else center
	var fl := _foot(front.x - side.x, front.z - side.z, ref)
	var fr := _foot(front.x + side.x, front.z + side.z, ref)
	var rl := _foot(rear.x - side.x, rear.z - side.z, ref)
	var rr := _foot(rear.x + side.x, rear.z + side.z, ref)
	var hf := (fl + fr) * 0.5
	var hr := (rl + rr) * 0.5
	var wb := car.cg_to_front + car.cg_to_rear
	var grade := (hf - hr) / wb
	var cross_grade := (fr + rr - fl - rl) / (2.0 * car.track)
	var gradient := pose.basis.x * cross_grade - pose.basis.z * grade
	slope = Vector2(gradient.x, gradient.z)
	var target := Vector2(atan(grade), atan(cross_grade))
	var floor_y := maxf(center, lerpf(hr, hf, car.cg_to_rear / wb))
	var travel := 0.5 + speed * dt * 2.0
	var reset := not active or p.distance_squared_to(_last) > travel * travel
	active = true
	var road_v := clampf((floor_y - support) / dt, -12.0, 12.0)
	support = floor_y
	_last = p
	if reset:
		angles = target
		rates = Vector2.ZERO
		heave = 0.0
		heave_speed = 0.0
		airborne = false
		road_v = 0.0
		vy = 0.0
		_road_v = 0.0

	var rise := sin(angles.x)
	var bank := sin(angles.y) * car.track * 0.5
	var front_y := maxf(fl + bank, fr - bank) - rise * car.cg_to_front
	var rear_y := maxf(rl + bank, rr - bank) + rise * car.cg_to_rear
	var contact_y := maxf(front_y, rear_y) - CarParts.SUSP_UP
	var next_y := p.y + (vy - 4.905 * dt) * dt
	var threshold := maxf(floor_y, contact_y)
	var separating := next_y > threshold + 0.004
	var launch := speed > 2.0 and floor_y <= center + 0.01 and (vy > 0.8 or road_v < -0.8)
	if not reset and (airborne or launch) and separating:
		if not airborne:
			rates = rates.limit_length(1.1)
		heave *= exp(-12.0 * dt)
		heave_speed = 0.0
		axle_grip = Vector2.ZERO
		airborne = true
		vy -= 9.81 * dt
		rates *= exp(-3.0 * dt)
		rates.x -= 0.55 * dt
		angles += rates * dt
		angles.x = clampf(angles.x, -0.75, 0.75)
		angles.y = clampf(angles.y, -0.65, 0.65)
		_last.y = next_y
		return next_y

	if airborne:
		landing_speed = maxf(0.0, road_v - vy) / sqrt(1.0 + slope.length_squared())
		var impact := minf(landing_speed, 10.0)
		if impact > 1.5:
			heave_speed = -minf((impact - 1.0) * 0.75, 3.2)
		rates += ((target - angles) * 8.0).limit_length(1.0) * (impact * 0.45)
		_road_v = vy
		vy = minf(road_v, 0.0)
	if airborne and landing_speed > 1.5:
		_landed = 0.8
	airborne = false
	heave_speed += clampf(_road_v - road_v, -5.0, 5.0)
	_road_v = road_v
	var damping := lerpf(22.0, 9.0, clampf(_landed / 0.7, 0.0, 1.0))
	_landed = maxf(0.0, _landed - dt)
	heave_speed -= (200.0 * car.quirk_soft * heave + damping * sqrt(car.quirk_soft) * heave_speed) * dt
	heave = clampf(heave + heave_speed * dt, -0.2, maxf(heave, 0.14))
	vy = minf(road_v, lerpf(vy, road_v, 1.0 - exp(-16.0 * dt)))
	rates += ((target - angles) * 340.0 - rates * 29.0) * dt
	rates = rates.limit_length(3.5)
	angles += rates * dt
	heave = maxf(heave, contact_y - floor_y)
	var front_gap := floor_y + heave - front_y
	var rear_gap := floor_y + heave - rear_y
	axle_grip = Vector2(1.0 - smoothstep(0.05, CarParts.SUSP_DOWN, front_gap),
			1.0 - smoothstep(0.05, CarParts.SUSP_DOWN, rear_gap))
	_last.y = floor_y
	return floor_y


func _foot(x: float, z: float, ref: float) -> float:
	var h := Terrain.height(x, z)
	if h <= ref + Vehicle.WALL_STEP or Terrain.slope(x, z, 0.2).length_squared() < Vehicle.WALL_SLOPE * Vehicle.WALL_SLOPE:
		return h
	return ref
