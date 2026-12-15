extends SceneTree

const REGION := "res://data/worlds/test/testbed/"
const CHUNKS := ["c_4_0", "c_5_0", "c_4_1", "c_5_1"]
const RUNS := 5


func _init() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGION + "region.json"))
	Terrain.load_region(REGION, info["terrain"])
	var total := 0.0
	for name: String in CHUNKS:
		var raw := FileAccess.get_file_as_bytes(REGION + "chunks/" + name + ".json.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		var data: Dictionary = JSON.parse_string(raw.get_string_from_utf8())
		ChunkBuilder.build(data)
		var times: Array[float] = []
		for i in RUNS:
			var t0 := Time.get_ticks_usec()
			ChunkBuilder.build(data)
			times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		times.sort()
		total += times[RUNS / 2]
		print("%s median %.1f ms (min %.1f max %.1f)" % [name, times[RUNS / 2], times[0], times[RUNS - 1]])
	print("total median %.1f ms" % total)
	quit(0)
