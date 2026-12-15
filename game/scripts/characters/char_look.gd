class_name CharLook
extends RefCounted

enum Hair { BALD, SHORT, LONG, BUN, CAP, HAT }
enum Arms { FREE, POCKETS, TEXTING, BEHIND }
enum Lower { NONE, SKIRT, COAT }

const SKINS := [
	Color(0.96, 0.8, 0.68), Color(0.9, 0.72, 0.58), Color(0.84, 0.64, 0.5), Color(0.72, 0.52, 0.38),
	Color(0.55, 0.38, 0.27), Color(0.4, 0.27, 0.19),
]
const HAIRS := [
	Color(0.12, 0.09, 0.07), Color(0.25, 0.16, 0.09), Color(0.42, 0.28, 0.15), Color(0.7, 0.55, 0.3),
	Color(0.85, 0.75, 0.5), Color(0.5, 0.22, 0.1), Color(0.55, 0.55, 0.55), Color(0.85, 0.85, 0.83),
]
const JACKETS := [
	Color(0.22, 0.26, 0.32), Color(0.45, 0.16, 0.14), Color(0.2, 0.34, 0.24), Color(0.52, 0.46, 0.36),
	Color(0.15, 0.15, 0.17), Color(0.6, 0.58, 0.55), Color(0.3, 0.22, 0.38), Color(0.62, 0.46, 0.16),
	Color(0.18, 0.3, 0.48), Color(0.55, 0.3, 0.32), Color(0.75, 0.72, 0.62), Color(0.36, 0.4, 0.22),
	Color(0.68, 0.2, 0.3), Color(0.2, 0.45, 0.5),
]
const TROUSERS := [
	Color(0.16, 0.18, 0.24), Color(0.12, 0.12, 0.13), Color(0.3, 0.32, 0.36), Color(0.4, 0.34, 0.24),
	Color(0.22, 0.28, 0.4), Color(0.45, 0.42, 0.38), Color(0.28, 0.22, 0.18),
]
const SHOES := [Color(0.08, 0.07, 0.07), Color(0.3, 0.2, 0.12), Color(0.85, 0.85, 0.82), Color(0.2, 0.2, 0.24)]
const VIS := 1.6
const GAIT_CAD := 0.5

var height := 1.75
var fem := false
var arms := Arms.FREE
var lower := Lower.NONE
var bag := false
var bag_color := Color(0.85, 0.85, 0.8)
var shoulders := 1.0
var hips := 1.0
var limbs := 1.0
var belly := 0.0
var head_size := 1.0
var age := 0.4
var skin := Color(0.9, 0.72, 0.58)
var hair := Color(0.25, 0.16, 0.09)
var hair_style := Hair.SHORT
var jacket := Color(0.22, 0.26, 0.32)
var trousers := Color(0.16, 0.18, 0.24)
var shoes := Color(0.08, 0.07, 0.07)
var hat := Color(0.1, 0.1, 0.12)
var short_sleeves := false
var backpack := false
var pack_color := Color(0.3, 0.3, 0.32)

var stride := 1.0
var bounce := 1.0
var arm_swing := 1.0
var posture := 0.0
var energy := 1.0
var curiosity := 0.5
var nervous := 0.3
var friendly := 0.5
var asym := 0.0
var pace := 1.0


static func _pick(rng: RandomNumberGenerator, arr: Array) -> Color:
	return arr[rng.randi() % arr.size()]


static func _q(v: float, step: float) -> float:
	return snappedf(v, step)


static func random(rng: RandomNumberGenerator) -> CharLook:
	var l := CharLook.new()
	l.age = rng.randf()
	l.fem = rng.randf() < 0.5
	var mean_h := 1.65 if l.fem else 1.79
	l.height = _q(clampf(rng.randfn(mean_h, 0.07) - maxf(l.age - 0.75, 0.0) * 0.2, 1.5, 1.98), 0.04)
	l.shoulders = _q(rng.randf_range(0.84, 0.98) if l.fem else rng.randf_range(0.96, 1.14), 0.06)
	l.hips = _q(rng.randf_range(1.02, 1.16) if l.fem else rng.randf_range(0.9, 1.04), 0.06)
	l.limbs = _q(rng.randf_range(0.9, 1.15), 0.08)
	l.belly = _q(clampf(rng.randfn(0.15 + l.age * 0.25, 0.25), 0.0, 1.0), 0.25)
	l.head_size = _q(rng.randf_range(0.95, 1.08), 0.05)
	l.skin = _pick(rng, SKINS)
	l.hair = _pick(rng, HAIRS.slice(0, 6))
	if l.age > 0.7 and rng.randf() < 0.7:
		l.hair = _pick(rng, HAIRS.slice(6))
	var hs := rng.randf()
	if l.fem:
		hs = 0.35 + rng.randf() * 0.65
		if hs < 0.5:
			hs = 0.3
		elif hs < 0.62:
			hs = 0.6
	if hs < (0.0 if l.fem else 0.08 + l.age * 0.12):
		l.hair_style = Hair.BALD
	elif hs < 0.5:
		l.hair_style = Hair.SHORT
	elif hs < 0.72:
		l.hair_style = Hair.LONG
	elif hs < 0.8:
		l.hair_style = Hair.BUN
	elif hs < 0.93:
		l.hair_style = Hair.CAP
	else:
		l.hair_style = Hair.HAT
	l.jacket = _pick(rng, JACKETS)
	l.trousers = _pick(rng, TROUSERS)
	l.shoes = _pick(rng, SHOES)
	l.hat = _pick(rng, JACKETS).darkened(0.25)
	l.short_sleeves = rng.randf() < 0.15
	l.backpack = l.age < 0.5 and rng.randf() < 0.25
	l.pack_color = _pick(rng, JACKETS).darkened(0.1)
	var lw := rng.randf()
	if l.fem and lw < 0.3:
		l.lower = Lower.SKIRT
	elif lw > (0.7 - l.age * 0.25):
		l.lower = Lower.COAT
	l.bag = rng.randf() < 0.12 + l.age * 0.12
	l.bag_color = Color(0.9, 0.9, 0.86) if rng.randf() < 0.5 else _pick(rng, JACKETS).lightened(0.2)
	var ar := rng.randf()
	if l.age > 0.7 and ar < 0.35:
		l.arms = Arms.BEHIND
	elif l.age < 0.45 and ar < 0.16:
		l.arms = Arms.TEXTING
	elif ar > 0.78:
		l.arms = Arms.POCKETS
	l.stride = rng.randf_range(0.88, 1.12) * (1.0 - maxf(l.age - 0.6, 0.0) * 0.4)
	l.bounce = rng.randf_range(0.8, 1.2) * (1.0 - l.age * 0.4)
	l.arm_swing = rng.randf_range(0.5, 1.4)
	l.posture = clampf(rng.randfn(0.0, 0.45) - maxf(l.age - 0.6, 0.0), -1.0, 1.0)
	l.energy = rng.randf_range(0.6, 1.4) * (1.1 - l.age * 0.4)
	l.curiosity = rng.randf()
	l.nervous = rng.randf()
	l.friendly = rng.randf()
	l.derive_traits()
	return l


static func uniform(jacket_col: Color, cap_col: Color, rng: RandomNumberGenerator) -> CharLook:
	var l := random(rng)
	l.age = rng.randf_range(0.2, 0.55)
	l.height = _q(rng.randf_range(1.72, 1.9), 0.04)
	l.shoulders = _q(rng.randf_range(1.02, 1.18), 0.08)
	l.belly = _q(rng.randf_range(0.0, 0.4), 0.25)
	l.jacket = jacket_col
	l.trousers = jacket_col.darkened(0.25)
	l.shoes = SHOES[0]
	l.short_sleeves = false
	l.backpack = false
	l.bag = false
	l.lower = Lower.NONE
	l.arms = Arms.FREE
	if cap_col.a > 0.0:
		l.hair_style = Hair.CAP
		l.hat = cap_col
	elif l.hair_style == Hair.CAP or l.hair_style == Hair.HAT:
		l.hair_style = Hair.SHORT
	l.posture = absf(l.posture) * 0.6 + 0.2
	return l


static func hero() -> CharLook:
	var l := CharLook.new()
	l.height = 1.8
	l.shoulders = 1.1
	l.hips = 1.0
	l.limbs = 1.0
	l.belly = 0.0
	l.age = 0.3
	l.skin = SKINS[1]
	l.hair = HAIRS[0]
	l.hair_style = Hair.SHORT
	l.lower = Lower.COAT
	l.jacket = Color(0.22, 0.26, 0.32)
	l.trousers = Color(0.12, 0.12, 0.14)
	l.shoes = SHOES[1]
	l.stride = 1.05
	l.bounce = 0.9
	l.arm_swing = 1.0
	l.posture = 0.3
	l.energy = 1.1
	l.curiosity = 0.6
	l.nervous = 0.2
	l.friendly = 0.5
	l.asym = 0.03
	return l


func derive_traits() -> void:
	var h := hash("%s|%.2f|%.2f|%.2f|%.2f" % [key(), stride, arm_swing, energy, posture])
	asym = (float(h & 0xff) / 255.0 - 0.5) * 0.24
	pace = 0.92 + float((h >> 8) & 0xff) / 255.0 * 0.16


func body_scale() -> float:
	return height / 1.75 * VIS


func key() -> String:
	return "%d_%d_%d_%s_%.2f_%.2f_%.2f_%.2f_%.2f_%.2f_%d_%s_%s_%s_%s_%s_%s_%d_%d_%s" % [int(fem), lower, int(bag), bag_color.to_html(false),
		height, shoulders, hips, limbs, belly, head_size, hair_style,
		skin.to_html(false), hair.to_html(false), jacket.to_html(false), trousers.to_html(false),
		shoes.to_html(false), hat.to_html(false), int(short_sleeves), int(backpack), pack_color.to_html(false)]
