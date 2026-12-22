extends SceneTree

func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	var small := OS.get_cmdline_user_args().has("--brzdac")
	cam.size = 8.65 if small else 35.0
	cam.position = Vector3(0, 25, 40)
	if small:
		cam.position = Vector3(0, 14, 40)
	cam.look_at(Vector3(0, 0.79 if small else 1.0, 0))
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-52, 35, 0)
	sun.shadow_enabled = true
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.scale = Vector3.ONE * 45
	root.add_child(ground)
	var cars: Array[Vehicle] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	if OS.get_cmdline_user_args().has("--fleet14"):
		await _fleet14(cam,rng)
		quit()
		return
	if OS.get_cmdline_user_args().has("--other"):
		await _other_models(cam,rng)
		quit()
		return
	if OS.get_cmdline_user_args().has("--shapes"):
		await _shapes(cam, rng)
		quit()
		return
	if small:
		for i in 2:
			var car := VehicleFactory.make("brzdac", rng, "", Color("#eb5020"), 0)
			car.freeze = true
			car.wear = Vector4.ZERO
			car.position.x = (i - 0.5) * 4.12
			car.rotation.y = 2.44 if i == 0 else -0.81
			root.add_child(car)
		await _save_view("brzdac")
		quit()
		return
	for n in range(1,4):
		if not OS.get_cmdline_user_args().has("--series%d" % n):
			continue
		var ids := [["brzdac", "zuk_a", "zar"], ["polo", "szlak_s", "sport"], ["klin", "szlak", "szlak_x"]]
		var colors := [["#eb5020", "#efb627", "#292f40"], ["#a81628", "#294e78", "#df382c"], ["#246aa0", "#235549", "#923748"]]
		cam.size = 15.9
		for i in 3:
			var id: String = ids[n-1][i]
			var color := Color.from_string(colors[n-1][i], Color.WHITE)
			var v := VehicleFactory.make(id, rng, "", color, 0)
			v.freeze = true
			v.wear = Vector4.ZERO
			v.position.x = (i - 1) * 5.0 - (0.4 if n == 1 else 0.0)
			root.add_child(v)
			cars.append(v)
		for view in ["front", "rear", "doors", "top"]:
			for v in cars:
				v.rotation.y = {"front": 2.44, "rear": -0.81, "doors": 2.25, "top": PI}[view]
				v.set_entry_door(1.05 if view == "doors" else 0.0)
			if view == "top":
				cam.position = Vector3(0, 20, 0.01)
				cam.look_at(Vector3.ZERO)
			await _save_view(view if n == 1 else "series%d-%s" % [n,view])
		quit()
		return
	for id: String in VehicleBody.COACHWORK:
		var number = VehicleBody.COACHWORK[id]
		if number is not int or number < 4 or number > 13:
			continue
		var i := cars.size()
		var paint := Color.from_string(PAINT[id], Color.WHITE)
		var v := VehicleFactory.make(id, rng, "", paint, 0)
		v.freeze = true
		v.wear = Vector4.ZERO
		v.position = Vector3((i % 6 - 2.5) * 5.65, 0, (floori(i / 6.0) - 2) * 9.0)
		root.add_child(v)
		cars.append(v)
	for view in ["front", "rear", "doors"]:
		for v in cars:
			v.rotation.y = {"front": 3.87, "rear": -0.79, "doors": 2.3}[view]
			v.set_entry_door(1.05 if view == "doors" else 0.0)
		await _save_view("series4-13-" + view)
	quit()


func _fleet14(cam: Camera3D, rng: RandomNumberGenerator) -> void:
	var cars: Array[Vehicle] = []
	var aspect := root.get_visible_rect().size.aspect()
	for id: String in VehicleBody.COACHWORK:
		var series: Variant = VehicleBody.COACHWORK[id]
		if series is not int or series < 14:
			continue
		var v := VehicleFactory.make(id, rng, "", Color.from_string(PAINT[id], Color.WHITE), 0)
		v.freeze = true
		v.wear = Vector4.ZERO
		root.add_child(v)
		cars.append(v)
	for view: String in ["front", "rear", "doors", "top"]:
		var top := view == "top"
		cam.size = maxf(23.8, 18.9*aspect) if top else maxf(29.5, 17.1*aspect)
		cam.position = Vector3(0,40,0.001) if top else Vector3(0,23,40)
		cam.look_at(Vector3(0,0 if top else 1,0))
		for i in cars.size():
			var v := cars[i]
			v.rotation.y = {"front": 3.91, "rear": -0.82, "doors": 2.25, "top": 0.0}[view]
			v.position = Vector3((i%5-(1.5 if i>=10 else 2.0))*(4.6 if top else 5.84), 0,
				(floori(i/5.0)-1)*(6.02 if top else 11.6))
			v.set_entry_door(1.05 if view == "doors" else 0.0)
		await _save_view("series14-18-" + view)
	for v in cars:
		v.queue_free()
	cam.size = maxf(35.4, 27.9*aspect)
	cam.position = Vector3(0,34,40)
	cam.look_at(Vector3(0,1,0))
	var row := 0
	for id: String in ["szlak", "klin", "morawa", "wektor", "iskra", "trakt"]:
		var i := 0
		for livery: String in VehicleModels.spec(id)["liv"]:
			var v := VehicleFactory.make(id, rng, livery, Color.TRANSPARENT, 0)
			v.freeze = true
			v.wear = Vector4.ZERO
			v.rotation.y = 2.39
			v.position = Vector3((i-2.5)*5.8, 0, (row-2)*8.55)
			if row >= 4:
				v.position = Vector3((i-2.5+(row-4)*4)*5.8,0,17.1)
			root.add_child(v)
			i += 1
		row += 1
	for i in 2:
		var v := VehicleFactory.make("szlak" if i == 0 else "klin", rng, "police", Color.TRANSPARENT, 0)
		v.freeze = true
		v.wear = Vector4.ZERO
		v.position = Vector3((i-0.5)*5.8,0,17.1)
		v.rotation.y = 0.83 if i == 0 else 2.25
		root.add_child(v)
		v.set_entry_door(1.05)
	await _save_view("series14-18-liveries")


func _other_models(cam: Camera3D, rng: RandomNumberGenerator) -> void:
	var cars: Array[Vehicle] = []
	for id in VehicleModels.ids():
		if id in VehicleBody.COACHWORK:
			continue
		var v := VehicleFactory.make(id, rng, "", Color("#b2bac2"), 0)
		v.freeze = true
		v.wear = Vector4.ZERO
		root.add_child(v)
		cars.append(v)
	for base in [true, false]:
		if not base and cars.all(func(car: Vehicle) -> bool: return car.model in VehicleModels.BASE_IDS):
			continue
		var i := 0
		var cols := 8 if base else 7
		var spacing := 4.83 if base else 3.3
		cam.size = 39 if base else 23.3
		cam.position = Vector3(0,40,0.001)
		cam.look_at(Vector3.ZERO)
		for v in cars:
			v.visible = (v.model in VehicleModels.BASE_IDS) == base
			if not v.visible:
				continue
			v.rotation.y = 0.0
			v.position = Vector3((i%cols-(cols-1)*0.5)*spacing,0,(floori(float(i)/cols)-(1.0 if base else 0.5))*(10.3 if base else 7.4))
			i += 1
		await _save_view("base" if base else "local")


func _shapes(cam: Camera3D, rng: RandomNumberGenerator) -> void:
	var pair := ["stolica_gt", "morawa_rs"]
	var neutral := Color("#b2bac2")
	var vehicles: Array[Vehicle] = []
	cam.size = 12.8
	cam.position = Vector3(0, 25, 38)
	cam.look_at(Vector3(0, 0.9, 0))
	for i in 4:
		var v := VehicleFactory.make(pair[i % 2], rng, "", neutral, 0)
		v.freeze = true
		v.wear = Vector4.ZERO
		v.position = Vector3((i % 2 - 0.5) * 6.05, 0, -4.48 if i < 2 else 4.48)
		v.rotation.y = 2.24 if i < 2 else -0.91
		root.add_child(v)
		vehicles.append(v)
	await _save_view("gt-rs")
	for v in vehicles:
		v.queue_free()
	cam.size = 32.5
	cam.position = Vector3(0, 40, 0.001)
	cam.look_at(Vector3.ZERO)
	var i := 0
	for id: String in VehicleBody.COACHWORK:
		var number: Variant = VehicleBody.COACHWORK[id]
		if number is int and number >= 14:
			continue
		var v := VehicleFactory.make(id, rng, "", neutral, 0)
		v.freeze = true
		v.wear = Vector4.ZERO
		v.position = Vector3((i % 10 - 4.5) * 3.2, 0, (floori(i / 10.0) - 1.5) * 6.42)
		root.add_child(v)
		i += 1
	await _save_view("shapes")


func _save_view(label: String) -> void:
	for frame in 6:
		await RenderingServer.frame_post_draw
	var path := "res://../docs/design/coachwork/%s.png" % label
	if root.get_texture().get_image().save_png(path) != OK:
		quit(1)


const PAINT := {
	"bis": "#d47b26", "piatka": "#b53231", "szostka": "#e3bb2c",
	"tik": "#58a190", "lipa": "#266892", "zajac": "#de8c32",
	"beskid": "#dda234", "plus": "#466cb3", "mis": "#9bb854",
	"kant": "#eddfbd", "kant_k": "#92362c", "jamnik": "#254456",
	"borewicz": "#c34a30", "mazur": "#437e6c", "stratos": "#dfae38",
	"mazur_s": "#346194", "mazur_k": "#8b353c", "bursztyn": "#308787",
	"fala": "#338e9c", "fala_s": "#963854", "kropka": "#dfb424",
	"szosa": "#982934", "perla": "#5b778c", "smuga": "#b32536",
	"bawaria": "#234675", "morawa_rs": "#7eb745", "luk": "#978b79",
	"grot": "#b8251f", "zar_am": "#282531", "stolica_gt": "#48769a",
	"morawa": "#49799a", "iskra": "#32a095", "trakt": "#485566",
	"wektor": "#843848", "step": "#275748", "kropla": "#f5d894",
	"odra": "#c8612c", "mewa": "#74b6bf", "bosto": "#dda950",
	"garbuska": "#753637", "stolica": "#497488", "vistula": "#63947c",
	"tarpan": "#b5412a", "puszcza": "#596340",
}
