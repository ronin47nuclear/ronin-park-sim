extends SceneTree
## Sala compartida con dos o más juegos de verdad y el servidor local (servidor/local.mjs):
##   godot --headless --path . -s res://tests/coop_test.gd -- anfitrion <carpeta>
##   godot --headless --path . -s res://tests/coop_test.gd -- invitado <carpeta> <nombre>
## El anfitrión deja la clave en <carpeta>/clave.txt y al terminar escribe estado.txt con lo que tiene;
## cada invitado compara su isla con eso. Hacen falta los tres a la vez (Ana, Gus y Caro): los lanza
## tests/coop.sh, cada uno con su propio user://.

var rol := ""
var dir := ""
var quien := ""
var c: Coop
var m: Reserve
var t := 0.0
var paso := 0
var paso_t := 0.0
var fails: Array[String] = []
var chats: Array[String] = []
var desvio := 0.0
var muestras := 0
var plantas0 := 0
var salto := 0.0
var _ant := {}
var fuera := ""
var sub := 0
var sub_t := 0.0
var jeep0 := Vector3.INF
var manejo := ""
var hubo_bengala := false
var lejos := 0.0
var salto_jeep := 0.0
var jeep1 := Vector3.INF
var bytes := [0, 0]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	rol = a[0]
	dir = a[1]
	quien = a[2] if a.size() > 2 else "Ana"
	Engine.max_fps = 60
	Demo.reserve_save_path = "user://coop_test_%s.sav" % quien
	Demo.reserve_size = 160
	Demo.reserve_seed = 4242
	c = Coop.new()
	c.nombre = quien
	Demo.coop = c
	root.add_child.call_deferred(c)
	c.chat.connect(func(_p: int, n: String, x: String) -> void: chats.append(n + ":" + x))
	c.fallo.connect(func(x: String) -> void: fuera = x)
	if rol == "anfitrion":
		c.conectado.connect(_entrar, CONNECT_ONE_SHOT)
		c.crear.call_deferred()
	else:
		c.mundo_listo.connect(_entrar)


func _entrar() -> void:
	Demo.mode = "reserva"
	m = load("res://scenes/reserva.tscn").instantiate()
	root.add_child(m)
	if rol == "anfitrion":
		m._spawn_item("helechos", m.clamp_to_map(m.island.camp + Vector3(6, 0, 6)))
		m.island.brush(m.island.camp + Vector3(20, 0, 0), 2.0, "subir")
		_escribir("clave.txt", c.codigo)


func _escribir(f: String, s: String) -> void:
	var h := FileAccess.open(dir.path_join(f + ".tmp"), FileAccess.WRITE)
	h.store_string(s)
	h.close()
	DirAccess.rename_absolute(dir.path_join(f + ".tmp"), dir.path_join(f))


func _leer(f: String) -> String:
	return FileAccess.get_file_as_string(dir.path_join(f)) if FileAccess.file_exists(dir.path_join(f)) else ""


func _check(ok: bool, msg: String) -> void:
	print("[%s] %s %s" % [quien, "ok   " if ok else "FALLA", msg])
	if not ok:
		fails.append(msg)


func _sigue() -> void:
	paso += 1
	paso_t = 0.0


func _fin() -> bool:
	print("[%s] RESULTADO: %s · enviado %.1f KB · recibido %.1f KB en %.0f s" % [quien, "OK" if fails.is_empty() else "FALLAS=%d" % fails.size(), bytes[0], bytes[1], t])
	quit(0 if fails.is_empty() else 1)
	return true


func _process(delta: float) -> bool:
	t += delta
	paso_t += delta
	if is_instance_valid(c):
		bytes = [c.enviados / 1024.0, c.recibidos / 1024.0]
	if t > 60.0:
		_check(false, "se acabó el tiempo en el paso %d %s" % [paso, fuera])
		return _fin()
	return _anfitrion() if rol == "anfitrion" else _invitado()


func _jugador(n: String) -> Figurita:
	for f: Figurita in m.figures:
		if f.nombre == n and f.has_meta("puesto"):
			return f
	return null


func _anfitrion() -> bool:
	if m == null and paso < 5:
		return false
	match paso:
		0:
			if _jugador("Gus") and _jugador("Caro"):
				_check(m.net.yo == m.possessed, "el anfitrión arranca dentro de su persona")
				_check(_jugador("Gus").net and m._pick(Vector2.ZERO) != _jugador("Gus"), "no puede manejar a la persona de otro")
				_sigue()
		1:  # cambios con la partida en marcha
			if paso_t > 3.0:
				m._add_piece("pared", m.cell_of(m.island.camp + Vector3(4, 0, 4)), 1, 0)
				m._spawn_item("bebedero", m.clamp_to_map(m.island.camp + Vector3(-6, 0, 5)))
				m.island.brush(m.island.camp + Vector3(24, 0, 6), 2.0, "subir")
				var h: Dictionary = m.herds[0]
				m._add_member(h, h["home"], true)
				c.decir("hola a todos")
				_sigue()
		2:
			var j := m.jeep
			if jeep0 == Vector3.INF:
				jeep0 = j.position
			if j.rider:
				manejo = j.rider.nombre
			lejos = maxf(lejos, Vector2(j.position.x - jeep0.x, j.position.z - jeep0.z).length())
			hubo_bengala = hubo_bengala or int(m.tools_owned.get("bengala", 0)) > 0
			if (paso_t > 7.0 and _leer("gus.txt") != "" and j.rider == null) or paso_t > 24.0:
				_check(manejo == "Gus" and lejos > 2.0, "Gus manejó el jeep %.1f m (maneja: %s)" % [lejos, manejo])
				_check(j.rider == null and not j.net, "al bajarse, el jeep queda libre")
				_check(hubo_bengala and int(m.tools_owned["bengala"]) == 0, "Gus fabricó una bengala y la usó")
				_check(int(m.mats["fibra"]) < 2 + m.island.harvested.size() * 2, "fabricar descuenta materiales de la isla")
				var ps := {}
				for f: Figurita in m.figures:
					ps[f.nombre] = f.pos
				_escribir("estado.txt", var_to_str({"dinos": m.wild.size(), "huella": m.net.huella(), "piezas": m._pieces_data(), "items": m.items.size(),
					"cosechado": m.island.harvested.size(), "gente": ps, "mats": m.mats.duplicate(), "tools": m.tools_owned.duplicate(), "jeep": j.position}))
				_check(chats.any(func(x: String) -> bool: return x.begins_with("Gus:")), "llega el chat de un invitado")
				_check(m.island.harvested.size() > 0, "un invitado recolectó una planta de la isla")
				_sigue()
		3:  # un depredador atrapa a Gus; a Caro la salva la lanza
			if paso_t > 3.0:
				var ca := _jugador("Caro")
				m.tools_owned["lanza"] = 1
				m.kill_figure(ca, m.wild[0], m.wild[0].herd)
				_check(int(m.tools_owned["lanza"]) == 0 and is_instance_valid(ca), "la lanza protege a un invitado")
				var b := _jugador("Gus")
				var lejos := b.pos
				m.kill_figure(b, m.wild[0], m.wild[0].herd)
				_check(is_instance_valid(b) and b in m.figures and b.pos.distance_to(m.island.camp) < 6.0 and lejos != b.pos, "Gus reaparece en el campamento")
				_sigue()
		4:  # Caro se corta y vuelve; después se va Gus
			if paso_t > 14.0:
				_check(_jugador("Caro") != null, "Caro volvió después del corte")
				_check(_jugador("Gus") == null, "la persona de quien se va desaparece")
				_check(m.save_game() and not Reserve.read_save(Demo.reserve_save_path)["crew"].any(func(x: Dictionary) -> bool: return x["n"] in ["Ana", "Gus", "Caro"]), "el guardado no incluye a las personas")
				_check(not paused and Engine.time_scale == 1.0, "el tiempo no se frena")
				m.queue_free()   # el anfitrión cierra
				_sigue()
		5:
			if paso_t > 1.5:
				return _fin()
	return false


func _invitado() -> bool:
	if paso == 0:
		if c.codigo == "" and _leer("clave.txt") != "":
			c.unirse(_leer("clave.txt").to_lower())
		if m and m.net.yo and m.net.fotos_vistas > 5:
			_check(m.net.huella() == int(c.mundo["huella"]), "misma isla que el anfitrión (terreno y biomas)")
			_check(m.wild.size() > 10 and m.herds.is_empty(), "ve los dinos (%d) y no los simula" % m.wild.size())
			_check(m.possessed == m.net.yo and m.net.yo.nombre == quien, "maneja a su propia persona")
			_check(m.figures.any(func(f: Figurita) -> bool: return f.nombre == "Ana"), "ve al anfitrión")
			plantas0 = m.island.harvested.size()
			_sigue()
		return false
	if is_instance_valid(m) and paso < 4:
		for d: WildDino in m.wild:     # movimiento suave: nadie salta entre cuadros
			if _ant.has(d):
				salto = maxf(salto, d.pos.distance_to(_ant[d]))
			_ant[d] = d.pos
	if is_instance_valid(m) and m.jeep:
		if m.jeep.rider:
			manejo = m.jeep.rider.nombre
		if jeep1 != Vector3.INF:
			salto_jeep = maxf(salto_jeep, jeep1.distance_to(m.jeep.position))
		jeep1 = m.jeep.position
	match paso:
		1:  # camina, chatea y recoge
			var f := m.net.yo
			if quien == "Gus":
				if paso_t < 0.1:
					c.decir("hola desde Gus")
				var e: Array = m.island.nearest_plant(f.pos, 40.0, Reserve.HARVEST.keys())
				if not e.is_empty() and sub == 0:
					var to := m.island.plant_pos(e[0], e[1])
					if Vector2(to.x - f.pos.x, to.z - f.pos.z).length() > 1.5:
						f.pos = m.clamp_to_map(f.pos.move_toward(to, 0.06))
						f.state = Figurita.S.WALK
					elif plantas0 == m.island.harvested.size() and int(paso_t * 60) % 60 == 0:
						var k := InputEventKey.new()
						k.keycode = KEY_G
						k.pressed = true
						m.net.tecla(k)
				if plantas0 != m.island.harvested.size() or sub > 0:
					_gus_maneja()
			else:
				f.pos = m.clamp_to_map(m.island.camp + Vector3(cos(t), 0, sin(t)) * 3.0)
			if _leer("estado.txt") != "":
				_sigue()
		2:
			if paso_t > 2.5:
				var s: Dictionary = str_to_var(_leer("estado.txt"))
				_check(m.wild.size() == int(s["dinos"]), "misma cantidad de dinos con la cría nueva (%d)" % m.wild.size())
				_check(m.net.huella() == int(s["huella"]), "el terreno editado en vivo es igual")
				if m.items.size() != int(s["items"]) or m._pieces_data() != s["piezas"]:
					print("[%s] items %d/%s piezas %s / %s" % [quien, m.items.size(), s["items"], m._pieces_data(), s["piezas"]])
				_check(m._pieces_data() == s["piezas"] and m.items.size() == int(s["items"]), "construcciones y objetos iguales")
				_check(m.island.harvested.size() >= int(s["cosechado"]) and int(s["cosechado"]) > 0, "lo recolectado desaparece en todos")
				_check(m._status.text.contains("Fondos") and m._status.text.contains("Madera"), "ve el estado de la isla")
				_check(m.mats == s["mats"] and m.tools_owned == s["tools"], "mismos materiales y herramientas")
				_check(m.jeep.position.distance_to(s["jeep"]) < 0.5 and m.jeep.rider == null, "el jeep quedó en el mismo lugar (%.2f m)" % m.jeep.position.distance_to(s["jeep"]))
				if quien == "Caro":
					_check(manejo == "Gus" and salto_jeep < 1.5, "ve a Gus manejar sin saltos (máximo %.2f m por cuadro)" % salto_jeep)
				_check(chats.has("Ana:hola a todos"), "llega el chat del anfitrión")
				_check(salto < 2.0, "los dinos se mueven sin saltos (máximo %.2f m por cuadro)" % salto)
				_check(m.save_game() == false, "el invitado no guarda la isla ajena")
				_sigue()
		3:
			if quien == "Gus" and paso_t > 4.0:
				_check(m.net.yo.pos.distance_to(m.island.camp) < 8.0, "atrapado: reaparece en el campamento")
				m.queue_free()
				_sigue()
			elif quien == "Caro" and paso_t > 3.0:
				c._ws.close(3000)      # se le corta la conexión
				_sigue()
		4:
			if quien == "Gus":
				if paso_t > 1.0:
					return _fin()
			elif paso_t > 5.0 and c.en_linea and m.net.yo and not m.net.yo.net and _personas("Caro") == 1:
				_check(true, "vuelve a su puesto tras un corte")
				_sigue()
		5:
			if fuera != "":
				_check(fuera.contains("cerró"), "se entera de que el anfitrión cerró (%s)" % fuera)
				return _fin()
	return false


func _personas(n: String) -> int:
	return m.figures.filter(func(f: Figurita) -> bool: return f.nombre == n).size()


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	m.net.tecla(e)


func _mantener(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = on
	Input.parse_input_event(e)


## Va al jeep, se sube con E, acelera con W, se baja y fabrica una bengala, que enciende con B.
func _gus_maneja() -> void:
	var f := m.net.yo
	sub_t += 1.0 / 60.0
	var antes := sub
	match sub:
		0:
			f.state = Figurita.S.IDLE
			f.pos = m.clamp_to_map(m.jeep.position + m.jeep.right() * 2.0)
			sub = 1
		1:
			if sub_t > 0.6:
				_tecla(KEY_E)
				sub = 2
		2:
			if f.vehicle:
				_check(m.jeep.rider == f and not m.jeep.net, "se subió al jeep y lo maneja su juego")
				_mantener(KEY_W, true)
				sub = 3
		3:
			if sub_t > 2.0:
				_mantener(KEY_W, false)
				sub = 4
		4:
			if sub_t > 0.7:
				_tecla(KEY_E)
				_check(f.vehicle == null, "se bajó del jeep")
				m._open_craft()
				_check(m._craft_win != null, "abre la mesa de trabajo")
				m.craft("bengala")
				sub = 5
		5:
			if int(m.tools_owned.get("bengala", 0)) > 0:
				_tecla(KEY_B)
				sub = 6
		6:
			if int(m.tools_owned["bengala"]) == 0:
				_check(f.vehicle == null, "sigue abajo del jeep")
				_escribir("gus.txt", "listo")
				sub = 7
	if sub != antes:
		sub_t = 0.0
