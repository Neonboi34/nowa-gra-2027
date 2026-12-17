class_name InteriorState
extends RefCounted

const LAYER_DROP := 1000.0

static var active := false
static var floor_y := 0.0


static func reset() -> void:
	active = false
	floor_y = 0.0
