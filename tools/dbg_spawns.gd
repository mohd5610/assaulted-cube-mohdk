extends SceneTree
## Dev tool: list spawn points with cell light to pick bright viewpoints.

func _init() -> void:
	var m := ACMap.new()
	m.load_file("res://assets/maps/" + OS.get_cmdline_user_args()[0] + ".acmap")
	for i in m.spawns.size():
		var sp: Dictionary = m.spawns[i]
		var c: Vector2i = sp["cell"]
		var lc: Color = m.cell_light(c.x, c.y)
		print("sp ", i, " cell=", c, " yaw=", sp["yaw"], " light=", snappedf(lc.r, 0.01), " type=", m.types[c.y * m.ssize + c.x])
	quit()
