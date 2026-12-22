class_name AnimalMeshes
extends RefCounted

enum Kind { SHEPHERD, LABRADOR, TERRIER, DACHSHUND, SPITZ, CAT, CAT_FLUFFY, DEER, HARE }

const SPEC := {
	Kind.SHEPHERD: {"len": 0.62, "hip": 0.46, "wide": 0.13, "leg": 0.045, "upper": 0.24, "lower": 0.23, "neck": Vector3(0, 0.55, -0.27), "tail": Vector3(0, 0.5, 0.3), "tail_len": 0.36, "tail_up": -0.7},
	Kind.LABRADOR: {"len": 0.6, "hip": 0.44, "wide": 0.155, "leg": 0.055, "upper": 0.23, "lower": 0.22, "neck": Vector3(0, 0.54, -0.26), "tail": Vector3(0, 0.49, 0.29), "tail_len": 0.33, "tail_up": -0.2},
	Kind.TERRIER: {"len": 0.46, "hip": 0.33, "wide": 0.11, "leg": 0.04, "upper": 0.17, "lower": 0.17, "neck": Vector3(0, 0.41, -0.2), "tail": Vector3(0, 0.39, 0.22), "tail_len": 0.2, "tail_up": 1.0},
	Kind.DACHSHUND: {"len": 0.66, "hip": 0.24, "wide": 0.105, "leg": 0.038, "upper": 0.11, "lower": 0.12, "neck": Vector3(0, 0.31, -0.3), "tail": Vector3(0, 0.28, 0.33), "tail_len": 0.26, "tail_up": 0.2},
	Kind.SPITZ: {"len": 0.52, "hip": 0.42, "wide": 0.145, "leg": 0.045, "upper": 0.22, "lower": 0.21, "neck": Vector3(0, 0.51, -0.22), "tail": Vector3(0, 0.49, 0.25), "tail_len": 0.3, "tail_up": 1.5},
	Kind.CAT: {"len": 0.34, "hip": 0.21, "wide": 0.065, "leg": 0.024, "upper": 0.11, "lower": 0.11, "neck": Vector3(0, 0.26, -0.15), "tail": Vector3(0, 0.25, 0.17), "tail_len": 0.3, "tail_up": 0.5},
	Kind.CAT_FLUFFY: {"len": 0.34, "hip": 0.2, "wide": 0.085, "leg": 0.03, "upper": 0.1, "lower": 0.1, "neck": Vector3(0, 0.27, -0.14), "tail": Vector3(0, 0.25, 0.17), "tail_len": 0.3, "tail_up": 0.9},
	Kind.DEER: {"len": 0.9, "hip": 0.86, "wide": 0.17, "leg": 0.045, "upper": 0.44, "lower": 0.44, "neck": Vector3(0, 0.95, -0.4), "tail": Vector3(0, 0.95, 0.44), "tail_len": 0.14, "tail_up": 0.6},
	Kind.HARE: {"len": 0.28, "hip": 0.17, "wide": 0.085, "leg": 0.028, "upper": 0.09, "lower": 0.09, "neck": Vector3(0, 0.24, -0.12), "tail": Vector3(0, 0.22, 0.15), "tail_len": 0.08, "tail_up": 1.0},
}

const MAIN := Color(0.86, 0.86, 0.86)
const LIGHT := Color(1.0, 1.0, 1.0)
const SHADE := Color(0.55, 0.55, 0.55)
const NOSE := Color(0.05, 0.04, 0.04)


static func is_cat(kind: int) -> bool:
	return kind == Kind.CAT or kind == Kind.CAT_FLUFFY


static func body(kind: int, mat: Material) -> ArrayMesh:
	var s: Dictionary = SPEC[kind]
	var st := SoftMesh.new()
	var l: float = s["len"]
	var w: float = s["wide"]
	var h: float = s["hip"]
	var y := h + w * 0.25
	var chest := y + w * 0.12
	var rump := y - (w * 0.2 if kind == Kind.SHEPHERD else 0.0)
	if kind == Kind.HARE:
		rump = y + w * 0.4
	st.loft([
		[Vector3(0, rump, l * 0.5), w * 0.5, w * 0.55],
		[Vector3(0, rump + w * 0.05, l * 0.33), w * 0.92, w * 0.95],
		[Vector3(0, y - w * 0.02, l * 0.05), w * 0.8, w * 0.82],
		[Vector3(0, chest - w * 0.05, -l * 0.26), w * 1.05, w * 1.22],
		[Vector3(0, chest + w * 0.05, -l * 0.46), w * 0.68, w * 0.85],
	], MAIN, 10, LIGHT)
	for sx: float in [-1.0, 1.0]:
		st.ball(Vector3(sx * w * 0.6, h + w * 0.05, l * 0.3), Vector3(w * 0.5, w * 0.8, w * 0.75), MAIN)
		st.ball(Vector3(sx * w * 0.62, h + w * 0.05, -l * 0.3), Vector3(w * 0.45, w * 0.75, w * 0.6), MAIN)
	if kind == Kind.SHEPHERD:
		st.ball(Vector3(0, y + w * 0.5, l * 0.02), Vector3(w * 0.85, w * 0.45, l * 0.38), SHADE, 10)
	return st.mesh(mat)


static func head(kind: int, mat: Material) -> ArrayMesh:
	var st := SoftMesh.new()
	match kind:
		Kind.CAT, Kind.CAT_FLUFFY:
			var f := 1.0 if kind == Kind.CAT else 1.14
			st.tube(Vector3(0, -0.02, 0.02), Vector3(0, 0.06, -0.05), 0.045 * f, 0.04, MAIN, 8)
			st.ball(Vector3(0, 0.085, -0.08), Vector3(0.072 * f, 0.064, 0.064), MAIN, 10)
			st.ball(Vector3(0, 0.064, -0.135), Vector3(0.036, 0.024, 0.024), LIGHT)
			st.ball(Vector3(0, 0.074, -0.158), Vector3(0.01, 0.008, 0.008), Color(0.5, 0.22, 0.22), 5)
			for sx: float in [-1.0, 1.0]:
				st.ball(Vector3(sx * 0.03, 0.1, -0.138), Vector3(0.011, 0.011, 0.007), Color(0.5, 0.62, 0.18), 5)
				st.loft([[Vector3(sx * 0.042, 0.125, -0.07), 0.028, 0.012], [Vector3(sx * 0.052, 0.19, -0.065), 0.003, 0.003]], SHADE, 6)
		Kind.DEER:
			st.loft([[Vector3(0, -0.06, 0.04), 0.09, 0.12], [Vector3(0, 0.18, -0.1), 0.055, 0.07], [Vector3(0, 0.36, -0.17), 0.05, 0.055]], MAIN, 8)
			st.ball(Vector3(0, 0.41, -0.2), Vector3(0.072, 0.07, 0.085), MAIN, 10)
			st.tube(Vector3(0, 0.39, -0.24), Vector3(0, 0.34, -0.36), 0.05, 0.028, SHADE, 8)
			st.ball(Vector3(0, 0.345, -0.375), Vector3(0.025, 0.02, 0.02), NOSE, 6)
			for sx: float in [-1.0, 1.0]:
				st.loft([[Vector3(sx * 0.05, 0.46, -0.16), 0.022, 0.012], [Vector3(sx * 0.11, 0.53, -0.14), 0.035, 0.012], [Vector3(sx * 0.15, 0.58, -0.13), 0.004, 0.004]], MAIN, 6)
				st.ball(Vector3(sx * 0.056, 0.43, -0.23), Vector3(0.012, 0.012, 0.012), NOSE, 5)
				st.rod(Vector3(sx * 0.03, 0.47, -0.19), Vector3(sx * 0.07, 0.66, -0.2), 0.012, Color(0.45, 0.38, 0.28))
				st.rod(Vector3(sx * 0.055, 0.57, -0.197), Vector3(sx * 0.05, 0.63, -0.27), 0.009, Color(0.45, 0.38, 0.28))
		Kind.HARE:
			st.ball(Vector3(0, 0.07, -0.07), Vector3(0.062, 0.062, 0.075), MAIN, 10)
			st.ball(Vector3(0, 0.052, -0.135), Vector3(0.03, 0.024, 0.02), LIGHT, 6)
			for sx: float in [-1.0, 1.0]:
				st.ball(Vector3(sx * 0.052, 0.09, -0.095), Vector3(0.01, 0.012, 0.012), NOSE, 5)
				st.loft([[Vector3(sx * 0.025, 0.11, -0.05), 0.022, 0.012], [Vector3(sx * 0.042, 0.21, -0.03), 0.028, 0.012], [Vector3(sx * 0.055, 0.29, 0.0), 0.006, 0.004]], MAIN, 6)
		_:
			var k := 1.0
			var snout := 0.15
			if kind == Kind.TERRIER:
				k = 0.82
				snout = 0.11
			elif kind == Kind.LABRADOR:
				k = 1.1
			elif kind == Kind.DACHSHUND:
				k = 0.8
				snout = 0.15
			elif kind == Kind.SPITZ:
				snout = 0.1
			st.loft([[Vector3(0, -0.06, 0.05), 0.085 * k, 0.11 * k], [Vector3(0, 0.07, -0.06), 0.066 * k, 0.078 * k], [Vector3(0, 0.13, -0.09), 0.062 * k, 0.062 * k]], MAIN, 10, LIGHT)
			st.ball(Vector3(0, 0.155, -0.12) * Vector3(1, k, 1), Vector3(0.088, 0.078, 0.092) * k, MAIN, 10)
			var y := 0.138 * k
			st.loft([[Vector3(0, y, -0.165), 0.055 * k, 0.048 * k], [Vector3(0, y - 0.01, -0.175 - snout * k), 0.032 * k, 0.028 * k]], LIGHT if kind == Kind.SPITZ else SHADE, 8)
			st.ball(Vector3(0, y + 0.006, -0.18 - snout * k), Vector3(0.022, 0.018, 0.018) * k, NOSE, 6)
			for sx: float in [-1.0, 1.0]:
				st.ball(Vector3(sx * 0.047 * k, 0.178 * k, -0.198), Vector3(0.012, 0.012, 0.01), NOSE, 5)
				var root := Vector3(sx * 0.055 * k, 0.215 * k, -0.11)
				if kind == Kind.LABRADOR or kind == Kind.DACHSHUND:
					var drop := 0.17 if kind == Kind.DACHSHUND else 0.12
					st.loft([[root, 0.02 * k, 0.038 * k], [root + Vector3(sx * 0.052, -0.05, 0), 0.018, 0.048 * k], [root + Vector3(sx * 0.055, -drop, -0.012), 0.009, 0.026]], SHADE, 8)
				else:
					var lift := 0.1 if kind == Kind.SHEPHERD else 0.072
					st.loft([[root - Vector3(0, 0.015, 0), 0.034 * k, 0.018], [root + Vector3(sx * 0.022, lift, 0.008), 0.004, 0.003]], SHADE, 6)
	return st.mesh(mat)


static func upper_leg(mat: Material) -> ArrayMesh:
	var st := SoftMesh.new()
	st.loft([[Vector3(0, 0.06, 0), 0.9, 0.9], [Vector3(0, -0.3, 0), 1.25, 1.45], [Vector3(0, -1.02, 0), 0.72, 0.78]], MAIN, 8)
	return st.mesh(mat)


static func lower_leg(mat: Material) -> ArrayMesh:
	var st := SoftMesh.new()
	st.loft([[Vector3(0, 0.02, 0), 0.78, 0.82], [Vector3(0, -0.45, 0), 0.55, 0.58], [Vector3(0, -0.84, 0), 0.62, 0.65]], MAIN, 7)
	st.ball(Vector3(0, -0.9, -0.38), Vector3(0.92, 0.12, 1.25), LIGHT, 7)
	return st.mesh(mat)


static func tail(fluffy: bool, mat: Material) -> ArrayMesh:
	var st := SoftMesh.new()
	var r := 2.0 if fluffy else 1.0
	st.loft([[Vector3(0, 0, 0), 0.08 * r, 0.08 * r], [Vector3(0, 0.03, 0.35), 0.085 * r, 0.085 * r],
		[Vector3(0, 0.14, 0.7), 0.065 * r, 0.065 * r], [Vector3(0, 0.34, 0.95), 0.028 * r, 0.028 * r]], MAIN, 7)
	return st.mesh(mat)
