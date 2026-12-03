extends SceneTree
## Prueba headless de la reserva libre:
##   godot --headless --fixed-fps 60 --path . -s res://tests/reserve_test.gd
## Genera la isla (misma semilla = misma isla), revisa biomas, especies y manadas, deja correr el
## ecosistema 3 minutos (conductas variadas, nadie en agua honda), coloca un bebedero, libera una
## especie, saca una foto desde el jeep, cumple un encargo y prueba la noche.

const SIM := 180.0

var m: Node
var t := 0.0
var phase := 0
var phase_t := 0.0
var fails: Array[String] = []
var acts := {}
var deep := 0
var gen_ms := 0


func _initialize() -> void:
	Demo.mode = "reserva"
	Demo.coins = 0
	Demo.reserve_seed = 4242
	Demo.reserve_save_path = "user://reserva_test.sav"
	Demo.reserve_size = 160
	Demo.photos.clear()
	Demo.dex.clear()
	var a := IslandGen.new()
	var t0 := Time.get_ticks_msec()
	a.generate(4242)
	gen_ms = Time.get_ticks_msec() - t0
	var b := IslandGen.new()
	b.generate(4242)
	var c := IslandGen.new()
	c.generate(77)
	_check(a.level == b.level and a.biome == b.biome, "misma semilla = misma isla")
	_check(a.level != c.level, "otra semilla = otra isla")
	m = load("res://scenes/reserva.tscn").instantiate()
	root.add_child(m)


func _check(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FALLA ") + msg)
	if not ok:
		fails.append(msg)


func _next() -> void:
	phase += 1
	phase_t = 0.0


func _process(delta: float) -> bool:
	if m == null or not is_instance_valid(m):
		print("RESULTADO: FALLA (no se cargó la reserva)")
		quit(1)
		return true
	t += delta
	phase_t += delta
	match phase:
		0:
			if t > 0.5:
				var isl: IslandGen = m.island
				var kinds := 0
				for bb in isl.biome_count:
					if int(isl.biome_count[bb]) > 100:
						kinds += 1
				var species := {}
				for h in m.herds:
					species[h["sp"]] = true
				print("  isla generada en %d ms · biomas=%d · especies=%s · dinos=%d" % [gen_ms, kinds, species.keys(), m.wild.size()])
				_check(kinds >= 5, "la isla tiene al menos 5 biomas")
				_check(species.size() >= 5, "hay al menos 5 especies")
				_check(m.wild.size() >= 12, "hay al menos 12 dinos")
				_check(not isl.is_deep(m.jeep.position), "el jeep arranca en tierra")
				_check(m.encargos.size() == 3, "hay 3 encargos")
				_next()
		1:  # el ecosistema corre solo
			for d: WildDino in m.wild:
				acts[d.act] = true
				if not d.flyer and m.island.is_deep(d.pos):
					deep += 1
			if phase_t > SIM:
				print("  conductas vistas: %s · nacimientos=%d · eventos=%d" % [acts.keys(), m.births, m.events.size()])
				_check(acts.size() >= 5, "se ven al menos 5 conductas distintas")
				_check(acts.has("beber"), "alguna manada fue a beber")
				_check(acts.has("pastar"), "alguna manada pastó")
				_check(deep == 0, "ningún dino caminó por agua honda (%d)" % deep)
				_next()
		2:  # hábitat: bebedero y liberar una especie
			var h: Dictionary = m.herds[0]
			var home: Vector3 = h["home"]
			var dry := home
			var before: Dictionary = m.comfort_parts(h["sp"], dry, 2)
			var coins: int = Demo.coins
			_check(m.place("bebedero", dry), "se coloca un bebedero")
			var after: Dictionary = m.comfort_parts(h["sp"], dry, 2)
			_check(float(after["agua"]) >= float(before["agua"]) and float(after["agua"]) > 19.0, "el bebedero da agua al hábitat")
			_check(Demo.coins == coins - 20, "el bebedero cuesta 20")
			var n: int = m.herds.size()
			Demo.coins += 100
			m.release_species = "gallimimus"
			_check(m.place("liberar", m.island.random_point(Ecology.B.PRADERA, RandomNumberGenerator.new())), "se libera una especie")
			_check(m.herds.size() == n + 1, "hay una manada nueva")
			_next()
		3:  # foto desde el jeep a un dino de la manada más cercana al campamento
			var lila: Figurita = m.figure("Lila")
			m.drive_jeep(lila)
			var d: WildDino = null
			for w: WildDino in m.wild:
				if not w.flyer:
					d = w
					break
			var off := Vector3(0, 0, d.rig.size.z * 2.5 + 6.0)
			m.jeep.position = m.clamp_to_map(d.pos + off)
			m.jeep.heading = PI
			_next()
		4:
			if phase_t > 0.3:
				m.photo.open()
				var d: WildDino = null
				var bd := INF
				for w: WildDino in m.wild:
					var dd: float = w.pos.distance_to(m.jeep.position)
					if dd < bd:
						bd = dd
						d = w
				var to: Vector3 = d.pos + Vector3(0, d.rig.size.y * 0.5, 0) - m.photo.eye()
				m.photo.yaw = atan2(to.x, to.z)
				m.photo.pitch = atan2(to.y, Vector2(to.x, to.z).length())
				m.photo.fov = clampf(rad_to_deg(2.0 * atan(d.rig.size.z * 1.6 / to.length())), PhotoMode.FOV_MIN, PhotoMode.FOV)
				_next()
		5:
			if phase_t > 0.3:
				var coins: int = Demo.coins
				m.photo.shoot()
				var r: Dictionary = m.photo.last
				_check(not r.is_empty(), "la foto encuentra a un dino salvaje")
				if not r.is_empty():
					print("  foto: %s %s total=%d manada=%d" % [r["nombre"], r["beh_label"], r["total"], r.get("herd", 1)])
					_check(Demo.dex.has(r["key"]), "la especie entra en la Dinopedia")
					_check(Demo.coins > coins, "la foto nueva paga fondos en la reserva")
					# un encargo hecho a medida se cumple con esa foto
					m.encargos.append({"kind": "foto", "sp": r["key"], "act": r["act"], "stars": 0, "pago": 50, "texto": "prueba"})
					var c2: int = Demo.coins
					m.on_photo(r)
					_check(Demo.coins == c2 + 50 and m.done_encargos >= 1, "la foto cumple un encargo y paga")
				m.photo.close()
				m.unpossess()
				_next()
		6:  # de noche los diurnos duermen
			m.hour = 23.5
			if phase_t > 2.0:
				var slept := false
				for h in m.herds:
					if Ecology.SPECIES[h["sp"]]["actividad"] == "dia" and h["do"] == "dormir":
						slept = true
				_check(slept, "de noche las especies diurnas duermen")
				m.album.open("")
				_check(m.album.is_open(), "la Dinopedia abre con 12 fichas")
				m.album.close()
				print("RESULTADO: " + ("OK" if fails.is_empty() else "FALLA (%d)" % fails.size()))
				quit(0 if fails.is_empty() else 1)
	if t > SIM + 60.0:
		print("RESULTADO: FALLA (tiempo agotado en la fase %d)" % phase)
		quit(1)
	return false
