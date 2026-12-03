extends SceneTree
## Prueba headless de la maqueta: provoca una fuga y verifica que el equipo la resuelva solo.
##   godot --headless --fixed-fps 60 --path . -s res://tests/maqueta_test.gd
## Beto deja el balde (nadie llena el comedero) y el raptor se enoja: tiene que romper la valla,
## escaparse, y Rulo (red), Tita (llave) y Pía (escoba) tienen que atraparlo, reparar y limpiar.
## Imprime "RESULTADO: OK" o "RESULTADO: FALLA".

const LIMIT := 300.0

var m: Node
var t := 0.0
var started := false


func _initialize() -> void:
	m = load("res://scenes/maqueta.tscn").instantiate()
	root.add_child(m)


func _process(delta: float) -> bool:
	t += delta
	if not started and t > 1.0:
		started = true
		m.figure("Beto").set_accessory("")
		m.eat_feeder()
		m.dino.stress = 100.0
		print("provocando la fuga (t=%.1f)" % t)
	var s: Dictionary = m.stats
	var done: bool = s["breaks"] >= 1 and s["escapes"] >= 1 and s["captures"] >= 1 and s["repairs"] >= 1 and s["cleaned"] >= 1
	if done or t > LIMIT:
		print("t=%.1f s  stats=%s" % [t, s])
		print("dino: ", m.dino.mood())
		for e in m.events:
			print("  · ", e)
		var j: Juice = m.juice
		print("jugo: hit-stops=%d nubes=%d partículas vivas=%d escala=%.2f" % [j.hitstops, j.puffs, j.live_parts(), Engine.time_scale])
		# Hubo golpes, así que tuvo que haber polvo y pausas; y la pausa nunca queda trabada.
		done = done and j.hitstops > 0 and j.puffs > 0 and j.live_parts() <= Juice.MAX_PARTS
		done = done and absf(j.time_base - 1.0) < 0.001
		print("RESULTADO: ", "OK" if done else "FALLA")
		quit()
	return false
