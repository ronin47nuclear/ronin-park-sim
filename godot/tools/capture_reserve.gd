extends SceneTree
## Capturas de la reserva libre (con ventana):
##   godot --fixed-fps 60 --path . --audio-driver Dummy --resolution 1600x900 -s res://tools/capture_reserve.gd -- <carpeta_absoluta> [semilla]
## la isla desde arriba · una manada de cerca · el jeep entre dinos · el visor · atardecer · Dinopedia.

var out := ""
var t := 0.0
var step := 0
var mark := 0.0
var m: Node
var subject: WildDino


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("capturas")
	DirAccess.make_dir_recursive_absolute(out)
	Demo.mode = "reserva"
	Demo.coins = 0
	Demo.reserve_seed = int(args[1]) if args.size() > 1 else 4242
	Demo.reserve_save_path = "user://reserva_captura.sav"
	m = load("res://scenes/reserva.tscn").instantiate()
	root.add_child(m)


func _shot(name: String) -> void:
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("captura ", name, " (t=%.1f)" % t)


func _biggest_herd() -> Dictionary:
	var best := {}
	for h in m.herds:
		if not (h["members"] as Array).is_empty() and not h["members"][0].flyer:
			if best.is_empty() or (h["members"] as Array).size() > (best["members"] as Array).size():
				best = h
	return best


## Un claro cerca del dino: tierra firme, sin troncos alrededor y a la misma altura.
func _clearing(c: Vector3) -> Vector3:
	var isl: IslandGen = m.island
	for r in [12.0, 16.0, 20.0, 9.0]:
		for k in 16:
			var p: Vector3 = c + Vector3(cos(k * 0.39), 0, sin(k * 0.39)) * r
			if not isl.in_map(p) or isl.is_deep(p) or absi(isl.level_at(p) - isl.level_at(c)) > 1:
				continue
			var ok := true
			for dz in range(-4, 5):
				for dx in range(-4, 5):
					if isl.trunks.has(isl.idx(p + Vector3(dx, 0, dz))):
						ok = false
			if ok:
				return m.clamp_to_map(p)
	return m.clamp_to_map(c + Vector3(12, 0, 8))


func _process(delta: float) -> bool:
	t += delta
	match step:
		0:
			if t > 1.0:
				m._cam_target = Vector3(80, 0, 80)
				m._cam_dist = 140.0
				m._cam_pitch = 1.05
				m._cam_yaw = -0.5
				mark = t
				step = 1
		1:
			if t > mark + 2.5:
				_shot("reserva_isla")
				var h := _biggest_herd()
				subject = h["members"][0]
				m._cam_dist = 28.0
				m._cam_pitch = 0.45
				mark = t
				step = 2
		2:
			m._cam_target = m.clamp_to_map(subject.pos)
			if t > mark + 3.0:
				_shot("reserva_manada")
				m.drive_jeep(m.figure("Lila"))
				m.jeep.position = _clearing(subject.pos)
				m.jeep.heading = atan2(subject.pos.x - m.jeep.position.x, subject.pos.z - m.jeep.position.z)
				mark = t
				step = 3
		3:
			if t > mark + 2.0:
				_shot("reserva_jeep")
				m.photo.open()
				mark = t
				step = 4
		4:
			var to: Vector3 = subject.pos + Vector3(0, subject.rig.size.y * 0.5, 0) - m.photo.eye()
			m.photo.yaw = atan2(to.x, to.z)
			m.photo.pitch = atan2(to.y, Vector2(to.x, to.z).length())
			m.photo.fov = clampf(rad_to_deg(2.0 * atan(subject.rig.size.z * 2.2 / to.length())), PhotoMode.FOV_MIN, PhotoMode.FOV)
			if t > mark + 1.5:
				_shot("reserva_visor")
				m.photo.shoot()
				mark = t
				step = 5
		5:
			if t > mark + 1.0:
				m.photo.close()
				m.unpossess()
				m.hour = 18.4
				m._cam_target = m.clamp_to_map(subject.pos)
				m._cam_dist = 45.0
				m._cam_pitch = 0.5
				mark = t
				step = 6
		6:
			if t > mark + 2.0:
				_shot("reserva_atardecer")
				m.album.open(subject.species)
				mark = t
				step = 7
		7:
			if t > mark + 0.6:
				_shot("reserva_dinopedia")
				quit()
	return false
