extends SceneTree
## Prueba headless del rig: cada especie y 20 híbridos se arman por partes, los voxels no se
## pierden, todas las animaciones corren y la pata que apoya no se hunde ni flota.
##   godot --headless --path . -s res://tests/rig_test.gd

const ANIMS := ["idle", "walk", "run", "eat", "headbutt", "windup", "netted", "carried", "dazed", "sleep"]


func _initialize() -> void:
	var fails := 0
	var genomes := []
	for id in DinoDNA.SPECIES:
		genomes.append([id, DinoDNA.preset(id)])
	var ids := DinoDNA.SPECIES.keys()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		var a: String = ids[rng.randi() % ids.size()]
		var b: String = ids[rng.randi() % ids.size()]
		var g := DinoDNA.hybrid(a, b, rng)
		genomes.append(["%s×%s" % [a, b], g])
	for e in genomes:
		var g: Dictionary = e[1]
		var whole := VoxelDinoBuilder.build(g)
		var rig := DinoRig.new()
		root.add_child(rig)
		rig.build(g)
		var msg := ""
		if not rig.has_bone("head") or not rig.has_bone("body"):
			msg += " falta cabeza/cuerpo;"
		if rig.legs.size() < 2:
			msg += " %d patas;" % rig.legs.size()
		if rig.tails.is_empty():
			msg += " sin cola;"
		if not whole["size"].is_equal_approx(rig.size):
			msg += " tamaño distinto;"
		var worst := 0.0
		for an in ANIMS:
			for f in 24:
				var t := f * 0.1
				rig.pose(an, t, t * 0.8, fmod(t, 1.0), f % 2 == 1)
				if an != "carried" and not rig.flyer and f > 1:
					var dy: float = rig._lowest_foot(rig._prev) + rig.position.y - rig._rest_ground
					worst = maxf(worst, absf(dy))
		if worst > 0.02:
			msg += " pie despegado %.3f m;" % worst
		print("%-28s partes=%2d patas=%d cola=%d tris=%5d (entera %5d)%s" % [e[0], rig.bones.size(),
			rig.legs.size(), rig.tails.size(), rig.tris, whole["tris"], msg])
		if msg != "":
			fails += 1
		rig.free()
	print("RESULTADO ", "OK" if fails == 0 else "FALLAS=%d" % fails)
	quit(1 if fails else 0)
