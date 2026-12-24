extends SceneTree
## Dev tool: check pickup visuals.

func _init() -> void:
	for t in [ACMap.ENT_CLIPS, ACMap.ENT_AMMO, ACMap.ENT_GRENADE, ACMap.ENT_HEALTH, ACMap.ENT_HELMET, ACMap.ENT_ARMOUR, ACMap.ENT_AKIMBO]:
		var pk := Pickup.new()
		pk.setup(t, Vector3.ZERO)
		var v: Node3D = pk.get("_visual") as Node3D
		var info := ""
		for c in v.get_children():
			info += str(c.name) + ":" + str(c.get_class()) + " "
		print("PICKUP type=", t, " children=", v.get_child_count(), " ", info)
		pk.free()
	quit()
