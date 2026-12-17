class_name RailMeshes
extends RefCounted

const Builder = TrainMeshes.Builder
const GAUGE := TrainMeshes.GAUGE
const HEAD := TrainMeshes.RAIL_HEAD
const RAIL_X := TrainMeshes.WHEEL_X
const CONTACT := TrainMeshes.CONTACT_HEIGHT
const SLEEPER_SPACING := 0.63
const IRON := Color("#3c464a")
const RUST := Color("#784e39")
const STEEL := Color("#a6aeb0")
const GRAVEL := Color("#766f68")
const CONCRETE := Color("#a59e90")
const WHITE := Color("#f3eee1")
const RED := Color("#c23530")
const YELLOW := Color("#ffcb37")
const BLUE := Color("#1a4265")
const GLASS := Color("#5b7982")
const WOOD := Color("#a0673c")
const BARRIER_PIVOT := Vector3(3.9, 1.24, -4.1)
const SIGN_CENTER := Vector3(0, 3.08, -0.084)


static func _finish(b: Builder) -> ArrayMesh:
	return b.finish(PropMeshes.material(PropMeshes.BENCH))


static func _strip(b: Builder, a: Vector3, c: Vector3, ax: Vector3, cx: Vector3,
		bottom: float, top: float, base_width: float, top_width: float, color: Color) -> void:
	var low_a := a + Vector3.UP*bottom
	var low_c := c + Vector3.UP*bottom
	var high_a := a + Vector3.UP*top
	var high_c := c + Vector3.UP*top
	b.quad(high_a-ax*top_width, high_a+ax*top_width, high_c+cx*top_width, high_c-cx*top_width, color, Vector3.UP)
	for s: float in [-1.0, 1.0]:
		b.quad(low_a+ax*base_width*s, high_a+ax*top_width*s, high_c+cx*top_width*s,
			low_c+cx*base_width*s, color.darkened(0.18), ax*s)


static func _rails(b: Builder, path: PackedVector3Array, bed: bool) -> void:
	var right := PackedVector3Array()
	var next_tie := SLEEPER_SPACING*0.5
	for i in path.size():
		var before := path[maxi(i-1, 0)]
		var after := path[mini(i+1, path.size()-1)]
		var left_normal := (path[i]-before).cross(Vector3.UP).normalized()
		var right_normal := (after-path[i]).cross(Vector3.UP).normalized()
		var bisector := (left_normal+right_normal).normalized()
		var factor := maxf(bisector.dot(left_normal), bisector.dot(right_normal))
		right.append(bisector / maxf(factor, 0.65))
	for i in range(1, path.size()):
		var a := path[i-1]
		var c := path[i]
		var ax := right[i-1]
		var cx := right[i]
		if bed:
			_strip(b, a, c, ax, cx, -0.55, -0.29, 2.13, 1.58, GRAVEL)
			var length := a.distance_to(c)
			var along := a.direction_to(c)
			var across := along.cross(Vector3.UP).normalized()
			var frame := Basis(across, across.cross(along), -along)
			while next_tie < length:
				b.box(a+along*next_tie-Vector3.UP*0.235, Vector3(2.68, 0.15, 0.255), CONCRETE, frame)
				next_tie += SLEEPER_SPACING
			next_tie -= length
		for s: float in [-1.0, 1.0]:
			var p := a+ax*RAIL_X*s
			var q := c+cx*RAIL_X*s
			_strip(b, p, q, ax, cx, -0.16, -0.055, 0.078, 0.023, RUST)
			_strip(b, p, q, ax, cx, -0.055, 0, HEAD*0.5, HEAD*0.5, STEEL)


static func track_segment(points: PackedVector3Array) -> ArrayMesh:
	var b := Builder.new()
	var path := PackedVector3Array()
	for p in points:
		if path.is_empty() or (p-path[-1]).cross(Vector3.UP).length_squared() > 0.000001:
			path.append(p)
	_rails(b, path, true)
	return _finish(b)


static func track_curve(curve: Curve3D) -> ArrayMesh:
	return track_segment(curve.tessellate_even_length(6, 1.5))


static func turnout(right_hand: bool = true) -> ArrayMesh:
	var b := Builder.new()
	var side := 1.0 if right_hand else -1.0
	var branch := PackedVector3Array()
	var length := 24.0
	for i in 41:
		var t := i/40.0
		var point := Vector3(side*4.4*t*t, 0, -length*t)
		branch.append(point)
		var center := Vector3(point.x*0.5, 0, point.z)
		var reach := absf(center.x)
		if i > 0:
			var last := branch[i-1]
			var prev := Vector3(last.x*0.5, 0, last.z)
			var dx := Vector3.RIGHT*(1.0+absf(prev.x)/1.58)
			var dx_end := Vector3.RIGHT*(1.0+reach/1.58)
			_strip(b, prev, center, dx, dx_end, -0.55, -0.29, 2.13, 1.58, GRAVEL)
			b.box((prev+center)*0.5-Vector3.UP*0.235, Vector3(2.72+reach*2.0, 0.15, 0.25), CONCRETE)
	_rails(b, PackedVector3Array([Vector3.ZERO, Vector3.FORWARD*length]), false)
	_rails(b, branch, false)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(s*(RAIL_X-0.18), -0.075, -length*0.575), Vector3(0.065, 0.15, 3.8), IRON)
	b.box(Vector3(-side*1.83, -0.15, -3.4), Vector3(0.65, 0.43, 1.32), IRON)
	b.box(Vector3(-side*1.83, 0.08, -3.4), Vector3(0.53, 0.055, 0.84), YELLOW)
	return _finish(b)


static func buffer_stop() -> ArrayMesh:
	var b := Builder.new()
	for s: float in [-1.0, 1.0]:
		var p := Vector3(RAIL_X*s, 0, 0)
		b.box(p+Vector3(0, 0.07, 0.54), Vector3(0.18, 0.14, 2.18), RUST)
		b.beam(p, p+Vector3.UP*1.08, 0.17, IRON)
		b.beam(p+Vector3.BACK*1.56, p+Vector3.UP*1.02, 0.17, IRON)
		b.box(Vector3(0.99*s, 0.86, -0.21), Vector3(0.49, 0.35, 0.23), IRON)
	b.box(Vector3(0, 0.91, 0), Vector3(3.1, 0.45, 0.25), RED)
	for i in 3:
		b.box(Vector3((i-1)*1.02, 0.91, -0.135), Vector3(0.47, 0.44, 0.024), WHITE)
	return _finish(b)


static func platform(length: float = 32.0, width: float = 4.8, ramp_length: float = 7.5) -> ArrayMesh:
	var b := Builder.new()
	var y := TrainMeshes.FLOOR
	var half := length*0.5
	b.box(Vector3(width*0.5, y*0.5-0.24, 0), Vector3(width, y+0.32, length), CONCRETE.darkened(0.27))
	b.box(Vector3(width*0.5, y-0.04, 0), Vector3(width, 0.08, length), CONCRETE)
	b.box(Vector3(0.19, y-0.055, 0), Vector3(0.42, 0.14, length), WHITE)
	b.box(Vector3(0.83, y+0.009, 0), Vector3(0.15, 0.018, length), YELLOW)
	var slabs := maxi(1, roundi(length/1.5))
	for i in range(1, slabs):
		b.box(Vector3(0.19, y+0.017, length*i/slabs-half), Vector3(0.42, 0.005, 0.026), GRAVEL)
	if ramp_length > 0.0:
		var a := Vector3(0, y, half)
		var c := Vector3(0, 0, half+ramp_length)
		var dx := Vector3.RIGHT*width
		b.quad(a, c, c+dx, a+dx, CONCRETE, Vector3.UP)
		b.tri(a, c, Vector3.BACK*half, GRAVEL, Vector3.LEFT)
		b.tri(a+dx, c+dx, Vector3.BACK*half+dx, GRAVEL, Vector3.RIGHT)
		for x: float in [0.19, 0.83]:
			var off := Vector3(x, 0, 0)
			b.beam(a+off, c+off, 0.42 if x < 0.5 else 0.15, WHITE if x < 0.5 else YELLOW, 0.028)
	return _finish(b)


static func rear_ramp(width: float, length: float, foot: float) -> ArrayMesh:
	var b := Builder.new()
	var y := TrainMeshes.FLOOR
	var a := Vector3(-width*0.5, y, 0)
	var c := Vector3(-width*0.5, -foot, length)
	var dx := Vector3.RIGHT*width
	b.quad(a, c, c+dx, a+dx, CONCRETE, Vector3.UP)
	b.tri(a, c, Vector3(-width*0.5, -foot, 0), GRAVEL, Vector3.LEFT)
	b.tri(a+dx, c+dx, Vector3(width*0.5, -foot, 0), GRAVEL, Vector3.RIGHT)
	for x: float in [-width*0.5+0.1, width*0.5-0.1]:
		b.beam(a+Vector3(x+width*0.5, 0.04, 0), c+Vector3(x+width*0.5, 0.04, 0), 0.12, YELLOW, 0.03)
	return _finish(b)


static func station_shelter() -> ArrayMesh:
	var b := Builder.new()
	for x: float in [-3.1, 0.0, 3.1]:
		b.box(Vector3(x, 1.9, 1.06), Vector3(0.12, 3.8, 0.14), BLUE)
		b.beam(Vector3(x, 2.78, 1.06), Vector3(x, 3.94, -0.87), 0.095, STEEL)
		b.beam(Vector3(x, 3.72, 1.23), Vector3(x, 4.01, -1.46), 0.115, BLUE)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(1.55*s, 1.85, 1.08), Vector3(2.99, 2.95, 0.045), GLASS)
		b.box(Vector3(3.1*s, 1.91, 0.03), Vector3(0.12, 3.82, 0.12), BLUE)
		b.box(Vector3(3.1*s, 1.85, 0.55), Vector3(0.045, 2.95, 0.92), GLASS)
		for z: float in [0.02, 0.57]:
			b.box(Vector3(s*1.61, 0.34, z), Vector3(0.14, 0.68, 0.12), IRON)
		b.box(Vector3(s*1.61, 0.66, 0.31), Vector3(0.14, 0.11, 0.85), IRON)
		b.box(Vector3(s*1.61, 1.01, 0.63), Vector3(0.11, 0.92, 0.1), IRON)
	for i in 4:
		b.box(Vector3(0, 0.735, -0.04+i*0.18), Vector3(4.66, 0.09, 0.15), WOOD)
		if i < 3:
			b.box(Vector3(0, 1.015+i*0.184, 0.56), Vector3(4.66, 0.145, 0.09), WOOD)
	b.box(Vector3(0, 1.91, 1.038), Vector3(6.23, 0.095, 0.024), WHITE)
	b.box(Vector3(0, 3.96, -0.12), Vector3(6.83, 0.15, 3.06), STEEL, Basis(Vector3.RIGHT, 0.107))
	b.box(Vector3(0, 4.08, -1.63), Vector3(6.88, 0.29, 0.13), BLUE)
	return _finish(b)


static func station_sign() -> ArrayMesh:
	var b := Builder.new()
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(2.11*s, 1.51, 0.14), Vector3(0.1, 3.02, 0.12), IRON)
	b.box(Vector3(0, SIGN_CENTER.y, 0), Vector3(5.5, 1.11, 0.12), WHITE)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(0, SIGN_CENTER.y, 0.069*s), Vector3(5.38, 0.99, 0.022), BLUE)
	return _finish(b)


static func station_building() -> ArrayMesh:
	var b := Builder.new()
	var brick := Color("#a3573e")
	var tile := Color("#6a3933")
	b.box(Vector3(0, 2.42, 0), Vector3(13.6, 4.84, 6.8), brick)
	b.box(Vector3(0, 0.32, 0), Vector3(13.82, 0.64, 6.98), GRAVEL)
	b.box(Vector3(0, 4.68, 0), Vector3(13.97, 0.27, 7.22), Color("#e6cca2"))
	for s: float in [-1.0, 1.0]:
		var end := Vector3(s*6.8, 4.84, 0)
		b.tri(end+Vector3.FORWARD*3.4, end+Vector3.UP*2.12, end+Vector3.BACK*3.4, brick, Vector3.RIGHT*s)
		b.box(end+Vector3(0.035*s, 0.74, 0), Vector3(0.1, 0.92, 0.81), IRON)
		for i in 5:
			b.box(end+Vector3(0.11*s, 0.41+i*0.16, 0), Vector3(0.1, 0.065, 0.81), STEEL)
		b.box(Vector3(0, 5.72, 1.99*s), Vector3(14.86, 0.24, 4.72), tile, Basis(Vector3.RIGHT, s*0.556))
		for x: float in [-6.51, -3.98, 3.98, 6.51]:
			b.box(Vector3(x, 2.59, 3.47*s), Vector3(0.49, 3.96, 0.21), brick.darkened(0.11))
			for j in 10:
				b.box(Vector3(x, 0.83+j*0.39, 3.59*s), Vector3(0.54, 0.15, 0.09), brick.lightened(0.25))
		for i in range(-2, 3):
			var x := i*2.65
			var bottom := 0.0 if i == 0 else 1.21
			var h := 3.68-bottom
			b.box(Vector3(x, bottom+h*0.5, 3.52*s), Vector3(1.82, h, 0.23), WHITE)
			b.box(Vector3(x, bottom+h*0.5, 3.65*s), Vector3(1.57, h-0.2, 0.08), GLASS)
			b.box(Vector3(x, bottom+h*0.5, 3.71*s), Vector3(0.079, h, 0.07), WHITE)
			b.box(Vector3(x, 2.99, 3.71*s), Vector3(1.6, 0.086, 0.07), WHITE)
			b.box(Vector3(x, 3.79, 3.56*s), Vector3(2.09, 0.22, 0.29), brick.lightened(0.35))
			if i != 0:
				b.box(Vector3(x, 1.15, 3.58*s), Vector3(2.03, 0.18, 0.36), CONCRETE)
		b.beam(Vector3(2.16*s, 3.16, -3.55), Vector3(2.16*s, 4.02, -5.42), 0.13, IRON)
		for i in 14:
			var z := (i-6.5)*0.46
			var p := Vector3(s*6.805, 4.29, z)
			b.box(p, Vector3(0.08, 0.21, 0.42), brick.lightened(0.16 if i%3 == 0 else 0.05))
			b.box(p+Vector3(0, -0.23, 0.23), Vector3(0.06, 0.21, 0.42), brick.darkened(0.11))
	b.box(Vector3(0, 4.11, -4.61), Vector3(5.36, 0.17, 2.62), BLUE)
	var dial := Vector3(0, 4.73, -5.92)
	b.cylinder(dial+Vector3.BACK*0.22, dial, 0.71, BLUE, 24)
	b.cylinder(dial, dial+Vector3.FORWARD*0.04, 0.63, WHITE, 24)
	dial.z -= 0.065
	for i in 12:
		var axes := Basis(Vector3.BACK, TAU*i/12.0)
		b.box(dial+axes.y*0.535, Vector3(0.04, 0.108, 0.035), IRON, axes)
	b.beam(dial, dial+Vector3(-0.27, 0.16, 0), 0.061, IRON)
	b.beam(dial, dial+Vector3(0.4, 0.23, 0), 0.049, IRON)
	b.box(Vector3(0, 6.99, 0), Vector3(14.94, 0.22, 0.28), tile.lightened(0.15))
	b.box(Vector3(4.48, 6.75, 0.82), Vector3(0.85, 2.24, 0.81), brick)
	b.box(Vector3(4.48, 7.86, 0.82), Vector3(1.02, 0.2, 1.02), GRAVEL)
	return _finish(b)


static func level_crossing() -> ArrayMesh:
	var b := Builder.new()
	b.box(Vector3(0, -0.095, 0), Vector3(GAUGE-0.16, 0.18, 12.0), IRON)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(2.84*s, -0.095, 0), Vector3(3.99, 0.18, 12.0), GRAVEL)
		var pivot := BARRIER_PIVOT*Vector3(s, 1, s)
		b.box(Vector3(pivot.x, 0.62, pivot.z), Vector3(0.61, 1.24, 0.61), RED)
		b.cylinder(pivot-Vector3.RIGHT*0.39, pivot+Vector3.RIGHT*0.39, 0.24, IRON)
		var post := Vector3(3.17*s, 0, -4.74*s)
		b.cylinder(post, post+Vector3.UP*4.68, 0.096, STEEL, 8)
		b.box(post+Vector3.UP*3.13, Vector3(0.21, 0.75, 1.64), IRON)
		for t: float in [-1.0, 1.0]:
			var p := post+Vector3(0, 4.25, 0)
			var axes := Basis(Vector3.RIGHT, t*0.5)
			b.box(p, Vector3(0.12, 0.23, 2.3), WHITE, axes)
			for tip: float in [-1.0, 1.0]:
				b.box(p+axes.z*tip*0.86, Vector3(0.135, 0.24, 0.45), RED, axes)
			var light := post+Vector3(0.09*s, 3.13, t*0.4)
			b.cylinder(light, light+Vector3.RIGHT*s*0.12, 0.32, Color("#202225"))
			b.cylinder(light+Vector3.RIGHT*s*0.12, light+Vector3.RIGHT*s*0.15, 0.231, RED.darkened(0.42))
	return _finish(b)


static func barrier_arm(length: float = 4.38) -> ArrayMesh:
	var b := Builder.new()
	b.box(Vector3(0, 0, length*0.5), Vector3(0.15, 0.22, length), WHITE)
	for i in 5:
		b.box(Vector3(0, 0, (i+0.5)*length/5.0), Vector3(0.16, 0.23, length*0.1), RED)
	b.box(Vector3(0, 0, -0.42), Vector3(0.23, 0.34, 0.84), IRON)
	return _finish(b)


static func crossing_light(index: int = 0) -> ArrayMesh:
	var b := Builder.new()
	for s: float in [-1.0, 1.0]:
		var p := Vector3(3.415*s, 3.13, (-4.74 + (0.4 if index == 0 else -0.4))*s)
		b.cylinder(p, p+Vector3.RIGHT*s*0.032, 0.226, RED)
	var mesh := ArrayMesh.new()
	b.add_lights(mesh, Color("#ff2013"))
	return mesh


static func railway_signal(lamps: int = 3) -> ArrayMesh:
	var b := Builder.new()
	var count := clampi(lamps, 2, 3)
	b.box(Vector3(0, 0.34, 0), Vector3(0.59, 0.68, 0.55), CONCRETE)
	for i in 7:
		b.cylinder(Vector3.UP*(0.66+i*0.54), Vector3.UP*(1.2+i*0.54), 0.116, WHITE if i%2 == 0 else RED, 8)
	b.box(Vector3(0, 4.38+0.34*(count-1), 0), Vector3(0.86, count*0.68+0.3, 0.34), IRON)
	for i in count:
		var y := 4.38+i*0.68
		b.cylinder(Vector3(0, y, -0.17), Vector3(0, y, -0.24), 0.282, Color("#171a1b"))
		b.box(Vector3(0, y+0.28, -0.41), Vector3(0.63, 0.06, 0.52), IRON, Basis(Vector3.RIGHT, -0.175))
	return _finish(b)


static func signal_lamp(index: int, color: Color) -> ArrayMesh:
	var b := Builder.new()
	var center := Vector3(0, 4.38+index*0.68, -0.245)
	b.cylinder(center, center+Vector3.FORWARD*0.033, 0.218, color, 16)
	var mesh := ArrayMesh.new()
	b.add_lights(mesh, color)
	return mesh


static func catenary_mast(side: int = 1) -> ArrayMesh:
	var b := Builder.new()
	var x := 3.36*signi(side)
	b.box(Vector3(x, 0, 0), Vector3(0.67, 1.15, 0.67), CONCRETE)
	b.box(Vector3(x, 4, 0), Vector3(0.14, 8.1, 0.34), IRON)
	for s: float in [-1.0, 1.0]:
		b.box(Vector3(x, 4, s*0.17), Vector3(0.36, 8.1, 0.065), STEEL)
	var top := Vector3(0, CONTACT+1.24, 0)
	var base := Vector3(x, CONTACT-0.7, 0)
	b.beam(base, top, 0.115, STEEL)
	b.beam(Vector3(x, 7.83, 0), top, 0.074, IRON)
	b.beam(base.lerp(top, 0.52), Vector3.UP*CONTACT, 0.054, IRON)
	for i in 6:
		var p := base.lerp(top, 0.16+i*0.029)
		b.cylinder(p, p+base.direction_to(top)*0.064, 0.157, RUST, 8)
	return _finish(b)


static func catenary_wire(start: Vector3 = Vector3.ZERO, end: Vector3 = Vector3(0, 0, -32)) -> ArrayMesh:
	var b := Builder.new()
	var a := start+Vector3.UP*(CONTACT+0.019)
	var c := end+Vector3.UP*(CONTACT+0.019)
	var spans := maxi(2, ceili(a.distance_to(c)/4.0))
	b.beam(a, c, 0.038, IRON)
	var prev := a+Vector3.UP*1.24
	for i in range(1, spans+1):
		var t := float(i)/spans
		var point := a.lerp(c, t)
		var wire := point+Vector3.UP*(1.24-2.8*t*(1.0-t))
		b.beam(prev, wire, 0.033, IRON)
		if i < spans:
			b.beam(point, wire, 0.022, IRON)
		prev = wire
	return _finish(b)
