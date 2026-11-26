class_name VehicleFactory
extends RefCounted


static func prewarm() -> void:
	var ref := Vehicle.new()
	var cols: Array[Color] = []
	for c in TrafficManager.CAR_COLORS:
		for k in 3:
			cols.append((c as Color).darkened(float(k) * 0.05))
	for c in cols:
		for variant in 2:
			ProcTex.car(c, variant)
			VehicleBody.mesh("car", c, variant, ref.length, ref.roof_height, ref.wheel_radius * 0.85)
	var pc := police_car()
	ProcTex.car(pc.body_color, pc.variant)
	VehicleBody.mesh("car", pc.body_color, pc.variant, pc.length, pc.roof_height, pc.wheel_radius * 0.85)
	pc.free()
	ref.free()


static func car(color: Color, variant: int = 0) -> Vehicle:
	var v := Vehicle.new()
	v.body_color = color
	v.variant = variant
	return v


static func police_car() -> Vehicle:
	var v := Vehicle.new()
	v.body_color = Color(0.86, 0.88, 0.9)
	v.variant = 2
	v.police = true
	v.max_hp = 850.0
	v.peak_torque = 300.0
	v.tire_mu = 1.36
	v.brake_torque_force = 17000.0
	return v


static func city_bus(color: Color) -> Vehicle:
	var v := Vehicle.new()
	v.kind = "bus"
	v.body_color = color
	v.length = 12.0
	v.width = 2.55
	v.body_height = 3.0
	v.roof_height = 3.0
	v.track = 2.1
	v.cg_to_front = 3.2
	v.cg_to_rear = 2.8
	v.cg_height = 1.25
	v.vehicle_mass = 11000.0
	v.tire_mu = 1.05
	v.yaw_inertia_k = 1.0
	v.cornering_drag = 0.1
	v.brake_torque_force = 90000.0
	v.handbrake_force = 30000.0
	v.steer_max = 0.78
	v.steer_rate = 1.9
	v.steer_return = 3.5
	v.drag_coef = 3.0
	v.wheel_radius = 0.5
	v.final_drive = 5.5
	v.gears = PackedFloat32Array([4.5, 2.6, 1.6, 1.1])
	v.reverse_ratio = 4.5
	v.idle_rpm = 600.0
	v.peak_torque = 1150.0
	v.peak_rpm = 1500.0
	v.redline = 2600.0
	v.shift_time = 0.4
	v.max_hp = 2200.0
	return v
