class_name Dialogue
extends PanelContainer
## Caja de diálogo de la campaña: abajo de la pantalla, nombre de quien habla (con su color) y el
## texto que aparece de a poco. Pausa el juego mientras está abierta. Clic, Espacio o Enter: seguir
## (si el texto todavía se está escribiendo, lo completa). Con Demo.auto_dialogue pasa sola.

## Color del nombre de cada personaje (los del equipo usan el color de su oficio).
const COLORS := {
	"Lila": Color(0.55, 0.9, 0.45), "Beto": Color(1.0, 0.75, 0.3), "Tita": Color(0.5, 0.75, 1.0),
	"Rulo": Color(1.0, 0.5, 0.4), "Pía": Color(0.95, 0.6, 0.9), "Nando": Color(1.0, 0.55, 0.35),
	"Radio": Color(0.8, 0.8, 0.8), "Seño": Color(1.0, 0.9, 0.4), "Biobloque": Color(0.4, 1.0, 0.6),
}
const CPS := 55.0  # letras por segundo

var _lines: Array = []
var _i := 0
var _shown := 0.0
var _done_cb: Callable
var _name: Label
var _text: RichTextLabel
var _more: Label
var _was_paused := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = -430
	offset_right = 430
	offset_top = -230
	offset_bottom = -110
	add_theme_stylebox_override("panel", Demo.panel_style())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vb := VBoxContainer.new()
	add_child(vb)
	_name = Label.new()
	_name.add_theme_font_size_override("font_size", 22)
	vb.add_child(_name)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(820, 56)
	_text.add_theme_font_size_override("normal_font_size", 19)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_text)
	_more = Label.new()
	_more.text = "Clic o Espacio ▸"
	_more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more.add_theme_color_override("font_color", Color(0.8, 0.75, 0.6))
	_more.add_theme_font_size_override("font_size", 14)
	vb.add_child(_more)
	visible = false


## lines: [[quien, texto], ...]. on_done se llama al cerrar la última.
func play(lines: Array, on_done: Callable = Callable()) -> void:
	_lines = lines
	_i = 0
	_done_cb = on_done
	if Demo.auto_dialogue or lines.is_empty():
		_finish.call_deferred()
		return
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	_show()


func is_open() -> bool:
	return visible


func _show() -> void:
	var who: String = _lines[_i][0]
	_name.text = who
	_name.add_theme_color_override("font_color", COLORS.get(who.get_slice(" ", 0), Color(1, 0.85, 0.4)))
	_text.text = _lines[_i][1]
	_text.visible_characters = 0
	_shown = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_shown += delta * CPS
	_text.visible_characters = int(_shown)
	_more.modulate.a = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)


func next() -> void:
	if _text.visible_characters >= 0 and _text.visible_characters < _text.get_total_character_count():
		_shown = 9999.0
		_text.visible_characters = -1
		return
	_i += 1
	if _i >= _lines.size():
		_finish()
	else:
		_show()


func _finish() -> void:
	if visible:
		visible = false
		get_tree().paused = _was_paused
	if _done_cb.is_valid():
		_done_cb.call()


func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		if k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER:
			next()
			get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		next()
		get_viewport().set_input_as_handled()
