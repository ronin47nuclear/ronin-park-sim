class_name ParkDay
extends Node
## La campaña del demo: cuatro capítulos en el Parque Huella Viva. Cada capítulo empieza y termina con
## diálogos, tiene objetivos (cada uno cumplido suma una estrella) y, entre capítulos, la tienda.
##   1 · La apertura: el tutorial y el primer día con Raspita.
##   2 · Llega Tambor: el triceratops (dos dardos y la red si se escapa).
##   3 · La excursión: doce chicos de la escuela que se asustan el doble.
##   4 · Emergencia nocturna: Púa, el híbrido, se escapa del laboratorio secreto; control RTS.
## Los capítulos 1 a 3 son un día de parque (9:00 a 18:00): llegan turistas que pagan la entrada, se
## divierten mirando a los dinos tranquilos y, si se van felices, dejan propina.

const ENTRADA := 10
const PROPINA := 5
const ENTRANCE := Vector3(46.5, 0, 27.0)
const OPEN_H := 9.0
const CLOSE_H := 18.0

## Tienda entre capítulos. cost = precio de cada nivel.
const SHOP := [
	{"id": "valla", "name": "Reforzar vallas", "desc": "Cada columna aguanta 2 golpes más.", "cost": [50, 80]},
	{"id": "comedero", "name": "Comedero automático", "desc": "Se rellena solo cada 30 s.", "cost": [70]},
	{"id": "helados", "name": "Carrito de helados", "desc": "Los turistas se divierten más rápido.", "cost": [40]},
	{"id": "ayudante", "name": "Contratar ayudante", "desc": "Nando (red), Mimo (escoba) y Chispa (llave).", "cost": [60, 60, 60]},
]

## Cada capítulo: cada cuánto llega un turista, cuántos entran a la vez y cada cuánto se inquietan los
## dinos. "tambor": momento del día (0..1) en que Tambor se pone nervioso; "school": chicos de la
## excursión; "night": la emergencia (sin reloj ni visitas).
const CHAPTERS := [
	{"title": "La apertura", "arrive": 8.0, "max": 6, "trouble": Vector2(55, 70)},
	{"title": "Llega Tambor", "arrive": 6.5, "max": 8, "trouble": Vector2(40, 55), "tambor": 0.35},
	{"title": "La excursión", "arrive": 8.0, "max": 4, "trouble": Vector2(32, 44), "school": 12},
	{"title": "Emergencia nocturna", "arrive": 0.0, "max": 0, "trouble": Vector2(999, 999), "night": true},
]

## Escondites de los turistas que quedaron adentro la noche de la emergencia.
const HIDING := [Vector3(3, 0, 27.5), Vector3(8, 0, 40), Vector3(15, 0, 44), Vector3(24, 0, 41),
	Vector3(31, 0, 38), Vector3(20, 0, 27.5), Vector3(11, 0, 23.4), Vector3(40, 0, 43)]
const LAB_SPECIES := ["raptor", "triceratops"]  # Púa: mezcla de Raspita y Tambor

var m: Node                 # la maqueta
var t := 0.0                # segundos de este capítulo (corre solo con el parque abierto)
var running := false
var finished := false
var earned := 0
var happy := 0
var unhappy := 0
var arrivals := 0
var kids_happy := 0
var kids_total := 0
var evacuated := 0
var hiding_total := 0
var escapes_start := 0
var knocks_start := 0
var tut := -1               # paso del tutorial (-1 = sin tutorial)
var tutorial_done := false
var hybrid: DinoAgent
var dialogue: Dialogue
var _cfg: Dictionary
var _arrive_t := 1.0
var _feed_t := 30.0
var _tambor_done := false
var _after_t := -1.0       # noche: tiempo que queda para evacuar después de encerrar a Púa
var _obj_state := {}        # índice de objetivo -> 1 cumplido / -1 fallado (queda fijo)
var _obj_t := 0.0
var _tut_mark := {}
var _layer: CanvasLayer
var _bar: Label
var _tut_panel: PanelContainer
var _tut_label: Label
var _obj_label: Label
var _modal: VBoxContainer


func chapter() -> int:
	return clampi(Demo.chapter, 1, CHAPTERS.size())


func is_night() -> bool:
	return bool(_cfg.get("night", false))


func setup(maqueta: Node) -> void:
	m = maqueta
	_cfg = CHAPTERS[chapter() - 1]
	m.trouble_range = _cfg["trouble"]
	for d in m.dinos:
		d.trouble = randf_range(_cfg["trouble"].x, _cfg["trouble"].y)
	escapes_start = m.stats["escapes"]
	knocks_start = m.stats["knocks"]
	m.trouble_enabled = false
	if is_night():
		_setup_night()
	_build_ui()
	dialogue.play(_intro(), _after_intro)


func _after_intro() -> void:
	if finished:
		return
	if is_night():
		_release_hybrid()
		if not Demo.skip_tutorial:
			_start_tutorial()
		else:
			skip_tutorial()
		return
	if _cfg.has("school"):
		_school_trip(int(_cfg["school"]))
	if chapter() == 1 and not Demo.skip_tutorial:
		_start_tutorial()
	else:
		tutorial_done = true
		_open()


func _open() -> void:
	running = true
	if is_night():
		m.event("¡Encuentra a los turistas escondidos y sácalos por la entrada!")
		return
	m.trouble_enabled = true
	m.event("Capítulo %d: ¡el Parque Huella Viva abre sus puertas!" % chapter())
	m.sfx("publico")


# ------------------------------------------------------------------ el día
func _process(delta: float) -> void:
	if finished:
		return
	if tut >= 0:
		_tutorial()
	_obj_t -= delta
	if _obj_t <= 0.0:
		_obj_t = 0.25
		_check_objectives()
	if is_night():
		_night(delta)
		_update_bar()
		return
	var length := Demo.day_length
	if running:
		t += delta
	# Turistas: llegan mientras el parque está abierto (los primeros, ya durante el tutorial).
	var open_for_visits := running or tut >= 2
	if open_for_visits and t < length * 0.85 and _visitors() < int(_cfg["max"]):
		_arrive_t -= delta
		if _arrive_t <= 0.0:
			_arrive_t = float(_cfg["arrive"]) * randf_range(0.7, 1.3)
			_arrive()
	# Escala con el largo del día (las pruebas lo acortan): el día real dura 150 s.
	var bonus := (1.6 if Demo.level("helados") > 0 else 1.0) * 150.0 / Demo.day_length
	var calm := _all_calm()
	for f: Figurita in m.tourists:
		if f.leaving:
			continue
		if calm:  # con los dinos tranquilos se pasean a gusto; mirarlos de cerca es lo mejor
			var near := _near_pen(f.pos)
			f.fun = minf(100.0, f.fun + (1.6 if near else 0.45) * bonus * (1.3 if f.kid else 1.0) * delta)
		f.stay -= delta
		if f.stay <= 0.0 and f.is_available():
			_send_home(f)
	if Demo.level("comedero") > 0:
		_feed_t -= delta
		if _feed_t <= 0.0:
			_feed_t = 30.0
			for pen: Pen in m.pens:
				if pen.dino and not pen.feeder_full:
					m.fill_feeder(null, pen)
			m.event("El comedero automático se rellenó.")
	# Capítulo 2: con tanto público, Tambor se pone nervioso (hay que dormirlo y traerlo).
	if _cfg.has("tambor") and running and not _tambor_done and t >= length * float(_cfg["tambor"]):
		_tambor_done = true
		var tb := _dino_named("Tambor")
		if tb and tb.in_pen():
			tb.stress = 100.0
			for d: DinoAgent in m.dinos:  # que no se escapen dos a la vez: Raspita espera
				if d != tb:
					d.trouble = maxf(d.trouble, 40.0)
			m.eat_feeder(tb.pen)
			dialogue.play([["Pía", "¡Tambor está mirando la valla raro! ¡Y yo recién barrí!"],
				["Lila", "Si rompe la valla: dos dardos para dormirlo y después Rulo con la red."]])
	if running and t >= length:
		_end_day()
	_update_bar()


func _visitors() -> int:
	var n := 0
	for f: Figurita in m.tourists:
		if not f.kid:
			n += 1
	return n


func _all_calm() -> bool:
	for d: DinoAgent in m.dinos:
		if d.is_threat():
			return false
	return true


func _near_pen(p: Vector3) -> bool:
	for pen: Pen in m.pens:
		if pen.dino and Vector3(p.x, 0, p.z).distance_to(pen.center()) < 15.0:
			return true
	return false


func _dino_named(n: String) -> DinoAgent:
	for d: DinoAgent in m.dinos:
		if d.nombre == n:
			return d
	return null


func _arrive() -> void:
	var f: Figurita = m.spawn_tourist(ENTRANCE + Vector3(0, 0, randf_range(-0.8, 0.8)))
	f.stay = randf_range(40.0, 70.0) * Demo.day_length / 150.0
	f.exit_point = ENTRANCE
	arrivals += 1
	earned += ENTRADA
	m.sfx("moneda", f.pos, -4.0)
	_float_text(f.pos + Vector3(0, 2.4, 0), "+%d" % ENTRADA, Color(1.0, 0.85, 0.25))


## Capítulo 3: la excursión llega toda junta en fila, con gorritas amarillas, y se queda casi todo el día.
func _school_trip(n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	for i in n:
		var look := VoxelHuman.tourist(rng)
		look["sombrero"] = "gorra"
		look["sombrero_col"] = Color(0.98, 0.82, 0.15)
		look["camisa"] = "manga_corta"
		look["camisa_col"] = Color(0.95, 0.95, 0.92)
		look["encima"] = "mochila"
		look["barba"] = false
		look["camara"] = false
		var f: Figurita = m.spawn_tourist(ENTRANCE + Vector3(-0.8 * (i / 2), 0, -0.5 + (i % 2)), look)
		f.make_kid()
		f.fun = 50.0
		f.stay = Demo.day_length * randf_range(0.7, 0.8)
		f.exit_point = ENTRANCE
		arrivals += 1
		earned += ENTRADA / 2  # entrada escolar
	kids_total = n
	m.event("¡Llegó la excursión de quinto grado! (%d chicos)" % n)
	m.sfx("publico")


func _send_home(f: Figurita) -> void:
	f.leaving = true
	f.say("¡Me encantó!" if f.fun >= 50.0 else "Quiero mi plata…", 2.0)


## Un turista llegó a la salida: si se va contento, deja propina (de noche: quedó a salvo).
func tourist_left(f: Figurita) -> void:
	if is_night():
		if not finished:
			evacuated += 1
			happy += 1
			_float_text(f.pos + Vector3(0, 2.4, 0), "¡A salvo!", Color(0.5, 1.0, 0.5))
			m.sfx("exito", f.pos, -8.0)
	else:
		_judge(f)
	m.remove_tourist(f)


func _judge(f: Figurita) -> void:
	if f.fun >= 50.0:
		happy += 1
		if f.kid:
			kids_happy += 1
		else:
			earned += PROPINA
		_float_text(f.pos + Vector3(0, 2.4, 0), "¡Feliz!" if f.kid else "+%d propina" % PROPINA, Color(0.5, 1.0, 0.5))
	else:
		unhappy += 1


func clock_text() -> String:
	var h := OPEN_H + (CLOSE_H - OPEN_H) * clampf(t / Demo.day_length, 0.0, 1.0)
	return "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0) / 10 * 10]


func _end_day() -> void:
	running = false
	finished = true
	tut = -1
	_tut_panel.visible = false
	if is_night():  # los que siguen escondidos salen solos ahora que Púa está encerrado
		for f: Figurita in m.tourists.duplicate():
			m.remove_tourist(f)
	else:
		for f: Figurita in m.tourists.duplicate():  # cierre: los que quedan se van ahora
			_judge(f)
			m.remove_tourist(f)
	_check_objectives(true)
	var s := stars()
	Demo.coins += earned
	Demo.stars.append(s)
	m.sfx("exito")
	m.trouble_enabled = false
	dialogue.play(_outro(), _summary.bind(s))


# ------------------------------------------------------------------ la noche (capítulo 4)
func _setup_night() -> void:
	m.rts_enabled = true
	m.trouble_enabled = false
	for d: DinoAgent in m.dinos:  # Raspita y Tambor duermen en sus corrales
		d.stress = 0.0
		d.sleepy = true
	for i in HIDING.size():
		var f: Figurita = m.spawn_tourist(HIDING[i])
		f.cower = true
		f.exit_point = ENTRANCE
		f.fun = 30.0
	hiding_total = HIDING.size()
	running = false


func _release_hybrid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var g := DinoDNA.hybrid(LAB_SPECIES[0], LAB_SPECIES[1], rng)
	g["lomo"] = "puas"
	hybrid = m.add_dino("hibrido", null, "Púa", g, Vector3(12, 0, 40))  # cuando sonó la alarma ya andaba por el fondo
	hybrid.target = Vector3(6, 0, 30)
	m.juice.impact(hybrid.pos, 1.0, true)
	m.sfx("rugido", hybrid.pos, 2.0)
	m.event("¡Púa anda suelto por el fondo del parque! Tres dardos para dormirlo y la red para llevarlo de vuelta.")


func _night(delta: float) -> void:
	if not running and tut < 0:
		return
	t += delta
	if hybrid and is_instance_valid(hybrid) and hybrid.state == DinoAgent.S.SECURED:
		# Con Púa encerrado ya es seguro: hay un rato para sacar a los que faltan.
		if _after_t < 0.0:
			_after_t = 30.0
			if evacuated < hiding_total:
				m.event("¡Púa está encerrado! Saca a los turistas que faltan: 30 segundos.")
		_after_t -= delta
		if evacuated >= hiding_total or _after_t <= 0.0:
			_end_day()


# ------------------------------------------------------------------ objetivos
## Cada objetivo: texto (con %d para el progreso), "now": progreso actual, "goal" y "kind":
## "reach" (llegar a goal), "limit" (no pasar de goal; se decide al final) o "need" (obligatorio).
func objectives() -> Array:
	var esc: int = m.stats["escapes"] - escapes_start
	var kn: int = m.stats["knocks"] - knocks_start
	match chapter():
		1:
			return [{"text": "Completa el tutorial", "now": 1 if tutorial_done else 0, "goal": 1, "kind": "reach"},
				{"text": "Turistas que se van felices: %d/6", "now": happy, "goal": 6, "kind": "reach"}]
		2:
			return [{"text": "Atrapa a Tambor si se escapa", "now": int(m.stats.get("cap_Tambor", 0)), "goal": 1, "kind": "reach"},
				{"text": "Turistas que se van felices: %d/8", "now": happy, "goal": 8, "kind": "reach"}]
		3:
			return [{"text": "Chicos de la excursión felices: %d/8", "now": kids_happy, "goal": 8, "kind": "reach"},
				{"text": "No más de 2 fugas (van %d)", "now": esc, "goal": 2, "kind": "limit"}]
		_:
			return [{"text": "Encierra a Púa en el laboratorio", "now": int(m.stats.get("secured", 0)), "goal": 1, "kind": "need"},
				{"text": "Turistas a salvo: %d/" + str(hiding_total), "now": evacuated, "goal": hiding_total, "kind": "reach"},
				{"text": "No más de 4 golpes (van %d)", "now": kn, "goal": 4, "kind": "limit"}]


func _check_objectives(final := false) -> void:
	var objs := objectives()
	var lines := PackedStringArray()
	for i in objs.size():
		var o: Dictionary = objs[i]
		var st: int = _obj_state.get(i, 0)
		if st == 0:
			if o["kind"] == "limit":
				if int(o["now"]) > int(o["goal"]):
					st = -1
				elif final:
					st = 1
			elif int(o["now"]) >= int(o["goal"]):
				st = 1
				if not final:
					m.sfx("exito", null, -10.0)
					m.event("Objetivo cumplido: " + _obj_text(o))
			_obj_state[i] = st
		var mark := "☐"
		if st == 1:
			mark = "✓"
		elif st == -1:
			mark = "✗"
		lines.append("%s %s%s" % [mark, _obj_text(o), "  (obligatorio)" if o["kind"] == "need" and st == 0 else ""])
	if _obj_label:
		_obj_label.text = "CAPÍTULO %d · %s\n%s" % [chapter(), String(_cfg["title"]).to_upper(), "\n".join(lines)]


func _obj_text(o: Dictionary) -> String:
	var s: String = o["text"]
	return s % int(o["now"]) if s.contains("%d") else s


func objectives_done() -> int:
	var n := 0
	var objs := objectives()
	for i in objs.size():
		if int(_obj_state.get(i, 0)) == 1 and objs[i]["kind"] != "need":
			n += 1
	return n


## Una estrella por terminar el capítulo y una por cada objetivo cumplido (máximo 3).
func stars() -> int:
	return mini(3, 1 + objectives_done())


# ------------------------------------------------------------------ historia
func _intro() -> Array:
	match chapter():
		1:
			return [["Lila Linterna", "¡Hola! Soy Lila, guardaparque de Huella Viva Parques. Hoy abrimos por primera vez."],
				["Beto Balde", "Y yo soy Beto. Con el comedero lleno, Raspita es un angelito. Con el comedero vacío… bueno."],
				["Lila Linterna", "Raspita es nuestra raptor: chiquita, rapidísima y con muy poca paciencia."],
				["Lila Linterna", "Tú miras la maqueta desde arriba y mueves al equipo. Te enseño lo básico."]]
		2:
			return [["Lila Linterna", "¡Llegó Tambor, un triceratops! Le armamos el corral grande, al lado del de Raspita."],
				["Tita Tuercas", "Le puse vallas nuevas, pero ese cuerno de adelante me tiene preocupada."],
				["Lila Linterna", "Ojo: Tambor es muy fuerte. Si se escapa, la red sola no alcanza: primero dos dardos para dormirlo."],
				["Rulo Red", "Cuando ronque, yo lo traigo de la soga. Despacito, sin despertarlo."]]
		3:
			return [["Seño", "¡Buen día! Somos quinto grado. Les prometí dinosaurios… y a los padres, que volvían enteros."],
				["Lila Linterna", "Los chicos se divierten mirando a los dinos tranquilos, pero se asustan el doble si alguno se escapa."],
				["Lila Linterna", "Que por lo menos 8 se vayan felices. Y que no haya más de 2 fugas."],
				["Beto Balde", "Ya llené los dos comederos. Y escondí los baldes, por las dudas."]]
		_:
			return [["Radio", "Kshhh… ¡Atención! Corte de luz en el sector de la caseta de los rangers. Kshhh…"],
				["Lila Linterna", "Uy, no. Debajo de la caseta está el laboratorio secreto de Biobloque…"],
				["Biobloque", "AVISO AUTOMÁTICO: incubadora 7 abierta. Espécimen PÚA fuera de contención. Que tengan buenas noches."],
				["Lila Linterna", "¡Mezclaron el ADN de Raspita y Tambor! Rápido como uno, fuerte como el otro… y con púas."],
				["Lila Linterna", "Quedan turistas escondidos en el parque. Esta noche mandas tú: todo el equipo a tus órdenes."]]


func _outro() -> Array:
	match chapter():
		1:
			return [["Lila Linterna", "¡Primer día terminado! Nadie terminó adentro de un corral… que no fuera el suyo."],
				["Radio", "Kshhh… Acá la central de Huella Viva. Mañana llega un camión con un paquete GRANDE. Kshhh…"],
				["Beto Balde", "¿Grande cuánto? ¿Grande balde o grande camión?"]]
		2:
			return [["Lila Linterna", "Dos dinos, un montón de turistas y todas las vallas en pie. ¡Bien!"],
				["Radio", "Kshhh… Mañana viene una excursión de la escuela. Doce chicos. Kshhh… Suerte."],
				["Pía Plumas", "Doce chicos… con helado… voy a necesitar otra escoba."]]
		3:
			return [["Seño", "¡Gracias! Dicen que fue la mejor excursión de la historia. Y nadie perdió una zapatilla."],
				["Pía Plumas", "Encontré un chupetín pegado a la valla. Y una mochila. Y… ¿eso es una puerta debajo de la caseta?"],
				["Lila Linterna", "Eh… no. Nada. Es el sótano de las escobas. ¡Vamos a cerrar!"]]
		_:
			return [["Lila Linterna", "Púa está otra vez en su incubadora. Con una frazada nueva, eso sí."],
				["Tita Tuercas", "Le cambié la cerradura. Y le puse otra cerradura a la cerradura."],
				["Biobloque", "AVISO AUTOMÁTICO: incubadoras 8, 9 y 10… estado: «moviéndose»."],
				["Lila Linterna", "…Mañana hablamos de eso."]]


# ------------------------------------------------------------------ resumen, tienda y final
func _summary(s: int) -> void:
	get_tree().paused = true
	_modal = Demo.modal(_layer, 640)
	_modal.add_child(Demo.title_label("Fin del capítulo %d" % chapter(), 32))
	_modal.add_child(Demo.title_label(String(_cfg["title"]), 20))
	var st := Demo.title_label("★".repeat(s) + "☆".repeat(3 - s), 54)
	_modal.add_child(st)
	var l := Label.new()
	var escapes: int = m.stats["escapes"] - escapes_start
	var lines := PackedStringArray()
	var objs := objectives()
	for i in objs.size():
		lines.append("%s %s" % ["✓" if int(_obj_state.get(i, 0)) == 1 else "✗", _obj_text(objs[i])])
	lines.append("")
	if is_night():
		lines.append("Turistas a salvo: %d de %d · Golpes: %d" % [evacuated, hiding_total, m.stats["knocks"] - knocks_start])
	else:
		lines.append("Turistas felices: %d de %d · Fugas: %d" % [happy, happy + unhappy, escapes])
		lines.append("Monedas ganadas: %d · Caja del parque: %d" % [earned, Demo.coins])
	l.text = "\n".join(lines)
	l.add_theme_font_size_override("font_size", 19)
	_modal.add_child(l)
	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_color_override("font_color", Color(0.85, 0.85, 0.7))
	tip.text = _tip(s, escapes)
	_modal.add_child(tip)
	if chapter() >= Demo.DAYS:
		_modal.add_child(Demo.big_button("Seguir", _ending, 600))
		return
	_modal.add_child(HSeparator.new())
	_modal.add_child(Demo.title_label("Tienda", 24))
	_shop_box = VBoxContainer.new()
	_modal.add_child(_shop_box)
	_shop_rows()
	var next := Demo.big_button("Capítulo %d: %s" % [chapter() + 1, CHAPTERS[chapter()]["title"]], _next_day, 600)
	_modal.add_child(next)
	next.grab_focus()


func _tip(s: int, escapes: int) -> String:
	if s == 3:
		return "¡Capítulo perfecto!"
	if is_night():
		return "Consejo: selecciona a varios arrastrando sobre el pasto y mándalos con clic derecho hasta los turistas escondidos."
	if escapes > 0:
		return "Consejo: con los comederos llenos los dinos se calman; si se escapan, el dardo de Lila los duerme y la red de Rulo los trae."
	return "Consejo: los turistas se divierten mirando a los dinos tranquilos en sus corrales."


var _shop_box: VBoxContainer

func _shop_rows() -> void:
	for c in _shop_box.get_children():
		c.queue_free()
	var coins := Label.new()
	coins.text = "Tienes %d monedas" % Demo.coins
	_shop_box.add_child(coins)
	for item in SHOP:
		var lvl := Demo.level(item["id"])
		var costs: Array = item["cost"]
		var hb := HBoxContainer.new()
		var info := Label.new()
		info.text = "%s%s\n%s" % [item["name"], "" if costs.size() == 1 else " (%d/%d)" % [lvl, costs.size()], item["desc"]]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 15)
		hb.add_child(info)
		var b := Button.new()
		b.custom_minimum_size = Vector2(150, 44)
		if lvl >= costs.size():
			b.text = "Comprado"
			b.disabled = true
		else:
			var cost: int = costs[lvl]
			b.text = "%d monedas" % cost
			b.disabled = Demo.coins < cost
			b.pressed.connect(buy.bind(item["id"]))
		hb.add_child(b)
		_shop_box.add_child(hb)


func buy(id: String) -> bool:
	for item in SHOP:
		if item["id"] != id:
			continue
		var lvl := Demo.level(id)
		var costs: Array = item["cost"]
		if lvl >= costs.size() or Demo.coins < int(costs[lvl]):
			return false
		Demo.coins -= int(costs[lvl])
		Demo.upgrades[id] = lvl + 1
		if id == "ayudante":
			Demo.hired.append(m.HELPERS[lvl][0])
		m.sfx("moneda")
		if _shop_box and is_instance_valid(_shop_box):
			_shop_rows()
		return true
	return false


func _next_day() -> void:
	Demo.chapter += 1
	get_tree().paused = false
	get_tree().reload_current_scene()


func _ending() -> void:
	Demo.close_modal(_modal)
	_modal = Demo.modal(_layer, 720)
	_modal.add_child(Demo.title_label("Fin del demo de campaña", 36))
	var total := Demo.total_stars()
	_modal.add_child(Demo.title_label("★ %d de %d estrellas" % [total, Demo.DAYS * 3], 28))
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 19)
	l.text = ("Cuatro capítulos, tres dinos y un laboratorio que no debería existir.\n\n" +
		"Las incubadoras 8, 9 y 10 siguen moviéndose. Biobloque Laboratorios no contesta el teléfono. " +
		"Y Beto jura que escuchó algo rascando el piso de la caseta.\n\n" +
		"Continuará: el parque completo, más especies, el laboratorio y el modo cooperativo para 4.")
	_modal.add_child(l)
	_modal.add_child(Demo.big_button("Jugar la campaña otra vez", func() -> void:
		Demo.new_game()
		get_tree().paused = false
		get_tree().reload_current_scene(), 680))
	_modal.add_child(Demo.big_button("Modo libre", func() -> void:
		Demo.mode = "libre"
		get_tree().paused = false
		get_tree().reload_current_scene(), 680))
	_modal.add_child(Demo.big_button("Menú principal", func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file(Demo.MENU), 680))


# ------------------------------------------------------------------ tutoriales
## Cada paso: texto, cómo se cumple y qué prepara al empezar. Capítulo 1: lo básico de la maqueta;
## capítulo 4: el control de emergencia (RTS).
func _steps() -> Array:
	if is_night():
		return [
			{"text": "¡Emergencia! Esta noche mandas a todo el equipo. Arrastra con el clic izquierdo sobre el pasto (no sobre una figurita) para dibujar un recuadro y elegir a varias.",
				"done": func() -> bool: return m.counters["box"] > 0},
			{"text": "Ahora haz clic derecho en el suelo: el grupo sale corriendo hacia ahí. Mándalos hasta un turista escondido (los que gritan «¡Socorro!»).",
				"done": func() -> bool: return m.counters["order"] > 0},
			{"text": "Cuando llega alguien del equipo, el turista sale corriendo hacia la entrada. Mientras tanto, Lila duerme a Púa con 3 dardos y Rulo lo arrastra al laboratorio con la red.",
				"done": func() -> bool: return evacuated > 0 or int(m.stats.get("secured", 0)) > 0},
		]
	return [
		{"text": "Mueve la cámara con WASD, gira con Q/E o clic derecho, y acércate con la rueda.",
			"done": func() -> bool: return m._cam_target.distance_to(_tut_mark["cam"]) > 3.0 or absf(m._cam_yaw - _tut_mark["yaw"]) > 0.4 or absf(m._cam_dist - _tut_mark["dist"]) > 6.0},
		{"text": "Tu equipo son figuritas de juguete. Agarra una con el clic izquierdo, arrástrala y suéltala en otro lugar.",
			"done": func() -> bool: return m.counters["drag"] > 0},
		{"text": "Cada figurita trabaja según su accesorio. Elige una y cámbiale el accesorio con las teclas 1 a 5 (o los botones de abajo).",
			"done": func() -> bool: return m.counters["acc"] > 0},
		{"text": "Puedes meterte dentro de una figurita: elígela y aprieta F (o sigue acercando con la rueda). Adentro: W/S para caminar, A/D para girar, Espacio para usar el accesorio.",
			"done": func() -> bool: return m.counters["possess"] > 0},
		{"text": "Para salir, aprieta F o mueve la rueda hacia atrás.",
			"done": func() -> bool: return m.counters["unpossess"] > 0},
		{"text": "¡Uy! El comedero se vació y Raspita se puso nerviosa: va a embestir la valla. Cuando se escape, manda a Rulo con la red. Truco: el dardo de Lila la duerme primero.",
			"start": func() -> void:
				m.eat_feeder()
				m.dino.stress = 100.0
				_tut_mark["cap"] = m.stats["captures"],
			"done": func() -> bool: return m.stats["captures"] > int(_tut_mark["cap"])},
		{"text": "¡Bien atrapada! Tita repara la valla rota y Pía barre los escombros. Espera a que terminen (o ayúdalas metiéndote en ellas).",
			"start": func() -> void:
				_tut_mark["rep"] = m.stats["repairs"]
				_tut_mark["clean"] = m.stats["cleaned"],
			"done": func() -> bool: return m.stats["repairs"] > int(_tut_mark["rep"]) and (m.stats["cleaned"] > int(_tut_mark["clean"]) or m.call("debris_left") == 0)},
	]


func _start_tutorial() -> void:
	tut = 0
	_tut_mark = {"cam": m._cam_target, "yaw": m._cam_yaw, "dist": m._cam_dist}
	_tut_panel.visible = true
	if is_night():
		running = true
	_show_step()


func _show_step() -> void:
	var steps := _steps()
	var s: Dictionary = steps[tut]
	if s.has("start"):
		(s["start"] as Callable).call()
	_tut_label.text = "%s %d/%d\n%s" % ["EMERGENCIA" if is_night() else "TUTORIAL", tut + 1, steps.size(), s["text"]]


func _tutorial() -> void:
	var steps := _steps()
	if (steps[tut]["done"] as Callable).call():
		m.sfx("exito", null, -6.0)
		tut += 1
		if tut >= steps.size():
			skip_tutorial()
			if not is_night():
				m.event("¡Tutorial completo! El parque es tuyo hasta las 18:00.")
		else:
			_show_step()


func skip_tutorial() -> void:
	tut = -1
	tutorial_done = true
	_tut_panel.visible = false
	if not running or is_night():
		_open()


# ------------------------------------------------------------------ interfaz
func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 10
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Demo.panel_style())
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.offset_left = -310
	bar.offset_right = 310
	bar.offset_top = 12
	_layer.add_child(bar)
	_bar = Label.new()
	_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar.add_theme_font_size_override("font_size", 20)
	_bar.add_theme_color_override("font_color", Demo.UI_COLOR)
	bar.add_child(_bar)
	# Objetivos del capítulo, a la derecha.
	var op := PanelContainer.new()
	op.add_theme_stylebox_override("panel", Demo.panel_style())
	op.anchor_left = 1.0
	op.anchor_right = 1.0
	op.offset_left = -400
	op.offset_right = -16
	op.offset_top = 178
	_layer.add_child(op)
	_obj_label = Label.new()
	_obj_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj_label.custom_minimum_size = Vector2(360, 0)
	_obj_label.add_theme_font_size_override("font_size", 16)
	_obj_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.8))
	op.add_child(_obj_label)
	_tut_panel = PanelContainer.new()
	_tut_panel.add_theme_stylebox_override("panel", Demo.panel_style())
	_tut_panel.anchor_left = 0.5
	_tut_panel.anchor_right = 0.5
	_tut_panel.offset_left = -330
	_tut_panel.offset_right = 330
	_tut_panel.offset_top = 84
	_tut_panel.visible = false
	_layer.add_child(_tut_panel)
	_tut_panel.theme = Demo.ui_theme()
	var vb := VBoxContainer.new()
	_tut_panel.add_child(vb)
	_tut_label = Label.new()
	_tut_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tut_label.custom_minimum_size = Vector2(620, 0)
	_tut_label.add_theme_font_size_override("font_size", 18)
	vb.add_child(_tut_label)
	var skip := Button.new()
	skip.text = "Saltar"
	skip.focus_mode = Control.FOCUS_NONE
	skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	skip.pressed.connect(skip_tutorial)
	vb.add_child(skip)
	dialogue = Dialogue.new()
	_layer.add_child(dialogue)
	# El aviso de "tiempo lento" baja para no tapar la barra.
	m._slow_label.offset_top = 250
	_check_objectives()
	_update_bar()


func _update_bar() -> void:
	if is_night():
		var p := "—"
		if hybrid and is_instance_valid(hybrid):
			p = hybrid.mood()
		_bar.text = "Capítulo 4/%d · Noche · Turistas a salvo %d/%d · Púa: %s" % [Demo.DAYS, evacuated, hiding_total, p]
		if _after_t >= 0.0:
			_bar.text += " · %d s" % ceili(_after_t)
		return
	var avg := 0.0
	for f: Figurita in m.tourists:
		avg += f.fun
	var mood := "—" if m.tourists.is_empty() else "%d%%" % int(avg / m.tourists.size())
	var state := clock_text() if running or t > 0.0 else ("Tutorial" if tut >= 0 else "…")
	_bar.text = "Capítulo %d/%d · %s · %d monedas · Turistas %d · Diversión %s" % [
		chapter(), Demo.DAYS, state, Demo.coins + earned, m.tourists.size(), mood]


func _float_text(at: Vector3, text: String, c: Color) -> void:
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.font_size = 56
	lb.outline_size = 14
	lb.pixel_size = 0.008
	lb.modulate = c
	lb.text = text
	lb.position = at
	m.add_child(lb)
	var tw := lb.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position", at + Vector3(0, 1.4, 0), 1.2)
	tw.tween_property(lb, "modulate:a", 0.0, 1.2).set_delay(0.4)
	tw.chain().tween_callback(lb.queue_free)
