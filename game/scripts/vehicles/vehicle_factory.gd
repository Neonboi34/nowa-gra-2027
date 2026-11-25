class_name VehicleFactory
extends RefCounted


static func car(color: Color, variant: int = 0) -> Vehicle:
	var v := Vehicle.new()
	v.body_color = color
	v.variant = variant
	return v


static func city_bus(color: Color) -> Vehicle:
	var v := Vehicle.new()
	v.kind = "bus"
	v.body_color = color
	v.length = 12.0
	v.width = 2.55
	v.body_height = 3.0
	v.wheelbase = 6.0
	v.vehicle_mass = 11000.0
	v.engine_force = 46000.0
	v.reverse_force = 20000.0
	v.max_speed = 22.0
	v.brake_force = 110000.0
	v.cornering = 7.0
	v.steer_max = 0.6
	v.drag = 3.0
	return v
