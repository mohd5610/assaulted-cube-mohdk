extends SceneTree
## Dev tool: report mapmodels in a map whose meshes resolve to no skin texture.

func _init() -> void:
	var map_name: String = OS.get_cmdline_user_args()[0]
	var m := ACMap.new()
	m.load_file("res://assets/maps/" + map_name + ".acmap")
	var seen := {}
	var unresolved := {}
	var total := 0
	for mm in m.resolved_mapmodels:
		var mm_name: String = str(mm["name"])
		if seen.has(mm_name):
			continue
		seen[mm_name] = true
		total += 1
		var dir := "res://assets/models/mapmodels/" + mm_name
		var md3_file := "tris.md3"
		if FileAccess.file_exists(dir + "/md3.cfg"):
			for raw in FileAccess.get_file_as_string(dir + "/md3.cfg").split("\n"):
				var p := raw.strip_edges().split(" ", false)
				if p.size() >= 2 and p[0] == "md3load":
					md3_file = p[1]
		if not FileAccess.file_exists(dir + "/" + md3_file):
			unresolved[mm_name + " (missing md3)"] = 1
			continue
		var md := MD3Loader.load_model(dir + "/" + md3_file, dir, "skin.jpg", Color(1, 1, 1))
		if not bool(md["ok"]):
			unresolved[mm_name + " (load fail)"] = 1
			continue
		var node: Node3D = md["node"]
		for c in node.get_children():
			if c is MeshInstance3D:
				var mi := c as MeshInstance3D
				var mat := mi.get_active_material(0) as StandardMaterial3D
				if mat != null and mat.albedo_texture == null:
					unresolved[mm_name + "/" + c.name] = 1
	print("MM total=", total, " unresolved=", unresolved.size())
	var keys := unresolved.keys()
	keys.sort()
	for k in keys.slice(0, 40):
		print("  NO SKIN: ", k)
	quit()
