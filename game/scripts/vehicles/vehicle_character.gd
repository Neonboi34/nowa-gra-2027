class_name VehicleCharacter
extends RefCounted

const TABLE := {
	"brzdac": {"tail": 0.34, "brake": 0.72, "lean": 1.35, "sound": {"pitch": 1.12, "rattle": 1.5, "lump": 0.3}},
	"bis": {"tail": 0.22, "brake": 0.82, "steer": 1.05, "lean": 1.25, "sound": {"pitch": 1.04, "rattle": 1.3, "lump": 0.22}},
	"beskid": {"rear": 1.14, "steer": 0.82, "brake": 0.84, "sound": {"tone": 0.9, "whine": 0.08}},
	"mewa": {"two_stroke": true, "brake": 0.64, "steer": 0.74, "soft": 0.7, "lean": 1.45, "torque": 0.92, "sound": {"pitch": 0.82, "tone": 0.75, "lump": 0.2}},
	"bosto": {"two_stroke": true, "brake": 0.58, "steer": 0.7, "soft": 0.75, "lean": 1.7, "torque": 0.82, "gear": 0.94, "sound": {"pitch": 0.74, "tone": 0.65, "rattle": 1.4}},
	"sport": {"steer": 1.3, "lean": 0.65, "brake": 0.78, "tail": 0.2, "sound": {"pitch": 1.2, "tone": 1.35}},
	"garbuska": {"steer": 0.62, "brake": 0.6, "soft": 0.6, "lean": 1.6, "gear": 0.9, "inertia": 1.12, "sound": {"pitch": 0.82, "tone": 0.65, "lump": 0.25, "whine": 0.16}},
	"stolica": {"steer": 0.74, "brake": 0.72, "soft": 0.68, "lean": 1.45, "tail": 0.12, "sound": {"pitch": 0.9, "tone": 0.75, "whine": 0.08}},
	"vistula": {"steer": 0.76, "brake": 0.7, "soft": 0.66, "lean": 1.35, "rear": 1.1, "torque": 0.94, "sound": {"pitch": 0.86, "tone": 0.7, "lump": 0.12}},
	"kant": {"steer": 0.7, "brake": 0.86, "gear": 0.88, "lean": 1.25, "sound": {"tone": 0.8, "whine": 0.14}},
	"kant_k": {"steer": 0.68, "brake": 0.76, "gear": 0.92, "soft": 0.75, "rear": 1.1, "torque": 0.93, "sound": {"tone": 0.75, "whine": 0.18}},
	"jamnik": {"inertia": 1.3, "lock": 0.84, "steer": 0.72, "brake": 0.8, "soft": 0.58, "lean": 1.55, "sound": {"tone": 0.72, "pitch": 0.93}},
	"borewicz": {"tail": 0.2, "hop": 0.3, "torque": 1.1, "brake": 0.9, "sound": {"tone": 1.1, "whine": 0.16, "lump": 0.12}},
	"mazur": {"lean": 1.35, "soft": 0.82, "brake": 0.95, "sound": {"tone": 0.95}},
	"mazur_s": {"lean": 1.05, "steer": 0.92, "gear": 1.06, "sound": {"tone": 1.1, "whine": 0.06}},
	"mazur_k": {"rear": 1.1, "brake": 0.82, "soft": 1.35, "hop": 0.18, "gear": 1.08, "torque": 0.92, "sound": {"tone": 0.85, "rattle": 1.3}},
	"stratos": {"steer": 1.34, "lean": 0.55, "grip": 1.1, "rear": 0.94, "soft": 1.4, "sound": {"pitch": 1.18, "tone": 1.45}},
	"tarpan": {"two_stroke": false, "soft": 1.6, "hop": 0.38, "brake": 0.7, "steer": 0.66, "torque": 0.85, "lean": 1.4, "sound": {"pitch": 0.85, "rattle": 1.7, "tone": 0.8, "whine": 0.2}},
	"puszcza": {"lean": 1.75, "grip": 0.9, "gear": 1.2, "soft": 0.7, "brake": 0.74, "steer": 0.72, "sound": {"pitch": 0.9, "whine": 0.3}},
	"odra": {"hop": 0.22, "steer": 0.82, "gear": 1.12, "brake": 0.82, "lean": 1.5, "sound": {"whine": 0.22, "rattle": 1.25}},
	"step": {"lean": 1.55, "soft": 0.85, "brake": 0.8, "torque": 0.86, "steer": 0.78, "sound": {"rattle": 1.4, "turbo": 0.14}},
	"piatka": {"steer": 1.2, "lean": 0.85, "tail": 0.16, "brake": 0.9, "sound": {"pitch": 1.14, "tone": 1.15}},
	"szostka": {"steer": 1.26, "torque": 1.1, "lean": 0.8, "gear": 1.1, "sound": {"pitch": 1.2, "tone": 1.3}},
	"tik": {"brake": 0.68, "grip": 0.9, "lean": 1.55, "torque": 0.88, "sound": {"pitch": 1.28, "rattle": 1.35, "lump": 0.1}},
	"lipa": {"rear": 1.1, "steer": 0.84, "soft": 0.8, "lean": 1.3, "torque": 0.93, "sound": {"tone": 0.85}},
	"zajac": {"torque": 1.16, "gear": 1.16, "rear": 0.94, "tail": 0.14, "brake": 0.86, "sound": {"pitch": 1.22, "tone": 1.2}},
	"mis": {"soft": 0.8, "inertia": 1.18, "torque": 0.93, "steer": 0.86, "lean": 1.2, "sound": {"pitch": 0.9, "tone": 0.82}},
	"kropla": {"drag": 0.82, "gear": 0.84, "steer": 0.95, "soft": 0.9, "sound": {"tone": 0.95, "whine": 0.05}},
	"plus": {"lean": 1.8, "grip": 0.9, "brake": 0.8, "steer": 0.95, "torque": 0.9, "sound": {"pitch": 1.16, "rattle": 1.2}},
	"fala": {"soft": 0.82, "lean": 1.2, "brake": 0.95, "sound": {"tone": 1.0, "turbo": 0.05}},
	"fala_s": {"soft": 1.15, "lean": 0.95, "gear": 0.94, "inertia": 1.08, "sound": {"tone": 0.9, "pitch": 0.96}},
	"bursztyn": {"torque": 1.08, "brake": 1.05, "rear": 1.06, "sound": {"tone": 1.05, "turbo": 0.1}},
	"polo": {"steer": 1.14, "rear": 0.96, "lean": 0.9, "gear": 1.04, "sound": {"pitch": 1.08, "tone": 1.2}},
	"szlak": {"inertia": 1.14, "steer": 0.9, "brake": 1.02, "gear": 0.92, "sound": {"tone": 0.78, "pitch": 0.94}},
	"zuk_a": {"tail": 0.24, "steer": 1.05, "soft": 0.85, "lean": 1.2, "sound": {"pitch": 0.92, "lump": 0.35, "tone": 0.9}},
	"trakt": {"rear": 0.93, "tail": 0.18, "hop": 0.14, "gear": 1.05, "sound": {"tone": 1.0, "turbo": 0.12, "pitch": 0.96}},
	"klin": {"steer": 1.12, "lean": 0.68, "brake": 1.12, "soft": 1.3, "drag": 0.9, "sound": {"turbo": 0.16, "tone": 1.25}},
	"szlak_s": {"steer": 1.08, "brake": 1.08, "lean": 0.85, "gear": 1.04, "sound": {"tone": 0.92, "turbo": 0.08}},
	"szlak_x": {"torque": 1.06, "inertia": 1.18, "brake": 1.12, "soft": 0.95, "sound": {"tone": 0.85, "turbo": 0.2, "pitch": 0.9}},
	"perla": {"soft": 0.52, "lean": 1.7, "grip": 0.95, "steer": 0.82, "brake": 0.9, "sound": {"tone": 0.6, "quiet": 2.0}},
	"morawa": {"lean": 1.0, "gear": 0.98, "brake": 1.02, "sound": {"tone": 1.05, "turbo": 0.07}},
	"morawa_rs": {"grip": 1.06, "brake": 1.18, "lean": 0.55, "soft": 1.55, "gear": 1.1, "sound": {"turbo": 0.3, "tone": 1.4, "lump": 0.14}},
	"smuga": {"drag": 0.85, "gear": 0.82, "steer": 0.96, "sound": {"tone": 0.9, "turbo": 0.1, "pitch": 1.06}},
	"luk": {"steer": 1.2, "brake": 1.1, "lean": 0.7, "rear": 1.03, "sound": {"turbo": 0.22, "tone": 1.15}},
	"grot": {"rear": 0.9, "hop": 0.2, "tail": 0.14, "gear": 0.9, "steer": 0.9, "sound": {"pitch": 0.86, "tone": 0.72, "lump": 0.35}},
	"zar": {"rear": 0.88, "hop": 0.5, "brake": 0.78, "lean": 1.25, "sound": {"pitch": 0.82, "tone": 0.62, "lump": 0.6}},
	"zar_am": {"rear": 0.9, "hop": 0.36, "soft": 0.68, "lean": 1.35, "gear": 0.86, "brake": 0.88, "sound": {"pitch": 0.9, "tone": 0.78, "lump": 0.48}},
	"iskra": {"hop": 0.16, "torque": 1.06, "gear": 1.08, "lean": 1.15, "sound": {"turbo": 0.26, "tone": 1.1}},
	"bawaria": {"soft": 0.8, "brake": 1.15, "inertia": 1.12, "sound": {"tone": 0.55, "quiet": 3.0, "pitch": 0.9}},
	"wektor": {"gear": 0.9, "steer": 0.96, "sound": {"tone": 0.95, "whine": 0.04, "pitch": 0.98}},
	"kropka": {"steer": 1.16, "rear": 0.97, "lean": 1.1, "brake": 0.96, "sound": {"pitch": 1.1, "tone": 1.05}},
	"szosa": {"gear": 0.8, "inertia": 1.1, "steer": 0.88, "rear": 1.08, "sound": {"tone": 0.82, "pitch": 1.02, "whine": 0.1}},
	"stolica_gt": {"grip": 1.06, "brake": 1.2, "lean": 0.75, "soft": 1.2, "sound": {"pitch": 0.94, "tone": 0.9, "lump": 0.22}},
	"pickup": {"hop": 0.3, "rear": 0.93, "tail": 0.14, "brake": 0.88, "soft": 1.3, "sound": {"rattle": 1.2, "turbo": 0.14}},
	"van_small": {"lean": 1.35, "steer": 1.05, "brake": 0.92, "torque": 0.9, "sound": {"rattle": 1.1, "turbo": 0.1, "pitch": 1.08}},
	"van": {"torque": 0.7, "gear": 0.9, "lean": 1.5, "brake": 0.8, "steer": 0.85, "sound": {"turbo": 0.2, "rattle": 1.15}},
	"minibus": {"torque": 0.8, "lean": 1.4, "inertia": 1.16, "brake": 0.85, "sound": {"turbo": 0.12, "tone": 0.85}},
	"high_van": {"torque": 0.72, "lean": 1.85, "grip": 0.93, "brake": 0.86, "sound": {"turbo": 0.24, "pitch": 1.06}},
	"camper": {"torque": 0.62, "lean": 2.1, "soft": 0.6, "brake": 0.7, "steer": 0.74, "gear": 0.95, "sound": {"rattle": 1.35, "pitch": 0.92}},
	"box_truck": {"brake": 0.8, "lean": 1.3, "sound": {"turbo": 0.26}},
	"flatbed": {"hop": 0.22, "rear": 0.95, "brake": 0.86, "soft": 1.3, "sound": {"whine": 0.22, "pitch": 1.08}},
	"recovery": {"inertia": 1.22, "soft": 1.2, "steer": 0.9, "torque": 1.1, "sound": {"whine": 0.28, "tone": 0.85}},
	"tipper": {"brake": 0.74, "soft": 1.5, "sound": {"rattle": 1.7, "lump": 0.22, "pitch": 0.9}},
	"timber": {"brake": 0.64, "steer": 0.72, "lock": 0.9, "sound": {"tone": 0.55, "lump": 0.28, "turbo": 0.18, "pitch": 0.8}},
	"curtain": {"lean": 1.8, "brake": 0.82, "inertia": 1.15, "sound": {"whine": 0.16, "turbo": 0.18, "tone": 0.8}},
	"tanker": {"lean": 1.7, "soft": 0.55, "brake": 0.72, "grip": 0.93, "sound": {"tone": 0.7, "turbo": 0.14, "pitch": 0.86}},
	"fire_truck": {"torque": 1.22, "brake": 1.05, "lean": 1.2, "sound": {"pitch": 1.15, "turbo": 0.3, "tone": 1.1}},
	"garbage": {"torque": 0.8, "steer": 1.15, "brake": 0.9, "sound": {"rattle": 2.0, "whine": 0.32, "pitch": 0.92}},
	"bus": {"lean": 1.35, "soft": 0.55, "brake": 0.8, "steer": 0.92, "sound": {"turbo": 0.2, "tone": 0.68, "pitch": 0.96}},
	"tractor_old": {"steer": 1.3, "hop": 0.2, "brake": 0.7, "soft": 1.8, "sound": {"pitch": 0.66, "lump": 0.8, "rattle": 1.9}},
	"tractor_big": {"brake": 0.8, "soft": 1.6, "sound": {"pitch": 0.82, "lump": 0.4, "turbo": 0.3, "whine": 0.2}},
	"moto_sport": {"brake": 1.1, "sound": {"pitch": 1.1, "tone": 1.5}},
	"moto_old": {"brake": 0.7, "steer": 0.85, "torque": 0.94, "sound": {"pitch": 0.92, "lump": 0.5, "tone": 0.85}},
	"junak": {"brake": 0.62, "steer": 0.76, "gear": 0.9, "sound": {"pitch": 0.78, "lump": 0.75, "tone": 0.7, "whine": 0.1}},
	"scooter": {"brake": 0.8, "sound": {"pitch": 1.22, "rattle": 1.3}},
}


static func apply(id: String, s: Dictionary) -> void:
	if not TABLE.has(id):
		return
	var t: Dictionary = TABLE[id]
	var p: Dictionary = s["phys"]
	for pair: Array in [["tire_mu", "grip", 1.25], ["rear_grip_factor", "rear", 1.05], ["brake_torque_force", "brake", 15000.0],
			["steer_rate", "steer", 3.2], ["steer_return", "steer", 5.0], ["steer_max", "lock", 0.62], ["final_drive", "gear", 3.9],
			["peak_torque", "torque", 225.0], ["drag_coef", "drag", 0.42], ["yaw_inertia_k", "inertia", 1.05]]:
		if t.has(pair[1]):
			p[pair[0]] = float(p.get(pair[0], pair[2])) * float(t[pair[1]])
	for key: String in ["tail", "hop", "lean", "soft"]:
		if t.has(key):
			p["quirk_" + key] = float(t[key])
	var engine: Dictionary = (s["engine"] as Dictionary).duplicate()
	if t.get("two_stroke", false):
		engine["sound"] = "two_stroke"
	engine["tune"] = t.get("sound", {})
	s["engine"] = engine
