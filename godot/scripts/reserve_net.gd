class_name ReserveNet
extends Node
## Reserva compartida. El juego del anfitrión simula la isla (dinos, clima, encargos, equipo) y 10
## veces por segundo manda dónde está cada uno; los invitados arman la misma isla con la semilla y
## los cambios, mueven a su propia persona y muestran lo demás suavizado entre instantáneas.
## El jeep lo mueve el juego de quien va al volante; quién se sube lo decide el anfitrión.

const RITMO := 0.1
const COLORES := [Color(1.0, 0.78, 0.25), Color(0.35, 0.7, 1.0), Color(0.45, 0.9, 0.45), Color(0.95, 0.5, 0.85)]
const LOOKS := [[1, "corto", 0], [3, "cola", 1], [4, "rulos", 0], [0, "largo", 2]]

var r: Reserve
var c: Coop
var invitado := false
var yo: Figurita                   # mi persona
var gente := {}                    # anfitrión: puesto -> Figurita · invitado: id -> Figurita
var dinos := {}                    # invitado: id -> WildDino
var fotos_vistas := 0              # instantáneas aplicadas (lo mira la prueba)
var _acts: Array = WildDino.ANIMS.keys()
var _t := 0.0
var _lento := 0.0
var _mundo_t := 0.0
var _ids := 0
var _firma := {}                   # sección -> hash de lo último que se mandó
var _edits := {}
var _donde := {}                   # puesto -> última posición (para quien vuelve)
var _jeep := [Vector3.ZERO, 0.0]   # dónde dice que está quien lo maneja
var _baje_t := 0.0                 # invitado: me acabo de bajar y las instantáneas aún no lo saben
var _texto_info := ""
var _barra: Label
var _copiar: Button
var _charla: Label
var _escribir: LineEdit
var _lineas: Array[String] = []


func setup(reserve: Reserve, coop: Coop) -> void:
	r = reserve
	c = coop
	invitado = not c.anfitrion
	r.juice.fixed_time = true      # nada de cámara lenta: el reloj es de todos
	_ui()
	c.lista_cambio.connect(_lista_cambio)
	c.chat.connect(_llega_chat)
	c.fallo.connect(_cortado)
	if invitado:
		r.jeep.net = true
		r._jeep_btn.visible = false
		if r.survival():
			var mesa := Button.new()
			mesa.text = "Mesa de trabajo (M)"
			mesa.focus_mode = Control.FOCUS_NONE
			mesa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mesa.pressed.connect(r._open_craft)
			r._jeep_btn.add_sibling(mesa)
		_jeep = [r.jeep.position, r.jeep.heading]
		c.enviar({"k": "listo"})
	else:
		yo = _persona(1)
		r.possess(yo)
	_barra_texto()
	if c.cerrada:                  # se cortó mientras se armaba la isla
		_cortado.call_deferred("La sala se cerró mientras entrabas.")


func _exit_tree() -> void:
	if is_instance_valid(c) and not c.is_queued_for_deletion():
		c.salir()


## ¿El teclado está ocupado (chat, pausa o álbum)? Entonces no mueve a nadie.
func ocupado() -> bool:
	return _escribir.has_focus() or r.pause_menu.is_open() or r.album.is_open()


func _process(delta: float) -> void:
	if not is_instance_valid(c):
		return
	for m: Array in c.tomar():
		if invitado:
			_del_anfitrion(m[1])
		else:
			_del_invitado(int(m[0]), m[1])
	if invitado:
		if not c.foto.is_empty():
			_leer_foto(c.foto)
			c.foto = PackedByteArray()
		_baje_t -= delta
	if r.jeep.net:
		_seguir_jeep(delta)
	_t -= delta
	if _t > 0.0 or not c.en_linea:
		return
	_t = maxf(_t + RITMO, 0.0)
	if invitado:
		if yo:
			var m := {"k": "yo", "p": yo.pos, "h": yo.heading, "s": yo.state}
			if yo.vehicle:
				m["j"] = [r.jeep.position, r.jeep.heading]
			c.enviar(m)
		return
	if c.jugadores.size() < 2:
		return
	_mandar_taller(0, false)
	_lento -= RITMO
	if _lento <= 0.0:
		_lento = 1.0
		_mandar_listas(0, false)
		_mandar_info(false)
	_mundo_t -= RITMO
	if _mundo_t <= 0.0:
		_mundo_t = 2.0
		_mandar_cambios(0, false)
	c.enviar_bytes(_foto())


# ------------------------------------------------------------------ anfitrión
func _persona(puesto: int) -> Figurita:
	var at: Vector3 = _donde.get(puesto, r.island.camp + Vector3(-1.5 + puesto, 0, 2.5))
	var f := r.add_crew(c.nombre_de(puesto), "guardaparque", LOOKS[(puesto - 1) % LOOKS.size()], r.clamp_to_map(at))
	f.set_meta("puesto", puesto)
	f.net = puesto != c.puesto
	f.possessed = f.net            # una persona de verdad: los dinos la oyen correr
	f.tag(f.nombre, COLORES[(puesto - 1) % COLORES.size()])
	gente[puesto] = f
	return f


func _lista_cambio() -> void:
	_barra_texto()
	if invitado:
		return
	for p: int in gente.keys():
		if p != 1 and not c.esta(p):
			_sacar(p)


func _sacar(p: int) -> void:
	var f: Figurita = gente[p]
	gente.erase(p)
	if not is_instance_valid(f):
		return
	r.leave_jeep(f)
	_donde[p] = f.pos
	r.event("%s salió de la isla." % f.nombre)
	r.figures.erase(f)
	f.queue_free()


func _del_invitado(p: int, m: Dictionary) -> void:
	if p < 2 or not c.esta(p):
		return
	match String(m.get("k", "")) if m.get("k") is String else "":
		"mundo":
			if not m.get("v") is int or int(m["v"]) != Coop.VERSION:
				c.enviar({"k": "version"}, p)
				return
			c.enviar({"k": "mundo", "v": Coop.VERSION, "datos": r.world_data(), "huella": huella()}, p)
		"listo":
			if not gente.has(p):
				_persona(p)
				r.event("%s llegó a la isla." % c.nombre_de(p))
			_mandar_listas(p, true)
			_mandar_cambios(p, true)
			_mandar_info(true)
			_mandar_taller(p, true)
		"yo":
			var f: Figurita = gente.get(p)
			if f == null or not m.get("p") is Vector3 or not m.get("h") is float or not (m["p"] as Vector3).is_finite() or not is_finite(m["h"]):
				return
			if f.vehicle:
				_jeep_de(m)
				return
			f.net_to(r.clamp_to_map(m["p"]), m["h"], Figurita.S.WALK if m.get("s") == Figurita.S.WALK else Figurita.S.IDLE)
			f.move_input = Vector3(sin(f.heading), 0, cos(f.heading)) if f.state == Figurita.S.WALK else Vector3.ZERO
		"recoger":
			var f: Figurita = gente.get(p)
			if f and r.survival():
				var got := r.hand_harvest(f)
				if got != "":
					c.enviar({"k": "dice", "p": p, "texto": got})


		"sube":
			var f: Figurita = gente.get(p)
			if f == null or f.vehicle:
				return
			if r.jeep.rider == null and f.pos.distance_to(r.jeep.position) < Jeep.BOARD_DIST + 2.5:
				_jeep = [r.jeep.position, r.jeep.heading]
				f.move_input = Vector3.ZERO
				r.board_jeep(f)
			else:
				dice(f, "El jeep está ocupado." if r.jeep.rider else "Acércate más al jeep.", p)
		"baja":
			var f: Figurita = gente.get(p)
			if f and f.vehicle:
				_jeep_de(m)
				r.jeep.position = _jeep[0]
				r.jeep.heading = _jeep[1]
				r.jeep.speed = 0.0
				r.leave_jeep(f)
				f.jump_to(f.pos)
		"fabricar":
			var f: Figurita = gente.get(p)
			if f and r.survival() and m.get("id") is String and Reserve.RECIPES.has(m["id"]) and not r.craft(m["id"], f):
				dice(f, "Faltan materiales.", p)
		"bengala":
			var f: Figurita = gente.get(p)
			if f and r.survival():
				r.flare(f)


func _jeep_de(m: Dictionary) -> void:
	var j: Variant = m.get("j")
	if j is Array and j.size() == 2 and j[0] is Vector3 and j[1] is float and (j[0] as Vector3).is_finite() and is_finite(j[1]):
		_jeep = [r.clamp_to_map(j[0]), j[1]]


## Globo de texto de una persona en las pantallas de los demás (a = 0: todas).
func dice(f: Figurita, texto: String, a := 0) -> void:
	if not invitado and f.has_meta("puesto"):
		c.enviar({"k": "dice", "p": int(f.get_meta("puesto")), "texto": texto}, a)


func bengala(at: Vector3) -> void:
	c.enviar({"k": "bengala", "donde": at})


## Un depredador atrapó a la persona de alguien: reaparece en el campamento.
func revive(f: Figurita) -> void:
	var at := r.clamp_to_map(r.island.camp + Vector3(0, 0, 2.5))
	c.enviar({"k": "atrapado", "p": int(f.get_meta("puesto")), "donde": f.pos, "camp": at})
	f.move_input = Vector3.ZERO
	f.jump_to(at)


func aviso(texto: String) -> void:
	if not invitado and not texto.begins_with("Estás dentro"):
		c.enviar({"k": "aviso", "texto": texto})


func huella() -> int:
	return hash([r.island.level, r.island.biome])


func _id(o: Node) -> int:
	if not o.has_meta("net_id"):
		_ids = _ids % 65000 + 1
		o.set_meta("net_id", _ids)
	return o.get_meta("net_id")


func _cambio(que: String, v: Variant) -> bool:
	var h := hash(v)
	if _firma.get(que) == h:
		return false
	_firma[que] = h
	return true


func _mandar_listas(a: int, todo: bool) -> void:
	var ds := []
	for d in r.wild:
		ds.append([_id(d), d.species, d.palette, d.rare, d.baby, d.pos])
	var gs := []
	for f in r.figures:
		if is_instance_valid(f):
			gs.append([_id(f), f.nombre, f.get_meta("rol", "guardaparque"), f.get_meta("look", LOOKS[0]), f.accessory, int(f.get_meta("puesto", 0)), f.pos])
	var firma := [ds.map(func(x: Array) -> Array: return x.slice(0, 5)), gs.map(func(x: Array) -> Array: return x.slice(0, 6))]
	if todo or _cambio("listas", firma):
		c.enviar({"k": "lista", "dinos": ds, "gente": gs}, a)


func _mandar_info(todo: bool) -> void:
	var txt := r._status.text
	if r.survival():
		txt += "\nMadera %d · Piedra %d · Fibra %d · Comida %d" % [r.mats["madera"], r.mats["piedra"], r.mats["fibra"], r.mats["comida"]]
	if _cambio("info", txt) or todo:
		c.enviar({"k": "info", "texto": txt})


## Materiales y herramientas de la isla, para la mesa de trabajo de los invitados.
func _mandar_taller(a: int, todo: bool) -> void:
	var t := [r.mats, r.tools_owned]
	if _cambio("taller", t) or todo:
		c.enviar({"k": "taller", "mats": r.mats, "tools": r.tools_owned}, a)


## Lo que cambió en la isla: objetos, construcciones, lo recolectado y el terreno.
func _mandar_cambios(a: int, todo: bool) -> void:
	var m := {"k": "cambios"}
	var its := r.items.map(func(it: Dictionary) -> Array: return [it["kind"], it["pos"], it.get("plants", []), snappedf(float(it.get("wear", 1.0)), 0.05)])
	if _cambio("items", its) or todo:
		m["items"] = its
	var ps := r._pieces_data()
	if _cambio("piezas", ps) or todo:
		m["piezas"] = ps
	if _cambio("recolectado", r.island.harvested.size()) or todo:
		m["recolectado"] = r.island.harvested.duplicate()
	if todo:
		m["terreno"] = r.island.edits.duplicate()
	elif not r.island.edits.is_empty():
		var dif := {}
		for i in r.island.edits:
			if _edits.get(i) != r.island.edits[i]:
				dif[i] = r.island.edits[i]
				_edits[i] = (r.island.edits[i] as Array).duplicate()
		if not dif.is_empty():
			m["terreno"] = dif
	if m.size() > 1:
		c.enviar(m, a)


func _foto() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(1)
	b.put_u8(1 if r.weather == "tormenta" else 0)
	b.put_float(r.hour)
	b.put_u16(r.day_n)
	_poner(b, r.jeep.position, r.jeep.heading)
	b.put_u16(_id(r.jeep.rider) if r.jeep.rider else 0)
	b.put_u8(r.wild.size())
	for d in r.wild:
		b.put_u16(_id(d))
		_poner(b, d.pos, d.heading)
		b.put_u8(maxi(0, _acts.find(d.act)))
	b.put_u8(r.figures.size())
	for f in r.figures:
		b.put_u16(_id(f))
		_poner(b, f.pos, f.heading)
		b.put_u8(f.state)
	return b.data_array


static func _poner(b: StreamPeerBuffer, p: Vector3, h: float) -> void:
	b.put_u16(clampi(roundi(p.x * 100.0), 0, 65535))
	b.put_16(clampi(roundi(p.y * 100.0), -32768, 32767))
	b.put_u16(clampi(roundi(p.z * 100.0), 0, 65535))
	b.put_u16(int(fposmod(h, TAU) / TAU * 65535.0))


static func _sacar_pos(b: StreamPeerBuffer) -> Array:
	var x := b.get_u16() * 0.01
	var y := b.get_16() * 0.01
	var z := b.get_u16() * 0.01
	return [Vector3(x, y, z), b.get_u16() / 65535.0 * TAU]


# ------------------------------------------------------------------ invitado
func _leer_foto(p: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = p
	b.seek(1)
	r.weather = "tormenta" if b.get_u8() == 1 else ""
	r.hour = b.get_float()
	r.day_n = b.get_u16()
	var jp := _sacar_pos(b)
	_al_volante(gente.get(b.get_u16()))
	if r.jeep.net:
		_jeep = jp
	for i in b.get_u8():
		var id := b.get_u16()
		var ph := _sacar_pos(b)
		var act: String = _acts[mini(b.get_u8(), _acts.size() - 1)]
		if dinos.has(id):
			(dinos[id] as WildDino).net_to(ph[0], ph[1], act)
	for i in b.get_u8():
		var id := b.get_u16()
		var ph := _sacar_pos(b)
		var st := b.get_u8()
		var f: Figurita = gente.get(id)
		if f and f != yo:
			f.net_to(ph[0], ph[1], st)
	fotos_vistas += 1


## Quién maneja, según el anfitrión. Si soy yo, el jeep lo mueve mi juego.
func _al_volante(f: Figurita) -> void:
	var j := r.jeep
	if f != yo or yo == null:
		_baje_t = 0.0
	elif _baje_t > 0.0:
		return
	if j.rider == f:
		return
	if yo and yo.vehicle:             # el anfitrión me bajó
		r.leave_jeep(yo)
	elif is_instance_valid(j.rider):
		j.rider.vehicle = null
	j.rider = f
	j.net = f == null or f != yo
	if f:
		f.vehicle = j
		f.move_input = Vector3.ZERO
		f.state = Figurita.S.IDLE
		if f == yo:
			j.speed = 0.0
			r.sfx("metal", j.position, -8.0)


func pedir_fabricar(id: String) -> void:
	c.enviar({"k": "fabricar", "id": id})


func _jeep_tecla() -> void:
	var j := r.jeep
	if yo.vehicle:
		c.enviar({"k": "baja", "j": [j.position, j.heading]})
		_jeep = [j.position, j.heading]
		_baje_t = 1.5
		r.leave_jeep(yo)
	elif j.rider:
		yo.say("Lo maneja %s." % j.rider.nombre, 1.5)
	elif not j.can_board(yo.pos):
		yo.say("Acércate al jeep.", 1.5)
	else:
		c.enviar({"k": "sube"})


func _seguir_jeep(delta: float) -> void:
	var j := r.jeep
	var antes := j.position
	var k := 1.0 - exp(-10.0 * delta)
	j.position = _jeep[0] if j.position.distance_to(_jeep[0]) > 12.0 else j.position.lerp(_jeep[0], k)
	j.heading = lerp_angle(j.heading, _jeep[1], k)
	j.speed = (j.position - antes).dot(j.forward()) / maxf(delta, 0.001)


func _del_anfitrion(m: Dictionary) -> void:
	match String(m.get("k", "")):
		"volvi":                       # se cortó y volvió: pedir todo de nuevo
			c.enviar({"k": "listo"})
		"lista":
			_leer_listas(m)
		"cambios":
			_leer_cambios(m)
		"info":
			_texto_info = String(m["texto"])
		"taller":
			r.mats = m["mats"]
			r.tools_owned = m["tools"]
		"bengala":
			r.flare_burst(m["donde"])
		"aviso":
			r.event(String(m["texto"]))
		"dice":
			for f: Figurita in gente.values():
				if int(f.get_meta("puesto", 0)) == int(m["p"]):
					f.say(String(m["texto"]), 0.9)
		"atrapado":
			var at: Vector3 = m["donde"]
			r.juice.pixels(at, Reserve.PIXEL_COLORS, 46, r.ground(at))
			for f: Figurita in gente.values():
				if int(f.get_meta("puesto", 0)) == int(m["p"]):
					r.scream(f)
					f.jump_to(m["camp"])


func _leer_listas(m: Dictionary) -> void:
	var vivos := {}
	for a: Array in m["dinos"]:
		vivos[a[0]] = true
		var d: WildDino = dinos.get(a[0])
		if d and d.baby != a[4]:       # la cría creció
			r.wild.erase(d)
			d.queue_free()
			d = null
		if d == null:
			dinos[a[0]] = r.puppet_dino(a[1], a[2], a[3], a[4], a[5])
	for id in dinos.keys():
		if not vivos.has(id):
			r.wild.erase(dinos[id])
			(dinos[id] as Node).queue_free()
			dinos.erase(id)
	vivos = {}
	for a: Array in m["gente"]:
		vivos[a[0]] = true
		var f: Figurita = gente.get(a[0])
		if f == null:
			f = r.add_crew(a[1], a[2], a[3], a[6])
			f.net = true
			gente[a[0]] = f
			if int(a[5]) > 0:
				f.set_meta("puesto", int(a[5]))
				f.tag(a[1], COLORES[(int(a[5]) - 1) % COLORES.size()])
			if int(a[5]) == c.puesto:
				if yo and is_instance_valid(yo):   # volvió tras un corte: sigo donde estaba
					r.leave_jeep(yo)
					f.jump_to(yo.pos)
				f.net = false
				yo = f
				r.possessed = null
				r.possess(f)
		if f.accessory != a[4]:
			f.set_accessory(a[4])
	for id in gente.keys():
		if not vivos.has(id):
			r.figures.erase(gente[id])
			if r.jeep.rider == gente[id]:
				r.jeep.rider = null
			(gente[id] as Node).queue_free()
			gente.erase(id)


func _leer_cambios(m: Dictionary) -> void:
	if m.has("terreno"):
		r.island.merge_edits(m["terreno"])
	if m.has("items"):
		r.net_items(m["items"])
	if m.has("piezas"):
		r.net_pieces(m["piezas"])
	for h: Array in m.get("recolectado", []):
		r.island.remove_plant(String(h[0]), int(h[1]))


## Teclas del invitado (camina con W/S/A/D como cualquiera).
func tecla(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo or r.photo.active:
		return
	match (e as InputEventKey).keycode:
		KEY_C:
			r.photo.open()
		KEY_TAB:
			r.album.open(r.photo.last.get("key", ""))
		KEY_G:
			if yo and r.survival() and yo.vehicle == null:
				if r.island.nearest_plant(yo.pos, 1.9, Reserve.HARVEST.keys()).is_empty():
					yo.say("Nada para recoger aquí.", 1.0)
				else:
					c.enviar({"k": "recoger"})
		KEY_J, KEY_E:
			if yo:
				_jeep_tecla()
		KEY_M:
			if r.survival():
				r._open_craft()
		KEY_B:
			if yo and r.survival():
				if int(r.tools_owned.get("bengala", 0)) > 0:
					c.enviar({"k": "bengala"})
				else:
					yo.say("No tengo bengalas.", 1.0)
		KEY_ESCAPE:
			r.pause_menu.open()
		_:
			return
	get_viewport().set_input_as_handled()


func texto_estado() -> String:
	return _texto_info


# ------------------------------------------------------------------ interfaz: clave, quiénes están y chat
func _ui() -> void:
	var capa := CanvasLayer.new()
	capa.layer = 6
	add_child(capa)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Demo.panel_style())
	top.theme = Demo.ui_theme()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 12
	capa.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	top.add_child(hb)
	_barra = Label.new()
	hb.add_child(_barra)
	_copiar = Button.new()
	_copiar.text = "Copiar clave"
	_copiar.focus_mode = Control.FOCUS_NONE
	_copiar.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(c.codigo)
		_copiar.text = "¡Copiada!")
	hb.add_child(_copiar)
	var vb := VBoxContainer.new()
	vb.anchor_top = 1.0
	vb.anchor_bottom = 1.0
	vb.offset_left = 20
	vb.offset_right = 440
	vb.offset_bottom = -110
	vb.offset_top = -110
	vb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capa.add_child(vb)
	_charla = Label.new()
	_charla.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_charla.custom_minimum_size = Vector2(420, 0)
	_charla.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_charla.add_theme_constant_override("outline_size", 6)
	vb.add_child(_charla)
	_escribir = LineEdit.new()
	_escribir.placeholder_text = "Enter para escribir"
	_escribir.max_length = 200
	_escribir.focus_mode = Control.FOCUS_CLICK
	_escribir.text_submitted.connect(func(s: String) -> void:
		if s.strip_edges() != "":
			c.decir(s)
		_escribir.clear()
		_escribir.release_focus())
	vb.add_child(_escribir)


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or r.photo.active or r.pause_menu.is_open() or r.album.is_open():
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_escribir.grab_focus()
		get_viewport().set_input_as_handled()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and _escribir.has_focus():
		_escribir.release_focus()
		get_viewport().set_input_as_handled()


func _barra_texto() -> void:
	var ns := PackedStringArray()
	for j: Dictionary in c.jugadores:
		ns.append(String(j["nombre"]) + ("" if bool(j["conectado"]) else " (volviendo…)"))
	_barra.text = "SALA %s · %s" % [c.codigo, ", ".join(ns)]


func _llega_chat(puesto: int, n: String, texto: String) -> void:
	_lineas.append("%s: %s" % [n, texto])
	if _lineas.size() > 6:
		_lineas.pop_front()
	_charla.text = "\n".join(_lineas)
	for f: Figurita in gente.values():
		if is_instance_valid(f) and int(f.get_meta("puesto", 0)) == puesto and f != r.possessed:
			f.say(texto.left(40), 4.0)


func _cortado(texto: String) -> void:
	if invitado:
		Demo.coop_aviso = texto
		get_tree().change_scene_to_file.call_deferred(Demo.MENU)
	else:
		_barra.text = "Sin sala: " + texto + " Sigues jugando en tu isla."
		_copiar.visible = false
		Demo.coop = null               # vuelve la pausa normal
		r.juice.fixed_time = false
		for p: int in gente.keys():
			if p != 1:
				_sacar(p)
