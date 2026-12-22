class_name Demo
extends RefCounted
## Estado de la partida del demo (sobrevive al cambio de escena) y ajustes guardados.
## mode "" = maqueta simple (un solo raptor; la usan las pruebas); "libre" = modo libre con los dos
## corrales; "campaign" = la campaña del demo (capítulos con historia, objetivos y tutorial).

const DAYS := 4                          # capítulos de la campaña del demo
const SETTINGS := "user://ajustes.cfg"
const MENU := "res://scenes/menu.tscn"
const PARK := "res://scenes/maqueta.tscn"
const LAB := "res://scenes/lab.tscn"
const RESERVE := "res://scenes/reserva.tscn"

static var mode := ""
static var day := 1                      # = capítulo (se mantiene el nombre por compatibilidad)
static var chapter: int:
	get: return day
	set(v): day = v
static var coins := 0
static var stars: Array[int] = []        # estrellas de cada día terminado
static var upgrades := {}                # id -> nivel (ver ParkDay.SHOP)
static var hired: Array[String] = []     # ayudantes contratados
static var day_length := 150.0           # segundos de juego por día (las pruebas lo acortan)
static var skip_tutorial := false        # las pruebas saltean el tutorial
static var auto_dialogue := false        # las pruebas pasan los diálogos solas
static var smooth_anim := true           # animación fluida; false = stop-motion (ajuste)
static var photos: Array = []              # álbum: una entrada por foto (ver PhotoMode.shoot)
static var dex := {}                       # Dinopedia: ficha -> {"beh": {comportamiento: mejor puntaje}, "best": puntaje}
static var reserve_seed := 1                # isla de la reserva libre (cada partida nueva elige otra)
static var intro_seen := false            # la intro con avisos sale una vez por sesión
static var reserve_continue := false       # la próxima reserva carga el guardado en vez de una isla nueva
static var reserve_save_path := "user://reserva.sav"
static var reserve_size := 224             # lado de la isla nueva en metros: 160 chica, 224 mediana, 288 grande
static var reserve_creative := false         # isla plana y fondos sin límite (modo creativo)


static func new_game() -> void:
	mode = "campaign"
	chapter = 1
	day = 1
	coins = 40
	stars = []
	upgrades = {}
	hired = []


static func level(id: String) -> int:
	return int(upgrades.get(id, 0))


static func total_stars() -> int:
	var n := 0
	for s in stars:
		n += s
	return n


# ------------------------------------------------------------------ ajustes
static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) != OK:
		return
	set_volume(float(cfg.get_value("audio", "volumen", 0.8)), false)
	set_fullscreen(bool(cfg.get_value("video", "pantalla_completa", false)), false)
	smooth_anim = bool(cfg.get_value("video", "animacion_fluida", true))


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volumen", volume())
	cfg.set_value("video", "pantalla_completa", fullscreen())
	cfg.set_value("video", "animacion_fluida", smooth_anim)
	cfg.save(SETTINGS)


static func volume() -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(0))


static func set_volume(v: float, save := true) -> void:
	v = clampf(v, 0.0, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(0, v <= 0.001)
	if save:
		save_settings()


static func fullscreen() -> bool:
	return DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN


static func set_fullscreen(on: bool, save := true) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	if save:
		save_settings()


# ------------------------------------------------------------------ estilo de interfaz compartido
const UI_COLOR := Color(1.0, 0.82, 0.3)


static func panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.08, 0.05, 0.92)
	sb.border_color = UI_COLOR
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(16)
	return sb


static func big_button(text: String, cb: Callable, w := 320.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 48)
	b.add_theme_font_size_override("font_size", 22)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	return b


static func title_label(text: String, size := 30) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", UI_COLOR)
	return l


static var coop: Coop = null                 # sala compartida en curso (null = juegas a solas)
static var coop_aviso := ""                  # por qué se cortó la sala (lo muestra el menú)


## Pausa el juego, salvo en una sala: ahí el mundo sigue para los demás.
static func freeze(tree: SceneTree, on: bool) -> void:
	tree.paused = on and coop == null


static var _theme: Theme

## Tema de botones del juego: madera oscura con borde dorado (se ven sobre paneles oscuros).
static func ui_theme() -> Theme:
	if _theme:
		return _theme
	_theme = Theme.new()
	var states := {"normal": [Color(0.32, 0.22, 0.12), Color(0.75, 0.6, 0.3)],
		"hover": [Color(0.45, 0.3, 0.15), UI_COLOR], "pressed": [Color(0.22, 0.15, 0.08), UI_COLOR],
		"focus": [Color(0, 0, 0, 0), Color(1, 1, 1, 0.8)], "disabled": [Color(0.2, 0.18, 0.15), Color(0.35, 0.32, 0.28)]}
	for st in states:
		var sb := StyleBoxFlat.new()
		sb.bg_color = states[st][0]
		sb.border_color = states[st][1]
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(8)
		if st == "focus":
			sb.draw_center = false
		_theme.set_stylebox(st, "Button", sb)
	_theme.set_color("font_color", "Button", Color(1, 0.96, 0.85))
	_theme.set_color("font_hover_color", "Button", Color(1, 1, 1))
	_theme.set_color("font_disabled_color", "Button", Color(0.55, 0.52, 0.48))
	return _theme


## Panel centrado a pantalla completa (con fondo oscurecido) que devuelve la caja donde poner cosas.
static func modal(parent: Node, width := 560.0) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.theme = ui_theme()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	panel.add_theme_stylebox_override("panel", panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.set_meta("root", dim)
	return box


static func close_modal(box: Control) -> void:
	if is_instance_valid(box):
		(box.get_meta("root") as Node).queue_free()


## Ajustes (volumen y pantalla completa) dentro de una caja; sirve en el menú y en la pausa.
static func settings_rows(box: VBoxContainer) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = "Volumen"
	l.custom_minimum_size = Vector2(140, 0)
	hb.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = volume()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float) -> void: set_volume(v))
	hb.add_child(s)
	box.add_child(hb)
	var fs := CheckButton.new()
	fs.text = "Pantalla completa"
	fs.button_pressed = fullscreen()
	fs.toggled.connect(func(on: bool) -> void: set_fullscreen(on))
	box.add_child(fs)
	var sm := CheckButton.new()
	sm.text = "Animación fluida (apagada = stop-motion)"
	sm.button_pressed = smooth_anim
	sm.toggled.connect(func(on: bool) -> void:
		smooth_anim = on
		save_settings())
	box.add_child(sm)


## Créditos leídos de res://CREDITOS.md (copia del registro de la raíz del proyecto).
static func credits_text() -> String:
	var f := FileAccess.open("res://CREDITOS.md", FileAccess.READ)
	if f == null:
		return "Ronin Park Sim — ver CREDITOS.md"
	var out := PackedStringArray()
	var header := true
	for line in f.get_as_text().split("\n"):
		line = line.strip_edges()
		if line.begins_with("## "):
			out.append("\n" + line.substr(3).to_upper())
			header = true
		elif line.begins_with("|"):
			var cells := line.trim_prefix("|").trim_suffix("|").split("|")
			if header:  # la primera fila de cada tabla son los títulos de columna
				header = false
				continue
			if line.begins_with("| ---"):
				continue
			var parts := PackedStringArray()
			for i in mini(3, cells.size()):
				parts.append(cells[i].strip_edges().replace("**", ""))
			out.append("· " + " — ".join(parts))
	return "\n".join(out).strip_edges()
