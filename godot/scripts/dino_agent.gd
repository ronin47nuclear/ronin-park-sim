class_name DinoAgent
extends Node3D
## Dinosaurio de la maqueta. Dentro de su corral pasea, come y, si se estresa, busca la valla más
## débil y la embiste hasta romperla. Suelto, persigue a la gente con una pose de aviso antes de
## cada carga. El dardo lo marea y lo duerme (los grandes necesitan más de uno); la red lo atrapa y
## una figurita lo arrastra de vuelta, saltando la valla. El híbrido del laboratorio no tiene corral:
## atrapado, vuelve al laboratorio.

const STEP := 0.1           # stop-motion (si la animación fluida está apagada)
const STRESS_RATE := 2.5
const DAZE_TIME := 3.5
const SLEEP_TIME := 12.0

## Conducta por especie. hits = golpes a la valla por embestida; darts = dardos para dormirlo;
## net_sleep = la red solo sirve con el dino mareado o dormido.
const KINDS := {
	"raptor": {"hunt": 2.5, "windup": 0.7, "charge": 6.0, "charge_t": 1.1, "knock": 1.1, "hits": 1, "darts": 1,
		"net_sleep": false, "walk": 1.3},
	"triceratops": {"hunt": 4.0, "windup": 1.1, "charge": 4.6, "charge_t": 1.5, "knock": 1.6, "hits": 2, "darts": 2,
		"net_sleep": true, "walk": 1.0},
	"hibrido": {"hunt": 3.0, "windup": 0.9, "charge": 6.2, "charge_t": 1.0, "knock": 1.4, "hits": 2, "darts": 3,
		"net_sleep": true, "walk": 1.5},
}

enum S { PEN, TO_FEEDER, EATING, TO_FENCE, HEADBUTT, ESCAPING, LOOSE, WINDUP, CHARGE, NETTED, CARRIED, DAZED, ASLEEP, SECURED }

var world: Node
var species := "raptor"
var nombre := "Raptor"      # apodo (Raspita, Tambor…)
var dex_key := "raptor"     # ficha de la Dinopedia (los híbridos comparten una)
var especie := "raptor"     # nombre de la especie para mostrar
var pen: Pen
var kind: Dictionary
var pos := Vector3.ZERO
var heading := 0.0
var stress := 20.0
var state := S.PEN
var target := Vector3.ZERO
var column := Vector2i.ZERO
var trouble := 40.0         # cuenta regresiva para inquietarse (la maneja la maqueta)
var darts := 0              # dardos recibidos en esta fuga
var darts_needed := 1
var net_needs_sleep := false
var captor: Node3D          # la figurita que lo arrastra de vuelta
var sleepy := false         # de noche duerme en su corral: no se estresa

var _timer := 0.0
var _hunt := 2.0
var _t := 0.0
var _frame := 0
var _clock := 0.0
var _out := false
var _charge_dir := Vector3.ZERO
var _victim = null
var _visual: Node3D
var rig: DinoRig
var anim := "idle"
var _gait := 0.0
var _last_pos := Vector3.ZERO
var _net: MeshInstance3D
var _rope: MeshInstance3D
var _label: Label3D
var _box := AABB()          # caja del dino en reposo (local)
var _lift := 0.0            # altura extra al pasar por encima de la valla


func setup(w: Node, id: String, p: Vector3, home: Pen = null, apodo := "", genome := {}) -> void:
	world = w
	species = id
	pen = home
	var g: Dictionary = genome if not genome.is_empty() else DinoDNA.preset(id)
	especie = DinoDNA.name_of(g) if not genome.is_empty() else String(DinoDNA.SPECIES[id]["nombre"])
	nombre = apodo if apodo != "" else especie
	kind = KINDS.get(id, KINDS["hibrido"]) if genome.is_empty() else KINDS["hibrido"]
	dex_key = id if genome.is_empty() else "hibrido"
	darts_needed = int(kind["darts"])
	net_needs_sleep = bool(kind["net_sleep"])
	pos = p
	target = p
	_visual = Node3D.new()
	add_child(_visual)
	rig = DinoRig.new()
	rig.build(g)
	_visual.add_child(rig)
	_box = _rig_box()
	_last_pos = p
	_net = MeshInstance3D.new()
	_net.mesh = _net_mesh()
	_net.visible = false
	_visual.add_child(_net)
	_rope = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 1.0)
	_rope.mesh = bm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.8, 0.72, 0.5)
	_rope.material_override = rm
	_rope.visible = false
	add_child(_rope)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 72
	_label.outline_size = 16
	_label.pixel_size = 0.008
	_label.position.y = maxf(3.0, rig.size.y + 1.0)
	_visual.add_child(_label)
	if pen == null:  # sin corral: arranca suelto
		_out = true
		state = S.LOOSE
		_hunt = 1.0


## Caja del dino en reposo, a partir de las mallas del rig.
func _rig_box() -> AABB:
	var box := AABB()
	var first := true
	for b in rig.bones.values():
		for c in (b as Node3D).get_children():
			if c is MeshInstance3D:
				var a: AABB = rig.global_transform.affine_inverse() * (c as MeshInstance3D).global_transform * (c as MeshInstance3D).mesh.get_aabb()
				box = a if first else box.merge(a)
				first = false
	return box


## Red de soga: una cúpula de cuerdas (meridianos y paralelos de cubitos) sobre el dino echado.
func _net_mesh() -> ArrayMesh:
	var st := VoxelMesher.begin()
	var c := _box.get_center()
	var rx := _box.size.x * 0.62 + 0.25
	var rz := _box.size.z * 0.55 + 0.25
	var ry := maxf(0.9, _box.size.y * 0.62)
	var rope := Color(0.82, 0.74, 0.5)
	var knot := Color(0.62, 0.5, 0.3)
	var s := 0.07
	# Cubitos pegados (paso menor que su lado) para que la soga se vea continua, no punteada.
	var arc := PI * 0.5 * maxf(maxf(rx, rz), ry)
	for m in 12:  # meridianos
		var a := TAU * m / 12.0
		var n := ceili(arc / (s * 0.8))
		for i in n + 1:
			var phi := PI * 0.5 * i / n
			var p := Vector3(cos(a) * cos(phi) * rx + c.x, sin(phi) * ry, sin(a) * cos(phi) * rz + c.z)
			VoxelMesher.box(st, p - Vector3.ONE * s * 0.5, Vector3.ONE * s, rope)
	for k in [0.0, 0.35, 0.68]:  # paralelos (el de abajo toca el suelo)
		var phi: float = PI * 0.5 * k
		var n := ceili(TAU * maxf(rx, rz) * cos(phi) / (s * 0.8))
		for i in n:
			var a := TAU * i / n
			var p := Vector3(cos(a) * cos(phi) * rx + c.x, sin(phi) * ry + 0.03, sin(a) * cos(phi) * rz + c.z)
			VoxelMesher.box(st, p - Vector3.ONE * s * 0.5, Vector3.ONE * s, knot if i % maxi(1, n / 8) == 0 else rope)
	VoxelMesher.box(st, Vector3(c.x - 0.1, ry - 0.05, c.z - 0.1), Vector3(0.2, 0.2, 0.2), knot)  # nudo de arriba
	return VoxelMesher.commit(st)


# ------------------------------------------------------------------ consultas
func is_loose() -> bool:
	return state == S.LOOSE or state == S.WINDUP or state == S.CHARGE or (state == S.ESCAPING and _out) \
		or state == S.DAZED or state == S.ASLEEP


## Suelto y despierto: asusta a los turistas.
func is_threat() -> bool:
	return is_loose() and state != S.ASLEEP


## El dardo sirve contra el dino suelto que todavía está despierto y de pie.
func can_dart() -> bool:
	return state == S.LOOSE or state == S.WINDUP or state == S.CHARGE or (state == S.ESCAPING and _out)


## La red: los chicos se atrapan despiertos; los grandes, solo mareados o dormidos.
func can_net() -> bool:
	if not is_loose():
		return false
	return not net_needs_sleep or state == S.DAZED or state == S.ASLEEP


func in_pen() -> bool:
	return state == S.PEN or state == S.TO_FEEDER or state == S.EATING or state == S.TO_FENCE or state == S.HEADBUTT


func mood() -> String:
	if state == S.SECURED:
		return "encerrado en el laboratorio"
	if state == S.DAZED:
		return "mareado por el dardo"
	if state == S.ASLEEP:
		return "dormido (¡rápido, la red!)"
	if is_loose() or state == S.ESCAPING:
		return "¡SUELTO!" + ("" if darts == 0 else " (dardos %d/%d)" % [darts, darts_needed])
	if state == S.NETTED or state == S.CARRIED:
		return "atrapado en la red"
	if state == S.EATING:
		return "comiendo"
	if state == S.HEADBUTT or state == S.TO_FENCE:
		return "embistiendo la valla"
	if stress < 40.0:
		return "tranquilo"
	if stress < 70.0:
		return "con hambre"
	return "inquieto"


## Le pega un dardo. Si ya recibió los que necesita, se marea y después se duerme.
func dart_hit(by: Node3D = null) -> void:
	darts += 1
	var who: String = by.nombre if by is Figurita else "Alguien"
	if darts < darts_needed:
		_label.text = "%d/%d" % [darts, darts_needed]
		# Se sacude el dardo: corta la carga y tarda un poco en volver a perseguir (y va más lento).
		if state == S.WINDUP or state == S.CHARGE:
			state = S.LOOSE
		_hunt = maxf(_hunt, 3.0)
		_victim = null
		world.event("¡Dardo! %s le acertó a %s: le falta%s %d más." % [who, nombre, "n" if darts_needed - darts > 1 else "", darts_needed - darts])
		return
	state = S.DAZED
	_timer = DAZE_TIME
	_out = true
	_victim = null
	_label.text = "?!"
	target = pos
	world.event("¡Dardo! %s le acertó a %s: se está mareando." % [who, nombre])


## Atrapado por una figurita con red: después lo arrastra de vuelta.
func net(by: Node3D) -> void:
	var was_asleep := state == S.ASLEEP or state == S.DAZED
	state = S.NETTED
	_timer = 0.6 if was_asleep else 1.4
	_net.visible = true
	_label.text = ""
	captor = by
	if by is Figurita and not by.possessed:
		by.escort = self
	world.on_captured(self, by)


## Hacia dónde lo arrastran: su corral o, si no tiene, la puerta del laboratorio.
func goal() -> Vector3:
	return pen.center() if pen else world.lab_door()


## Punto delante del dino (camino a casa) donde camina quien lo arrastra.
func drag_lead() -> Vector3:
	var d := _flat(goal() - pos)
	if d.length() < 0.01:
		return pos
	return pos + d.normalized() * (_box.size.z * 0.5 + 1.3)


# ------------------------------------------------------------------ comportamiento
func _process(delta: float) -> void:
	if state == S.SECURED:
		return
	if in_pen() and not sleepy:
		stress = minf(100.0, stress + STRESS_RATE * delta)
	match state:
		S.PEN when sleepy:  # de noche: duerme quieto
			pass
		S.PEN:
			_timer -= delta
			if _flat(target - pos).length() < 0.3 or _timer <= 0.0:
				target = pen.random_point(world._rng)
				_timer = randf_range(2.0, 5.0)
			_walk(target, delta, 1.1)
			_decide()
		S.TO_FEEDER:
			if not pen.feeder_full:
				state = S.PEN
			elif _walk(pen.feeder_inside, delta, 1.6) < 0.4:
				state = S.EATING
				_timer = 2.0
				_label.text = "ñam"
		S.EATING:
			_timer -= delta
			if _timer <= 0.0:
				world.eat_feeder(pen)
				stress = 10.0
				state = S.PEN
				_label.text = ""
		S.TO_FENCE:
			if world.is_broken(column):
				_start_escape(column)
			elif _walk(world.column_inside(column), delta, 1.8) < 0.3:
				_face(world.column_center(column))
				state = S.HEADBUTT
				_timer = 0.7
		S.HEADBUTT:
			if stress < 60.0:
				state = S.PEN
			else:
				_timer -= delta
				if _timer <= 0.0:
					_timer = 1.2
					if world.damage_column(column, int(kind["hits"])):
						_start_escape(column)
		S.ESCAPING:
			if _walk(target, delta, 2.4) < 0.3:
				if _out:
					state = S.LOOSE
					_hunt = 1.5
					darts = 0
					world.on_escaped(self)
				else:
					_out = true
					target = world.column_center(column) + world.column_normal(column) * 3.0
		S.LOOSE:
			if _flat(target - pos).length() < 0.4:
				target = world.random_map_point()
			_walk(target, delta, float(kind["walk"]) * _slow())
			_hunt -= delta
			if _hunt <= 0.0:
				_hunt = float(kind["hunt"])
				_victim = world.nearest_human(pos, 9.0)
				if _victim:
					state = S.WINDUP
					_timer = float(kind["windup"])
					_label.text = "!"
					world.sfx("rugido", pos, -3.0)
		S.WINDUP:
			if _victim != null and is_instance_valid(_victim):
				var vp: Vector3 = _victim.pos
				_face(vp)
			_timer -= delta
			if _timer <= 0.0:
				_charge_dir = Vector3(sin(heading), 0, cos(heading))
				state = S.CHARGE
				_timer = float(kind["charge_t"])
				_label.text = "" if darts == 0 else "%d/%d" % [darts, darts_needed]
		S.CHARGE:
			pos = world.clamp_to_map(pos + _charge_dir * float(kind["charge"]) * _slow() * delta)
			world.knock_near(pos + _charge_dir * (_box.size.z * 0.3), float(kind["knock"]), pos - _charge_dir)
			_timer -= delta
			if _timer <= 0.0:
				state = S.LOOSE
				target = world.random_map_point()
		S.DAZED:  # tambalea despacio, sin rumbo
			_timer -= delta
			if _flat(target - pos).length() < 0.2:
				target = world.clamp_to_map(pos + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)))
			_walk(target, delta, 0.45)
			if _timer <= 0.0:
				state = S.ASLEEP
				_timer = SLEEP_TIME
				_label.text = "Zzz"
				world.event("%s se durmió. ¡Ahora la red!" % nombre)
		S.ASLEEP:
			_timer -= delta
			_label.text = "Zzz" if int(_clock * 2.0) % 2 == 0 else "zZz"
			if _timer <= 0.0:
				state = S.LOOSE
				darts = 0
				_hunt = 3.0
				target = world.random_map_point()
				_label.text = "!"
				world.event("¡%s se despertó!" % nombre)
		S.NETTED:
			_timer -= delta
			if _timer <= 0.0:
				state = S.CARRIED
		S.CARRIED:
			_carry(delta)
	if in_pen():
		pos = pen.clamp_in(pos)
	_animate(delta)


## Arrastrado dentro de la red: avanza a saltitos hacia casa y pasa por encima de la valla.
func _carry(delta: float) -> void:
	var left := _walk(goal(), delta, 1.5)
	if pen:
		var e := pen.edge_distance(pos)
		_lift = maxf(0.0, 1.0 - absf(e) / 1.4) * 2.0  # por encima de la valla
	if left < 0.3:
		_lift = 0.0
		_net.visible = false
		_rope.visible = false
		if captor and is_instance_valid(captor) and captor.get("escort") == self:
			captor.escort = null
		captor = null
		_out = false
		darts = 0
		if pen:
			state = S.PEN
			stress = 30.0
			_timer = 0.0
			world.on_returned(self)
		else:
			state = S.SECURED
			visible = false
			world.on_secured(self)


func _decide() -> void:
	if stress > 40.0 and pen.feeder_full:
		state = S.TO_FEEDER
	elif stress >= 85.0:
		var broken: Variant = world.broken_column_near(pos, pen)
		if broken != null:
			_start_escape(broken)
		else:
			column = world.weakest_column(pos, pen)
			state = S.TO_FENCE


func _start_escape(col: Vector2i) -> void:
	column = col
	_out = false
	state = S.ESCAPING
	target = world.column_center(col)


func _walk(t: Vector3, delta: float, spd: float) -> float:
	var d := _flat(t - pos)
	var dist := d.length()
	if dist > 0.001:
		pos += d / dist * minf(spd * delta, dist)
		heading = atan2(d.x, d.z)
	return maxf(0.0, dist - spd * delta)


func _face(t: Vector3) -> void:
	var d := _flat(t - pos)
	if d.length() > 0.01:
		heading = atan2(d.x, d.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


# ------------------------------------------------------------------ animación
func _animate(delta: float) -> void:
	var smooth := Demo.smooth_anim
	_t += delta
	if not smooth and _t < STEP:
		_place()
		return
	var dt := _t
	_t = 0.0 if smooth else fmod(_t, STEP)
	_frame += 1
	_clock += dt if smooth else STEP
	var odd := (int(_clock * 10.0) % 2 == 1) if smooth else (_frame % 2 == 1)
	var moved := _flat(pos - _last_pos).length()
	_last_pos = pos
	var speed := moved / maxf(dt if smooth else STEP, 0.0001)
	_gait += moved / maxf(0.3, rig.size.z * 0.55)
	var u := 0.0
	match state:
		S.HEADBUTT:
			anim = "headbutt"
			u = clampf(1.0 - _timer / 1.2, 0.0, 1.0)
		S.WINDUP:
			anim = "windup"
		S.EATING:
			anim = "eat"
		S.NETTED:
			anim = "sleep" if _timer < 0.7 else "netted"
		S.CARRIED:
			anim = "carried"
		S.DAZED:
			anim = "dazed"
		S.ASLEEP:
			anim = "sleep"
			u = clampf(1.0 - _timer / SLEEP_TIME, 0.0, 1.0)
		S.PEN when sleepy:
			anim = "sleep"
			u = 1.0
		_:
			if speed > 2.0:
				anim = "run"
			elif speed > 0.15:
				anim = "walk"
			else:
				anim = "idle"
	rig.pose(anim, _clock, _gait, u, odd, dt if smooth else -1.0)
	if anim == "run" and ((odd and not smooth) or (smooth and _frame % 6 == 0)):
		world.kick_dust(pos - Vector3(sin(heading), 0, cos(heading)) * rig.size.z * 0.3)
	_place()


func _place() -> void:
	var p := pos
	if state == S.CARRIED:
		p.y += _lift + absf(sin(_clock * 6.0)) * 0.12  # saltitos al arrastrarlo
	_visual.position = p
	_visual.rotation = Vector3(0, heading, 0)
	var show_rope := state == S.CARRIED and captor != null and is_instance_valid(captor)
	_rope.visible = show_rope
	if show_rope:
		var a: Vector3 = captor.pos + Vector3(0, 1.0, 0)
		var b := p + Vector3(0, maxf(0.9, _box.size.y * 0.62), 0)
		var len := a.distance_to(b)
		if len > 0.05:
			_rope.position = (a + b) * 0.5
			_rope.look_at_from_position(_rope.position, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
			_rope.scale = Vector3(1, 1, len)


## Cada dardo que todavía no lo durmió lo hace un poco más lento.
func _slow() -> float:
	return 1.0 - 0.18 * float(darts) / maxf(1.0, float(darts_needed))
