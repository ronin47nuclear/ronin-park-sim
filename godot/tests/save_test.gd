extends SceneTree
## Prueba headless del guardado de la reserva:
##   godot --headless --fixed-fps 60 --path . -s res://tests/save_test.gd
## Juega un rato una isla, pone objetos, agrega una foto, guarda, cierra la escena y la vuelve a
## abrir con "Continuar": la isla, las manadas, los objetos, los encargos, la Dinopedia y el álbum
## tienen que volver iguales. Usa un archivo propio (no toca el guardado del jugador).

const PATH := "user://reserva_savetest.sav"

var m: Node
var t := 0.0
var phase := 0
var fails: Array[String] = []
var snap := {}


func _initialize() -> void:
	for f in [PATH, PATH + ".tmp"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	Demo.reserve_save_path = PATH
	Demo.reserve_size = 160
	Demo.reserve_continue = false
	Demo.mode = "reserva"
	Demo.coins = 0
	Demo.reserve_seed = 31337
	Demo.photos.clear()
	Demo.dex.clear()
	m = load("res://scenes/reserva.tscn").instantiate()
	root.add_child(m)


func _check(ok: bool, msg: String) -> void:
	print(("  ok   " if ok else "  FALLA ") + msg)
	if not ok:
		fails.append(msg)


func _snapshot() -> Dictionary:
	var herds := []
	var pals := []
	var first := Vector3.ZERO
	for h in m.herds:
		var ms: Array = h["members"]
		if ms.is_empty():
			continue
		herds.append("%s×%d" % [h["sp"], ms.size()])
		for d: WildDino in ms:
			pals.append("%s/%s/%s" % [d.palette, d.rare, d.baby])
		if first == Vector3.ZERO:
			first = (ms[0] as WildDino).pos
	var its := []
	for it in m.items:
		its.append("%s@%s" % [it["kind"], (it["pos"] as Vector3).snapped(Vector3.ONE * 0.01)])
	var enc := []
	for e in m.encargos:
		enc.append(e["texto"])
	return {"seed": Demo.reserve_seed, "day": m.day_n, "hour": m.hour, "coins": Demo.coins, "herds": herds,
		"pals": pals, "first": first, "items": its, "enc": enc, "trunks": m.island.trunks.size(),
		"photos": Demo.photos.size(), "dex": Demo.dex.keys(), "jeep": m.jeep.position}


func _process(delta: float) -> bool:
	t += delta
	match phase:
		0:
			if t > 8.0:
				var cp: Vector3 = m.island.camp
				Demo.coins = 500
				_check(m.place("bebedero", cp + Vector3(6, 0, 6)), "pone un bebedero")
				_check(m.place("arboleda", cp + Vector3(-8, 0, 7)), "pone una arboleda")
				_check(m.place("helechos", cp + Vector3(7, 0, -7)), "pone helechos")
				m.day_n = 3
				m.hour = 17.25
				m.jeep.position = m.clamp_to_map(cp + Vector3(5, 0, -3))
				var img := Image.create(32, 18, false, Image.FORMAT_RGB8)
				img.fill(Color(0.2, 0.6, 0.3))
				Demo.photos.append({"key": "triceratops", "nombre": "Triceratops", "especie": "Triceratops",
					"beh": "pastando", "total": 72, "stars": 2, "img": img})
				Demo.dex["triceratops"] = {"beh": {"pastar": 72}, "best": 72, "stars": 2}
				snap = _snapshot()
				_check(m.save_game(), "guarda la partida")
				_check(FileAccess.file_exists(PATH), "el archivo existe")
				_check(String(Demo.photos[0].get("file", "")) != "", "la foto se guardó como PNG")
				m.queue_free()  # al salir vuelve a guardar (autoguardado)
				phase = 1
				t = 0.0
		1:
			if t > 0.2:
				Demo.photos.clear()
				Demo.dex.clear()
				Demo.coins = 0
				Demo.mode = ""
				Demo.reserve_seed = 1
				Demo.reserve_continue = true
				m = load("res://scenes/reserva.tscn").instantiate()
				root.add_child(m)
				phase = 2
				t = 0.0
		2:
			if t > 0.1:
				var s := _snapshot()
				_check(not Demo.reserve_continue, "Continuar se usa una sola vez")
				_check(s["seed"] == snap["seed"], "misma isla (semilla %d)" % s["seed"])
				_check(s["day"] == snap["day"] and absf(s["hour"] - snap["hour"]) < 0.05, "mismo día y hora (día %d)" % s["day"])
				_check(s["coins"] == snap["coins"], "mismos fondos (%d)" % s["coins"])
				_check(s["herds"] == snap["herds"], "mismas manadas: %s" % ", ".join(s["herds"]))
				_check(s["pals"] == snap["pals"], "mismos colores, variantes raras y crías (%d dinos)" % (s["pals"] as Array).size())
				_check((s["first"] as Vector3).distance_to(snap["first"]) < 1.0, "los dinos vuelven a su lugar")
				_check(s["items"] == snap["items"], "mismos objetos (%d)" % (s["items"] as Array).size())
				_check(s["trunks"] == snap["trunks"], "los árboles plantados siguen ahí (%d troncos)" % s["trunks"])
				_check(s["enc"] == snap["enc"], "mismos encargos")
				_check(s["photos"] == 1 and Demo.photos[0]["img"] != null, "la foto vuelve al álbum con su imagen")
				_check(Demo.dex.has("triceratops") and int(Demo.dex["triceratops"]["stars"]) == 2, "la Dinopedia se conserva")
				_check((s["jeep"] as Vector3).distance_to(snap["jeep"]) < 0.5, "el jeep queda donde lo dejaste")
				var f := FileAccess.open(PATH + ".roto", FileAccess.WRITE)
				f.store_string("esto no es un guardado {")
				f.close()
				_check(Reserve.read_save(PATH + ".roto").is_empty(), "un archivo roto no rompe el juego")
				_check(Reserve.read_save("user://no_existe.sav").is_empty(), "sin guardado no hay botón Continuar")
				phase = 3
				t = 0.0
		3:
			# deja correr la isla cargada un rato: que no se rompa nada
			if t > 10.0:
				_check(m.wild.size() > 0, "la isla cargada sigue viva")
				print("RESULTADO: " + ("OK" if fails.is_empty() else "FALLA (%d)" % fails.size()))
				quit(0 if fails.is_empty() else 1)
	return false
