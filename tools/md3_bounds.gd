extends SceneTree
## Dev tool: print model-space AABB (Godot coords) for weapon/pickup models.

func _init() -> void:
	var guns := ["knife", "assault"]
	for g: String in guns:
		var dir: String = "res://assets/models/weapons/" + g
		var md: Dictionary = MD3Loader.load_model(dir + "/tris_high.md3", dir, "", Color(1, 1, 1))
		var bb: AABB = md["aabb"]
		print("WEAPON ", g, " ok=", md["ok"], " min=", bb.position, " size=", bb.size)
	for p: String in ["health", "pistolclips", "nade", "ammobox", "helmet", "kevlar", "akimbo"]:
		var dir2: String = "res://assets/models/pickups/" + p
		var md2: Dictionary = MD3Loader.load_model(dir2 + "/" + p + ".md3", dir2, "skin.jpg", Color(1, 1, 1))
		var bb2: AABB = md2["aabb"]
		print("PICKUP ", p, " ok=", md2["ok"], " min=", bb2.position, " size=", bb2.size)
	quit()
