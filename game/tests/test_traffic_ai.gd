extends SceneTree

const Policy := preload("res://scripts/traffic/traffic_policy.gd")

var failed := 0


func _init() -> void:
	var distribution := 0
	var deterministic := true
	for seed_value in range(1, 200):
		var profile := Policy.personality(seed_value * 7919)
		deterministic = deterministic and profile == Policy.personality(seed_value * 7919)
		distribution |= 1 << profile
	_check("seeded personalities repeat and cover all types", deterministic and distribution == 7)
	_check("following holds a stopped queue", Policy.following_speed(2.2, 0.0, 4.0, 0.8) == 0.0)
	_check("following falls with shorter gap and slower lead",
		Policy.following_speed(5.0, 3.0, 4.0, 0.8) < Policy.following_speed(10.0, 3.0, 4.0, 0.8)
		and Policy.following_speed(5.0, 3.0, 4.0, 0.8) < Policy.following_speed(5.0, 8.0, 4.0, 0.8))
	_check("following speed matches lead at target headway",
		is_equal_approx(Policy.following_speed(10.2, 10.0, 4.0, 0.8), 10.0))
	_check("yield to approaching siren behind",
		Policy.yield_to_siren(Vector2(-12.0, 1.0), Vector2.RIGHT, Vector2.RIGHT, 5.0)
		and not Policy.yield_to_siren(Vector2(12.0, 1.0), Vector2.RIGHT, Vector2.RIGHT, 5.0)
		and not Policy.yield_to_siren(Vector2(-12.0, 1.0), Vector2.RIGHT, Vector2.LEFT, 5.0))
	_check("recent nearby gunfire or explosion triggers flight",
		Policy.flee_duration(Vector2.ZERO, Vector2(8.0, 0.0), 10.0, 0.5, CharEvents.Kind.GUNSHOT) > 0.0
		and Policy.flee_duration(Vector2.ZERO, Vector2(8.0, 0.0), 10.0, 0.5, CharEvents.Kind.EXPLOSION) > 0.0
		and Policy.flee_duration(Vector2.ZERO, Vector2(8.0, 0.0), 5.0, 0.5, CharEvents.Kind.GUNSHOT) == 0.0
		and Policy.flee_duration(Vector2.ZERO, Vector2(8.0, 0.0), 10.0, 2.0, CharEvents.Kind.GUNSHOT) == 0.0
		and Policy.flee_duration(Vector2.ZERO, Vector2(8.0, 0.0), 10.0, 0.5, CharEvents.Kind.HORN) == 0.0)
	_test_zebra()
	quit(1 if failed > 0 else 0)


func _test_zebra() -> void:
	var manager := TrafficManager.new()
	manager.net.edges.append({})
	var walks := PedNetwork.new()
	walks.e_zebra.append(1)
	walks.e_road.append(0)
	walks.e_pts.append(PackedVector2Array([Vector2(4.0, -3.0), Vector2(4.0, 3.0)]))
	manager.register_zebras(walks)
	var driver := TrafficDriver.new()
	driver.manager = manager
	driver.lane_marks.append([0.0, 0])
	_check("road lane intersects a mapped zebra",
		driver._crosses_zebra(Vector2(2.0, 1.0), Vector2(6.0, 1.0), 4.0)
		and not driver._crosses_zebra(Vector2(2.0, 4.0), Vector2(6.0, 4.0), 4.0))
	driver.free()
	manager.free()


func _check(label: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failed += 1
