class_name DinoRig
extends Node3D
## Esqueleto rígido de un dino voxel: cada parte (cuerpo, tramos de cuello y cola, cabeza, muslo y
## pierna de cada pata, brazos, alas) es una malla que gira sobre su articulación, como un juguete
## articulado. Las poses son diccionarios hueso -> rotación (Vector3, radianes), igual que en el
## Taller 3D de La Forja: ciclos con las patas en fase opuesta, rodilla que solo se dobla al avanzar
## y claves suavizadas. La pata que apoya siempre toca el suelo (se baja el cuerpo lo que haga falta).
##
## Ejes (Godot, el dino mira a +Z): rotación X positiva = hocico abajo / pata hacia atrás / cola
## arriba. Rotación Y = girar a la izquierda. Ala: rotación Z positiva = sube el ala izquierda.

const TAU_ := TAU

var bones := {}                 # nombre -> Node3D
var rest := {}                  # nombre -> posición de reposo
var legs: Array = []            # [{id, phase, front, foot (local de la pierna)}]
var necks: Array[String] = []
var tails: Array[String] = []
var size := Vector3.ONE         # metros (ancho, alto, largo)
var tris := 0
var quadruped := false
var flyer := false
var _rest_ground := 0.0
var _prev := {}
var _last := ""
var _from := {}
var _blend := 1.0
const BLEND := 0.2
# mirada: giro extra de cuello y cabeza hacia algo (lo fija quien use el rig; look_w = 0 la apaga)
var look_yaw := 0.0
var look_pitch := 0.0
var look_w := 0.0
## Dinos ya armados (genoma -> partes): los de la misma especie y color comparten las mallas.
static var _cache := {}
const CACHE_MAX := 96


func build(genome: Dictionary) -> void:
	var key := var_to_str(genome)
	if not _cache.has(key):
		if _cache.size() >= CACHE_MAX:
			_cache.clear()
		_cache[key] = VoxelDinoBuilder.build_rig(genome)
	var r: Dictionary = _cache[key]
	size = r["size"]
	tris = r["tris"]
	flyer = genome.get("plan", "") == "volador"
	var piv := {}
	for p in r["parts"]:
		var id: String = p["name"]
		var node := Node3D.new()
		node.name = id
		var parent: Node3D = self if p["parent"] == "" else bones[p["parent"]]
		node.position = p["pivot"] - (Vector3.ZERO if p["parent"] == "" else piv[p["parent"]])
		parent.add_child(node)
		if p["mesh"] != null:
			var mi := MeshInstance3D.new()
			mi.mesh = p["mesh"]
			node.add_child(mi)
		bones[id] = node
		rest[id] = node.position
		piv[id] = p["pivot"]
		if id.begins_with("neck"):
			necks.append(id)
		elif id.begins_with("tail"):
			tails.append(id)
	for id in bones:
		if id.begins_with("leg") and id.ends_with("a") and bones.has(id.left(-1) + "b"):
			var base: String = id.left(-1)
			var front := base.ends_with("F")
			quadruped = quadruped or front
			var shin: Node3D = bones[base + "b"]
			var foot := Vector3.ZERO
			for c in shin.get_children():
				if c is MeshInstance3D:
					var bb: AABB = c.mesh.get_aabb()
					foot = Vector3(bb.get_center().x, bb.position.y, bb.get_center().z)
			legs.append({"id": base, "front": front, "left": base.substr(3, 1) == "L", "foot": foot})
	for l in legs:
		# Bípedo: izquierda 0, derecha 0.5. Cuadrúpedo al trote: diagonales juntas.
		var ph := 0.0 if l["left"] else 0.5
		if quadruped and l["front"]:
			ph = 0.5 - ph
		l["phase"] = ph
	_rest_ground = _lowest_foot({})


func has_bone(id: String) -> bool:
	return bones.has(id)


## Aplica una pose. Claves: nombre de hueso -> rotación; "@" = desplazamiento de la raíz;
## "root" = rotación de la raíz; "body@" = desplazamiento del cuerpo; "squash" = escala vertical.
func apply(p: Dictionary) -> void:
	for id in bones:
		var b: Node3D = bones[id]
		b.rotation = p.get(id, Vector3.ZERO)
		b.position = rest[id]
	bones["body"].position += p.get("body@", Vector3.ZERO)
	position = p.get("@", Vector3.ZERO)
	rotation = p.get("root", Vector3.ZERO)
	scale = Vector3(1.0, p.get("squash", 1.0), 1.0)


## Animaciones: idle, walk, run, eat, headbutt, windup, netted, carried, dazed, sleep.
## Calcula y aplica la pose de una animación. t = segundos; gait = fase del paso (vueltas);
## u = avance 0..1 para animaciones con principio y fin; odd = cuadro impar (temblores, picoteo).
func pose(anim: String, t: float, gait := 0.0, u := 0.0, odd := false, dt := -1.0) -> Dictionary:
	var p := {}
	match anim:
		"walk":
			_gait(p, gait, 0.42, 0.75)
			_tail(p, 0.05, 0.13, gait, 0.0)
			_neck_head(p, 0.0, 0.0, 0.06 * sin(TAU_ * gait * 2.0), 0.0)
			p["body"] = Vector3(0.0, 0.0, 0.04 * sin(TAU_ * gait))
			_arms(p, 0.15 * sin(TAU_ * gait), -0.15 * sin(TAU_ * gait))
			_wings(p, 0.35 + 0.25 * sin(TAU_ * gait * 2.0), 0.9)
		"run":
			_gait(p, gait, 0.78, 1.25)
			_tail(p, 0.18, 0.05, gait, 0.0)
			p["body"] = Vector3(0.14, 0.0, 0.03 * sin(TAU_ * gait))
			_neck_head(p, 0.12, 0.0, -0.18, 0.0)
			_arms(p, -0.7, -0.7)
			_wings(p, 0.9 * sin(TAU_ * gait * 2.0), 0.0)
		"eat":
			_legs_bend(p, -0.15, 0.3)
			p["body"] = Vector3(0.16, 0.0, 0.0)
			_neck_head(p, 0.62, 0.0, 0.45 + (0.28 if odd else 0.0), 0.0)
			_tail(p, 0.25, 0.06, t * 0.5, 0.0)
			_arms(p, 0.3, 0.3)
			_wings(p, 0.15, 1.0)
		"headbutt":
			# u: 0 = se echa atrás, 0.5 = cabeza baja, 0.75–1 = embiste.
			var wind := smoothstep(0.0, 0.45, u) * (1.0 - smoothstep(0.55, 0.75, u))
			var hit := smoothstep(0.6, 0.8, u)
			_legs_bend(p, -0.3 * wind - 0.1 * hit, 0.55 * wind + 0.2 * hit)
			p["body"] = Vector3(-0.12 * wind + 0.32 * hit, 0.0, 0.0)
			_neck_head(p, -0.15 * wind + 0.3 * hit, 0.0, -0.3 * wind + 0.25 * hit, 0.0)
			_tail(p, 0.15 * wind + 0.3 * hit, 0.04, t, 0.0)
			_arms(p, -0.6 * hit, -0.6 * hit)
			p["@"] = Vector3(0, 0, size.z * 0.13 * hit)
		"windup":
			# Aviso antes de la carga: se agacha, cola arriba y meneándose, mira a la presa.
			_legs_bend(p, -0.45, 0.95)
			p["body"] = Vector3(0.2, 0.0, 0.0)
			_neck_head(p, 0.12, 0.0, -0.3, 0.0)
			_tail(p, 0.4, 0.26, t * 4.0, 0.0)
			_arms(p, -0.9, -0.9)
			_wings(p, 0.8, 0.0)
			p["@"] = Vector3(size.x * (0.012 if odd else -0.012), 0, 0)
		"netted":
			# Pataleo dentro de la red.
			for i in legs.size():
				var l: Dictionary = legs[i]
				var k := sin(t * 13.0 + i * 1.7)
				p[l["id"] + "a"] = Vector3(0.6 * k, 0, 0)
				p[l["id"] + "b"] = Vector3(0.5 + 0.4 * k, 0, 0)
			_tail(p, 0.1, 0.42, t * 3.0, 0.0)
			_neck_head(p, -0.1, 0.25 * sin(t * 9.0), -0.2, 0.0)
			p["root"] = Vector3(0, 0, 0.12 * sin(t * 7.0))
			_arms(p, -1.2 + 0.5 * sin(t * 11.0), -1.2 - 0.5 * sin(t * 11.0))
			_wings(p, 0.6 * sin(t * 15.0), 0.4)
		"carried":
			# Lo arrastran de vuelta dentro de la red: echado y hecho un bollo, se mece con cada tirón.
			var sw := sin(t * 6.0)
			_legs_bend(p, -1.05, 2.1)
			p["body"] = Vector3(0.05 + 0.03 * sw, 0.0, 0.05 * sw)
			p["root"] = Vector3(0, 0, 0.08 * sw)
			_neck_head(p, 0.5, 0.35, 0.4, 0.25)
			_tail(p, -0.45, 0.04, t * 0.6, 0.6)
			_arms(p, 0.9, 0.9)
			_wings(p, -0.4, 1.0)
		"dazed":
			# Mareado por el dardo: paso lento y desparejo, se bambolea, la cabeza le da vueltas.
			_gait(p, gait, 0.3, 0.5)
			var w := sin(t * 2.3)
			p["root"] = Vector3(0, 0, 0.14 * w)
			p["body"] = Vector3(0.08, 0.0, 0.06 * sin(t * 3.1))
			_neck_head(p, 0.3 + 0.1 * sin(t * 1.7), 0.35 * sin(t * 1.9), 0.25, 0.45 * sin(t * 2.6))
			_tail(p, -0.25, 0.06, t * 0.4, 0.0)
			_arms(p, 0.6, 0.45)
			_wings(p, -0.25, 0.5)
		"sleep":
			# Dormido: patas plegadas, panza al suelo, cuello y cola caídos, respira hondo.
			var br := sin(TAU_ * t / 3.2)
			_legs_bend(p, -1.0, 2.0)
			p["body"] = Vector3(0.05, 0.0, 0.0)
			p["root"] = Vector3(0, 0, 0.22)
			p["squash"] = 1.0 + 0.03 * br
			_neck_head(p, 0.55, 0.3, 0.35 + 0.04 * br, 0.3)
			_tail(p, -0.5, 0.0, 0.0, 0.55)
			_arms(p, 0.9, 0.9)
			_wings(p, -0.4, 1.0)
		_:  # idle: respira, mira alrededor, la cola se mece
			var b := sin(TAU_ * t / 2.6)
			p["body"] = Vector3(0.025 * b, 0.0, 0.0)
			p["squash"] = 1.0 + 0.012 * b
			_neck_head(p, -0.03 * b, 0.35 * sin(t * 0.55), 0.05 * b, 0.12 * sin(t * 0.31))
			_tail(p, 0.03, 0.08, t * 0.35, 0.0)
			_arms(p, 0.1 * b, 0.1 * b)
			_wings(p, 0.1 + 0.05 * b, 1.0)
	_ground(p)
	# Al cambiar de animación: en stop-motion, un cuadro intermedio ("in-between"); con animación
	# fluida (dt >= 0), una mezcla suave de BLEND segundos desde la última pose.
	if anim != _last and not _prev.is_empty():
		_from = _prev
		_blend = 0.0 if dt >= 0.0 else BLEND
		if dt < 0.0:
			p = _mix(_prev, p, 0.5)
	if dt >= 0.0 and _blend < BLEND and not _from.is_empty():
		_blend += dt
		p = _mix(_from, p, smoothstep(0.0, BLEND, _blend))
	_prev = p
	_last = anim
	apply(p if look_w < 0.01 else _with_look(p))
	return p


## La pose con el cuello y la cabeza girados hacia lo que mira (no toca la pose original).
func _with_look(p: Dictionary) -> Dictionary:
	var q := p.duplicate()
	var n := maxi(1, necks.size())
	for id in necks:
		var a: Vector3 = q.get(id, Vector3.ZERO)
		q[id] = Vector3(a.x + look_pitch * 0.4 / n * look_w, lerpf(a.y, look_yaw * 0.6 / n, look_w), a.z)
	var h: Vector3 = q.get("head", Vector3.ZERO)
	var share := 0.4 if not necks.is_empty() else 0.7
	q["head"] = Vector3(h.x + look_pitch * 0.6 * look_w, lerpf(h.y, look_yaw * share, look_w), h.z)
	return q


# ------------------------------------------------------------------ piezas de pose
func _gait(p: Dictionary, ph: float, amp: float, knee: float) -> void:
	for l in legs:
		var a: float = TAU_ * (ph + l["phase"])
		p[l["id"] + "a"] = Vector3(amp * sin(a), 0, 0)
		p[l["id"] + "b"] = Vector3(0.08 + knee * maxf(0.0, -cos(a)), 0, 0)


## Agacharse: muslo adelante (hip < 0) y pierna atrás (knee > 0).
func _legs_bend(p: Dictionary, hip: float, knee: float) -> void:
	for l in legs:
		p[l["id"] + "a"] = Vector3(hip, 0, 0)
		p[l["id"] + "b"] = Vector3(knee, 0, 0)


## Cola: lift (rad, + arriba) repartido entre los tramos; onda lateral que viaja a la punta.
func _tail(p: Dictionary, lift: float, amp: float, phase: float, yaw: float) -> void:
	var n := maxi(1, tails.size())
	for i in tails.size():
		p[tails[i]] = Vector3(-lift / n, yaw / n + amp * sin(TAU_ * phase - i * 0.9) * (1.0 + 0.35 * i), 0)


func _neck_head(p: Dictionary, pitch: float, yaw: float, head_pitch: float, head_roll: float) -> void:
	var n := maxi(1, necks.size())
	for id in necks:
		p[id] = Vector3(pitch / n, yaw * 0.6 / n, 0)
	p["head"] = Vector3(head_pitch, yaw * 0.4, head_roll)


func _arms(p: Dictionary, left: float, right: float) -> void:
	if bones.has("armL"):
		p["armL"] = Vector3(left, 0, 0)
		p["armR"] = Vector3(right, 0, 0)


## flap: + sube; fold: 0 = abiertas, 1 = plegadas hacia atrás.
func _wings(p: Dictionary, flap: float, fold: float) -> void:
	if bones.has("wingL"):
		p["wingL"] = Vector3(0, 1.1 * fold, flap)
		p["wingR"] = Vector3(0, -1.1 * fold, -flap)


## Baja (o sube) la raíz para que la pata más baja siga tocando el suelo.
func _ground(p: Dictionary) -> void:
	if legs.is_empty() or flyer:
		return
	var dy := _rest_ground - _lowest_foot(p)
	p["@"] = p.get("@", Vector3.ZERO) + Vector3(0, dy, 0)


func _lowest_foot(p: Dictionary) -> float:
	var low := INF
	for l in legs:
		var ra: float = p.get(l["id"] + "a", Vector3.ZERO).x
		var rb: float = p.get(l["id"] + "b", Vector3.ZERO).x
		var knee: Vector3 = rest[l["id"] + "a"] + _rx(rest[l["id"] + "b"], ra)
		var foot := knee + _rx(l["foot"], ra + rb)
		low = minf(low, foot.y)
	return low


static func _rx(v: Vector3, ang: float) -> Vector3:
	return Vector3(v.x, v.y * cos(ang) - v.z * sin(ang), v.y * sin(ang) + v.z * cos(ang))


static func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var r := {}
	for k in b:
		var va = a.get(k, 1.0 if k == "squash" else Vector3.ZERO)
		r[k] = lerp(va, b[k], t)
	for k in a:
		if not r.has(k):
			r[k] = lerp(a[k], 1.0 if k == "squash" else Vector3.ZERO, t)
	return r
