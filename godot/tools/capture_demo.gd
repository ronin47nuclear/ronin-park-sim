extends SceneTree
## Capturas de la campaña del demo (con ventana):
##   godot --fixed-fps 60 --path . --audio-driver Dummy --resolution 1600x900 -s res://tools/capture_demo.gd -- <carpeta_absoluta>
## menú · diálogo del capítulo 1 · tutorial · la excursión (cap. 3) · la noche con el recuadro RTS (cap. 4) ·
## Púa atrapado y arrastrado con la red · resumen del capítulo · final del demo.

var out := ""
var t := 0.0
var step := 0
var mark := 0.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("capturas")
	DirAccess.make_dir_recursive_absolute(out)
	change_scene_to_file(Demo.MENU)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("captura ", name, " (t=%.1f)" % t)


func _park() -> ParkDay:
	var m := current_scene
	if m and "park" in m and m.park:
		return m.park
	return null


func _go(chapter: int) -> void:
	Demo.chapter = chapter
	change_scene_to_file(Demo.PARK)
	mark = t


func _process(delta: float) -> bool:
	t += delta
	var p := _park()
	match step:
		0:
			if t > 2.0:
				_shot("camp_menu")
				Demo.new_game()
				_go(1)
				step = 1
		1:
			if p and t > mark + 2.5:
				_shot("camp_dialogo")
				p.dialogue._finish()
				step = 2
		2:
			if t > mark + 4.5:
				_shot("camp_tutorial")
				_go(3)
				step = 3
		3:
			if p and t > mark + 1.5 and p.dialogue.is_open():
				p.dialogue._finish()
				var m := current_scene
				m._cam_target = Vector3(38, 0, 27)
				m._cam_dist = 22.0
				step = 4
		4:
			if t > mark + 8.0:
				_shot("camp_excursion")
				_go(4)
				step = 5
		5:
			if p and t > mark + 1.5 and p.dialogue.is_open():
				_shot("camp_noche_dialogo")
				p.dialogue._finish()
				step = 6
		6:
			if t > mark + 4.0:
				var m := current_scene
				m._cam_target = Vector3(40, 0, 27)
				m._cam_dist = 24.0
				var pick: Array = [m.figure("Beto"), m.figure("Tita"), m.figure("Pía")]
				m.set_group(pick)
				step = 7
		7 when t < mark + 4.6:  # la cámara sigue al grupo elegido
			var m := current_scene
			var c := Vector3.ZERO
			for f in m.group:
				c += f.pos
			m._cam_target = c / maxf(1.0, m.group.size()) + Vector3(0, 0, -3.0)
		7:
			if true:  # recuadro alrededor del grupo elegido (como lo dibuja el jugador)
				var m := current_scene
				var r := Rect2(m._camera.unproject_position(m.group[0].pos), Vector2.ZERO)
				for f in m.group:
					r = r.expand(m._camera.unproject_position(f.pos + Vector3(0, 2.2, 0)))
					r = r.expand(m._camera.unproject_position(f.pos))
				r = r.grow(24)
				m._box_rect.position = r.position
				m._box_rect.size = r.size
				m._box_rect.visible = true
			if t > mark + 5.0:
				_shot("camp_noche_rts")
				current_scene._box_rect.visible = false
				step = 8
		8:  # espera a que Rulo arrastre a Púa con la soga
			var h: DinoAgent = p.hybrid if p else null
			if h and h.state == DinoAgent.S.CARRIED:
				var m := current_scene
				m._cam_target = h.pos
				m._cam_dist = 16.0
				m._cam_pitch = 1.1
				mark = t
				step = 9
			elif t > mark + 120.0:
				print("Púa no llegó a ser arrastrado")
				step = 10
		9:
			var h2: DinoAgent = p.hybrid
			if is_instance_valid(h2) and h2.state == DinoAgent.S.CARRIED:
				current_scene._cam_target = h2.pos
			if t > mark + 1.2:
				_shot("camp_red_arrastre")
				step = 10
		10:
			if p and p.finished and p.dialogue.is_open():
				p.dialogue._finish()
			if p and p.finished and p._modal and paused:
				mark = t
				step = 11
		11:
			if t > mark + 1.0:
				_shot("camp_resumen")
				p._ending()
				mark = t
				step = 12
		12:
			if t > mark + 1.0:
				_shot("camp_final")
				paused = false
				quit()
	return false
