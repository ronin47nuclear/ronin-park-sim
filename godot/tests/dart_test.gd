extends SceneTree
## Prueba headless del dardo tranquilizante:
##   godot --headless --fixed-fps 60 --path . -s res://tests/dart_test.gd
## Rulo arranca sin red, así que el raptor suelto solo se frena con el dardo de Lila. Verifica que
## el dardo lo deja mareado y después dormido, que dormido no persigue a nadie, y que cuando Rulo
## recupera la red lo atrapa. También verifica que ninguna figurita de afuera cruce la valla sana.

const LIMIT := 240.0

var m: Node
var t := 0.0
var started := false
var dazed_at := -1.0
var asleep_at := -1.0
var net_given := false
var fails: Array[String] = []
var knocks_asleep := -1


func _initialize() -> void:
	m = load("res://scenes/maqueta.tscn").instantiate()
	root.add_child(m)


func _process(delta: float) -> bool:
	t += delta
	if not started and t > 1.0:
		started = true
		m.figure("Beto").set_accessory("")
		m.figure("Rulo").set_accessory("")
		m.eat_feeder()
		m.dino.stress = 100.0
	var d: DinoAgent = m.dino
	if d.state == DinoAgent.S.DAZED and dazed_at < 0.0:
		dazed_at = t
		print("mareado a t=%.1f" % t)
	if d.state == DinoAgent.S.ASLEEP and asleep_at < 0.0:
		asleep_at = t
		print("dormido a t=%.1f" % t)
	if asleep_at > 0.0 and not net_given and t > asleep_at + 0.5:
		net_given = true
		m.figure("Rulo").set_accessory("red")
	if d.state == DinoAgent.S.ASLEEP and knocks_asleep < 0:
		knocks_asleep = m.stats["knocks"]
	if d.state == DinoAgent.S.ASLEEP and m.stats["knocks"] > knocks_asleep:
		fails.append("embistió a alguien dormido")
	_check_fence()
	var captured: bool = m.stats["captures"] >= 1
	if captured or t > LIMIT:
		if dazed_at < 0.0:
			fails.append("el dardo nunca acertó")
		if asleep_at < 0.0:
			fails.append("nunca se durmió")
		elif dazed_at > 0.0 and absf(asleep_at - dazed_at - DinoAgent.DAZE_TIME) > 0.3:
			fails.append("mareo de %.1f s (esperado %.1f)" % [asleep_at - dazed_at, DinoAgent.DAZE_TIME])
		if not captured:
			fails.append("Rulo no lo atrapó después del dardo")
		print("t=%.1f s  stats=%s" % [t, m.stats])
		for e in m.events:
			print("  · ", e)
		for f in fails:
			print("FALLA: ", f)
		print("RESULTADO: ", "OK" if fails.is_empty() else "FALLAS=%d" % fails.size())
		quit(0 if fails.is_empty() else 1)
	return false


## Ninguna figurita que camina puede quedar dentro del corral si entró por un tramo sano.
## (Solo mira las que caminan; las que vuelan pueden caer adentro.)
var _was_out := {}

func _check_fence() -> void:
	for f in m.figures:
		var inside: bool = m.is_inside_pen(f.pos)
		var key: String = f.nombre
		if _was_out.get(key, false) and inside and f.state == Figurita.S.WALK:
			var gap := false
			for col in m.fence:
				if m.is_broken(col) and Vector2(f.pos.x, f.pos.z).distance_to(Vector2(m.column_center(col).x, m.column_center(col).z)) < 2.0:
					gap = true
			if not gap:
				fails.append("%s cruzó la valla sana en %s" % [key, f.pos])
		_was_out[key] = not inside
