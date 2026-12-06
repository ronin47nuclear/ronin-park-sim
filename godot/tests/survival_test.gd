extends SceneTree
## Prueba headless de la Isla en Supervivencia:
##   godot --headless --fixed-fps 60 --path . -s res://tests/survival_test.gd
## Construir cuesta materiales, el equipo tala lo marcado, se recoge a mano, se craftea, hay hambre,
## la lanza salva a la figurita y todo vuelve al cargar.

const PATH := "user://reserva_survtest.sav"
var m: Node
var t := 0.0
var phase := 0
var fails: Array[String] = []
var tree_e: Array = []
var wood0 := 0
var snap := {}


func _initialize() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	Demo.reserve_save_path = PATH
	Demo.reserve_continue = false
	Demo.reserve_creative = false
	Demo.mode = "reserva"
	Demo.coins = 0
	Demo.reserve_seed = 777
	Demo.reserve_size = 160
	m = load("res://scenes/reserva.tscn").instantiate()
	root.add_child(m)


func _check(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FALLA ") + msg)
	if not ok:
		fails.append(msg)


func _process(delta: float) -> bool:
	t += delta
	match phase:
		0:
			if t > 2.0:
				_check(m.survival(), "la isla nueva está en Supervivencia")
				var w0: int = m.mats["madera"]
				m.tool = "pieza:pared"
				m._build_at(m.clamp_to_map(m.island.camp + Vector3(-6, 0, 8)))
				_check(m.pieces.size() == 1 and int(m.mats["madera"]) == w0 - 2, "una pared cuesta 2 de madera")
				var types := ["frondoso", "conifera"]
				tree_e = m.island.nearest_plant(m.island.camp, 60.0, types)
				_check(not tree_e.is_empty(), "hay un árbol cerca del campamento")
				wood0 = m.mats["madera"]
				m.tool = "recolectar"
				m._mark_area(m.island.plant_pos(tree_e[0], tree_e[1]))
				_check(m._find_mark(tree_e[0], tree_e[1]) >= 0, "se marca el árbol para talar")
				m.tool = ""
				phase = 1
				t = 0.0
		1:
			if not m.island.plant_alive(tree_e[0], tree_e[1]) or t > 60.0:
				var p: Vector3 = m.island.plant_pos(tree_e[0], tree_e[1])
				_check(not m.island.plant_alive(tree_e[0], tree_e[1]), "el equipo tala el árbol marcado (%.0f s)" % t)
				_check(int(m.mats["madera"]) > wood0, "suma madera (%d)" % m.mats["madera"])
				_check(not m.island.trunks.has(m.island.idx(p)), "el tronco ya no estorba")
				# a mano
				var f: Figurita = m.figures[0]
				var near: Array = m.island.nearest_plant(f.pos, 80.0, m.HARVEST.keys())
				m.possess(f)
				f.pos = m.island.plant_pos(near[0], near[1]) + Vector3(0.6, 0, 0)
				var tot0 := 0
				for k in m.mats:
					tot0 += int(m.mats[k])
				m.hand_harvest()
				var tot1 := 0
				for k in m.mats:
					tot1 += int(m.mats[k])
				_check(tot1 > tot0 and not m.island.plant_alive(near[0], near[1]), "G recoge a mano lo que está al lado")
				# crafteo
				m.mats["madera"] = 20
				m.mats["piedra"] = 20
				m.mats["fibra"] = 20
				_check(m.craft("hacha") and m.craft("lanza") and int(m.tools_owned["hacha"]) == 1, "la mesa de trabajo fabrica herramientas")
				# lanza
				var d: WildDino = m.wild[0]
				var herd: Dictionary = {}
				for h in m.herds:
					if d in h["members"]:
						herd = h
				m.kill_figure(f, d, herd)
				_check(f in m.figures and int(m.tools_owned["lanza"]) == 0, "la lanza salva a la figurita metida (y se rompe)")
				# hambre
				m.mats["comida"] = 0
				m._eat_t = m.EAT_EVERY
				m._survival_tick(0.0)
				_check(m._hungry, "sin comida el equipo pasa hambre")
				m.mats["comida"] = 50
				m._eat_t = m.EAT_EVERY
				m._survival_tick(0.0)
				_check(not m._hungry, "con bayas vuelven a comer")
				snap = {"mats": m.mats.duplicate(), "harv": m.island.harvested.size()}
				_check(m.save_game(), "guarda la partida")
				m.queue_free()
				phase = 2
				t = 0.0
		2:
			if t > 0.2:
				Demo.reserve_continue = true
				m = load("res://scenes/reserva.tscn").instantiate()
				root.add_child(m)
				phase = 3
				t = 0.0
		3:
			if t > 0.3:
				_check(not m.island.plant_alive(tree_e[0], tree_e[1]), "el árbol talado sigue talado al cargar")
				_check(m.island.harvested.size() == snap["harv"], "todas las plantas recolectadas vuelven así (%d)" % m.island.harvested.size())
				_check(int(m.mats["comida"]) == int(snap["mats"]["comida"]) and int(m.mats["madera"]) == int(snap["mats"]["madera"]), "los materiales vuelven al cargar")
				_check(int(m.tools_owned.get("hacha", 0)) == 1, "las herramientas vuelven al cargar")
				print("RESULTADO: " + ("OK" if fails.is_empty() else "FALLA (%d)" % fails.size()))
				quit(0 if fails.is_empty() else 1)
	return false
