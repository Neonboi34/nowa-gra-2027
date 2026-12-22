extends BoneAttachment3D

const CANVAS := Color("526941")
const TRIM := Color("303f29")
var pouch := Node3D.new()
var hinge := Node3D.new()
# Same roughness marker as char_entry.gdshader, used by the outline pass.
const OUTLINE := 0.4314
var flap_cloth := ShaderMaterial.new()
var cloth := ShaderMaterial.new()
var pressure := 0.0
var ribbon := ImmediateMesh.new()
var webbing := StandardMaterial3D.new()
var unit := 1.0
var phase := 0.0
var sway := Vector3.ZERO
var swing_velocity := Vector3.ZERO
var previous := Vector3.ZERO
var progress := 0.0


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = OUTLINE
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part


# Cross sections in metres, from the rolled base up to the lip and back inside.
const PROFILE := [
	Vector3(0.001,-0.121,0.001), Vector3(0.123,-0.117,0.047),
	Vector3(0.159,-0.101,0.067), Vector3(0.176,-0.067,0.081),
	Vector3(0.181,0.002,0.084), Vector3(0.173,0.081,0.070),
	Vector3(0.174,0.103,0.073), Vector3(0.172,0.114,0.070),
	Vector3(0.157,0.114,0.057), Vector3(0.149,0.065,0.050),
	Vector3(0.001,-0.080,0.001)
]
const BRASS := Color("dba654")
const FLAP := Color("788c54")


func _finish(parent: Node3D, surface: SurfaceTool) -> void:
	var mat := cloth if parent == pouch else flap_cloth
	mat.shader = preload("res://shaders/bag_canvas.gdshader")
	mat.set_shader_parameter("flap",parent == hinge)
	surface.set_material(mat)
	surface.index()
	surface.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = surface.commit()
	parent.add_child(part)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	st.set_color(tint)
	for point in [a,b,c,a,c,d]:
		st.add_vertex(point)


func _ring(profile: Vector3, i: int) -> Vector3:
	var t := TAU * (i % 32) / 32.0
	var x := signf(cos(t)) * pow(absf(cos(t)), 0.57)
	var z := signf(sin(t)) * pow(absf(sin(t)), 0.57)
	var sag := (1.0 - x*x) * smoothstep(-0.09,0.10,profile.y)
	var fold := 0.006 * sin(11*x + 19*profile.y) * sin(5*x - 8*profile.y)
	return Vector3(x * profile.x, profile.y - 0.019*sag, z * (profile.z + fold))


func _shell() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(1, PROFILE.size()):
		var low: Vector3 = PROFILE[row-1]
		var high: Vector3 = PROFILE[row]
		for i in 32:
			var tint := CANVAS
			if row >= 9:
				tint = Color("20291c")
			elif row <= 2 or row >= 6:
				tint = TRIM
			elif i % 16 in [0,1,14,15]:
				tint = Color("415535")
			_quad(st, _ring(low,i), _ring(low,i+1), _ring(high,i+1), _ring(high,i), tint)
	_finish(pouch, st)


# Each row describes the half width, height and depth relative to the hinge.
const COVER := [
	Vector3(0.164,-0.015,0), Vector3(0.175,0.006,-0.017),
	Vector3(0.178,0.014,-0.075), Vector3(0.177,0.004,-0.129),
	Vector3(0.173,-0.017,-0.156), Vector3(0.168,-0.091,-0.170),
	Vector3(0.157,-0.115,-0.171), Vector3(0.150,-0.120,-0.171),
	Vector3(0.146,-0.127,-0.171), Vector3(0.141,-0.134,-0.170),
	Vector3(0.139,-0.136,-0.161)
]


func _cover_point(row: int, i: int) -> Vector3:
	var p: Vector3 = COVER[row]
	var u := i / 10.0 - 1.0
	var edge := u * u
	var front := smoothstep(2.0,5.0,float(row))
	var fold := 0.005 * sin(11*u + 15*p.y) * front
	return Vector3(u*p.x, p.y - 0.018*(1-edge) + edge*lerpf(-0.012,0.029,front), p.z + edge*front*0.020 + fold)


func _cover() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(1,COVER.size()):
		for i in 20:
			var tint := FLAP
			if row >= 9 or i == 0 or i == 19:
				tint = TRIM
			elif row == 8 and i % 2 == 0:
				tint = Color("c1bd89")
			_quad(st, _cover_point(row-1,i), _cover_point(row,i),
				_cover_point(row,i+1), _cover_point(row-1,i+1), tint)
	_finish(hinge,st)
	_box(hinge,Vector3(0,-0.137,-0.175),Vector3(0.047,0.091,0.012),TRIM)
	var stud := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.016
	disc.bottom_radius = 0.022
	disc.height = 0.012
	disc.radial_segments = 12
	var metal := StandardMaterial3D.new()
	metal.albedo_color = BRASS
	metal.metallic = 0.48
	metal.roughness = OUTLINE
	disc.material = metal
	stud.mesh = disc
	stud.rotation.x = -PI/2
	stud.position = Vector3(0,-0.151,-0.186)
	hinge.add_child(stud)



func setup(body: CharBody) -> void:
	bone_name = body.skel.get_bone_name(CharMesh.CHEST)
	body.skel.add_child(self)
	body.wears_shoulder_bag = true
	var root := Node3D.new()
	add_child(root)
	unit = body.look.body_scale()
	root.scale = Vector3.ONE * unit
	root.add_child(pouch)
	var strap := MeshInstance3D.new()
	strap.mesh = ribbon
	webbing.albedo_color = TRIM
	webbing.roughness = OUTLINE
	webbing.cull_mode = BaseMaterial3D.CULL_DISABLED
	root.add_child(strap)
	_shell()
	for side: float in [-1.0,1.0]:
		_box(pouch,Vector3(side*0.176,0.087,0),Vector3(0.014,0.066,0.045),TRIM)
	pouch.add_child(hinge)
	hinge.position = Vector3(0,0.125,0.075)
	_cover()
	update_pose(body, Vector3.ZERO, false, 0.0)


func update_pose(body: CharBody, motion: Vector3, opening: bool, delta: float) -> void:
	progress = move_toward(progress, float(opening), delta * 1.65)
	var reach := smoothstep(0,0.62,progress)
	motion.y = 0
	var speed := minf(motion.length(), 8)
	phase += speed * delta * 3.2
	swing_velocity -= (motion - previous).limit_length(6) * 0.12
	previous = motion
	var stride := Vector3(0.008*sin(phase), -0.010*cos(2*phase), 0.033*cos(phase)) * speed/8
	# Substeps keep the damped spring stable on slow frames.
	var remaining := minf(delta, 0.1)
	while remaining > 0:
		var dt := minf(remaining, 0.01)
		swing_velocity += ((stride - sway)*190 - swing_velocity*14)*dt
		sway += swing_velocity*dt
		remaining -= dt
	var chest := body.skel.get_bone_global_pose(CharMesh.CHEST)
	var hips := chest.affine_inverse() * body.skel.get_bone_global_pose(CharMesh.HIPS)
	var offset := sway * (1-reach)
	# The strap yields when the arm swings back past the hip.
	var hip_inv := body.skel.get_bone_global_pose(CharMesh.HIPS).affine_inverse()
	var hand := hip_inv * body.skel.get_bone_global_pose(CharMesh.HAND_L)
	var wrist := hand.origin/unit
	var palm := wrist - hand.basis.y*0.12
	var depth := maxf(wrist.z,palm.z)
	var near_hip := (1.0-smoothstep(0.13,0.29,absf(wrist.x+0.24))) * (1.0-smoothstep(0.08,0.29,wrist.y))
	var contact := clampf((depth-offset.z+0.065)/0.12,0,1)*near_hip*(1-reach)
	pressure = lerpf(pressure,contact,1.0-exp(-delta*(32 if contact > pressure else 7)))
	var rest := hips.origin/unit + hips.basis * (Vector3(-0.223,-0.158,0.206+pressure*0.094) + offset)
	var held := Vector3(-0.05,-0.235,-0.27)
	pouch.position = rest.lerp(held,reach) + Vector3(-0.115,0,-0.09)*sin(PI*reach)
	var carry := hips.basis * Basis(Vector3.UP,2.04) * Basis(Vector3.BACK,-0.08 - offset.z*4)
	pouch.basis = carry.slerp(Basis.IDENTITY,reach)
	for material: ShaderMaterial in [cloth,flap_cloth]:
		material.set_shader_parameter("motion",Vector3(offset.z,offset.y,offset.x))
		material.set_shader_parameter("pressure",pressure)
	hinge.rotation.x = smoothstep(0.5,1,progress) * 1.48 + offset.z*0.8
	body.bag_reach = reach
	body.bag_grip = (pouch.transform * (hinge.transform * Vector3(0.015,-0.15,-0.18))) * unit
	var spine := chest.affine_inverse() * body.skel.get_bone_global_pose(CharMesh.SPINE)
	spine.origin /= unit
	hips.origin /= unit
	ribbon.clear_surfaces()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLES,webbing)
	for side: float in [-1.0,1.0]:
		_strap(side,spine,hips,reach)
	ribbon.surface_end()


# Follow the coat from the shoulder ridge down to the waist. Only the
# unsupported section below the waist moves freely with the bag.
func _strap(side: float, spine: Transform3D, hips: Transform3D, reach: float) -> void:
	var front := side < 0
	var end := pouch.transform * Vector3(-side*0.18,0.117,0)
	var waist := spine * Vector3(-0.109 if front else -0.068,0.045, -0.103 if front else 0.119)
	var rim := hips * Vector3(-0.169,0.068,-0.077 if front else 0.09)
	if front:
		waist = waist.lerp(Vector3(0.039,-0.125,-0.129),reach)
		rim = rim.lerp(Vector3(0.07,-0.145,-0.18),reach)
	else:
		rim = (hips * Vector3(-0.09,0.122,0.186)).lerp(Vector3(-0.198,-0.176,0.045),reach)
	var free := rim.lerp(end,0.48) + sway*0.25*(1-reach)
	if not front:
		free = (pouch.transform * Vector3(-0.126,0.185,0.046) + sway*0.18).lerp(Vector3(-0.216,-0.176,-0.121),reach)
	var points := PackedVector3Array([
		Vector3(0.146,0.261,0), Vector3(0.144,0.255,side*0.043),
		Vector3(0.137,0.229,side*0.078),Vector3(0.118,0.182,side*0.106),
		Vector3(0.068,0.102,-0.139 if front else 0.121),
		Vector3(0.012,0.026,-0.135 if front else 0.119),
		spine * Vector3(lerpf(-0.049,0.02,reach if front else 0.0),0.109,-0.126 if front else 0.118),
		waist,rim,free])
	var tab := pouch.transform * Vector3(-side*0.19,0.15,0)
	points.append(tab)
	points.append(end)
	# Round the bends without overshooting the clearance above the flap.
	var curve := PackedVector3Array([points[0]])
	for i in range(1,points.size()-2):
		curve.append(points[i].lerp(points[i-1],0.22))
		curve.append(points[i].lerp(points[i+1],0.22))
	curve.append(tab)
	curve.append(end)
	points = curve
	var prev := Vector3.ZERO
	var edge := Vector3.ZERO
	for i in points.size():
		var at := points[i]
		var tangent := (points[mini(i+1,points.size()-1)] - points[maxi(i-1,0)]).normalized()
		var normal := Vector3(0,0,side)
		if i < 6:
			normal = Vector3.UP.lerp(normal,i/6.0).normalized()
		elif i >= 13:
			normal = normal.lerp(Vector3.LEFT,(0.69*smoothstep(12,16,i)) * (1.0-reach if front else 1.0)).normalized()
		var width := normal.cross(tangent).normalized()*side*0.021
		if width.dot(edge) < 0:
			width = -width
		if i > 0:
			ribbon.surface_set_normal(normal)
			for vertex: Vector3 in [prev-edge,prev+edge,at+width,prev-edge,at+width,at-width]:
				ribbon.surface_add_vertex(vertex)
		prev = at
		edge = width
