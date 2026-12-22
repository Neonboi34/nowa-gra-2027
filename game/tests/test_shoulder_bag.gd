extends SceneTree

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func run() -> void:
	InputSetup.ensure()
	var p := Player.new()
	root.add_child(p)
	p.set_physics_process(false)
	var bag := p.bag
	var chest := p.body.skel.get_bone_global_pose(CharMesh.CHEST)
	var hips := p.body.skel.get_bone_global_pose(CharMesh.HIPS)
	var local: Vector3 = hips.affine_inverse() * (chest * (bag.pouch.position * bag.pouch.get_parent().scale.x))
	check(local.x < 0 and local.z > 0 and local.y < -0.13, "behind left hip")
	bag.update_pose(p.body, Vector3.FORWARD * 5, false, 0.05)
	check(bag.sway.length() > 0.001, "swing")
	for frame in 120:
		bag.update_pose(p.body, Vector3.ZERO, false, 1.0/60)
	check(bag.sway.length() < 0.001, "settled")
	var contacts := 0
	for speed: float in [0.0,1.5,5.0,7.5]:
		p.body._vel = Vector3.FORWARD*speed
		for frame in 120:
			p.body._animate(1.0/60)
			bag.update_pose(p.body,p.body._vel,false,1.0/60)
			var sk := p.body.skel
			var inv := sk.get_bone_global_pose(CharMesh.CHEST).affine_inverse()
			var elbow := inv*sk.get_bone_global_pose(CharMesh.LARM_L)
			var hand := inv*sk.get_bone_global_pose(CharMesh.HAND_L)
			for i in 10:
				var pos := elbow.origin.lerp(hand.origin,i/6.0)/bag.unit if i <= 6 else hand.origin/bag.unit-hand.basis.y*(i-6)*0.046
				var q := bag.pouch.transform.affine_inverse()*pos
				if absf(q.x)<0.19 and absf(q.y)<0.14 and absf(q.z)<0.11:
					contacts += 1
	check(contacts == 0,"sleeve or palm in bag: %d samples"%contacts)
	p.body._vel = Vector3.ZERO
	var toggle := InputEventAction.new()
	toggle.action = "inventory"
	toggle.pressed = true
	p.velocity = Vector3.RIGHT
	p._unhandled_input(toggle)
	check(not p.browsing, "moving")
	p.velocity = Vector3.ZERO
	p._unhandled_input(toggle)
	p._physics_process(0.25)
	check(p.browsing and not p.bag_ui.visible, "opening")
	p._physics_process(0.5)
	check(p.bag_ui.visible and p.body.bag_reach == 1, "opened")
	var inv := p.inventory
	var item := WeaponDefs.PISTOL
	inv.give(WeaponDefs.LEVER, 30)
	check(inv.slots.is_empty() and not inv.fits(WeaponDefs.LEVER, Rect2i(0,0,2,2)), "large weapon stays out of the bag")
	check(inv.fits(item, Rect2i(6,0,2,2)), "free cell")
	inv.slots[WeaponDefs.SMG] = Rect2i(5,0,3,2)
	check(not inv.fits(item, Rect2i(6,0,2,2)), "collision")
	check(not inv.fits(item, Rect2i(7,4,2,2)), "bounds")
	var restored := Inventory.new()
	var data: Dictionary = JSON.parse_string(JSON.stringify(inv.to_dict()))
	restored.from_dict(data)
	check(restored.slots.is_empty() and restored.owned[WeaponDefs.LEVER] and restored.rounds_left(WeaponDefs.LEVER) == 30, "save")
	await process_frame
	await process_frame
	p.take_damage(1.0, {})
	check(not p.browsing and not p.bag_ui.visible, "damage")
	p.free()
	print("Bag failures: ", failures)
	quit(1 if failures else 0)
