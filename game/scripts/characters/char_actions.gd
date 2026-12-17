class_name CharActions
extends RefCounted

const STAGGER_LEN := 1.2
const GETUP_1 := 0.45
const GETUP_2 := 0.55
const GETUP_3 := 0.65
const PLANK_PITCH := -1.25


static func hump(x: float, a: float, b: float) -> float:
	return sin(clampf((x - a) / (b - a), 0.0, 1.0) * PI)


static func aim_angles(local_target: Vector3, shoulder: Vector3) -> Vector2:
	var d := local_target - shoulder
	var horizontal := maxf(Vector2(d.x, d.z).length(), 0.3)
	return Vector2(clampf(atan2(d.y, horizontal), -0.9, 0.9), clampf(atan2(-d.x, -d.z), -0.8, 0.8))


static func melee_phase(u: float) -> Vector2:
	var wind := smoothstep(0.0, 0.26, u) * (1.0 - smoothstep(0.26, 0.4, u))
	var strike := smoothstep(0.26, 0.5, u) * (1.0 - smoothstep(0.62, 1.0, u))
	return Vector2(wind, strike)


static func stagger_env(p: float) -> Vector3:
	var knock := smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.3, 0.95, p))
	return Vector3(knock, hump(p, 0.12, 0.5), hump(p, 0.45, 0.82))


static func crouch_drop(leg: float, thigh: float, shin: float) -> float:
	return 2.0 * leg - leg * (cos(thigh) + cos(shin - thigh))


static func swim_arm(c: float, side: float) -> Array[Vector3]:
	var e := 0.5 + 0.5 * cos(c)
	var out := 0.15 + 0.85 * absf(sin(c))
	return [Vector3(lerpf(1.75, 2.95, e), 0.0, side * out * 0.9), Vector3((1.0 - e) * 1.5, 0.0, 0.0)]


static func swim_leg(c: float, side: float) -> Array[Vector3]:
	var k := 0.5 + 0.5 * cos(c - 2.3)
	return [Vector3(0.1 + 0.55 * k, 0.0, side * (0.1 + 0.35 * (1.0 - k))), Vector3(-0.15 - 1.25 * k, 0.0, 0.0), Vector3(0.5 * (1.0 - k) + 0.2, 0.0, 0.0)]


static func plank_hips_y(rest: PackedVector3Array, s: float) -> float:
	var up := rest[CharMesh.SPINE] + rest[CharMesh.CHEST] + rest[CharMesh.CLAV_L] + rest[CharMesh.UARM_L]
	var shoulder_y := up.y * cos(PLANK_PITCH) - up.z * sin(PLANK_PITCH)
	var reach := rest[CharMesh.LARM_L].length() + rest[CharMesh.HAND_L].length()
	return reach + 0.03 * s - shoulder_y


static func stage_hips(face_up: bool, rest: PackedVector3Array, s: float) -> Vector3:
	var r := rest[CharMesh.HIPS]
	if face_up:
		return Vector3(r.x, 0.17 * s, r.z + 0.02 * s)
	return Vector3(r.x, plank_hips_y(rest, s), r.z - 0.04 * s)


static func stage_pose(face_up: bool, b: int) -> Vector3:
	if face_up:
		match b:
			CharMesh.SPINE:
				return Vector3(0.12, 0, 0)
			CharMesh.CHEST:
				return Vector3(0.1, 0, 0)
			CharMesh.HEAD:
				return Vector3(-0.1, 0, 0)
			CharMesh.UARM_L:
				return Vector3(-0.75, 0, -0.3)
			CharMesh.UARM_R:
				return Vector3(-0.75, 0, 0.3)
			CharMesh.LARM_L, CharMesh.LARM_R:
				return Vector3(0.15, 0, 0)
			CharMesh.ULEG_L:
				return Vector3(1.5, 0, 0.08)
			CharMesh.ULEG_R:
				return Vector3(1.5, 0, -0.08)
			CharMesh.LLEG_L, CharMesh.LLEG_R:
				return Vector3(-0.08, 0, 0)
			CharMesh.FOOT_L, CharMesh.FOOT_R:
				return Vector3(-0.2, 0, 0)
		return Vector3.ZERO
	match b:
		CharMesh.HIPS:
			return Vector3(PLANK_PITCH, 0, 0)
		CharMesh.NECK:
			return Vector3(0.7, 0, 0)
		CharMesh.HEAD:
			return Vector3(0.45, 0, 0)
		CharMesh.UARM_L:
			return Vector3(-PLANK_PITCH, 0, -0.15)
		CharMesh.UARM_R:
			return Vector3(-PLANK_PITCH, 0, 0.15)
		CharMesh.ULEG_L, CharMesh.ULEG_R:
			return Vector3(-0.1, 0, 0)
		CharMesh.FOOT_L, CharMesh.FOOT_R:
			return Vector3(0.7, 0, 0)
	return Vector3.ZERO
