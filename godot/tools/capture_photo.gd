extends SceneTree
## Capturas del jeep y del visor de fotos (con ventana):
##   godot --fixed-fps 60 --path . --audio-driver Dummy --resolution 1600x900 -s res://tools/capture_photo.gd -- <carpeta_absoluta>
## el jeep en la maqueta · manejando (cámara de persecución) · el visor apuntando a Raspita ·
## la tarjeta de la foto con su puntaje.

var out := ""
var t := 0.0
var step := 0
var mark := 0.0
var m: Node


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("capturas")
	DirAccess.make_dir_recursive_absolute(out)
	Demo.mode = ""
	m = load("res://scenes/maqueta.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("captura ", name, " (t=%.1f)" % t)


func _aim() -> void:
	var d: DinoAgent = m.dino
	var to: Vector3 = d.pos + Vector3(0, d.rig.size.y * 0.5, 0) - m.photo.eye()
	m.photo.yaw = atan2(to.x, to.z)
	m.photo.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	m.photo.fov = clampf(rad_to_deg(2.0 * atan(d.rig.size.z * 1.4 / to.length())), PhotoMode.FOV_MIN, PhotoMode.FOV)


func _process(delta: float) -> bool:
	t += delta
	match step:
		0:
			if t > 1.5:
				m.trouble_enabled = false
				m._cam_target = m.jeep.position
				m._cam_dist = 14.0
				m._cam_pitch = 0.6
				m._cam_yaw = 0.9
				mark = t
				step = 1
		1:
			if t > mark + 2.0:
				_shot("foto_jeep_maqueta")
				m.drive_jeep(m.figure("Lila"))
				m.jeep.position = Vector3(30.0, 0, 23.0)
				m.jeep.heading = -PI * 0.75
				m.jeep.speed = 5.0
				mark = t
				step = 2
		2:
			m.jeep.throttle = 0.4
			m.jeep.steer = 0.15
			if t > mark + 2.2:
				_shot("foto_jeep_manejando")
				m.jeep.position = Vector3(25.6, 0, 15.0)
				m.jeep.heading = -PI / 2.0
				m.jeep.speed = 0.0
				m.jeep.throttle = 0.0
				m.jeep.steer = 0.0
				m.dino.state = DinoAgent.S.PEN
				mark = t
				step = 3
		3:
			m.jeep.throttle = 0.0
			if t > mark + 1.0:
				m.photo.open()
				_aim()
				mark = t
				step = 4
		4:
			_aim()
			if t > mark + 1.2:
				_shot("foto_visor")
				m.photo.shoot()
				mark = t
				step = 5
		5:
			if t > mark + 1.4:
				m.photo.close()
				mark = t
				step = 6
		6:
			if t > mark + 0.5:
				_shot("foto_tarjeta")
				m.album.open("raptor")
				mark = t
				step = 7
		7:
			if t > mark + 0.6:
				_shot("foto_dinopedia")
				quit()
	return false
