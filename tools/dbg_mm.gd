extends SceneTree
## Dev tool: list mapmodels near a cell and whether their MD3 + skins resolve.

func _init() -> void:
	var m := ACMap.new()
	m.load_file("res://assets/maps/ac_desert.acmap")
	var sp: Dictionary = m.spawns[0]
	var sc: Vector2i = sp["cell"]
	for mm in m.mapmodels:
		var p: Dictionary = mm["pos"]
		var cx: float = p["x"]
		var cy: float = p["y"]
		if absf(cx - float(sc.x)) < 28.0 and absf(cy - float(sc.y)) < 28.0:
			var d: String = "res://assets/models/mapmodels/" + str(mm["dir"])
			var f: String = str(mm["md3"])
			print("mm dir=", mm["dir"], " md3=", f, " exists=", ResourceLoader.exists(d + "/" + f), " pos=", cx, ",", cy)
	quit()
