extends SceneTree
## Prueba headless de la isla grande y el modo construir:
##   godot --headless --fixed-fps 60 --path . -s res://tests/build_mode_test.gd
## Isla de 288 m, más dinos, piezas que se colocan, bloquean a los dinos (la puerta solo a ellos),
## se quitan devolviendo la mitad, y vuelven al cargar la partida.

const PATH := "user://reserva_buildtest.sav"
var m: Node
var t := 0.0
var phase := 0
var fails: Array[String] = []
var gen_ms := 0
var n_pieces := 0
var plans0 := 0
var lv_t := 0
var t_p := Vector3.ZERO


func _initialize() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)
	Demo.reserve_save_path = PATH
	Demo.reserve_continue = false
	Demo.mode = "reserva"
	Demo.coins = 0
	Demo.reserve_seed = 5150
	Demo.reserve_size = 288
	Demo.reserve_creative = false
	var t0 := Time.get_ticks_msec()
	m = load("res://scenes/reserva.tscn").instantiate()
	root.add_child(m)
	gen_ms = Time.get_ticks_msec() - t0


func _check(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FALLA ") + msg)
	if not ok:
		fails.append(msg)


func _process(delta: float) -> bool:
	t += delta
	match phase:
		0:
			if t > 2.0:
				_check(IslandGen.N == 288, "isla grande de 288 m (carga en %d ms)" % gen_ms)
				_check(m.wild.size() > 40, "más dinos en la isla grande (%d)" % m.wild.size())
				Demo.reserve_creative = true  # costos en fondos (la supervivencia tiene su propia prueba)
				Demo.coins = 500
				var c: Vector3 = m.clamp_to_map(m.island.camp + Vector3(-14, 0, 14))
				m.tool = "pieza:pared"
				m._build_at(c)
				m.tool = "pieza:puerta"
				m._build_at(c + Vector3(1, 0, 0))
				m.tool = "pieza:techo"
				m._build_at(c)
				m.tool = "pieza:pared"
				m._build_at(c)  # misma capa: no se duplica
				n_pieces = m.pieces.size()
				_check(n_pieces == 3, "se colocan piezas y no se duplican en la misma capa (%d)" % n_pieces)
				var wall_c: Vector3 = m._cell_pos(m.cell_of(c))
				var door_c: Vector3 = m._cell_pos(m.cell_of(c + Vector3(1, 0, 0)))
				var outside := wall_c + Vector3(0, 0, -1.0)
				_check(not m.can_walk(outside, wall_c), "la pared bloquea el paso")
				_check(m.can_walk(door_c + Vector3(0, 0, -1.0), door_c), "la puerta deja pasar a las figuritas")
				var d: WildDino = m.wild[0]
				_check(not m.dino_can_walk(d, door_c + Vector3(0, 0, -1.0), door_c), "la puerta no deja pasar a los dinos")
				_check(m.hidden_at(wall_c), "bajo techo quedas escondido")
				var before: int = Demo.coins
				m._remove_at(door_c)
				_check(m.pieces.size() == 2 and Demo.coins == before + 3, "quitar devuelve la mitad")
				var n0: int = m.pieces.size()
				var c0: int = Demo.coins
				var a: Vector2i = m.cell_of(c) + Vector2i(4, -10)
				m.tool = "pieza:valla"
				m._build_rect(a, a + Vector2i(3, 2))
				_check(m.pieces.size() - n0 == 10, "rectángulo de vallas 4×3 = 10 piezas (%d)" % (m.pieces.size() - n0))
				m.undo()
				_check(m.pieces.size() == n0 and Demo.coins == c0, "deshacer quita todo y devuelve los fondos")
				var pp: Vector3 = m.clamp_to_map(m.island.camp + Vector3(9, 0, 10))
				_check(m.place_prefab("refugio", pp), "pone el plano de un refugio")
				plans0 = m.pieces.filter(func(x: Dictionary) -> bool: return x["plan"]).size()
				_check(plans0 >= 15, "el plano tiene sus piezas (%d)" % plans0)
				var tp: Vector3 = m.clamp_to_map(m.island.camp + Vector3(-20, 0, -18))
				var lv0: int = m.island.level_at(tp)
				m.tool = "terreno:subir"
				m._terrain_at(tp)
				_check(m.island.level_at(tp) == lv0 + 1 and not m.island.edits.is_empty(), "el pincel sube el terreno")
				var tree_ok := true
				var tree_n := 0
				for tt: String in m.island.plants:
					for tr: Transform3D in m.island.plants[tt]:
						if tr.basis.get_scale().x > 0.01 and m.island.level_at(tr.origin) >= IslandGen.WL:
							tree_n += 1
							if absf(tr.origin.y - m.island.level_at(tr.origin) * IslandGen.HS) > 0.01:
								tree_ok = false
				var tp2: Vector3 = m.clamp_to_map(m.island.camp + Vector3(30, 0, 25))
				m._brush = 6.0
				m._terrain_at(tp2)
				m.tool = "terreno:agua"
				m._terrain_at(tp2 + Vector3(-12, 0, 0))
				for tt: String in m.island.plants:
					for tr: Transform3D in m.island.plants[tt]:
						var under: bool = m.island.level_at(tr.origin) < IslandGen.WL
						if tr.basis.get_scale().x > 0.01 and (under or absf(tr.origin.y - m.island.level_at(tr.origin) * IslandGen.HS) > 0.01):
							tree_ok = false
				_check(tree_ok, "los árboles siguen al terreno y bajo el agua desaparecen (%d plantas)" % tree_n)
				m.tool = "terreno:subir"
				lv_t = m.island.level_at(tp)
				t_p = tp
				m.tool = ""
				phase = 10
				t = 0.0
		10:
			if t > 40.0:
				var left: int = m.pieces.filter(func(x: Dictionary) -> bool: return x["plan"]).size()
				_check(left < plans0, "el equipo levanta el plano (quedan %d de %d)" % [left, plans0])
				n_pieces = m.pieces.size()
				Demo.reserve_creative = false
				_check(m.save_game(), "guarda con piezas y planos")
				m.queue_free()
				phase = 1
				t = 0.0
		1:
			if t > 0.2:
				Demo.reserve_size = 160
				Demo.reserve_continue = true
				m = load("res://scenes/reserva.tscn").instantiate()
				root.add_child(m)
				phase = 2
				t = 0.0
		2:
			if t > 0.3:
				_check(IslandGen.N == 288, "al continuar vuelve el tamaño guardado")
				_check(m.pieces.size() == n_pieces, "las piezas y planos vuelven al cargar (%d)" % m.pieces.size())
				_check(m.island.level_at(t_p) == lv_t, "el terreno editado vuelve al cargar")
				m.queue_free()
				phase = 3
				t = 0.0
		3:
			if t > 0.2:
				Demo.reserve_continue = false
				Demo.reserve_creative = true
				Demo.reserve_size = 160
				m = load("res://scenes/reserva.tscn").instantiate()
				root.add_child(m)
				phase = 4
				t = 0.0
		4:
			if t > 0.5:
				_check(Demo.coins == 99999, "modo creativo: fondos sin límite")
				var lv: Dictionary = {}
				for i in 200:
					var p: Vector3 = m.island.camp + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30))
					if m.island.in_map(p) and not m.island.is_deep(p):
						lv[m.island.level_at(p)] = true
				_check(lv.size() <= 2, "modo creativo: isla plana")
				Demo.reserve_creative = false
				print("RESULTADO: " + ("OK" if fails.is_empty() else "FALLA (%d)" % fails.size()))
				quit(0 if fails.is_empty() else 1)
	return false
