class_name Album
extends CanvasLayer
## Dinopedia y álbum de fotos (tecla Tab o botón). Una pestaña por ficha: a la izquierda los datos
## (los que faltan dicen qué foto hay que sacar para descubrirlos), a la derecha tus fotos de esa
## especie, las mejores primero. Pausa el juego mientras está abierta.

var _box: VBoxContainer
var _key := ""
var _body: HBoxContainer


func _ready() -> void:
	layer = 19
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_open() -> bool:
	return _box != null


func open(key := "") -> void:
	if _box or get_tree().paused:
		return
	Demo.freeze(get_tree(), true)
	_key = key if Dinopedia.ENTRIES.has(key) else _first_key()
	_box = Demo.modal(self, 1080)
	var head := Demo.title_label("DINOPEDIA", 30)
	_box.add_child(head)
	var sub := Label.new()
	sub.text = "Datos descubiertos: %d de %d · Fotos en el álbum: %d" % [
		Dinopedia.found_facts(Demo.dex), Dinopedia.total_facts(), Demo.photos.size()]
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.85, 0.82, 0.7))
	_box.add_child(sub)
	var tabs := GridContainer.new()
	tabs.columns = 6
	tabs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(tabs)
	for k in Dinopedia.ENTRIES:
		var seen := Demo.dex.has(k)
		var b := Button.new()
		b.text = Dinopedia.ENTRIES[k]["titulo"] if seen else "???"
		b.custom_minimum_size = Vector2(170, 34)
		b.toggle_mode = true
		b.button_pressed = k == _key
		b.pressed.connect(_show.bind(k))
		tabs.add_child(b)
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 18)
	_box.add_child(_body)
	var close_b := Demo.big_button("Cerrar (Tab)", close, 300)
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(close_b)
	_fill()


func close() -> void:
	if _box:
		Demo.close_modal(_box)
		_box = null
	get_tree().paused = false


func _first_key() -> String:
	for k in Dinopedia.ENTRIES:
		if Demo.dex.has(k):
			return k
	return Dinopedia.ENTRIES.keys()[0]


func _show(k: String) -> void:
	var was := _key
	_key = k
	if was != k and _box:
		close()
		open(k)


func _fill() -> void:
	var e: Dictionary = Dinopedia.ENTRIES[_key]
	var seen := Demo.dex.has(_key)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 470)
	left.add_theme_constant_override("separation", 8)
	_body.add_child(left)
	var t := Label.new()
	t.text = e["titulo"] if seen else "Ficha sin descubrir"
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4) if e["real"] else Color(0.6, 1.0, 0.7))
	left.add_child(t)
	var ficha := Label.new()
	ficha.text = e["ficha"] if seen else "Saca una foto de este dinosaurio para abrir su ficha."
	ficha.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ficha.add_theme_color_override("font_color", Color(0.8, 0.78, 0.68))
	ficha.add_theme_font_size_override("font_size", 15)
	left.add_child(ficha)
	left.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 380)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 10)
	scroll.add_child(facts)
	var got := Dinopedia.unlocked(_key, Demo.dex)
	var datos: Array = e["datos"]
	for i in datos.size():
		var l := Label.new()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(530, 0)
		if i in got:
			l.text = "• " + String(datos[i][1])
			l.add_theme_color_override("font_color", Color(0.97, 0.94, 0.85))
		else:
			l.text = "? Dato oculto: " + Dinopedia.hint(_key, datos[i][0])
			l.add_theme_color_override("font_color", Color(0.55, 0.53, 0.47))
		l.add_theme_font_size_override("font_size", 17)
		facts.add_child(l)
	# Fotos de esta ficha, las mejores primero.
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(440, 470)
	_body.add_child(right)
	var pt := Label.new()
	var mine := Demo.photos.filter(func(p): return p["key"] == _key)
	mine.sort_custom(func(a, b): return int(a["total"]) > int(b["total"]))
	pt.text = "Tus fotos (%d)" % mine.size()
	pt.add_theme_font_size_override("font_size", 20)
	right.add_child(pt)
	var ps := ScrollContainer.new()
	ps.custom_minimum_size = Vector2(440, 430)
	ps.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(ps)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	ps.add_child(grid)
	if mine.is_empty():
		var none := Label.new()
		none.text = "Todavía no hay fotos.\nMétete en una figurita, sube al jeep (E)\ny saca la cámara con C."
		none.add_theme_color_override("font_color", Color(0.7, 0.68, 0.6))
		grid.add_child(none)
	for p in mine.slice(0, 12):
		var cell := VBoxContainer.new()
		var img := TextureRect.new()
		img.custom_minimum_size = Vector2(205, 115)
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if p["img"] != null:
			img.texture = ImageTexture.create_from_image(p["img"])
		else:
			var ph := ColorRect.new()
			ph.color = Color(0.2, 0.2, 0.18)
			ph.set_anchors_preset(Control.PRESET_FULL_RECT)
			img.add_child(ph)
		cell.add_child(img)
		var cap := Label.new()
		cap.text = "%s %s · %s" % [PhotoMode._stars_text(int(p["stars"])), p["nombre"], p["beh"]]
		cap.add_theme_font_size_override("font_size", 13)
		cell.add_child(cap)
		grid.add_child(cell)


func _input(e: InputEvent) -> void:
	if _box and e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_ESCAPE or e.keycode == KEY_TAB):
		close()
		get_viewport().set_input_as_handled()
