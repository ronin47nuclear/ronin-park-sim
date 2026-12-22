extends SceneTree
## Prueba headless de la campaña completa del demo (4 capítulos):
##   godot --headless --fixed-fps 60 --path . -s res://tests/demo_test.gd
## - el menú carga y los créditos del juego son copia fiel de CREDITOS.md de la raíz;
## - día 1: el tutorial avanza paso a paso (simula las acciones del jugador) y termina solo
##   cuando el equipo atrapa al raptor, repara y limpia;
## - en cada día llegan turistas, pagan, se van, y al cierre hay resumen con 1–3 estrellas;
## - la tienda cobra y la mejora se aplica al día siguiente (vallas más fuertes, ayudante nuevo);
## - capítulo 2: llega Tambor; capítulo 3: la excursión (12 chicos que cuentan como visitas);
## - capítulo 4 (noche): manda al equipo con órdenes RTS a rescatar a los turistas escondidos y el
##   equipo duerme a Púa (3 dardos), lo atrapa con la red y lo lleva al laboratorio;
## - después del capítulo 4 aparece el final del demo y la escala de tiempo queda normal.

const DAY := 65.0  # días acortados; con la valla reforzada Tambor necesita un poco más de tiempo
const LIMIT := 900.0
const SEED := 47     # mismo azar en cada corrida: con días tan cortos, si Tambor se despierta no hay segundo intento

var t := 0.0
var phase := "menu"
var fails: Array[String] = []
var day_seen := 0
var tut_steps_seen := {}
var menu_frames := 0
var start_ch := 1


func _initialize() -> void:
	seed(SEED)
	_check_credits()
	change_scene_to_file(Demo.MENU)


func _process(delta: float) -> bool:
	t += delta
	if t > LIMIT:
		fails.append("se pasó el tiempo en la fase " + phase)
		return _finish()
	match phase:
		"menu":
			menu_frames += 1
			if menu_frames == 20:
				if current_scene == null or current_scene.name != "Menu":
					fails.append("el menú no cargó")
				seed(SEED)
				Demo.new_game()
				Demo.auto_dialogue = true
				var args := OS.get_cmdline_user_args()
				Demo.day_length = float(args[0]) if args.size() > 0 else DAY  # -- 150 = día real
				if args.size() > 1:  # -- 50 4 = empezar en el capítulo 4
					Demo.chapter = int(args[1])
					start_ch = Demo.chapter
					for i in Demo.chapter - 1:
						Demo.stars.append(1)
				change_scene_to_file(Demo.PARK)
				phase = "day"
		"day":
			var m := current_scene
			if m == null or not ("park" in m) or m.park == null:
				return false
			var p: ParkDay = m.park
			if Demo.day != day_seen:
				day_seen = Demo.day
				print("día %d · vallas aguantan %d · equipo %d" % [Demo.day, m.fence_max, m.figures.size()])
				if start_ch == 1 and Demo.day == 2 and m.fence_max != Maqueta_FENCE() + 2:
					fails.append("la valla reforzada no se aplicó (%d)" % m.fence_max)
				if start_ch == 1 and Demo.day == 3 and m.figures.size() != 6:
					fails.append("el ayudante contratado no apareció")
			if Demo.day == 2 and m.dinos.size() != 2:
				fails.append("Tambor no llegó en el capítulo 2")
			if p.tut >= 0 and not p.is_night():
				_drive_tutorial(m, p)
			if p.is_night() and not p.finished:
				_drive_night(m, p)
			if p.finished and get_root().get_tree().paused:
				_check_day(p)
				if Demo.day == 1:
					if not p.buy("valla"):
						fails.append("no pudo comprar la valla con %d monedas" % Demo.coins)
				elif Demo.day == 2:
					if not p.buy("ayudante"):
						fails.append("no pudo contratar con %d monedas" % Demo.coins)
				if Demo.day < Demo.DAYS:
					p._next_day()
				else:
					p._ending()
					phase = "end"
		"end":
			print("estrellas por día: %s · total %d · monedas %d" % [Demo.stars, Demo.total_stars(), Demo.coins])
			if Demo.stars.size() != Demo.DAYS:
				fails.append("faltan días: %s" % [Demo.stars])
			paused = false
			return _finish()
	return false


func Maqueta_FENCE() -> int:
	return 4


## Hace lo que haría el jugador en cada paso del tutorial.
func _drive_tutorial(m: Node, p: ParkDay) -> void:
	if not tut_steps_seen.has(p.tut):
		tut_steps_seen[p.tut] = t
		print("  tutorial paso %d (t=%.1f)" % [p.tut + 1, t])
	match p.tut:
		0:
			m._cam_target += Vector3(0.2, 0, 0)
		1:
			m.counters["drag"] += 1
		2:
			m.select(m.figure("Beto"))
			m._set_acc("balde")
		3:
			m.possess(m.figure("Beto"))
		4:
			m.unpossess()
		_:
			pass  # el resto lo resuelve el equipo solo


func _check_day(p: ParkDay) -> void:
	var s: int = Demo.stars[-1]
	print("fin del capítulo %d: fugas %d · llegaron %d · felices %d · tristes %d · ganó %d · estrellas %d" % [
		Demo.day, p.m.stats["escapes"] - p.escapes_start, p.arrivals, p.happy, p.unhappy, p.earned, s])
	if p.is_night():
		print("  noche: a salvo %d de %d · Púa: %s · golpes %d · t=%.0f s" % [p.evacuated, p.hiding_total, p.hybrid.mood() if p.hybrid else "-", p.m.stats["knocks"] - p.knocks_start, p.t])
		if int(p.m.stats.get("secured", 0)) < 1:
			fails.append("Púa no quedó encerrado")
		if p.evacuated < 4:
			fails.append("rescataron pocos turistas (%d)" % p.evacuated)
		return
	if Demo.day == 2:
		print("  Tambor atrapado %d vez/veces" % int(p.m.stats.get("cap_Tambor", 0)))
		if int(p.m.stats.get("cap_Tambor", 0)) < 1:
			for e in p.m.events:
				print("    · ", e)
			fails.append("Tambor no se escapó o no lo atraparon en el capítulo 2")
	if Demo.day == 3:
		print("  excursión: chicos felices %d de %d" % [p.kids_happy, p.kids_total])
		if p.kids_total != 12:
			fails.append("la excursión no llegó")
	if p.arrivals < 3:
		fails.append("día %d: llegaron pocos turistas (%d)" % [Demo.day, p.arrivals])
	if p.happy + p.unhappy != p.arrivals:
		fails.append("día %d: turistas sin evaluar (%d+%d de %d)" % [Demo.day, p.happy, p.unhappy, p.arrivals])
	if s < 1 or s > 3:
		fails.append("estrellas fuera de rango: %d" % s)
	if Demo.day == 1 and tut_steps_seen.size() != p._steps().size():
		fails.append("el tutorial no pasó por todos los pasos (%d)" % tut_steps_seen.size())
	if p.m.tourists.size() != 0:
		fails.append("quedaron turistas en el parque al cierre")


func _check_credits() -> void:
	var a := FileAccess.get_file_as_string("res://CREDITOS.md")
	var b := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../CREDITOS.md"))
	if a == "" or a != b:
		fails.append("godot/CREDITOS.md no es copia de ../CREDITOS.md (copiar de nuevo)")
	if Demo.credits_text().count("·") < 5:
		fails.append("los créditos del juego salieron vacíos")


func _finish() -> bool:
	if absf(Engine.time_scale - 1.0) > 0.001:
		fails.append("la escala de tiempo quedó en %.2f" % Engine.time_scale)
	for f in fails:
		print("FALLA: ", f)
	print("RESULTADO: ", "OK" if fails.is_empty() else "FALLAS=%d" % fails.size())
	quit(0 if fails.is_empty() else 1)
	return true


var _rescuers := {}  # turista -> figurita mandada
var _night_t := 0.0

## Capítulo 4: hace lo que haría el jugador con el control RTS: elige con el recuadro y manda a
## alguien del equipo (no a Lila ni a Rulo, que se ocupan de Púa) hasta cada turista escondido.
func _drive_night(m: Node, p: ParkDay) -> void:
	if p.hybrid == null:
		return
	_night_t -= 1.0 / 60.0
	if _night_t > 0.0:
		return
	_night_t = 1.0
	var free: Array = []
	for f in m.figures:
		if f.nombre != "Lila" and f.nombre != "Rulo" and not (f in _rescuers.values()) and f.is_available():
			free.append(f)
	for tt in m.tourists:
		if not tt.cower or _rescuers.has(tt):
			continue
		if free.is_empty():
			break
		var f = free.pop_back()
		m.set_group([f])
		m.counters["box"] += 1
		m.order_group(tt.pos)
		_rescuers[tt] = f
	# El que ya rescató (el turista salió) queda libre para el siguiente.
	for tt in _rescuers.keys():
		if not is_instance_valid(tt) or not tt.cower:
			_rescuers.erase(tt)
