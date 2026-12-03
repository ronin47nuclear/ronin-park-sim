extends SceneTree
## Prueba headless: arma las 5 especies y 20 híbridos al azar, y exporta uno a .glb.
##   godot --headless --path . -s res://tests/build_test.gd
## Imprime "RESULTADO: OK" o "RESULTADO: FALLA".

func _initialize() -> void:
	var ok := true
	var t0 := Time.get_ticks_msec()
	for id in DinoDNA.SPECIES:
		var r := VoxelDinoBuilder.build(DinoDNA.preset(id))
		print("%s: %d tris, %.1f x %.1f x %.1f m" % [id, r["tris"], r["size"].x, r["size"].y, r["size"].z])
		ok = ok and r["tris"] > 100
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var ids: Array = DinoDNA.SPECIES.keys()
	for i in 40:
		var g := DinoDNA.hybrid(ids[rng.randi() % ids.size()], ids[rng.randi() % ids.size()], rng)
		var r := VoxelDinoBuilder.build(g)
		if r["tris"] <= 100:
			print("FALLA híbrido ", g)
			ok = false
	# cada híbrido lleva al menos un rasgo emblemático de cada padre (todos los pares, 5 semillas)
	var faltan := 0
	for a in ids:
		for b in ids:
			for s in 5:
				rng.seed = s
				var g := DinoDNA.hybrid(a, b, rng)
				if not (DinoDNA.has_signature(g, a) and DinoDNA.has_signature(g, b)):
					faltan += 1
					if faltan <= 5:
						print("FALLA rasgo: %s + %s -> %s" % [a, b, g])
	print("rasgos emblemáticos: %d pares x 5 semillas, %d fallas" % [ids.size() * ids.size(), faltan])
	ok = ok and faltan == 0
	var hr := VoxelDinoBuilder.build(DinoDNA.hybrid("raptor", "triceratops", rng))
	var path := OS.get_user_data_dir().path_join("prueba_hibrido.glb")
	var err := VoxelDinoBuilder.save_glb(hr["mesh"], "prueba", path)
	print("glb: ", path, " err=", err)
	ok = ok and err == OK and FileAccess.file_exists(path)
	print("tiempo total %d ms" % (Time.get_ticks_msec() - t0))
	print("RESULTADO: ", "OK" if ok else "FALLA")
	quit()
