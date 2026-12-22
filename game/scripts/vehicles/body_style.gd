extends RefCounted

const SPOKES := {
	"morawa": 7, "perla": 9, "szlak_s": 12, "trakt": 5,
	"klin": 5, "wektor": 8, "szlak": 10, "bursztyn": 6,
	"iskra": 8, "bawaria": 6, "szlak_x": 7, "kropka": 5, "plus": 4
}

const FRONTS := {
	"morawa": [0.105,0.07,0.08,1,3], "perla": [-0.13,-0.06,-0.17,2,1],
	"szlak_s": [0.025,0.11,0.04,3,4], "trakt": [0.12,-0.08,-0.11,4,2],
	"klin": [-0.105,-0.1,0.12,4,1], "wektor": [0.065,0.03,-0.12,1,4],
	"szlak": [0.12,0.1,0.09,3,2], "bursztyn": [-0.14,0.06,-0.14,2,3],
	"iskra": [0.07,0.1,-0.17,1,2], "bawaria": [0.09,-0.105,0.065,4,3],
	"szlak_x": [-0.1,0.075,0.14,3,1], "kropka": [-0.07,-0.09,-0.14,2,4],
	"plus": [0.13,0.09,0.08,3,3]
}

static func fascia(p: Vector3, design: Array, end: float) -> Vector3:
	if design.is_empty():
		return p
	var outer := smoothstep(end-0.64,end-0.18,absf(p.z))
	var center := 1.0-smoothstep(0.12,0.31,absf(p.x))
	var above := smoothstep(0.68,0.91,p.y)*(1.0-smoothstep(0.99,1.14,p.y))
	if p.z < 0:
		p.x *= 1.0 + outer * above * center * float(design[0])
		p.y += outer * above * center * float(design[1])*0.55
	else:
		p.y += outer * above * center * float(design[2])*0.48
	return p

static func wells(shell: Array, spec: Dictionary) -> void:
	if spec["cat"] not in ["car","van"]:
		return
	for axle: Dictionary in spec["axles"]:
		var radius: float = axle["r"]
		var inner := float(axle["x"]) - float(axle["w"])*0.54
		var edge := minf(float(spec["W"])*0.465,float(axle["x"])+float(axle["w"])*0.32)
		for side: float in [-1.0,1.0]:
			var origin := Vector3(inner*side,radius,axle["z"])
			var width := Vector3.RIGHT * side * (edge-inner)
			for j in 14:
				var a := origin + Vector3.UP.rotated(Vector3.RIGHT, PI*(j/14.0-0.5))*(radius+0.034)
				var b := origin + Vector3.UP.rotated(Vector3.RIGHT, PI*((j+1)/14.0-0.5))*(radius+0.034)
				var tint := Color("#181b22")
				VehicleBody._tri(shell[0],shell[1],shell[2],origin,a,b,tint,Vector3.RIGHT*side)
				VehicleBody._tri(shell[0],shell[1],shell[2],a,b,b+width,tint,origin-a)
				VehicleBody._tri(shell[0],shell[1],shell[2],a,b+width,a+width,tint,origin-a)

const SHAPES := {
	"morawa": [-0.12, -0.37, 0.035, -0.13, 0.07, 0.03],
	"perla": [-0.22, 0.14, 0.13, 0.015, -0.04, -0.065],
	"szlak_s": [-0.08, 0.23, -0.065, 0.04, -0.025, 0.045],
	"trakt": [0.26, -0.19, -0.105, -0.095, 0.115, -0.11],
	"klin": [0.21, -0.35, 0.058, -0.16, 0.13, -0.085],
	"wektor": [0.13, 0.17, -0.065, 0.015, -0.06, 0.055],
	"szlak": [-0.1, 0.24, 0.035, 0.06, -0.04, 0.04],
	"bursztyn": [-0.21, -0.24, 0.12, -0.085, 0.09, -0.09],
	"iskra": [-0.17, -0.33, 0.115, -0.19, 0.125, -0.11],
	"bawaria": [0.25, -0.18, -0.09, -0.09, 0.08, -0.06],
	"szlak_x": [-0.15, 0.23, 0.08, 0.015, -0.035, 0.05],
	"kropka": [0.18, -0.27, -0.09, -0.08, 0.095, -0.085],
	"plus": [-0.17, 0.1, 0.095, 0.025, -0.055, 0.035],
}

static func sculpt(p: Vector3, shape: Array) -> Vector3:
	if shape.is_empty() or p.y <= 1.08:
		return p
	var roof := smoothstep(1.18, 1.94, p.y)
	var rear := smoothstep(-0.45, 1.28, p.z)
	var waist := smoothstep(1.08, 1.24, p.y) * (1.0 - roof)
	var run := 1.0 - smoothstep(1.52, 2.1, absf(p.z))
	p.x *= 1.0 + roof * float(shape[5])
	p.y += roof * (float(shape[2]) + rear * float(shape[3])) + waist * rear * run * float(shape[4])
	p.z += roof * lerpf(shape[0], shape[1], rear)
	return p

static func open_cab(buf: Array, layout: Dictionary, back: float) -> void:
	var hinge: Vector3 = layout["hinge"]
	var width := absf(hinge.x) * 0.88
	var vertices: PackedVector3Array = buf[0]
	var normals: PackedVector3Array = buf[1]
	var colors: PackedColorArray = buf[2]
	var out := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var belt: float = layout["handle"].y
	for i in range(0, vertices.size(), 3):
		var mid := (vertices[i] + vertices[i+1] + vertices[i+2]) / 3.0
		if absf(normals[i].y) < 0.89 or mid.y < belt - 0.12 or mid.y > belt + 0.41 or colors[i].a < 0.5:
			for j in 3:
				out[0].append(vertices[i+j])
				out[1].append(normals[i+j])
				out[2].append(colors[i+j])
			continue
		var poly := PackedVector3Array([vertices[i], vertices[i+1], vertices[i+2]])
		for cut in [[2, hinge.z, true], [2, back, false], [0, -width, true], [0, width, false]]:
			var keep := VehicleBody._clip_panel(poly, cut[0], cut[1], not cut[2])
			for j in range(2, keep.size()):
				VehicleBody._tri(out[0],out[1],out[2],keep[0],keep[j-1],keep[j],colors[i],normals[i])
			poly = VehicleBody._clip_panel(poly, cut[0], cut[1], cut[2])
			if poly.is_empty():
				break
	for i in 3:
		buf[i] = out[i]

static func fittings(shell: Array, spec: Dictionary) -> void:
	var end := float(spec["L"])*0.5
	var y := 0.695 if spec["cat"] == "car" else 0.91
	var points: PackedVector3Array = shell[0]
	var face := INF
	var shape := Vector3(0,y,-end-0.18)
	for i in range(0,points.size(),3):
		if points[i].z > -end+0.38:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(shape,Vector3.BACK,points[i],points[i+1],points[i+2])
		if hit != null:
			face = minf(face,hit.z)
	if face > -end+0.22 or face < -end-0.022:
		return
	var base := Vector3(0,y,face)
	for p: Array in [
		[-0.266,0.266,-0.017,0.018,-0.069,0.069,"trim"],
		[-0.251,0.251,-0.022,-0.017,-0.054,0.054,"#dcdeda"],
		[-0.25,-0.209,-0.024,-0.022,-0.053,0.053,"#264681"]
	]:
		VehicleBody._cabin_part(shell,base,1.0,1.0,1.0,p)

static func cabin(id: String, layout: Dictionary, shell: Array, inset: float) -> void:
	var spec := VehicleModels.spec(id)
	var hinge: Vector3 = layout["hinge"]
	var depth := float(layout["rear"]) - hinge.z
	var half := absf(hinge.x) * inset
	var height := float(layout["top"]) - hinge.y
	var single: bool = spec["cat"] in ["tractor","bus"]
	var bench := (id in VehicleBody.COACHWORK and id not in ["sport","grot","zar","zar_am","stolica_gt","bosto","tarpan","stratos","luk","smuga"]) or id == "camper"
	var back := minf(1.78, (float(spec["L"])*0.36 - hinge.z)/depth) if bench else 1.0
	var transit := id in ["bus","minibus"]
	if transit:
		back = (float(spec["L"])*0.46 - hinge.z)/depth
	open_cab(shell, layout, hinge.z + depth*back)
	wells(shell, spec)
	if spec["cat"] != "tractor":
		fittings(shell, spec)
	var fabric := "#736967" if spec["era"] == "old" else "#505967"
	var trim := "#292f38"
	var parts := [
		[-0.95,0.95,0.0,back,0.008,0.055,"#242632"],
		[-0.87,0.87,0.0,0.20,0.29,0.49,trim],
		[-0.69,-0.25,0.05,0.18,0.49,0.544,"#1b2029"],
		[-0.86,0.86,0.20,0.215,0.39,0.415,"#90959b"],
		[-0.125,0.125,0.2,0.93,0.055,0.24,trim],
		[-0.033,0.033,0.40,0.46,0.24,0.34,"#a5a9ae"],
		[-0.15,0.15,0.215,0.235,0.326,0.46,"#101924"],
		[-0.115,0.115,0.235,0.24,0.35,0.435,"#47748b"]
	]
	for side: float in [-1.0,1.0]:
		if single and side > 0.0:
			continue
		var x := side * 0.47
		parts.append_array([
			[x-0.31,x+0.31,0.37,0.94,0.055,0.23,fabric],
			[x-0.29,x+0.29,0.81,0.96,0.23,0.65,fabric],
			[x-0.16,x+0.16,0.80,0.81,0.24,0.60,trim],
			[x-0.12,x+0.12,0.85,0.89,0.65,0.68,"chrome"],
			[x-0.17,x+0.17,0.82,0.94,0.68,0.785,fabric]
		])
	if bench:
		parts.append_array([
			[-0.79,0.79,1.01,back,0.055,0.235,fabric],
			[-0.76,0.76,back-0.13,back,0.235,0.535,fabric]
		])
		for x: float in [-0.46,0.46]:
			parts.append([x-0.14,x+0.14,back-0.12,back-0.02,0.535,0.623,trim])
	if transit:
		var rows := 7 if id == "bus" else 4
		for row in rows:
			var z := lerpf(1.1,back-0.64,float(row)/(rows-1))
			for sign_x: float in [-1.0,1.0]:
				var x := sign_x*0.57
				parts.append_array([
					[x-0.22,x+0.22,z+0.18,z+0.39,0.055,0.21,trim],
					[x-0.28,x+0.28,z,z+0.51,0.21,0.265,"#365973"],
					[x-0.28,x+0.28,z+0.41,z+0.51,0.265,0.605,"#365973"],
					[x-0.24,x+0.24,z+0.42,z+0.5,0.605,0.624,"#d1a342"]
				])
	if not single and id.hash() % 3 == 0:
		parts.append([0.27,0.57,0.51,0.74,0.23,0.253,"#c4ab70"])
	elif not single and id.hash() % 3 == 1:
		parts.append([0.37,0.52,0.47,0.67,0.23,0.252,"#171c24"])
		parts.append([0.38,0.51,0.49,0.655,0.252,0.254,"#465e6a"])
	for part: Array in parts:
		VehicleBody._cabin_part(shell,hinge,half,depth,height,part)
	var hub := Vector3(-half*0.47,hinge.y+height*0.465,hinge.z+depth*0.31)
	var up := Vector3(0,0.89,-0.456)
	var radius := minf(0.184,half*0.207)
	for i in 12:
		var a := Vector2.from_angle(i*TAU/12)*radius
		var b := Vector2.from_angle((i+1)*TAU/12)*radius
		var p := hub + Vector3.RIGHT*a.x + up*a.y
		var q := hub + Vector3.RIGHT*b.x + up*b.y
		VehicleBody._wiper_bar(shell,p,q,Vector3.BACK,0.026,0.026,Color("#181a20"))
		if i in [0,6,9]:
			VehicleBody._wiper_bar(shell,hub,p,Vector3.BACK,0.032,0.021,Color("#3a4046"))
	VehicleBody._wiper_bar(shell,hub,hub-Vector3(0,0.08,depth*0.13),Vector3.RIGHT,0.076,0.076,Color("#242732"))

static func lining(panel: Array, layout: Dictionary) -> void:
	var hinge: Vector3 = layout["hinge"]
	var x := absf(hinge.x)
	var side := signf(hinge.x)
	var depth := float(layout["rear"]) - hinge.z
	var height: float = layout["handle"].y - hinge.y
	if height < 0.15:
		return
	for p in [[0.904,0.977,0.06,0.94,0.09,0.95,"#343740"],[0.851,0.904,0.28,0.78,0.48,0.57,"#565964"],[0.887,0.904,0.19,0.34,0.73,0.79,"chrome"]]:
		if side < 0:
			var start: float = p[0]
			p[0] = -p[1]
			p[1] = -start
		VehicleBody._cabin_part(panel, hinge, x, depth, height, p)
