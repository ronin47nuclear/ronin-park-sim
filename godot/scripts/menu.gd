extends Node3D
## Pantalla de título: un turista huye del raptor en una mesa de juguete (en stop-motion) y el menú
## del demo: la campaña (4 capítulos), modo libre, laboratorio de híbridos, ajustes, créditos y salir.

const STEP := 0.1

var _raptor: DinoRig
var _runner: Figurita
var _keeper: Figurita
var _t := 0.0
var _clock := 0.0
var _layer: CanvasLayer
var _main: VBoxContainer
var _modal: VBoxContainer


func _ready() -> void:
	Demo.load_settings()
	_build_scene()
	_build_menu()
	add_child(MenuMusic.new())
	_dev_badge()
	if Demo.coop_aviso != "":
		_friends_panel()
		var note := Demo.title_label(Demo.coop_aviso, 18)
		_modal.add_child(note)
		_modal.move_child(note, 1)
		Demo.coop_aviso = ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autotest-sala="):
			if Demo.coop_aviso == "" and not get_tree().root.has_meta("autotest"):
				get_tree().root.set_meta("autotest", true)
				_autotest_room.call_deferred(arg.trim_prefix("--autotest-sala="))
			return
	if "--autotest" in OS.get_cmdline_user_args():
		_autotest()
	elif not Demo.intro_seen and DisplayServer.get_name() != "headless":
		_intro()


## Cartel fijo: el juego está en desarrollo.
func _dev_badge() -> void:
	var b := Label.new()
	b.text = "EN DESARROLLO · lo que ves puede cambiar"
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -420
	b.offset_right = -16
	b.offset_top = 12
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	b.add_theme_constant_override("outline_size", 6)
	_layer.add_child(b)


## Intro al abrir el juego: portada, título y avisos. Cualquier tecla o clic la cierra.
func _intro() -> void:
	Demo.intro_seen = true
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var img := TextureRect.new()
	img.texture = load("res://assets/arte/portada.webp")
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.modulate = Color(1, 1, 1, 0)
	root.add_child(img)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Demo.panel_style())
	panel.theme = Demo.ui_theme()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -380
	panel.offset_right = 380
	panel.offset_top = -230
	panel.offset_bottom = -24
	root.add_child(panel)
	var lb := Label.new()
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.text = "RONIN PARK SIM · demo en desarrollo

Avisos:
· Es una versión de prueba: puede haber errores, y el arte y los textos van a cambiar.
· Las tormentas tienen destellos de relámpagos.
· Las figuritas pueden ser atrapadas por los dinos: se deshacen en píxeles, sin sangre.
· La partida de la reserva se guarda sola.

Pulsa cualquier tecla o haz clic para empezar"
	panel.add_child(lb)
	var tw := create_tween()
	tw.tween_property(img, "modulate:a", 1.0, 1.2)
	root.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed):
			root.queue_free())
	root.focus_mode = Control.FOCUS_ALL
	root.grab_focus()


## Prueba del .exe por internet: "--autotest-sala=nueva" crea una sala y "--autotest-sala=CLAVE" entra.
func _autotest_room(clave: String) -> void:
	Demo.reserve_save_path = "user://autotest_sala.sav"
	var tree := get_tree()
	var made := clave == "nueva"
	var status := Label.new()
	add_child(status)
	_connect_room("Anfitrion" if made else "Invitado", status, "" if made else clave, false)
	Demo.coop.fallo.connect(func(t: String) -> void: print("autotest-sala: ", t))
	Demo.coop.conectado.connect(func() -> void: print("autotest-sala: clave=", Demo.coop.codigo), CONNECT_ONE_SHOT)
	tree.create_timer(20.0 if made else 12.0).timeout.connect(func() -> void:
		var m := tree.current_scene as Reserve
		if m and m.net and m.net.yo:
			print("autotest-sala: isla=%d dinos=%d personas=%s huella=%d yo=%s" % [Demo.reserve_seed, m.wild.size(), Demo.coop.jugadores.map(func(j: Dictionary) -> String: return String(j["nombre"])), m.net.huella(), m.net.yo.nombre])
		else:
			print("autotest-sala: FALLA, no entró: ", Demo.coop_aviso)
		tree.create_timer(12.0 if made else 1.0).timeout.connect(tree.quit))


## Chequeo del ejecutable exportado:  RoninParkSim_Demo.exe -- --autotest
## Carga el banco de sonido y los créditos desde el paquete, abre el día 1 unos segundos y sale.
func _autotest() -> void:
	var d := SoundDirector.new()
	add_child(d)
	print("autotest: sonidos=%d sin_licencia=%d créditos=%d caracteres" % [
		d.files.size(), d.missing.size(), Demo.credits_text().length()])
	var tree := get_tree()
	tree.create_timer(1.0).timeout.connect(func() -> void:
		Demo.new_game()
		tree.change_scene_to_file(Demo.PARK))
	tree.create_timer(7.0).timeout.connect(func() -> void:
		var m := tree.current_scene
		print("autotest: escena=%s día=%d figuritas=%d tutorial=%d" % [
			m.name, Demo.day, m.figures.size(), m.park.tut if m.park else -9])
		tree.quit())


func _build_scene() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.75, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.72, 0.78)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	# Mesa de juguete con pasto voxel y un tramo de valla.
	var st := VoxelMesher.begin()
	VoxelMesher.box(st, Vector3(-9, -0.6, -4), Vector3(18, 0.6, 8), Color(0.42, 0.62, 0.3))
	VoxelMesher.box(st, Vector3(-9.3, -1.4, -4.3), Vector3(18.6, 0.8, 8.6), Color(0.45, 0.3, 0.18))
	for i in 9:
		VoxelMesher.box(st, Vector3(-8 + i * 2.0, 0, -2.6), Vector3(0.3, 1.4, 0.3), Color(0.55, 0.36, 0.2))
	VoxelMesher.box(st, Vector3(-8, 0.9, -2.55), Vector3(16.3, 0.2, 0.2), Color(0.6, 0.4, 0.22))
	VoxelMesher.box(st, Vector3(-8, 0.4, -2.55), Vector3(16.3, 0.2, 0.2), Color(0.6, 0.4, 0.22))
	var table := MeshInstance3D.new()
	table.mesh = VoxelMesher.commit(st)
	add_child(table)
	var holder := Node3D.new()
	add_child(holder)
	_raptor = DinoRig.new()
	holder.add_child(_raptor)
	var g := DinoDNA.preset("raptor")
	g["tamano"] = 3.2
	_raptor.build(g)
	holder.position = Vector3(1.4, 0, 0.4)
	holder.rotation.y = PI * 0.5
	_runner = _fig(VoxelHuman.tourist(_seeded(7)), "", true, Vector3(5.0, 0, 0.6))
	_keeper = _fig(VoxelHuman.crew("captura", 4, "rulos", 0), "red", false, Vector3(7.4, 0, -0.6))
	var cam := Camera3D.new()
	cam.fov = 36
	add_child(cam)
	cam.look_at_from_position(Vector3(2.4, 4.6, 15.5), Vector3(2.4, 1.3, 0))
	cam.current = true


static func _seeded(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func _fig(look: Dictionary, acc: String, scared: bool, at: Vector3) -> Figurita:
	var f := Figurita.new()
	add_child(f)
	f.setup(null, "", scared, look, at)
	f.process_mode = Node.PROCESS_MODE_DISABLED
	if acc != "":
		f.accessory = acc
		f._acc.mesh = VoxelMesher.voxels(Figurita._acc_voxels(acc), 0.07, Vector3(-0.035, 0, -0.035))
	f.state = Figurita.S.WALK
	f.scared = 3.0 if scared else 0.0
	f.heading = PI * 0.5 if scared else -PI * 0.5
	f._visual.rotation.y = f.heading
	return f


func _process(delta: float) -> void:
	_t += delta
	if _t < STEP:
		return
	_t -= STEP
	_clock += STEP
	# Corren en el lugar (stop-motion): el raptor persigue, el turista huye, Rulo viene con la red.
	_raptor.pose("run", _clock, _clock * 1.6, 0.0, int(_clock * 10) % 2 == 1)
	for f in [_runner, _keeper]:
		f._gait = _clock * 1.7
		f._last_pos = f.pos - Vector3(sin(f.heading), 0, cos(f.heading)) * 0.24
		f._pose(_clock, false)


# ------------------------------------------------------------------ menú
func _build_menu() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	var left := MarginContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.add_theme_constant_override("margin_left", 48)
	left.add_theme_constant_override("margin_top", 40)
	_layer.add_child(left)
	_main = VBoxContainer.new()
	left.theme = Demo.ui_theme()
	_main.add_theme_constant_override("separation", 10)
	left.add_child(_main)
	var t := Demo.title_label("RONIN PARK SIM", 64)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.02))
	t.add_theme_constant_override("outline_size", 14)
	_main.add_child(t)
	var sub := Label.new()
	sub.text = "Un parque de dinos en miniatura · DEMO"
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	sub.add_theme_constant_override("outline_size", 6)
	_main.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	_main.add_child(gap)
	var play := Demo.big_button("Campaña (demo · 4 capítulos)", _play)
	_main.add_child(play)
	_main.add_child(Demo.big_button("Isla (sola o con amigos)", _island_panel))
	_main.add_child(Demo.big_button("Ajustes", _settings))
	_main.add_child(Demo.big_button("Créditos", _credits))
	if OS.get_name() != "Web":
		_main.add_child(Demo.big_button("Salir", func() -> void: get_tree().quit()))
	play.grab_focus()
	var ver := Label.new()
	ver.text = "Demo v0.2 · Godot 4.8"
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = 16
	ver.offset_top = -34
	ver.add_theme_color_override("font_color", Color(0.1, 0.12, 0.2))
	_layer.add_child(ver)


## Isla: continuar la guardada o crear una nueva eligiendo tamaño, reglas y semilla.
func _island_panel() -> void:
	_close()
	_modal = Demo.modal(_layer, 560)
	_modal.add_child(Demo.title_label("Isla"))
	var saved := Reserve.read_save(Demo.reserve_save_path)
	if not saved.is_empty():
		var rules: String = "creativa" if bool(saved.get("creative", false)) else "supervivencia"
		_modal.add_child(Demo.big_button("Continuar (Isla %d · día %d · %s)" % [int(saved["seed"]), int(saved["day"]), rules], _continue, 520))
	var size_b := Demo.big_button(_size_text(), func() -> void: pass, 520)
	size_b.pressed.connect(func() -> void:
		var sizes := [160, 224, 288]
		Demo.reserve_size = sizes[(sizes.find(Demo.reserve_size) + 1) % sizes.size()]
		size_b.text = _size_text())
	_modal.add_child(size_b)
	var rules_b := Demo.big_button(_rules_text(), func() -> void: pass, 520)
	rules_b.pressed.connect(func() -> void:
		Demo.reserve_creative = not Demo.reserve_creative
		rules_b.text = _rules_text())
	_modal.add_child(rules_b)
	var seed_e := LineEdit.new()
	seed_e.placeholder_text = "Semilla (vacío = al azar)"
	seed_e.custom_minimum_size = Vector2(520, 44)
	_modal.add_child(seed_e)
	_modal.add_child(Demo.big_button("Crear isla nueva", func() -> void: _reserve(seed_e.text), 520))
	_modal.add_child(Demo.big_button("Jugar con amigos (en prueba)", _friends_panel, 520))
	_modal.add_child(Demo.big_button("Laboratorio de híbridos", func() -> void: _go(Demo.LAB), 520))
	_modal.add_child(Demo.big_button("Volver", _close, 520))


## Sala con clave: crear una (con tu isla o con una nueva) o entrar a la de alguien.
func _friends_panel() -> void:
	_close()
	_modal = Demo.modal(_layer, 560)
	_modal.add_child(Demo.title_label("Jugar con amigos"))
	var name_e := _line("Tu nombre", Coop.recordado(), 16)
	var code_e := _line("Clave de la sala (5 letras)", "", 5)
	var status := Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(520, 0)
	var join := func(_t := "") -> void:
		if code_e.text.strip_edges().length() != 5:
			status.text = "Escribe la clave de 5 letras que te pasaron."
			return
		_connect_room(name_e.text, status, code_e.text, false)
	code_e.text_submitted.connect(join)
	_modal.add_child(Demo.big_button("Entrar con la clave", join, 520))
	_modal.add_child(HSeparator.new())
	var saved := Reserve.read_save(Demo.reserve_save_path)
	if not saved.is_empty():
		_modal.add_child(Demo.big_button("Crear sala con mi Isla %d (día %d)" % [int(saved["seed"]), int(saved["day"])],
			func() -> void: _connect_room(name_e.text, status, "", true), 520))
	_modal.add_child(Demo.big_button("Crear sala con isla nueva" + (" (reemplaza la guardada)" if not saved.is_empty() else ""),
		func() -> void: _connect_room(name_e.text, status, "", false), 520))
	_modal.add_child(status)
	_modal.add_child(Demo.big_button("Volver", _close, 520))
	name_e.grab_focus()


func _line(hint: String, text: String, max_len: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = text
	e.max_length = max_len
	e.custom_minimum_size = Vector2(520, 44)
	_modal.add_child(e)
	return e


## clave "" = crear la sala (mine: con la isla guardada).
func _connect_room(who: String, status: Label, clave: String, mine: bool) -> void:
	if Demo.coop:
		return
	who = who.strip_edges()
	if who == "":
		status.text = "Escribe tu nombre para que te reconozcan."
		return
	Coop.recordar(who)
	var c := Coop.new()
	c.nombre = who
	Demo.coop = c
	get_tree().root.add_child(c)
	status.text = "Conectando…"
	c.fallo.connect(_room_failed.bind(status))   # se desconecta solo al dejar el menú
	if clave == "":
		c.conectado.connect(func() -> void:
			if mine:
				_continue()
			else:
				_reserve(), CONNECT_ONE_SHOT)
		c.crear()
	else:
		c.conectado.connect(func() -> void:
			if is_instance_valid(status):
				status.text = "Dentro de la sala. Trayendo la isla…", CONNECT_ONE_SHOT)
		c.mundo_listo.connect(func() -> void:
			Demo.mode = "reserva"
			Demo.reserve_continue = false
			_go(Demo.RESERVE))
		c.unirse(clave)


func _room_failed(text: String, status: Label) -> void:
	if Demo.coop:
		Demo.coop.salir()
	if is_instance_valid(status):
		status.text = text


func _rules_text() -> String:
	return "Reglas: " + ("Creativo (plana, todo libre)" if Demo.reserve_creative else "Supervivencia (recolectar, craftear, comer)")


func _play() -> void:
	Demo.new_game()
	_go(Demo.PARK)


## Isla nueva. La Dinopedia y el álbum se conservan (son tu colección); la isla guardada se reemplaza.
func _reserve(seed_text := "") -> void:
	var saved := Reserve.read_save(Demo.reserve_save_path)
	if not saved.is_empty():
		Reserve.load_album(saved)
	Demo.mode = "reserva"
	Demo.coins = 0
	Demo.reserve_continue = false
	Demo.reserve_seed = int(seed_text) if seed_text.strip_edges().is_valid_int() else randi_range(1, 99999)
	_go(Demo.RESERVE)


func _size_text() -> String:
	var names := {160: "chica", 224: "mediana", 288: "grande"}
	return "Tamaño de isla nueva: %s (%d m)" % [names.get(Demo.reserve_size, "mediana"), Demo.reserve_size]


func _continue() -> void:
	Demo.mode = "reserva"
	Demo.reserve_continue = true
	_go(Demo.RESERVE)


func _free() -> void:
	Demo.mode = "libre"
	_go(Demo.PARK)


func _go(path: String) -> void:
	get_tree().change_scene_to_file(path)


func _settings() -> void:
	_close()
	_modal = Demo.modal(_layer, 480)
	_modal.add_child(Demo.title_label("Ajustes"))
	Demo.settings_rows(_modal)
	_modal.add_child(Demo.big_button("Volver", _close, 440))


func _credits() -> void:
	_close()
	_modal = Demo.modal(_layer, 980)
	_modal.add_child(Demo.title_label("Créditos"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(940, 520)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var l := Label.new()
	l.text = "Ronin Park Sim — un juego original.\n\n" + Demo.credits_text()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(910, 0)
	scroll.add_child(l)
	_modal.add_child(scroll)
	_modal.add_child(Demo.big_button("Volver", _close, 940))


func _close() -> void:
	if Demo.coop:  # se cerró el panel mientras conectaba
		Demo.coop.salir()
	if _modal:
		Demo.close_modal(_modal)
		_modal = null


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		_close()
