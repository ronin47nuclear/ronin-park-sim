extends SceneTree
## Capturas de la maqueta (con ventana):
##   godot --fixed-fps 60 --path . --audio-driver Dummy -s res://tools/capture_maqueta.gd -- <carpeta_absoluta>
## 1) vista general · 2) figurita en la mano · 3) golpe que rompe la valla (polvo y astillas) ·
## 4) raptor suelto y caos · 5) dentro de una figurita (Rulo).

var m: Node
var out := ""
var t := 0.0
var step := 0
var t_escape := -1.0
var t_step := 0.0      # cuándo empezó el paso actual
var breaks := 0
var impact_shot := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("capturas")
	DirAccess.make_dir_recursive_absolute(out)
	m = load("res://scenes/maqueta.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("captura ", name, " (t=%.1f)" % t)


func _process(delta: float) -> bool:
	t += delta / maxf(Engine.time_scale, 0.01)
	match step:
		0:
			if t > 4.0:
				_shot("maqueta_general")
				var tita: Node = m.figure("Tita")
				m.select(tita)
				m.holding = tita
				tita.pickup()
				tita.pos = Vector3(27, 0, 24)
				m.juice.time_base = 0.25
				m._cam_target = Vector3(26, 0, 22)
				m._cam_dist = 22.0
				step = 1
		1:
			if t > 7.0:
				_shot("maqueta_en_la_mano")
				m.holding.drop(m.holding.pos)
				m.holding = null
				m.juice.time_base = 1.0
				m.figure("Beto").set_accessory("")
				m.eat_feeder()
				m.dino.stress = 100.0
				m._cam_target = Vector3(22, 0, 20)
				m._cam_dist = 30.0
				step = 2
		2:
			# Mientras embiste, la cámara se acerca a esa columna para la foto del golpe que la rompe
			# (un instante después, con polvo y astillas en el aire y el mundo en pausa).
			if not impact_shot and m.dino.state == DinoAgent.S.HEADBUTT:
				m._cam_target = m.column_center(m.dino.column)
				m._cam_dist = 14.0
			if not impact_shot and m.stats["breaks"] > breaks:
				breaks = m.stats["breaks"]
				t_step = t
				impact_shot = true
			if impact_shot and t_step > 0.0 and t > t_step + 0.4:
				_shot("maqueta_impacto")
				t_step = -1.0
			if t_escape < 0.0 and m.stats["escapes"] >= 1:
				t_escape = t
			if t_escape > 0.0:
				m._cam_target = m._cam_target.lerp(m.dino.pos, 0.05)
			if (t_escape > 0.0 and t > t_escape + 2.5 and m.stats["knocks"] >= 1) or t > 60.0:
				_shot("maqueta_raptor_suelto")
				m.select(m.figure("Rulo"))
				m.possess(m.figure("Rulo"))
				t_step = t
				step = 3
		3:
			# La cámara de dentro se acerca con suavidad: esperar a que llegue (antes se sacaba al instante).
			if (t > t_step + 2.5 and m._cam_eye.distance_to(m.possessed.pos) < 6.0) or t > t_step + 8.0:
				_shot("maqueta_dentro_de_rulo")
				quit()
	return false
