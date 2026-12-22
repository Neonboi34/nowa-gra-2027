extends SceneTree

var failures := 0


func _check(condition: bool, label: String) -> void:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures += 1


func _initialize() -> void:
	_test_egg()
	_test_egg_topdown()
	_test_gate_math()
	_test_latch()
	_test_steep()
	_test_pitch()
	_test_migration()
	print("PASS cam input" if failures == 0 else "FAIL cam input (%d)" % failures)
	quit(0 if failures == 0 else 1)


func _rig(yaw_deg: float, pitch_deg: float) -> Dictionary:
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0))
	var chest := Vector3(0.0, 0.9, 0.0)
	var yaw := deg_to_rad(yaw_deg)
	return {
		"cam": chest + b.z * 40.0,
		"right": b.x,
		"up": b.y,
		"fwd": -b.z,
		"fh": Vector3(-sin(yaw), 0.0, -cos(yaw)),
		"chest": chest,
		"steep": EggMath.steepness(pitch_deg),
	}


func _w(rig: Dictionary, wp: Vector3) -> float:
	return EggMath.cut_weight(wp, rig["cam"], rig["right"], rig["up"], rig["fwd"], rig["fh"], rig["chest"], 0.0, 5.0, rig["steep"])


func _test_egg() -> void:
	for yaw in [45.0, 135.0, -135.0, -45.0, 0.0, 90.0]:
		var rig := _rig(yaw, -38.0)
		var fh: Vector3 = rig["fh"]
		var fwd: Vector3 = rig["fwd"]
		var chest: Vector3 = rig["chest"]
		var tag := "yaw %.0f" % yaw
		_check(_w(rig, chest - fwd * 6.0) > 0.95, "point on the sight line in front is cut (%s)" % tag)
		_check(_w(rig, Vector3(0.0, 2.5, 0.0) - fh * 0.8) > 0.9, "wall face on the camera side is cut (%s)" % tag)
		_check(_w(rig, Vector3(0.0, 2.5, 0.0) + fh * 0.8) == 0.0, "wall face behind the player stays solid (%s)" % tag)
		_check(_w(rig, Vector3(0.0, 6.0, 0.0) + fh * 0.5) == 0.0, "high wall behind the touching player stays solid (%s)" % tag)
		_check(_w(rig, chest - fwd * 6.0 + (rig["right"] as Vector3) * 12.0) == 0.0, "point far to the side is not cut (%s)" % tag)
		_check(_w(rig, Vector3(0.0, 0.5, 0.0) - fh * 2.0) == 0.0, "low point in front is not cut (%s)" % tag)
		var edge := _w(rig, chest - fwd * 6.0 + (rig["right"] as Vector3) * 5.5)
		_check(edge > 0.0 and edge < 0.95, "rim is soft (%s, %.2f)" % [tag, edge])


func _test_egg_topdown() -> void:
	for pitch in [-90.0, -75.0]:
		var rig := _rig(45.0, pitch)
		var chest: Vector3 = rig["chest"]
		var tag := "pitch %.0f" % pitch
		_check(float(rig["steep"]) > 0.6, "steepness high (%s)" % tag)
		_check(_w(rig, chest + Vector3(0.0, 6.0, 0.0)) > 0.95, "roof above the player is cut (%s)" % tag)
		_check(_w(rig, chest + Vector3(8.0, 6.0, 0.0)) == 0.0, "roof far from the player stays (%s)" % tag)
		_check(_w(rig, chest + Vector3(0.0, 1.0, 0.0)) == 0.0, "low point above the player stays (%s)" % tag)
	_check(EggMath.steepness(-38.0) == 0.0 and EggMath.steepness(-90.0) == 1.0, "steepness range")


func _test_gate_math() -> void:
	var rig := _rig(45.0, -38.0)
	var cam: Vector3 = rig["cam"]
	var fh: Vector3 = rig["fh"]
	var right: Vector3 = rig["right"]
	var head := Vector3(0.0, 1.65, 0.0)
	var feet := Vector3(0.0, 0.55, 0.0)
	var pts: Array[Vector3] = [head, Vector3(0.0, 1.0, 0.0), feet]
	var beside := PackedFloat32Array([right.x * 6.0, right.z * 6.0, 4.0, 2.5, 2.2])
	_check(EggMath.blocked_points(pts, cam, beside).count(1) == 0, "crown beside the player blocks nothing")
	var between := PackedFloat32Array([-fh.x * 8.0, -fh.z * 8.0, 7.0, 3.0, 3.0])
	_check(EggMath.blocked_points(pts, cam, between).count(1) == 3, "crown between camera and player blocks all points")
	var behind := PackedFloat32Array([fh.x * 6.0, fh.z * 6.0, 4.0, 3.0, 3.0])
	_check(EggMath.blocked_points(pts, cam, behind).count(1) == 0, "crown behind the player blocks nothing")
	_check(EggMath.blocked_points(pts, cam, PackedFloat32Array()).count(1) == 0, "no crowns block nothing")
	var rig2 := _rig(45.0, -38.0)
	var worst := 0.0
	for h in [2.0, 6.0, 15.0, 40.0]:
		for off in [0.5, 2.0, 6.0]:
			for sx in [-6.0, 0.0, 6.0]:
				worst = maxf(worst, _w(rig2, Vector3(0.0, h, 0.0) + fh * off + right * sx))
	_check(worst == 0.0, "building behind the player is never cut at any height (%.2f)" % worst)
	_check(EggMath.radius_for(1.0, 0.0) >= 2.0 and EggMath.radius_for(1.0, 0.0) <= 3.0, "on-foot radius near 2.5 m")
	_check(EggMath.radius_for(0.45, 0.0) >= 1.5 and EggMath.radius_for(2.6, 0.0) <= 3.2, "radius range across zoom")
	_check(EggMath.radius_for(1.0, 2.2) > EggMath.radius_for(1.0, 0.0), "vehicle radius follows its size")
	var k := 0.0
	var steps := 0
	while k < 1.0 and steps < 100:
		k = EggMath.step_strength(k, true, 0.0, 0.016)
		steps += 1
	_check(steps >= 6 and steps <= 9, "fade in takes about 0.12 s (%d frames)" % steps)
	var held := EggMath.step_strength(1.0, false, 0.1, 0.016)
	_check(held == 1.0, "hold keeps the egg open")
	var out := 1.0
	steps = 0
	while out > 0.0 and steps < 200:
		out = EggMath.step_strength(out, false, 0.0, 0.016)
		steps += 1
	_check(steps >= 17 and steps <= 21, "fade out takes about 0.3 s (%d frames)" % steps)


func _test_latch() -> void:
	var l := InputLatch.new()
	var fwd := Vector2(0.0, -1.0)
	var d0 := l.map(fwd, 0.0, 1000)
	_check(d0.is_equal_approx(fwd), "latch maps with the current yaw")
	var d1 := l.map(fwd, PI * 0.5, 1016)
	_check(d1.is_equal_approx(fwd), "held forward keeps its world direction across a yaw change")
	var d2 := l.map(fwd, PI, 1032)
	_check(d2.is_equal_approx(fwd), "still latched after more rotation")
	l.map(Vector2.ZERO, PI, 1048)
	var d3 := l.map(fwd, PI, 1064)
	_check(d3.is_equal_approx(fwd.rotated(-PI)), "re-maps after release")
	var l2 := InputLatch.new()
	l2.map(fwd, 0.0, 1000)
	var d4 := l2.map(Vector2(1.0, -1.0).normalized(), PI * 0.5, 1016)
	_check(d4.is_equal_approx(Vector2(1.0, -1.0).normalized().rotated(-PI * 0.5)), "re-maps when the direction changes")
	var pad := InputLatch.new()
	pad.map(fwd * 0.3, 0.0, 1000)
	_check(pad.map(fwd, PI / 2, 1016).is_equal_approx(fwd), "stick pressure alone never redirects movement")
	for i in 3:
		pad.map(fwd.rotated(0.09 * i), 0.5, 1032 + i * 16)
	var steering := fwd.rotated(0.36)
	var mapped := pad.map(steering, 0.5, 1100)
	var correction := steering.angle_to(mapped)
	_check(correction < 0.0 and correction >= -0.28, "gradual steering updates the reference without snapping")
	var l3 := InputLatch.new()
	l3.map(fwd, 0.0, 1000)
	var d5 := l3.map(fwd, PI * 0.5, 2000)
	_check(d5.is_equal_approx(fwd.rotated(-PI * 0.5)), "stale latch re-maps")


func _test_steep() -> void:
	_check(TopDownCamera.occlusion_deg(4.0, 3.0) == 0.0, "low houses never steepen the view")
	var tall := TopDownCamera.occlusion_deg(40.0, 6.0)
	var far := TopDownCamera.occlusion_deg(40.0, 30.0)
	_check(tall > 75.0 and far < tall and far > 40.0, "tall near blocks need a steeper view (%.0f, %.0f)" % [tall, far])
	_check(TopDownCamera.steep_for(0.0, -38.0) == 0.0 and TopDownCamera.steep_for(20.0, -38.0) == 0.0, "open ground keeps the iso pitch")
	var s := TopDownCamera.steep_for(80.0, -38.0)
	_check(is_equal_approx(TopDownCamera.pitch_for(s, -38.0), -TopDownCamera.STEEP_MAX_PITCH), "steepening is capped below straight down (%.2f)" % s)
	var r := TopDownCamera.steep_goal_step(0.2, 0.6, 0.0, 0.15)
	_check(r.x == 0.6 and r.y == 0.0, "goal rises at once")
	r = TopDownCamera.steep_goal_step(0.6, 0.2, 0.0, 0.15)
	_check(r.x == 0.6 and r.y > 0.0, "goal holds when the block clears")
	r = TopDownCamera.steep_goal_step(0.6, 0.2, TopDownCamera.STEEP_HOLD, 0.15)
	_check(r.x == 0.2, "goal falls after the hold")
	r = TopDownCamera.steep_goal_step(0.6, 0.58, 1.0, 0.15)
	_check(r.x == 0.6 and r.y == 0.0, "small jitter is ignored and resets the hold")
	_check(not Settings.iso_auto_rotate and Settings.iso_auto_tilt, "defaults: no auto rotate, steeper view on")


func _test_migration() -> void:
	var had := FileAccess.file_exists(Settings.PATH)
	var backup := FileAccess.get_file_as_bytes(Settings.PATH) if had else PackedByteArray()
	var old_rot := Settings.iso_auto_rotate
	var old_auto := Settings.iso_auto_tilt
	var cf := ConfigFile.new()
	cf.set_value("video", "iso_auto_rotate", true)
	cf.set_value("video", "iso_auto_tilt", false)
	cf.save(Settings.PATH)
	Settings.load_all()
	_check(not Settings.iso_auto_rotate and Settings.iso_auto_tilt, "old saves lose auto rotate and gain the steeper view")
	Settings.iso_auto_rotate = true
	Settings.iso_auto_tilt = false
	Settings.save_all()
	Settings.load_all()
	_check(Settings.iso_auto_rotate and not Settings.iso_auto_tilt, "migration runs once")
	Settings.iso_auto_rotate = old_rot
	Settings.iso_auto_tilt = old_auto
	if had:
		var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))


func _test_pitch() -> void:
	_check(is_equal_approx(TopDownCamera.pitch_for(0.0, -38.0), -38.0), "tilt 0 is the iso pitch")
	_check(is_equal_approx(TopDownCamera.pitch_for(1.0, -38.0), -90.0), "tilt 1 is top-down")
	_check(is_equal_approx(TopDownCamera.pitch_for(3.0, -38.0), -90.0) and is_equal_approx(TopDownCamera.pitch_for(-3.0, -38.0), -38.0), "pitch is clamped")
	var path := ProjectSettings.globalize_path(Settings.PATH)
	var backup := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(Settings.PATH) else PackedByteArray()
	var had := FileAccess.file_exists(Settings.PATH)
	var old_tilt := Settings.iso_tilt
	var old_auto := Settings.iso_auto_tilt
	var cam := TopDownCamera.new()
	cam.adjust_tilt(5.0)
	_check(Settings.iso_tilt == 1.0, "tilt clamps at 1")
	cam.adjust_tilt(-5.0)
	_check(Settings.iso_tilt == 0.0, "tilt clamps at 0")
	cam.adjust_tilt(0.35)
	Settings.iso_auto_tilt = true
	Settings.save_all()
	Settings.iso_tilt = 0.0
	Settings.iso_auto_tilt = false
	Settings.load_all()
	_check(is_equal_approx(Settings.iso_tilt, 0.35) and Settings.iso_auto_tilt, "tilt and auto tilt persist")
	cam.free()
	Settings.iso_tilt = old_tilt
	Settings.iso_auto_tilt = old_auto
	if had:
		var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(path)
