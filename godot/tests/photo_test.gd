extends SceneTree
## Prueba headless del jeep y de las fotos:
##   godot --headless --fixed-fps 60 --path . -s res://tests/photo_test.gd
## Lila sube al jeep (J), maneja con W (teclas simuladas), choca contra la valla del corral sin
## atravesarla, saca fotos de Raspita desde el jeep (puntaje, rareza, Dinopedia), una foto vacía,
## se baja con E y al final un golpe la tira del jeep.

var m: Node
var t := 0.0
var phase := 0
var phase_t := 0.0
var fails: Array[String] = []
var lila: Figurita
var start_pos := Vector3.ZERO
var first := {}


func _initialize() -> void:
	Demo.mode = ""
	Demo.photos.clear()
	Demo.dex.clear()
	m = load("res://scenes/maqueta.tscn").instantiate()
	root.add_child(m)


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _check(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FALLA ") + msg)
	if not ok:
		fails.append(msg)


func _next() -> void:
	phase += 1
	phase_t = 0.0


func _process(delta: float) -> bool:
	t += delta
	phase_t += delta
	var jeep: Jeep = m.jeep
	match phase:
		0:
			if t > 1.0:
				m.trouble_enabled = false
				lila = m.figure("Lila")
				m.drive_jeep(lila)
				_check(jeep.rider == lila and m.possessed == lila, "J: Lila sube al jeep y manejas")
				start_pos = jeep.position
				_key(KEY_W, true)
				_next()
		1:  # acelerar por el camino
			if phase_t > 2.5:
				_key(KEY_W, false)
				var d := jeep.position.distance_to(start_pos)
				print("  jeep: %.1f m en 2.5 s, velocidad %.1f" % [d, jeep.speed])
				_check(d > 8.0, "el jeep avanza con W")
				_check(lila.pos.distance_to(jeep.seat_pos()) < 0.01, "Lila va parada en el jeep")
				# a la valla este del corral de Raspita, de frente
				jeep.position = Vector3(26.0, 0, 14.0)
				jeep.heading = -PI / 2.0
				jeep.speed = 0.0
				_key(KEY_W, true)
				_next()
		2:  # contra la valla
			if phase_t > 3.0:
				_key(KEY_W, false)
				print("  contra la valla: x=%.2f choques=%d" % [jeep.position.x, jeep.bumps])
				_check(jeep.position.x > 22.5 + 0.9, "el jeep no atraviesa la valla (x=%.2f)" % jeep.position.x)
				_check(jeep.bumps > 0, "el choque se nota (rebote)")
				jeep.speed = 0.0
				_next()
		3:  # foto de Raspita desde el jeep
			if phase_t > 1.0:
				var d: DinoAgent = m.dino
				d.state = DinoAgent.S.PEN
				m.photo.open()
				_check(m.photo.active, "C: se abre el visor")
				_check(not lila.visible, "la figurita se esconde para no tapar la foto")
				var to: Vector3 = d.pos + Vector3(0, d.rig.size.y * 0.5, 0) - m.photo.eye()
				m.photo.yaw = atan2(to.x, to.z)
				m.photo.pitch = atan2(to.y, Vector2(to.x, to.z).length())
				var dist: float = to.length()
				m.photo.fov = clampf(rad_to_deg(2.0 * atan(d.rig.size.z * 1.6 / dist)), PhotoMode.FOV_MIN, PhotoMode.FOV)
				_next()
		4:
			if phase_t > 0.5:
				m.photo.shoot()
				first = m.photo.last
				_check(not first.is_empty(), "la foto encuentra a Raspita")
				if not first.is_empty():
					print("  foto 1: %s %s total=%d %s" % [first["nombre"], first["beh_label"], first["total"], first["parts"]])
					_check(int(first["parts"]["rareza"]) == 15, "primera foto de la especie: rareza máxima")
					_check(int(first["stars"]) >= 1, "la foto vale al menos una estrella")
					_check(first.get("facts", []).size() >= 2, "descubre datos de la Dinopedia")
				_check(Demo.photos.size() == 1 and Demo.dex.has("raptor"), "queda en el álbum y en la Dinopedia")
				_next()
		5:
			if phase_t > 0.4:
				m.photo.shoot()
				var r: Dictionary = m.photo.last
				if not r.is_empty() and not first.is_empty() and r["anim"] == first["anim"]:
					_check(int(r["parts"]["rareza"]) == 3, "repetir la misma foto ya no es rara")
				m.photo.yaw += PI  # de espaldas al corral: foto vacía
				_next()
		6:
			if phase_t > 0.4:
				m.photo.shoot()
				_check(m.photo.last.is_empty(), "foto sin dinosaurios = vacía")
				_check(Demo.photos.size() == 2, "las fotos vacías no se guardan")
				m.photo.close()
				_check(lila.visible and not m.photo.active, "C: se cierra el visor y vuelve Lila")
				_next()
		7:  # bajarse
			if phase_t > 0.3:
				_key(KEY_E, true)
				_key(KEY_E, false)
				_next()
		8:
			if phase_t > 0.3:
				_check(jeep.rider == null and lila.vehicle == null, "E: Lila se baja del jeep")
				_check(lila.pos.y == 0.0 and not m.is_inside_pen(lila.pos), "se baja al suelo, fuera del corral")
				_check(Dinopedia.found_facts(Demo.dex) >= 2, "la Dinopedia cuenta los datos descubiertos")
				_check(m.fence_blocks(Vector3(30, 2.0, 14.2), Vector3(15, 1.0, 14.2)), "de lejos y a pie, la valla tapa la foto")
				_check(not m.fence_blocks(Vector3(25.6, 3.6, 14.2), Vector3(15, 1.0, 14.2)), "parada en el jeep se ve por encima de la valla")
				m.album.open("raptor")
				_check(m.album.is_open() and paused, "Tab: se abre la Dinopedia y pausa")
				m.album.close()
				_check(not m.album.is_open() and not paused, "se cierra la Dinopedia")
				m.unpossess()
				m.drive_jeep(lila)
				_next()
		9:  # un golpe la tira del jeep
			if phase_t > 0.3:
				m.knock_near(jeep.position, 3.0, jeep.position + Vector3(2, 0, 0))
				_next()
		10:
			if phase_t > 0.5:
				_check(jeep.rider == null and lila.vehicle == null, "un golpe tira a Lila del jeep")
				print("RESULTADO: " + ("OK" if fails.is_empty() else "FALLA (%d)" % fails.size()))
				quit(0 if fails.is_empty() else 1)
	if t > 60.0:
		print("RESULTADO: FALLA (tiempo agotado en la fase %d)" % phase)
		quit(1)
	return false
