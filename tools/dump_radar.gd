extends SceneTree
## Dev tool: dump the generated radar map texture for a map and print pickup/model info.

func _init() -> void:
	var m := ACMap.new()
	var mp := "res://assets/maps/ac_desert.acmap"
	m.load_file(mp)
	print("map ssize=", m.ssize, " light_ok=", m.light_ok, " items=", m.items.size(), " spawns=", m.spawns.size())
	var n: int = m.ssize
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var avg := {}
	for cy in n:
		for cx in n:
			var i: int = cy * n + cx
			var t: int = m.types[i]
			if t == ACMap.TYPE_SOLID or t == ACMap.TYPE_SEMISOLID:
				img.set_pixel(cx, cy, Color(0.03, 0.03, 0.03, 1.0))
				continue
			var lc: Color = m.cell_light(cx, cy)
			var slot: int = m.ftex[i]
			if not avg.has(slot):
				var tex: Texture2D = m.get_texture(slot)
				var c := Color(0.62, 0.5, 0.38)
				if tex != null:
					var im: Image = tex.get_image()
					if im != null:
						if im.is_compressed():
							im.decompress()
						c = im.get_pixel(im.get_width() / 2, im.get_height() / 2)
				avg[slot] = c
			var base: Color = avg[slot]
			img.set_pixel(cx, cy, Color(clampf(lc.r * 2.2 + 0.06, 0.03, 1.0) * base.r, clampf(lc.g * 2.2 + 0.06, 0.03, 1.0) * base.g, clampf(lc.b * 2.2 + 0.06, 0.03, 1.0) * base.b, 1.0))
	img.resize(n * 4, n * 4, Image.INTERPOLATE_NEAREST)
	img.save_png("/tmp/acshots/radar_dump.png")
	print("spawn0=", m.spawns[0])
	for it in m.items:
		print("item ", it["type"], " pos=", it["pos"])
	quit()
