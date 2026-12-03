class_name PackMind
extends RefCounted
## La mente secreta de una manada lista (raptores sobre todo; también dilofosaurios y el T-Rex,
## que aprenden más lento). Ve y oye a las figuritas, las acecha, carga, las busca donde las perdió
## y aprende de lo que le pasa:
##   emboscada — si se le escapan, aprende a esperar escondida junto al agua o al campamento
##   flanqueo  — en grupo, unos cortan el paso mientras otro persigue
##   cerca     — tras tocar la cerca eléctrica, vigila el campamento y entra apenas se corta la luz
##   horario   — recuerda a qué hora atrapó a alguien y vuelve a rondar a esa hora
## El jugador nunca ve los números: lo descubre por lo que hacen (y por el diario de la isla).
## No hay jerarquías ni rangos: cada manada recuerda solo lo que le pasó a ella.

const TACTICS := ["emboscada", "flanqueo", "cerca", "horario"]
const NAMES := ["Sombra", "Garra", "Susurro", "Tuerto", "Ráfaga", "Pico", "Ceniza", "Zarpa", "Niebla", "Chispa",
	"Cicatriz", "Eco"]
const REVEAL := {
	"emboscada": "%s esperaba escondido cerca del agua. Aprendió a emboscar.",
	"flanqueo": "Los raptores de %s se separan para cortar el paso. Aprendieron a rodear.",
	"cerca": "%s rondaba la cerca justo cuando se cortó la luz. Aprendió a vigilar el campamento.",
	"horario": "%s vuelve al campamento a la misma hora. Recuerda cuándo salimos.",
}
const SIGHT := 24.0
const CHARGE_AT := 11.0
const CHARGE_MAX := 7.0      # segundos de carga antes de cansarse

var name := ""
var learn := {"emboscada": 0.0, "flanqueo": 0.0, "cerca": 0.0, "horario": 0.0}
var catches := 0
var fails := 0
var hours: Array = []
var revealed := {}
# en memoria (no se guarda)
var state := "patrulla"      # patrulla · acecho · carga · buscar · emboscada · cerca
var target: Figurita = null
var last_seen := Vector3.INF
var state_t := 0.0
var rate := 1.0


func _init(learn_rate := 1.0) -> void:
	rate = learn_rate


func knows(t: String) -> bool:
	return float(learn.get(t, 0.0)) >= 0.5


func to_dict() -> Dictionary:
	return {"name": name, "learn": learn.duplicate(), "catches": catches, "fails": fails, "hours": hours.duplicate(),
		"revealed": revealed.duplicate()}


static func from_dict(d: Dictionary, learn_rate: float) -> PackMind:
	var m := PackMind.new(learn_rate)
	m.name = String(d.get("name", ""))
	for t in TACTICS:
		m.learn[t] = float((d.get("learn", {}) as Dictionary).get(t, 0.0))
	m.catches = int(d.get("catches", 0))
	m.fails = int(d.get("fails", 0))
	m.hours = (d.get("hours", []) as Array).duplicate()
	m.revealed = (d.get("revealed", {}) as Dictionary).duplicate()
	return m


## Ganas de ir por una figurita: hambre, aburrimiento o estrés (0..1).
static func drive(h: Dictionary) -> float:
	return maxf(maxf(float(h["hunger"]) - 0.4, float(h.get("bored", 0.0))), float(h.get("stress", 0.0)))


## Piensa cada medio segundo. Devuelve true si decidió qué hace la manada.
func think(r: Node, h: Dictionary, dt: float) -> bool:
	var members: Array = h["members"]
	var lead: WildDino = members[0]
	state_t += dt
	if r.calm_t > 0.0:  # el director pidió calma: se aleja un rato
		if state in ["acecho", "carga", "buscar", "cerca"]:
			state = "patrulla"
			target = null
			r._set_do(h, "pasear", h["home"], 12.0)
			return true
		return false
	var want := drive(h)
	var seen := spot(r, h, lead)
	if seen != null and (want > 0.35 or state in ["acecho", "carga", "emboscada"]):
		var dist := _flat(lead.pos, seen.pos)
		target = seen
		last_seen = seen.pos
		if state == "carga" and state_t > CHARGE_MAX:
			_lost(r, h, true)  # se cansó
			return true
		if state == "carga" or dist < CHARGE_AT:
			if state != "carga":
				state = "carga"
				state_t = 0.0
				lead.act = "rugir"  # aviso: ruge antes de cargar
				lead.timer = 0.6
				r.sfx("rugido", lead.pos, -2.0)
			r._set_do(h, "cazar_humano", seen.pos, 1.0)
		else:
			state = "acecho"
			r._set_do(h, "acechar", seen.pos, 1.0)
		return true
	if state in ["acecho", "carga"]:
		_lost(r, h, state == "carga")
		return true
	if state == "buscar":
		if state_t > 14.0:
			state = "patrulla"
			fails += 1
			grow("emboscada", 0.45, r, h)
			if members.size() > 1:
				grow("flanqueo", 0.3, r, h)
			return false
		var p: Vector3 = last_seen + Vector3(r._rng.randf_range(-6, 6), 0, r._rng.randf_range(-6, 6))
		r._set_do(h, "buscar", r.clamp_to_map(p), 3.0)
		return true
	if state == "emboscada" and float(h["busy"]) > 0.0:
		return true
	if state == "cerca" and not r.powered():
		r._set_do(h, "buscar", r.island.camp, 3.0)
		return true
	state = "patrulla"
	if want < 0.5:
		return false
	# tácticas aprendidas
	if knows("cerca") and not r.powered():
		state = "cerca"
		state_t = 0.0
		_reveal("cerca", r)
		r._set_do(h, "buscar", r.island.camp, 3.0)
		return true
	if knows("horario") and _hour_match(float(r.hour)):
		_reveal("horario", r)
		r._set_do(h, "buscar", _camp_edge(r, lead.pos), 6.0)
		return true
	if knows("emboscada") and r._rng.randf() < 0.35:
		var spot_p: Variant = _ambush_point(r, lead.pos)
		if spot_p != null:
			state = "emboscada"
			state_t = 0.0
			r._set_do(h, "emboscada", spot_p, 28.0)
			return true
	return false


## La figurita más cercana que la manada ve u oye (null si ninguna).
func spot(r: Node, _h: Dictionary, lead: WildDino) -> Figurita:
	var best: Figurita = null
	var bd := INF
	var eye := lead.pos + Vector3(0, lead.rig.size.y * 0.8, 0)
	for f: Figurita in r.figures:
		if not is_instance_valid(f) or not f.is_available() or f.vehicle != null or f.turista:
			continue
		if r.powered() and r.in_camp(f.pos):
			continue
		var dist := _flat(lead.pos, f.pos)
		var sight := SIGHT + (8.0 if state == "emboscada" else 0.0)
		var running: bool = f.possessed and f.move_input.length() > 0.7 or f.order != Vector3.INF
		if r.hidden_at(f.pos) and not running:
			sight *= 0.45
		var ok: bool = dist < sight and not r.island.canopy_blocks(eye, f.pos + Vector3(0, 1.0, 0))
		if not ok and running and dist < 12.0:
			ok = true  # la oye correr
		if ok and dist < bd:
			bd = dist
			best = f
	return best


func on_catch(r: Node, h: Dictionary) -> void:
	catches += 1
	hours.append(snappedf(float(r.hour), 0.5))
	if hours.size() > 6:
		hours.pop_front()
	state = "patrulla"
	target = null
	grow("flanqueo", 0.3, r, h)
	if catches >= 2:
		grow("horario", 0.35, r, h)


func on_shock(r: Node, h: Dictionary) -> void:
	grow("cerca", 0.22, r, h)


func on_power_cut(r: Node, h: Dictionary) -> void:
	grow("cerca", 0.3, r, h)


## Aprende un poco de una táctica. Al cruzar la mitad, la manada se gana un apodo.
func grow(t: String, amount: float, r: Node, h: Dictionary) -> void:
	var before := float(learn[t])
	learn[t] = clampf(before + amount * rate, 0.0, 1.0)
	if before < 0.5 and float(learn[t]) >= 0.5 and name == "":
		name = NAMES[r._rng.randi_range(0, NAMES.size() - 1)]
		r.event("Los guardaparques le pusieron nombre a un %s que aprende rápido: %s." % [r.info_name(h["sp"]).to_lower(), name])
		r.log_day(3, "Al %s más listo lo llamamos %s." % [r.info_name(h["sp"]).to_lower(), name])


func _reveal(t: String, r: Node) -> void:
	if revealed.has(t):
		return
	revealed[t] = true
	var who := name if name != "" else "Un depredador"
	r.event(REVEAL[t] % who)
	r.log_day(4, REVEAL[t] % who)


func _lost(r: Node, h: Dictionary, was_charge: bool) -> void:
	state = "buscar"
	state_t = 0.0
	if was_charge and target != null and is_instance_valid(target):
		r.log_day(3, "%s escapó de %s por poco." % [target.nombre, name if name != "" else "un " + r.info_name(h["sp"]).to_lower()])
		r.calm_t = maxf(r.calm_t, 25.0)
	target = null


func _hour_match(hr: float) -> bool:
	for x in hours:
		if absf(float(x) - hr) < 1.0:
			return true
	return false


func _camp_edge(r: Node, from: Vector3) -> Vector3:
	var c: Vector3 = r.island.camp
	var d := from - c
	d.y = 0
	if d.length() < 0.1:
		d = Vector3(1, 0, 0)
	return r.clamp_to_map(c + d.normalized() * (r.CAMP_R + 4.0))


## Un lugar escondido (bosque o arboleda) cerca de un bebedero, de la orilla o del campamento.
func _ambush_point(r: Node, from: Vector3) -> Variant:
	var spots: Array[Vector3] = []
	for it in r.items:
		if it["kind"] == "bebedero" and r.item_works(it):
			spots.append(it["pos"])
	spots.append(_camp_edge(r, from))
	var shore: Variant = r.island.nearest_shore(from, 40.0)
	if shore != null:
		spots.append(shore)
	var c: Vector3 = spots[r._rng.randi_range(0, spots.size() - 1)]
	for k in 12:
		var p: Vector3 = r.clamp_to_map(c + Vector3(r._rng.randf_range(-9, 9), 0, r._rng.randf_range(-9, 9)))
		if r.hidden_at(p) and not r.island.is_deep(p) and not r.in_camp(p):
			return p
	return r.clamp_to_map(c + Vector3(6, 0, 6))


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
