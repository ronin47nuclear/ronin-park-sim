class_name PhotoMode
extends Control
## Visor de cámara: desde los ojos de la figurita (a pie o parada en el jeep). Mouse: apuntar,
## rueda: zoom, clic o Espacio: foto, C / Esc / clic derecho: guardar la cámara.
## El tiempo va más lento mientras miras. Cada foto se puntúa (encuadre, tamaño, comportamiento,
## rareza y composición), se guarda en el álbum (Demo.photos) y descubre datos de la Dinopedia.

const FOV := 38.0
const FOV_MIN := 7.0
const FOV_MAX := 55.0
const SLOW := 0.4
const PARTS := [["encuadre", "Encuadre", 30], ["tamano", "Tamaño", 20], ["comportamiento", "Comportamiento", 25],
	["rareza", "Rareza", 15], ["composicion", "Composición", 10]]
const THUMB := Vector2i(320, 180)

var world: Node
var active := false
var yaw := 0.0
var pitch := 0.0
var fov := FOV
var live := {}        # lo que se vería en la foto ahora (se recalcula 6 veces por segundo)
var last := {}        # última foto sacada
var shots := 0
var _eval_t := 0.0
var _flash := 0.0
var _card: PanelContainer
var _card_img: TextureRect
var _card_text: Label
var _card_t := 0.0
var _info: Label
var _busy := false
var _who: Figurita   # figurita escondida mientras miras por el visor


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_info = Label.new()
	_info.anchor_left = 0.5
	_info.anchor_right = 0.5
	_info.anchor_top = 1.0
	_info.anchor_bottom = 1.0
	_info.offset_left = -360
	_info.offset_right = 360
	_info.offset_top = -150
	_info.offset_bottom = -60
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.add_theme_font_size_override("font_size", 18)
	_info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_info.add_theme_constant_override("outline_size", 6)
	add_child(_info)


## La tarjeta de resultado vive aparte (se ve también después de guardar la cámara).
func build_card(layer: CanvasLayer) -> void:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", Demo.panel_style())
	_card.anchor_left = 1.0
	_card.anchor_right = 1.0
	_card.offset_left = -372
	_card.offset_right = -16
	_card.offset_top = 16
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	layer.add_child(_card)
	var vb := VBoxContainer.new()
	_card.add_child(vb)
	_card_img = TextureRect.new()
	_card_img.custom_minimum_size = Vector2(THUMB)
	_card_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	vb.add_child(_card_img)
	_card_text = Label.new()
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.custom_minimum_size = Vector2(330, 0)
	_card_text.add_theme_font_size_override("font_size", 15)
	vb.add_child(_card_text)


func can_open() -> bool:
	return world.possessed != null and world.possessed.is_available()


func open() -> void:
	if active or not can_open():
		return
	active = true
	visible = true
	var f: Figurita = world.possessed
	yaw = f.heading
	pitch = -0.06
	fov = FOV
	world.juice.time_base = SLOW
	_who = f
	f.visible = false  # que su propia cabeza no tape la foto
	world.counters["camera"] = world.counters.get("camera", 0) + 1
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_evaluate_now()


func close() -> void:
	if not active:
		return
	active = false
	visible = false
	if _who and is_instance_valid(_who):
		_who.visible = true
	_who = null
	world.juice.time_base = 1.0
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func eye() -> Vector3:
	var f: Figurita = world.possessed
	var up := 2.9 if f.vehicle != null else 2.0  # en el jeep se para en el asiento: ve por encima de la valla
	if world.has_method("eye_bonus"):
		up += world.eye_bonus(f.pos)
	return f.pos + Vector3(0, up, 0) + Vector3(sin(yaw), 0, cos(yaw)) * 0.25


func look_dir() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


func apply_camera(cam: Camera3D) -> void:
	var e := eye()
	cam.fov = fov
	cam.look_at_from_position(e, e + look_dir())


func _process(delta: float) -> void:
	if _card and _card.visible:
		_card_t -= delta
		if _card_t <= 0.0:
			_card.visible = false
	_flash = maxf(0.0, _flash - delta * 3.0)
	if not active:
		return
	if world.possessed == null or not can_open():
		close()
		return
	_eval_t -= delta
	if _eval_t <= 0.0:
		_evaluate_now()
	queue_redraw()


func _evaluate_now() -> void:
	_eval_t = 0.16
	var cam: Camera3D = world.get_viewport().get_camera_3d()
	if cam == null:
		return
	apply_camera(cam)
	live = evaluate(cam, get_viewport_rect().size, world.photo_subjects(), eye(), Demo.dex, world.fence_blocks)
	if live.is_empty():
		_info.text = "No hay ningún dinosaurio en el cuadro\nRueda: zoom · Clic: foto · C: guardar la cámara"
	else:
		_info.text = "%s — %s\n%s   %d pts\nRueda: zoom · Clic: foto · C: guardar la cámara" % [
			who(live), live["beh_label"], _stars_text(int(live["stars"])), int(live["total"])]


# ------------------------------------------------------------------ puntuación
## Mira todos los dinos y devuelve la mejor foto posible con esta cámara (o {} si no sale ninguno).
static func evaluate(cam: Camera3D, vp: Vector2, dinos: Array, from: Vector3, dex: Dictionary,
		blocks: Callable = Callable()) -> Dictionary:
	var best := {}
	for d in dinos:
		if not is_instance_valid(d) or not d.visible or (d is DinoAgent and d.state == DinoAgent.S.SECURED):
			continue
		var r: Dictionary = score_dino(cam, vp, d, from, dex, blocks)
		if not r.is_empty() and (best.is_empty() or int(r["total"]) > int(best["total"])):
			best = r
	if best.is_empty():
		return best
	# manada: cuántos de la misma especie salen en el cuadro (3 o más suman composición)
	var n := 0
	for d in dinos:
		if is_instance_valid(d) and d.visible and d.dex_key == best["key"] and not cam.is_position_behind(d.pos):
			if Rect2(Vector2.ZERO, vp).has_point(cam.unproject_position(d.pos + Vector3(0, d.rig.size.y * 0.5, 0))):
				n += 1
	best["herd"] = n
	if n >= 3:
		var comp: int = best["parts"]["composicion"]
		best["parts"]["composicion"] = mini(10, comp + 4)
		best["total"] = int(best["total"]) + int(best["parts"]["composicion"]) - comp
		best["stars"] = stars_for(int(best["total"]))
		best["beh_label"] = String(best["beh_label"]) + " · manada de %d" % n
	return best


static func score_dino(cam: Camera3D, vp: Vector2, d: Node3D, from: Vector3, dex: Dictionary,
		blocks: Callable = Callable()) -> Dictionary:
	var sz: Vector3 = d.rig.size
	var fwd := Vector3(sin(d.heading), 0, cos(d.heading))
	var side := Vector3(fwd.z, 0, -fwd.x)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var behind := 0
	for cx in [-0.5, 0.5]:
		for cy in [0.0, 1.0]:
			for cz in [-0.5, 0.5]:
				var p: Vector3 = d.pos + side * sz.x * cx + Vector3(0, sz.y * cy, 0) + fwd * sz.z * cz
				if cam.is_position_behind(p):
					behind += 1
					continue
				var s := cam.unproject_position(p)
				lo = Vector2(minf(lo.x, s.x), minf(lo.y, s.y))
				hi = Vector2(maxf(hi.x, s.x), maxf(hi.y, s.y))
	if behind >= 8:
		return {}
	var rect := Rect2(lo, hi - lo)
	var area := maxf(rect.get_area(), 1.0)
	var clip := rect.intersection(Rect2(Vector2.ZERO, vp))
	var inside := clip.get_area() / area if rect.intersects(Rect2(Vector2.ZERO, vp)) else 0.0
	if behind > 0:
		inside *= 0.5
	var size := maxf(rect.size.x / vp.x, rect.size.y / vp.y)
	if inside < 0.2 or size < 0.025:
		return {}
	var p := {}
	var hidden := blocks.is_valid() and bool(blocks.call(from, d.pos + Vector3(0, sz.y * 0.5, 0)))
	p["encuadre"] = roundi(30.0 * pow(inside, 1.5) * (0.55 if hidden else 1.0))
	var t := 0.0
	if size < 0.3:
		t = inverse_lerp(0.025, 0.3, size)
	elif size <= 0.8:
		t = 1.0
	else:
		t = clampf(lerpf(1.0, 0.25, inverse_lerp(0.8, 1.6, size)), 0.15, 1.0)
	p["tamano"] = roundi(20.0 * t)
	var act := act_of(d)
	var beh := Dinopedia.behaviour(act)
	p["comportamiento"] = int(beh[1])
	var e: Dictionary = dex.get(d.dex_key, {})
	if e.is_empty():
		p["rareza"] = 15
	elif not (e["beh"] as Dictionary).has(act):
		p["rareza"] = 9
	else:
		p["rareza"] = 3
	var c := clip.get_center() / vp
	var dmin := 1.0
	for q in [Vector2(1, 1) / 3.0, Vector2(2, 1) / 3.0, Vector2(1, 2) / 3.0, Vector2(2, 2) / 3.0, Vector2(0.5, 0.5)]:
		dmin = minf(dmin, c.distance_to(q))
	var place := clampf(1.0 - dmin / 0.22, 0.0, 1.0)
	var to_cam := Vector3(from.x - d.pos.x, 0, from.z - d.pos.z).normalized()
	var face := clampf((fwd.dot(to_cam) + 0.3) / 1.0, 0.0, 1.0)
	p["composicion"] = roundi(6.0 * place + 4.0 * face)
	var rare: bool = d.get("rare") == true
	if rare:
		p["rareza"] = 15
	var total := 0
	for k in p:
		total += int(p[k])
	return {"dino": d, "key": d.dex_key, "nombre": d.nombre, "especie": d.especie, "anim": act, "act": act, "rare": rare,
		"beh_label": beh[0], "hidden": hidden, "parts": p, "total": total, "stars": stars_for(total), "rect": rect}


## Conducta que se ve: los dinos salvajes la dicen (act); los de la maqueta se traducen de su animación.
static func act_of(d: Node3D) -> String:
	if d is DinoAgent:
		if d.state == DinoAgent.S.CHARGE:
			return "cargar"
		var a: String = d.anim
		if a == "eat":
			return "pastar" if Ecology.is_herbivore(d.species) else "comer"
		return {"idle": "descansar", "walk": "pasear", "run": "correr", "sleep": "dormir", "headbutt": "embestir",
			"windup": "cargar", "dazed": "mareado", "netted": "red", "carried": "trasladado"}.get(a, "descansar")
	return String(d.get("act"))


## "Raspita · Raptor", o solo "Gallimimus" si no tiene apodo.
static func who(r: Dictionary) -> String:
	return String(r["nombre"]) if String(r["nombre"]).begins_with(String(r["especie"])) else "%s · %s" % [r["nombre"], r["especie"]]


static func stars_for(total: int) -> int:
	if total >= 88:
		return 3
	if total >= 60:
		return 2
	if total >= 30:
		return 1
	return 0


static func _stars_text(n: int) -> String:
	return "★".repeat(n) + "☆".repeat(3 - n)


# ------------------------------------------------------------------ foto
func shoot() -> void:
	if not active or _busy:
		return
	_evaluate_now()
	var r := live.duplicate()
	shots += 1
	world.sfx("ui", null, 2.0)
	var img: Image = null
	if DisplayServer.get_name() != "headless":
		_busy = true
		visible = false  # la foto sale sin el marco del visor
		await RenderingServer.frame_post_draw
		img = world.get_viewport().get_texture().get_image()
		visible = active
		_busy = false
		if img:
			img.resize(THUMB.x, THUMB.y, Image.INTERPOLATE_BILINEAR)
	_flash = 1.0
	record(r, img)
	_show_card(r, img)


## Guarda la foto en el álbum y actualiza la Dinopedia. Devuelve los datos nuevos descubiertos.
func record(r: Dictionary, img: Image) -> Array:
	last = r
	if r.is_empty():
		return []
	var key: String = r["key"]
	var before := Dinopedia.unlocked(key, Demo.dex)
	if not Demo.dex.has(key):
		Demo.dex[key] = {"beh": {}, "best": 0, "stars": 0}
	var e: Dictionary = Demo.dex[key]
	var old_stars := int(e["stars"])
	var old_beh := int(e["beh"].get(r["anim"], -1))
	e["beh"][r["anim"]] = maxi(old_beh, int(r["total"]))
	e["best"] = maxi(int(e["best"]), int(r["total"]))
	e["stars"] = maxi(old_stars, int(r["stars"]))
	Demo.photos.append({"key": key, "nombre": r["nombre"], "especie": r["especie"], "beh": r["beh_label"],
		"total": r["total"], "stars": r["stars"], "img": img})
	var now := Dinopedia.unlocked(key, Demo.dex)
	var fresh := []
	for i in now:
		if not i in before:
			fresh.append(Dinopedia.ENTRIES[key]["datos"][i][1])
	r["facts"] = fresh
	# En la campaña, mejorar tu foto de un comportamiento paga (no se puede repetir la misma foto para cobrar).
	var gain := 0
	if Demo.mode == "campaign" or Demo.mode == "reserva":
		var had := stars_for(old_beh) if old_beh >= 0 else 0
		gain = 4 * maxi(0, int(r["stars"]) - had) + 3 * fresh.size()
		Demo.coins += gain
	r["coins"] = gain
	world.counters["photo"] = world.counters.get("photo", 0) + 1
	if world.has_method("on_photo"):
		world.on_photo(r)
	world.event("Foto de %s %s: %s" % [r["nombre"], r["beh_label"], _stars_text(int(r["stars"]))])
	if int(r["stars"]) >= 2:
		world.sfx("exito", null, -4.0)
	return fresh


func _show_card(r: Dictionary, img: Image) -> void:
	if _card == null:
		return
	_card_img.texture = ImageTexture.create_from_image(img) if img else null
	_card_img.visible = img != null
	var lines := PackedStringArray()
	if r.is_empty():
		lines.append("Foto sin dinosaurios.\nApunta a uno y acércate con la rueda.")
	else:
		lines.append("%s — %s" % [who(r), r["beh_label"]])
		lines.append("%s   %d / 100" % [_stars_text(int(r["stars"])), int(r["total"])])
		if r.get("hidden", false):
			lines.append("Algo le tapa la cara (una valla o los árboles). Prueba desde otro lado o desde más alto.")
		for part in PARTS:
			lines.append("  %s: %d / %d" % [part[1], int(r["parts"][part[0]]), part[2]])
		for f in r.get("facts", []):
			lines.append("\nDato nuevo en la Dinopedia:\n" + f)
		if int(r.get("coins", 0)) > 0:
			lines.append("+%d monedas" % int(r["coins"]))
	_card_text.text = "\n".join(lines)
	_card.visible = true
	_card_t = 6.0


# ------------------------------------------------------------------ dibujo y entrada
func _draw() -> void:
	var s := size
	var m := 46.0
	var l := 46.0
	var c := Color(1, 1, 1, 0.85)
	for corner in [Vector2(m, m), Vector2(s.x - m, m), Vector2(m, s.y - m), Vector2(s.x - m, s.y - m)]:
		var dx := l if corner.x < s.x / 2 else -l
		var dy := l if corner.y < s.y / 2 else -l
		draw_line(corner, corner + Vector2(dx, 0), c, 3.0)
		draw_line(corner, corner + Vector2(0, dy), c, 3.0)
	var faint := Color(1, 1, 1, 0.18)
	for i in [1, 2]:
		draw_line(Vector2(s.x * i / 3.0, m), Vector2(s.x * i / 3.0, s.y - m), faint, 1.0)
		draw_line(Vector2(m, s.y * i / 3.0), Vector2(s.x - m, s.y * i / 3.0), faint, 1.0)
	var mid := s / 2
	draw_line(mid - Vector2(12, 0), mid + Vector2(12, 0), c, 1.5)
	draw_line(mid - Vector2(0, 12), mid + Vector2(0, 12), c, 1.5)
	draw_string(get_theme_default_font(), Vector2(m + 8, m + 26), "x%.1f" % (FOV / fov), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, c)
	draw_string(get_theme_default_font(), Vector2(s.x - m - 140, m + 26), "FOTOS: %d" % shots, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, c)
	if not live.is_empty():
		var r: Rect2 = live["rect"]
		var col: Color = [Color(1, 0.4, 0.3), Color(1, 0.8, 0.3), Color(0.6, 1, 0.5), Color(0.5, 1, 0.9)][int(live["stars"])]
		var k := minf(24.0, minf(r.size.x, r.size.y) * 0.3)
		for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
			var dx := k if corner.x <= r.get_center().x else -k
			var dy := k if corner.y <= r.get_center().y else -k
			draw_line(corner, corner + Vector2(dx, 0), col, 2.0)
			draw_line(corner, corner + Vector2(0, dy), col, 2.0)
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, _flash * 0.8))


func _input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		var k := 0.0035 * fov / FOV
		yaw -= mm.relative.x * k
		pitch = clampf(pitch - mm.relative.y * k, -1.2, 0.9)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				fov = maxf(FOV_MIN, fov * 0.88)
			MOUSE_BUTTON_WHEEL_DOWN:
				fov = minf(FOV_MAX, fov / 0.88)
			MOUSE_BUTTON_LEFT:
				shoot()
			MOUSE_BUTTON_RIGHT:
				close()
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo:
		var kc := (e as InputEventKey).keycode
		if kc == KEY_SPACE or kc == KEY_ENTER:
			shoot()
			get_viewport().set_input_as_handled()
		elif kc == KEY_C or kc == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif kc == KEY_A or kc == KEY_LEFT:
			yaw += 0.08
		elif kc == KEY_D or kc == KEY_RIGHT:
			yaw -= 0.08
