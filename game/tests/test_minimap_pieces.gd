extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _sample(map: Minimap, point: Vector2) -> Array[Color]:
	var colors: Array[Color] = []
	for piece in map._pieces:
		for clip in piece.clips:
			if clip.has_point(point):
				var pixel := Vector2i(piece._world_to_tex(point).floor())
				colors.append(piece.tex.get_image().get_pixelv(pixel))
	return colors


func _run() -> void:
	var map := Minimap.new()
	var a := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	a.fill(Color.RED)
	var b := Image.create_empty(10, 10, false, Image.FORMAT_RGBA8)
	b.fill(Color.BLUE)
	b.set_pixel(7, 4, Color.CYAN)
	map.setup_pieces([
		{
			"texture": ImageTexture.create_from_image(a), "own": Rect2(0, 0, 10, 10),
			"info": {"minimap": {"origin": [0, 0], "mpp": 1.0}, "centers": [
				{"name": "Shared", "pos": [4, 5], "kind": "city"},
				{"name": "Village", "pos": [1, 1], "kind": "village"},
			]},
		},
		{
			"texture": ImageTexture.create_from_image(b), "own": Rect2(6, 0, 12, 10),
			"info": {"minimap": {"origin": [1, -3], "mpp": 2.0}, "centers": [
				{"name": "Shared", "pos": [5, 5], "kind": "city"},
				{"name": "Shared", "pos": [16, 5], "kind": "town"},
				{"name": "Other", "pos": [17, 7], "kind": "town"},
			]},
		},
	])
	_expect(_sample(map, Vector2(16, 6)) == [Color.CYAN], "sample piece B using its origin and mpp")
	_expect(_sample(map, Vector2(8, 6)) == [Color.RED], "draw only piece A in the overlap")
	_expect(_sample(map, Vector2(11, 6)) == [Color.BLUE], "clip piece A's texture margin")
	_expect(_sample(map, Vector2(19, 6)).is_empty(), "clip piece B's texture margin")
	_expect(map.labels == [
		["Shared", Vector2(4, 5), "city"],
		["Shared", Vector2(16, 5), "town"],
		["Other", Vector2(17, 7), "town"],
	], "merge nearby labels with the same name and retain distinct towns")
	var road_color := Color8(232, 228, 216)
	_expect(map.apply_road_edits({"merged": {"edges": [
		{"ov": true, "pts": [[2, 4], [17, 4]], "w": 3.0},
	]}}), "apply a road edit across both pieces")
	_expect(_sample(map, Vector2(8, 4)) == [road_color], "paint the edit on piece A")
	_expect(_sample(map, Vector2(16, 4)) == [road_color], "paint the edit on piece B")
	map.free()
	if failures == 0:
		print("PASS: minimap pieces")
	quit(0 if failures == 0 else 1)
