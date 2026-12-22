class_name PauseMenu
extends CanvasLayer
## Pausa (Esc): continuar, ajustes, reiniciar el día, volver al menú. Sigue andando con el árbol en
## pausa (process_mode ALWAYS); la maqueta y las figuritas se congelan.

var _box: VBoxContainer


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS


func is_open() -> bool:
	return _box != null


func open() -> void:
	if _box or get_tree().paused:
		return
	Demo.freeze(get_tree(), true)
	_box = Demo.modal(self, 460)
	_box.add_child(Demo.title_label("Pausa"))
	var cont := Demo.big_button("Continuar", close, 420)
	_box.add_child(cont)
	Demo.settings_rows(_box)
	var restart_text := "Reiniciar el capítulo" if Demo.mode == "campaign" else "Reiniciar la maqueta"
	if Demo.coop == null:
		_box.add_child(Demo.big_button(restart_text, _restart, 420))
	var out_text := "Menú principal"
	if Demo.coop:
		out_text = "Cerrar la sala y salir" if Demo.coop.anfitrion else "Salir de la sala"
	_box.add_child(Demo.big_button(out_text, _menu, 420))
	cont.grab_focus()


func close() -> void:
	if _box:
		Demo.close_modal(_box)
		_box = null
	get_tree().paused = false


func _restart() -> void:
	close()
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _menu() -> void:
	close()
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(Demo.MENU)


func _unhandled_input(e: InputEvent) -> void:
	if _box and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
