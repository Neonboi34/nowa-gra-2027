extends SceneTree

const DIR := "res://data/worlds/normal/podlasie_south/chunks/"


func _load(kx: int, kz: int) -> void:
	var path := DIR + "c_%d_%d.json.gz" % [kx, kz]
	if not FileAccess.file_exists(path):
		return
	var raw := FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	var data: Dictionary = JSON.parse_string(raw.get_string_from_utf8())
	var idx := Sight.build_index(data.get("buildings", []), data["origin"])
	Sight.register(Vector2i(kx, kz), 1, idx)


func _bench(name: String, e: Vector2) -> void:
	var c := Vector2i(floori(e.x / 256.0), floori(e.y / 256.0))
	Sight.clear()
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			_load(c.x + dx, c.y + dz)
	for r in [60.0, 100.0, 150.0]:
		for cull in [true, false]:
			Sight.cull_cells = cull
			Sight.compute(e, r)
			var t0 := Time.get_ticks_usec()
			for i in 20:
				Sight.compute(e + Vector2(i * 0.05, 0.0), r)
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 20.0
			print("%s r=%d cull=%s: %.2f ms, seen %d" % [name, int(r), str(cull), ms, Sight.seen.size()])
	Sight.cull_cells = true


func _init() -> void:
	_bench("square", Vector2(12348.78, -2865.31))
	_bench("sklodowskiej", Vector2(12412.32, -2800.24))
	quit(0)
