class_name Reserve
extends Maqueta
## Reserva libre (sandbox): una isla nueva en cada partida (semilla), con biomas y manadas salvajes.
## Cada manada busca agua, comida y su bioma; los carnívoros persiguen a sus presas y las presas
## huyen. Si una manada está cómoda nacen crías; si no, se muda. Tú recorres la isla a pie o en
## jeep sacando fotos, colocas bebederos, helechos, arboledas y comederos, y liberas especies nuevas.
## Encargos y eventos cambian en cada partida. Hereda de Maqueta la cámara, las figuritas, el jeep,
## el visor de fotos y la Dinopedia.

const DAY_LEN := 600.0          # segundos reales por día completo (24 h)
const START_FUNDS := 220
const RARE_CHANCE := 0.06
var MAX_DINOS := 60

var island: IslandGen
var wild: Array[WildDino] = []
var herds: Array[Dictionary] = []
var items: Array[Dictionary] = []   # {kind, pos, node}
var encargos: Array[Dictionary] = []
var hour := 8.5
var day_n := 1
var tool := ""                       # objeto que se va a colocar con el próximo clic ("" = ninguno)
var release_species := ""
var done_encargos := 0
var births := 0
var _sun: DirectionalLight3D
var _env: Environment
var _think_t := 0.0
var _comfort_t := 0.0
var _event_t := 120.0
var _items_root: Node3D
var _tools_box: VBoxContainer
var _tool_label: Label
var _picker: VBoxContainer
var _tools_panel: PanelContainer
var _save_t := 60.0
var _loaded := false
# mundo vivo: desgaste, cerca del campamento, clima, diario y el director de los depredadores listos
const REPAIR_COST := 5
var camp_r := 10.0                 # medio lado del cuadrado de la cerca eléctrica del campamento
var calm_t := 0.0                  # segundos en que el director pide a los depredadores que se alejen
var weather := ""                  # "" o "tormenta"
var weather_t := 0.0               # horas de tormenta que quedan
var season := ""                   # "", "sequia" o "celo" (dura el día)
var diary: Array = []              # [{day, lines}]
var _today: Array = []             # [[prioridad, texto]] de lo que pasa hoy
var _stats := {"fotos": 0, "crias": 0, "atrapados": 0, "arreglos": 0}
var _pending_crew := 0             # reemplazos que llegan en el bote al amanecer
var _menace := 0.0
var _quiet_t := 0.0
var _shock_t := {}
var _t_live := 0.0
var _live_think_t := 0.0
var _wire_mat: StandardMaterial3D
var _rain: CPUParticles3D
var _flash := 0.0
var _bolt_t := 8.0
var _bolt_hit := false
var _last_hour := -1
var _was_powered := true
var _sep_t := 0.0
var net: ReserveNet                # sala compartida (null = a solas)
var _diary_card: PanelContainer
var _diary_win: PanelContainer
const CREW_NAMES := ["Nico", "Tamara", "Joaquín", "Maite", "Rafa", "Inés", "Bruno", "Carla", "Dani", "Olga", "Tomás", "Vera"]
const PIXEL_COLORS := [Color(0.86, 0.7, 0.55), Color(0.74, 0.66, 0.44), Color(0.36, 0.4, 0.26), Color(0.78, 0.68, 0.45),
	Color(0.36, 0.22, 0.12)]


func _ready() -> void:
	var save := {}
	var guest := Demo.coop != null and not Demo.coop.anfitrion
	if guest:  # la isla del anfitrión; las manadas llegan aparte (ReserveNet)
		save = Demo.coop.mundo["datos"]
		Demo.reserve_seed = int(save["seed"])
	elif Demo.reserve_continue:
		save = read_save(Demo.reserve_save_path)
		if not save.is_empty():
			Demo.reserve_seed = int(save["seed"])
	Demo.reserve_continue = false
	_rng.seed = Demo.reserve_seed + (int(save.get("day", 0)) * 7919 if not save.is_empty() else 0)
	trouble_enabled = false
	sound = SoundDirector.new()
	add_child(sound)
	juice = Juice.new()
	add_child(juice)
	if Demo.coins <= 0 or Demo.mode != "reserva":
		Demo.coins = START_FUNDS
	Demo.mode = "reserva"
	if not save.is_empty():
		Demo.coins = int(save["coins"])
	if not save.is_empty():
		Demo.reserve_size = int(save.get("size", 160))
		Demo.reserve_creative = bool(save.get("creative", false))
	IslandGen.N = Demo.reserve_size
	var area := float(IslandGen.N * IslandGen.N) / (160.0 * 160.0)
	MAX_DINOS = int(60 * clampf(area, 1.0, 1.6))
	island = IslandGen.new()
	island.generate(Demo.reserve_seed, Demo.reserve_creative)
	if not save.is_empty() and save.has("edits"):
		island.apply_edits(save["edits"])
	_build_world()
	jeep = Jeep.new()
	add_child(jeep)
	var cp := island.camp
	jeep.setup(self, cp + Vector3(3.0, 0, 1.5), PI * 0.5)
	jeep.position.y = ground(jeep.position)
	add_crew("Lila", "guardaparque", [2, "corto", 2], clamp_to_map(cp + Vector3(-1.0, 0, -1.5)))
	add_crew("Beto", "cuidador", [3, "cola", 0], clamp_to_map(cp + Vector3(0.2, 0, -1.5)), "llave")
	_camera = Camera3D.new()
	_camera.fov = 38
	_camera.far = 400
	add_child(_camera)
	_cam_target = cp
	_cam_dist = 40.0
	_cam_pitch = 0.75
	ui_title = ("ISLA CREATIVA %d" if Demo.reserve_creative else "RESERVA · ISLA %d") % Demo.reserve_seed
	_build_ui()
	_build_tools()
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	album = Album.new()
	add_child(album)
	if not save.is_empty():
		_restore(save, guest)
		event("Llegaste a la Isla %d. G: recoger · C: cámara · Enter: chat." % Demo.reserve_seed if guest else "Vuelves a la Isla %d, día %d. Tus manadas te esperan." % [Demo.reserve_seed, day_n])
	else:
		_spawn_item("generador", clamp_to_map(island.camp + Vector3(5.5, 0, -6.0)))
		_spawn_roster()
		for k in 3:
			_new_encargo()
		event("Bienvenido a la Isla %d. Sube al jeep (J) y saca fotos (C). Tab: Dinopedia." % Demo.reserve_seed)
	_loaded = not guest
	_was_powered = powered()
	_last_hour = int(hour)
	for it in items:
		_mark_item(it)
	if Demo.coop:
		net = ReserveNet.new()
		add_child(net)
		net.setup(self, Demo.coop)
	_update_ui()
	_update_camera(1.0)
	sound.start_ambient()


func _build_world() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.66, 0.74, 0.78)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.72, 0.74, 0.78)
	_env.ambient_light_energy = 0.7
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.7, 0.74, 0.76)
	_env.fog_density = 0.0016
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	add_child(_sun)
	island.build_nodes(self)
	_items_root = Node3D.new()
	add_child(_items_root)
	# campamento: caseta de guardaparques
	var vox := {}
	VoxelMesher.fill(vox, Vector3i(0, 0, 0), Vector3i(5, 3, 4), Color(0.56, 0.44, 0.3))
	VoxelMesher.fill(vox, Vector3i(-1, 4, -1), Vector3i(6, 4, 5), Color(0.4, 0.42, 0.3))
	vox.erase(Vector3i(2, 0, 4))
	vox.erase(Vector3i(2, 1, 4))
	var hut := MeshInstance3D.new()
	hut.mesh = VoxelMesher.voxels(vox, 0.5)
	hut.position = island.camp + Vector3(-1.5, 0, -6.0)
	add_child(hut)
	_build_fence()
	_build_rain()
	_apply_light()


# ------------------------------------------------------------------ terreno (lo usan figuritas, jeep y dinos)
func ground(p: Vector3) -> float:
	return island.height_at(p)


func ground_y(p: Vector3) -> float:
	return ground(p)


func clamp_flat(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, 1.0, IslandGen.N - 1.0), p.y, clampf(p.z, 1.0, IslandGen.N - 1.0))


func clamp_to_map(p: Vector3) -> Vector3:
	var q := clamp_flat(p)
	q.y = ground(q)
	return q


func can_walk(a: Vector3, b: Vector3) -> bool:
	if not island.in_map(b) or island.is_deep(b):
		return false
	if island.trunks.has(island.idx(b)) and island.idx(b) != island.idx(a):
		return false
	var pc: Variant = _walls.get(island.idx(b))
	if pc != null and island.idx(b) != island.idx(a) and String(pc["k"]) != "puerta":
		return false
	return absi(island.level_at(b) - island.level_at(a)) <= 1


func fence_move(from: Vector3, to: Vector3) -> Vector3:
	var t := clamp_flat(to)
	if can_walk(from, t):
		t.y = ground(t)
		return t
	# deslizarse por un eje
	for alt in [Vector3(t.x, 0, from.z), Vector3(from.x, 0, t.z)]:
		if can_walk(from, alt):
			alt.y = ground(alt)
			return alt
	return Vector3(from.x, ground(from), from.z)


func fence_blocks(a: Vector3, b: Vector3) -> bool:
	return island.canopy_blocks(a, b)


func photo_subjects() -> Array:
	var all: Array = []
	all.append_array(dinos)
	all.append_array(wild)
	return all


func _ground_point(m: Vector2) -> Variant:
	var o := _camera.project_ray_origin(m)
	var d := _camera.project_ray_normal(m)
	var t := 0.0
	while t < 500.0:
		var p := o + d * t
		if island.in_map(p) and p.y <= ground(p) + 0.01:
			return Vector3(p.x, ground(p), p.z)
		if p.y < -2.0:
			break
		t += 0.5
	if d.y < -0.001:
		return o + d * ((island.water_y() - o.y) / d.y)
	return null


## Parada en un mirador se ve desde más alto (fotos por encima de los árboles y de la manada).
func eye_bonus(p: Vector3) -> float:
	for it in items:
		if it["kind"] == "mirador" and item_works(it) and Vector2(p.x - it["pos"].x, p.z - it["pos"].z).length() < 3.5:
			return 5.0
	return 0.0


func zoom_out() -> void:
	if possessed:
		unpossess()
		return
	_cam_dist = minf(140.0 * IslandGen.N / 160.0, _cam_dist * 1.15)


# ------------------------------------------------------------------ especies y manadas
func _spawn_roster() -> void:
	var roster: Array[String] = []
	for sp in Ecology.SPECIES:
		var prefs: Array = Ecology.SPECIES[sp]["biomas"]
		var room := 0
		for b in prefs:
			room += int(island.biome_count.get(b, 0))
		if room > 250 and _rng.randf() < float(Ecology.SPECIES[sp]["rareza"]):
			roster.append(sp)
	if not "triceratops" in roster:
		roster.append("triceratops")
	if not "pteranodon" in roster and int(island.biome_count.get(Ecology.B.PLAYA, 0)) > 100:
		roster.append("pteranodon")
	var extra := int(round(float(IslandGen.N * IslandGen.N) / (160.0 * 160.0))) - 1
	for sp in roster:
		var n := (2 if Ecology.is_herbivore(sp) and _rng.randf() < 0.5 else 1) + extra
		for k in n:
			add_herd(sp, island.random_point(int(Ecology.SPECIES[sp]["biomas"][0]), _rng))


func add_herd(sp: String, at: Vector3, count := -1) -> Dictionary:
	var size: Array = Ecology.SPECIES[sp]["manada"]
	if count < 0:
		count = _rng.randi_range(size[0], size[1])
	var h := {"sp": sp, "members": [], "home": at, "goal": at, "do": "pasear", "comfort": 60.0,
		"thirst": _rng.randf_range(0.0, 0.8), "hunger": _rng.randf_range(0.0, 0.8), "busy": 0.0,
		"prey": null, "comfy_t": 0.0, "sad_t": 0.0, "why": "", "stress": 0.0, "bored": _rng.randf_range(0.0, 0.3),
		"mind": PackMind.new(float(Ecology.SMART[sp])) if Ecology.SMART.has(sp) else null}
	herds.append(h)
	for i in count:
		_add_member(h, at + Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4)))
	return h


func _add_member(h: Dictionary, at: Vector3, baby := false, fixed := {}) -> WildDino:
	if wild.size() >= MAX_DINOS:
		return null
	var sp: String = h["sp"]
	var g := DinoDNA.preset(sp)
	var rare: bool = bool(fixed["rare"]) if fixed.has("rare") else _rng.randf() < RARE_CHANCE
	if fixed.has("pal"):
		g["paleta"] = fixed["pal"]
	elif rare:
		var pals := DinoDNA.PALETTES.keys()
		pals.erase(g["paleta"])
		g["paleta"] = pals[_rng.randi_range(0, pals.size() - 1)]
	var d := WildDino.new()
	add_child(d)
	var p := clamp_to_map(at)
	if island.is_deep(p):
		p = clamp_to_map(h["home"])
	d.setup(self, sp, p, g, rare, baby)
	d.palette = String(g["paleta"])
	d.herd = h
	var r := maxf(1.0, d.rig.size.z * 0.8)
	var k: int = (h["members"] as Array).size()
	d.slot = Vector3(cos(k * 2.4) * r * (1 + k / 3), 0, sin(k * 2.4) * r * (1 + k / 3))
	if d.flyer:
		d.act = "volar"
		d.pos.y += 9.0
	h["members"].append(d)
	wild.append(d)
	return d


func is_guest() -> bool:
	return net != null and net.invitado


## Invitado de una sala: el mundo lo simula el anfitrión; aquí solo cámara, luz e interfaz.
func _guest_process(delta: float) -> void:
	_update_debris(delta)
	_t_live += delta
	_control_possessed(delta)
	_update_camera(delta)
	_ui_layer.visible = not photo.active
	_tools_panel.visible = false
	hour = fmod(hour + delta * 24.0 / DAY_LEN, 24.0)
	_apply_light()
	if _rain:
		_rain.emitting = weather == "tormenta"
		if possessed:
			_rain.global_position = possessed.pos + Vector3(0, 22, 0)
	_ui_t -= delta
	if _ui_t <= 0.0:
		_ui_t = 0.2
		_update_ui()


## Con el chat, la pausa o el álbum abiertos, el teclado no mueve nada.
func _control_possessed(real_dt: float) -> void:
	if net and net.ocupado():
		if possessed:
			possessed.move_input = Vector3.ZERO
			if possessed.vehicle == jeep:
				jeep.throttle = 0.0
				jeep.steer = 0.0
		return
	super._control_possessed(real_dt)


func _pan_camera(real_dt: float) -> void:
	if net == null or not net.ocupado():
		super._pan_camera(real_dt)


## A la persona de otro no se la agarra ni se la maneja.
func _pick(m: Vector2) -> Figurita:
	var f := super._pick(m)
	return null if f and f.net else f


func possess(f: Figurita) -> void:
	if f and f.net:
		return
	super.possess(f)


func unpossess() -> void:
	if not is_guest():
		super.unpossess()


func board_jeep(f: Figurita) -> void:
	super.board_jeep(f)
	if f and jeep.rider == f:
		jeep.net = f.net             # lo mueve el juego de quien va al volante


func leave_jeep(f: Figurita) -> void:
	var was := f != null and jeep != null and jeep.rider == f
	super.leave_jeep(f)
	if was:
		jeep.net = is_guest()


func drive_jeep(f: Figurita) -> void:
	if jeep and jeep.rider and jeep.rider.net:
		super.event("%s está manejando el jeep." % jeep.rider.nombre)
		return
	super.drive_jeep(f)


func event(msg: String) -> void:
	if is_guest() and msg.begins_with("Estás dentro"):
		return
	super.event(msg)
	if net:
		net.aviso(msg)


## Dino que mueve el anfitrión.
func puppet_dino(sp: String, pal: String, rare: bool, baby: bool, at: Vector3) -> WildDino:
	var g := DinoDNA.preset(sp)
	g["paleta"] = pal
	var d := WildDino.new()
	add_child(d)
	d.net = true
	d.setup(self, sp, at, g, rare, baby)
	d.palette = pal
	d.net_to(at, d.heading, "pasear")
	wild.append(d)
	return d


## Objetos del anfitrión: agrega los nuevos, saca los que ya no están y copia el desgaste.
func net_items(list: Array) -> void:
	var seen := {}
	for a: Array in list:
		var key := [a[0], a[1]]
		seen[key] = true
		var it: Dictionary = {}
		for x in items:
			if x["kind"] == a[0] and x["pos"] == a[1]:
				it = x
				break
		if it.is_empty():
			_spawn_item(String(a[0]), a[1], (a[2] as Array).duplicate(true))
			it = items[-1]
		it["wear"] = float(a[3])
		_mark_item(it)
	for x in items.duplicate():
		if not seen.has([x["kind"], x["pos"]]):
			(x["node"] as Node).queue_free()
			items.erase(x)
	_was_powered = powered()
	if _wire_mat:
		_wire_mat.emission_enabled = _was_powered
		_wire_mat.albedo_color = Color(0.85, 0.8, 0.45) if _was_powered else Color(0.3, 0.3, 0.3)


func net_pieces(list: Array) -> void:
	if hash(list) == hash(_pieces_data()):
		return
	for pc in pieces:
		(pc["node"] as Node).queue_free()
	pieces.clear()
	_walls.clear()
	_roofs.clear()
	for pd: Dictionary in list:
		_add_piece(String(pd["k"]), pd["c"], int(pd["r"]), int(pd["col"]), bool(pd.get("plan", false)))


func _process(delta: float) -> void:
	if is_guest():
		_guest_process(delta)
		return
	super._process(delta)
	hour += delta * 24.0 / DAY_LEN
	if hour >= 24.0:
		hour -= 24.0
		day_n += 1
		event("Amanece el día %d en la isla." % day_n)
	_living_tick(delta)
	_ghost_tick()
	if Demo.reserve_creative:
		Demo.coins = 99999
	else:
		_survival_tick(delta)
	_apply_light()
	_tools_panel.visible = not (photo._card and photo._card.visible) and not photo.active
	for h in herds:
		_herd_tick(h, delta)
	_sep_t -= delta
	if _sep_t <= 0.0:
		_sep_t = 0.1
		_separate()
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.5
		for h in herds:
			_herd_think(h)
		_check_encargos_live()
	_comfort_t -= delta
	if _comfort_t <= 0.0:
		_comfort_t = 5.0
		for h in herds:
			_comfort(h, 5.0)
		_wear_tick(5.0)
	_save_t -= delta
	if _save_t <= 0.0:
		_save_t = 60.0
		save_game()
	_event_t -= delta
	if _event_t <= 0.0:
		_event_t = _rng.randf_range(maxf(60.0, 110.0 - day_n * 8.0), maxf(100.0, 200.0 - day_n * 12.0))
		_random_event()


func _apply_light() -> void:
	# sol bajo y cálido al amanecer y al atardecer, azul y oscuro de noche
	var t := (hour - 6.0) / 13.0
	var up := sin(clampf(t, 0.0, 1.0) * PI)
	var night_k := clampf(1.0 - up * 3.0, 0.0, 1.0) if (hour < 6.5 or hour > 18.5) else 0.0
	_sun.rotation = Vector3(-deg_to_rad(8.0 + 60.0 * up), deg_to_rad(-120.0 + 240.0 * clampf(t, 0.0, 1.0)), 0)
	var warm := Color(1.0, 0.72, 0.5).lerp(Color(1.0, 0.95, 0.86), up)
	_sun.light_color = warm.lerp(Color(0.55, 0.62, 0.85), night_k)
	_sun.light_energy = lerpf(1.25 * clampf(up * 2.0, 0.25, 1.0), 0.25, night_k)
	var sky := Color(0.66, 0.74, 0.78).lerp(Color(0.95, 0.74, 0.58), (1.0 - up) * 0.5)
	_env.background_color = sky.lerp(Color(0.08, 0.1, 0.18), night_k)
	_env.fog_light_color = _env.background_color
	_env.ambient_light_color = Color(0.72, 0.74, 0.78).lerp(Color(0.3, 0.36, 0.55), night_k)
	_env.ambient_light_energy = lerpf(0.7, 0.45, night_k)
	if weather == "tormenta":
		_sun.light_energy *= 0.4
		_env.background_color = _env.background_color.lerp(Color(0.32, 0.35, 0.4), 0.6)
		_env.fog_light_color = _env.background_color
		_env.fog_density = 0.006
	else:
		_env.fog_density = 0.0016
	if _flash > 0.0:
		_sun.light_energy += _flash * 2.5
		_env.ambient_light_energy += _flash


func is_night() -> bool:
	return hour < 6.0 or hour >= 20.0


## Movimiento de cada integrante hacia su lugar en la manada (cada cuadro).
func _herd_tick(h: Dictionary, delta: float) -> void:
	h["busy"] = maxf(0.0, float(h["busy"]) - delta)
	h["thirst"] = float(h["thirst"]) + delta / 110.0 * (2.0 if season == "sequia" else 1.0)
	h["hunger"] = float(h["hunger"]) + delta / 90.0 * (1.6 if season == "celo" and not Ecology.is_herbivore(h["sp"]) else 1.0)
	_needs_tick(h, delta)
	var members: Array = h["members"]
	if members.is_empty():
		return
	var lead: WildDino = members[0]
	var hunting: bool = h["do"] == "cazar" and h["prey"] != null and is_instance_valid(h["prey"])
	if hunting:
		h["goal"] = (h["prey"] as WildDino).pos
	var mind: PackMind = h.get("mind")
	var human: Figurita = null
	if h["do"] == "cazar_humano" and mind != null and mind.target != null and is_instance_valid(mind.target):
		human = mind.target
		h["goal"] = human.pos
	for d: WildDino in members:
		if d.act == "mareado" or d.act == "rugir":
			if d.timer <= 0.0:
				d.act = "descansar"
			continue
		var g: Vector3 = h["goal"] + (Vector3.ZERO if (hunting and d == lead) else d.slot)
		if human != null:
			g = _chase_point(d, lead, human, mind)
		# si hay otro dino en su lugar, le alcanza con quedar cerca (salvo que persiga o huya)
		var near := 1.2
		if d.crowd > 0.0 and not h["do"] in ["huir", "cazar", "cazar_humano", "acechar", "buscar"]:
			near = maxf(near, d.rig.size.z * 1.2)
		var far := Vector2(d.pos.x - g.x, d.pos.z - g.z).length() > near
		if far:
			d.goal = g
			if h["do"] in ["huir", "cazar"]:
				d.act = h["do"]
			elif h["do"] in ["cazar_humano", "acechar", "buscar"]:
				d.act = {"cazar_humano": "cazar", "acechar": "acechar", "buscar": "buscar"}[h["do"]]
			elif d.flyer and h["do"] != "descansar" and h["do"] != "dormir":
				d.act = "volar"
			else:
				d.act = "pasear"
			d.speed_mul = (1.0 if d == lead else 1.15) * {"cazar_humano": 0.72, "acechar": 0.5, "buscar": 0.8}.get(h["do"], 1.0)
		else:
			d.goal = Vector3.INF
			d.act = "pasear" if h["do"] in ["huir", "cazar"] else {"cazar_humano": "cazar"}.get(h["do"], String(h["do"]))
	if human != null:
		for d: WildDino in members:
			if Vector2(d.pos.x - human.pos.x, d.pos.z - human.pos.z).length() < maxf(1.1, d.rig.size.z * 0.45):
				kill_figure(human, d, h)
				return
	if hunting:
		var prey: WildDino = h["prey"]
		var reach := lead.rig.size.z * 0.5 + prey.rig.size.z * 0.5 + 0.6
		if Vector2(lead.pos.x - prey.pos.x, lead.pos.z - prey.pos.z).length() < reach:
			prey.act = "mareado"
			prey.timer = 2.5
			lead.act = "rugir"
			lead.timer = 1.5
			sfx("rugido", lead.pos, -2.0)
			event("¡%s alcanzó a %s! Se lleva un buen susto y escapa." % [lead.especie, prey.especie])
			log_day(2, "Un %s alcanzó a un %s, que escapó del susto." % [lead.especie.to_lower(), prey.especie.to_lower()])
			h["hunger"] = 0.0
			_set_do(h, "descansar", lead.pos, 10.0)
			h["prey"] = null
		elif float(h["busy"]) <= 0.0:
			event("%s se cansó de perseguir a %s." % [lead.especie, prey.especie])
			h["prey"] = null
			_set_do(h, "descansar", lead.pos, 8.0)


## Que los dinos no se atraviesen: a cada par encimado lo separa de a poco (el grande cede menos).
func _separate() -> void:
	var row: Array[WildDino] = wild.duplicate()  # ordenados de oeste a este: solo se comparan vecinos
	row.sort_custom(func(p: WildDino, q: WildDino) -> bool: return p.pos.x < q.pos.x)
	var widest := 0.0
	for d in row:
		d.push = Vector3.ZERO
		var bd := d.body()
		widest = maxf(widest, bd.x + bd.y)
	for i in row.size():
		var a := row[i]
		var ba := a.body()
		var limit := a.pos.x + ba.x + ba.y + widest
		for j in range(i + 1, row.size()):
			var b := row[j]
			if b.pos.x > limit:
				break
			var o := WildDino.overlap(a, b)
			if o == Vector3.ZERO:
				continue
			var k := b.rig.size.z / (a.rig.size.z + b.rig.size.z)
			a.push += o * 4.0 * k
			b.push -= o * 4.0 * (1.0 - k)
			a.crowd = 3.0
			b.crowd = 3.0
	for d in wild:
		d.push = d.push.limit_length(2.0)


## ¿Se puede correr a un dino de a hasta b con un empujón? Nunca al agua honda, a través de una
## pared o puerta, ni hacia adentro de la cerca eléctrica.
func can_shove(a: Vector3, b: Vector3) -> bool:
	if not can_walk(a, b):
		return false
	if _walls.has(island.idx(b)) and island.idx(b) != island.idx(a):
		return false
	return not (in_camp(b) and not in_camp(a) and powered())


## Lo que le llama la atención a un dino: su presa, un cazador cerca, o la figurita o el jeep más
## próximo. A quien está escondido no lo mira.
func look_target(d: WildDino) -> Node3D:
	var h := d.herd  # vacía en los juegos invitados: ahí solo cuenta lo que hay cerca
	if h.get("do", "") == "cazar" and is_instance_valid(h["prey"]):
		return h["prey"]
	var mind: PackMind = h.get("mind")
	if mind != null and is_instance_valid(mind.target):
		return mind.target
	var best: Node3D = null
	var bd := 22.0
	for o in wild:
		if o != d and d.species in (Ecology.SPECIES[o.species]["caza"] as Array):
			var dist := o.pos.distance_to(d.pos)
			if dist < bd:
				bd = dist
				best = o
	if best != null:
		return best
	bd = 18.0
	for f: Figurita in figures:
		if is_instance_valid(f) and f.vehicle == null and not hidden_at(f.pos):
			var dist := f.pos.distance_to(d.pos)
			if dist < bd:
				bd = dist
				best = f
	if jeep != null and jeep.position.distance_to(d.pos) < bd:
		best = jeep
	return best


func _set_do(h: Dictionary, what: String, where: Vector3, secs: float) -> void:
	h["do"] = what
	h["goal"] = clamp_to_map(where)
	h["busy"] = secs


func _center(h: Dictionary) -> Vector3:
	var members: Array = h["members"]
	return (members[0] as WildDino).pos if not members.is_empty() else h["home"]


## Decide qué hace la manada (dos veces por segundo).
func _herd_think(h: Dictionary) -> void:
	var members: Array = h["members"]
	if members.is_empty():
		return
	var sp: String = h["sp"]
	var c := _center(h)
	var info: Dictionary = Ecology.SPECIES[sp]
	# huir de un carnívoro que caza cerca (o de uno grande demasiado cerca)
	if Ecology.is_herbivore(sp) or sp == "compsognathus":
		var threat: Variant = _threat_near(h, c)
		if threat != null:
			var away: Vector3 = c - (threat as Vector3)
			away.y = 0
			if away.length() < 0.1:
				away = Vector3(1, 0, 0)
			if h["do"] != "huir":
				_set_do(h, "huir", c + away.normalized() * 22.0, 5.0)
				h["stress"] = minf(1.0, float(h.get("stress", 0.0)) + 0.15)
			return
	var mind: PackMind = h.get("mind")
	if mind != null and (Ecology.awake(sp, hour) or mind.state in ["carga", "acecho"]):
		if mind.think(self, h, 0.5):
			return
	if float(h["busy"]) > 0.0 and h["do"] in ["huir", "cazar", "beber", "pastar", "comer", "llamar", "descansar"]:
		if h["do"] in ["beber", "pastar", "comer"] and _arrived(h):
			_finish_need(h)
		return
	if not Ecology.awake(sp, hour):
		_set_do(h, "dormir", h["home"], 20.0)
		return
	if weather == "tormenta" and (members[0].flyer or Ecology.is_herbivore(sp)) and _rng.randf() < 0.6:
		_set_do(h, "descansar", c, 10.0)
		return
	if float(h["thirst"]) > 1.0:
		var drink: Variant = _water_target(c)
		if drink != null:
			_set_do(h, "beber", drink, 16.0)
			return
	if float(h["hunger"]) > 1.0:
		if Ecology.is_herbivore(sp):
			_set_do(h, "pastar", _food_target(h, c), 18.0)
			return
		var meat: Variant = _item_near(c, "comedero", 45.0)
		if meat != null:
			_set_do(h, "comer", meat, 16.0)
			return
		var prey := _find_prey(h, c)
		if prey:
			h["prey"] = prey
			_set_do(h, "cazar", prey.pos, 8.0)
			event("¡%s está cazando! Persigue a %s." % [info_name(sp), prey.especie])
			return
	# pasear por su zona, descansar o llamar
	var r := _rng.randf()
	if r < 0.15:
		_set_do(h, "descansar", c, _rng.randf_range(5.0, 10.0))
	elif r < 0.22 and sp in ["parasaurolofo", "trex", "dilofosaurio", "triceratops"]:
		_set_do(h, "llamar", c, 2.5)
		sfx("rugido", c, -10.0)
	else:
		var home: Vector3 = h["home"]
		var prefs: Array = info["biomas"]
		var p := home
		for k in 8:
			p = home + Vector3(_rng.randf_range(-20, 20), 0, _rng.randf_range(-20, 20))
			if island.in_map(p) and int(island.biome_at(p)) in prefs:
				break
		if members[0].flyer:
			p = home + Vector3(_rng.randf_range(-40, 40), 0, _rng.randf_range(-40, 40))
		_set_do(h, "pasear", p, _rng.randf_range(6.0, 12.0))


func info_name(sp: String) -> String:
	return String(DinoDNA.SPECIES[sp]["nombre"])


func _arrived(h: Dictionary) -> bool:
	var c := _center(h)
	var g: Vector3 = h["goal"]
	return Vector2(c.x - g.x, c.z - g.z).length() < 3.0


func _finish_need(h: Dictionary) -> void:
	match String(h["do"]):
		"beber":
			if float(h["busy"]) < 10.0:
				h["thirst"] = 0.0
		"pastar", "comer":
			if float(h["busy"]) < 10.0:
				h["hunger"] = 0.0


func _threat_near(h: Dictionary, c: Vector3) -> Variant:
	for o in herds:
		if o == h or (o["members"] as Array).is_empty():
			continue
		var osp: String = o["sp"]
		if not h["sp"] in (Ecology.SPECIES[osp]["caza"] as Array):
			continue
		var oc := _center(o)
		var d := Vector2(oc.x - c.x, oc.z - c.z).length()
		if (o["do"] == "cazar" and d < 22.0) or d < 9.0:
			return oc
	return null


func _find_prey(h: Dictionary, c: Vector3) -> WildDino:
	var wants: Array = Ecology.SPECIES[h["sp"]]["caza"]
	var best: WildDino = null
	var bd := 45.0
	for o in herds:
		if not o["sp"] in wants:
			continue
		for d: WildDino in o["members"]:
			var dist := d.pos.distance_to(c)
			if dist < bd:
				bd = dist
				best = d
	return best


func _water_target(c: Vector3) -> Variant:
	var trough: Variant = _item_near(c, "bebedero", 40.0)
	if trough != null:
		return trough
	return island.nearest_shore(c, 40.0)


func _food_target(h: Dictionary, c: Vector3) -> Vector3:
	var ferns: Variant = _item_near(c, "helechos", 30.0)
	if ferns != null and _rng.randf() < 0.6:
		return ferns
	var best := c
	var bf := -1.0
	for k in 8:
		var p := c + Vector3(_rng.randf_range(-18, 18), 0, _rng.randf_range(-18, 18))
		if not island.in_map(p) or island.is_deep(p):
			continue
		var f := island.food_near(p, 4.0)
		if f > bf:
			bf = f
			best = p
	return best


func _item_near(c: Vector3, kind: String, r: float) -> Variant:
	var best: Variant = null
	var bd := r
	for it in items:
		if it["kind"] == kind and item_works(it):
			var d := (it["pos"] as Vector3).distance_to(c)
			if d < bd:
				bd = d
				best = it["pos"]
	return best


func _items_count(c: Vector3, kind: String, r: float) -> int:
	var n := 0
	for it in items:
		if it["kind"] == kind and item_works(it) and (it["pos"] as Vector3).distance_to(c) < r:
			n += 1
	return n


# ------------------------------------------------------------------ confort, crías y mudanzas
## Confort 0..100: bioma (35), agua (20), comida (25), grupo (10), tranquilidad (10).
func comfort_parts(sp: String, home: Vector3, members: int) -> Dictionary:
	var info: Dictionary = Ecology.SPECIES[sp]
	var p := {}
	var share := island.biome_share(home, info["biomas"], 10.0)
	var groves := _items_count(home, "arboleda", 14.0)
	if Ecology.B.BOSQUE in (info["biomas"] as Array):
		share = minf(1.0, share + 0.15 * groves)
	p["bioma"] = 35.0 * share
	var wd: float = island.water_dist[island.idx(home)]
	if _items_count(home, "bebedero", 18.0) > 0:
		wd = 0.0
	p["agua"] = 20.0 * clampf(1.0 - (wd - float(info["agua"]) * 0.5) / float(info["agua"]), 0.0, 1.0)
	if Ecology.is_herbivore(sp):
		var f := island.food_near(home, 10.0) + 0.12 * _items_count(home, "helechos", 14.0)
		p["comida"] = 25.0 * clampf(f / 0.3, 0.0, 1.0)
	elif sp == "pteranodon":
		p["comida"] = 25.0 * clampf(1.0 - wd / 30.0, 0.0, 1.0)
	else:
		var prey := 0.0
		for o in herds:
			if o["sp"] in (info["caza"] as Array) and _center(o).distance_to(home) < 60.0:
				prey += 0.5
		if _items_count(home, "comedero", 30.0) > 0:
			prey += 1.0
		p["comida"] = 25.0 * clampf(prey, 0.0, 1.0)
	var size: Array = info["manada"]
	p["grupo"] = 10.0 if members >= int(size[0]) and members <= int(size[1]) + 1 else 4.0
	var calm := 10.0
	if Ecology.is_herbivore(sp):
		for o in herds:
			if Ecology.is_big_hunter(o["sp"]) and _center(o).distance_to(home) < 25.0:
				calm -= 5.0
	p["tranquilidad"] = maxf(0.0, calm)
	return p


func _comfort(h: Dictionary, dt: float) -> void:
	var members: Array = h["members"]
	if members.is_empty():
		return
	var parts := comfort_parts(h["sp"], h["home"], members.size())
	var total := 0.0
	var worst := ""
	var wv := INF
	var maxes := {"bioma": 35.0, "agua": 20.0, "comida": 25.0, "grupo": 10.0, "tranquilidad": 10.0}
	for k in parts:
		total += float(parts[k])
		var rel := float(parts[k]) / float(maxes[k])
		if rel < wv:
			wv = rel
			worst = k
	h["comfort"] = lerpf(float(h["comfort"]), total, 0.5)
	h["why"] = worst if wv < 0.6 else ""
	var sp: String = h["sp"]
	if float(h["comfort"]) >= 70.0 and float(h.get("stress", 0.0)) < 0.6:
		h["comfy_t"] = float(h["comfy_t"]) + dt
		h["sad_t"] = 0.0
		var size: Array = Ecology.SPECIES[sp]["manada"]
		if float(h["comfy_t"]) > 90.0 and members.size() < int(size[1]) + 1:
			h["comfy_t"] = 0.0
			var baby := _add_member(h, _center(h), true)
			if baby:
				births += 1
				event("¡Nació una cría de %s! La manada está cómoda." % info_name(sp))
				_stats["crias"] += 1
				log_day(2, "Nació una cría de %s." % info_name(sp))
				sfx("exito", baby.pos, -4.0)
	elif float(h["comfort"]) < 35.0:
		h["sad_t"] = float(h["sad_t"]) + dt
		h["comfy_t"] = 0.0
		if float(h["sad_t"]) > 60.0:
			h["sad_t"] = 0.0
			_migrate(h)
	else:
		h["comfy_t"] = maxf(0.0, float(h["comfy_t"]) - dt * 0.5)
	# las crías crecen
	for d: WildDino in members:
		if d.baby:
			d.timer -= dt
			if d.timer < -240.0:
				d.baby = false
				d._visual.scale = Vector3.ONE
				d.rig.size *= 2.0
				d.nombre = d.especie + (" (variante rara)" if d.rare else "")


func _migrate(h: Dictionary) -> void:
	var sp: String = h["sp"]
	var best: Vector3 = h["home"]
	var bs := -INF
	for k in 24:
		var p := island.random_point(-1, _rng)
		var parts := comfort_parts(sp, p, (h["members"] as Array).size())
		var s := 0.0
		for v in parts.values():
			s += float(v)
		if s > bs:
			bs = s
			best = p
	h["home"] = best
	_set_do(h, "pasear", best, 30.0)
	event("Los %s no estaban cómodos y se mudan a otra zona de la isla." % info_name(sp))
	log_day(2, "Los %s se mudaron: no estaban cómodos." % info_name(sp))


# ------------------------------------------------------------------ objetos y liberar especies
func _build_tools() -> void:
	var layer := _ui_layer
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Demo.panel_style())
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -236
	panel.offset_right = -16
	panel.offset_top = -170
	panel.theme = Demo.ui_theme()
	layer.add_child(panel)
	_tools_panel = panel
	# los accesorios de la maqueta no se usan en la reserva
	for b in layer.find_children("*", "Button", true, false):
		var tx: String = (b as Button).text
		if tx.length() > 1 and tx[0] in "12345" and tx[1] == " " or tx.begins_with("Meterse"):
			(b as Button).visible = false
	_tools_box = VBoxContainer.new()
	panel.add_child(_tools_box)
	var t := Label.new()
	t.text = "HÁBITAT"
	t.add_theme_color_override("font_color", UI_COLOR)
	_tools_box.add_child(t)
	for k in Ecology.ITEMS:
		var b := Button.new()
		b.text = "%s · %d" % [Ecology.ITEMS[k][0], int(Ecology.ITEMS[k][1])]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(set_tool.bind(k))
		_tools_box.add_child(b)
	var rel := Button.new()
	rel.text = "Liberar especie…"
	rel.focus_mode = Control.FOCUS_NONE
	rel.pressed.connect(_open_picker)
	_tools_box.add_child(rel)
	if survival():
		_mats_label = Label.new()
		_mats_label.add_theme_font_size_override("font_size", 13)
		_mats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mats_label.custom_minimum_size = Vector2(190, 0)
		_tools_box.add_child(_mats_label)
		_tools_box.move_child(_mats_label, 0)
		var hv := Button.new()
		hv.text = "Recolectar (marca)"
		hv.focus_mode = Control.FOCUS_NONE
		hv.pressed.connect(func() -> void:
			tool = "recolectar"
			_tool_label.text = "Clic en árboles, rocas, helechos o arbustos: el equipo los recolecta. Metido en una figurita: G recoge a mano.")
		_tools_box.add_child(hv)
		var cr := Button.new()
		cr.text = "Mesa de trabajo…"
		cr.focus_mode = Control.FOCUS_NONE
		cr.pressed.connect(_open_craft)
		_tools_box.add_child(cr)
	var ter := Button.new()
	ter.text = "Terreno…"
	ter.focus_mode = Control.FOCUS_NONE
	ter.pressed.connect(_open_terrain)
	_tools_box.add_child(ter)
	var bld := Button.new()
	bld.text = "Construir…"
	bld.focus_mode = Control.FOCUS_NONE
	bld.pressed.connect(_open_builder)
	_tools_box.add_child(bld)
	var fix := Button.new()
	fix.text = "Reparar · %d" % REPAIR_COST
	fix.focus_mode = Control.FOCUS_NONE
	fix.pressed.connect(func() -> void:
		tool = "reparar"
		_tool_label.text = "Clic junto a un objeto roto para arreglarlo. Clic derecho: cancelar.")
	_tools_box.add_child(fix)
	var dia := Button.new()
	dia.text = "Diario (L)"
	dia.focus_mode = Control.FOCUS_NONE
	dia.pressed.connect(toggle_diary)
	_tools_box.add_child(dia)
	_tool_label = Label.new()
	_tool_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tool_label.custom_minimum_size = Vector2(190, 0)
	_tool_label.add_theme_font_size_override("font_size", 13)
	_tools_box.add_child(_tool_label)


func set_tool(k: String) -> void:
	tool = k
	release_species = ""
	_tool_label.text = "Clic en el suelo para poner: %s. Clic derecho: cancelar." % Ecology.ITEMS[k][0]


func _open_picker() -> void:
	if _picker:
		return
	_picker = Demo.modal(_ui_layer, 520)
	_picker.add_child(Demo.title_label("Liberar especie", 26))
	var note := Label.new()
	note.text = "Fondos: %d. Cada especie prefiere ciertos biomas: suéltala donde vaya a estar cómoda." % Demo.coins
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(480, 0)
	_picker.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 2
	_picker.add_child(grid)
	for sp in Ecology.SPECIES:
		var info: Dictionary = Ecology.SPECIES[sp]
		var bnames := PackedStringArray()
		for b in info["biomas"]:
			bnames.append(Ecology.BIOME_NAMES[b])
		var b := Button.new()
		b.text = "%s · %d\n%s" % [info_name(sp), int(info["precio"]), " / ".join(bnames)]
		b.custom_minimum_size = Vector2(235, 54)
		b.disabled = Demo.coins < int(info["precio"])
		b.pressed.connect(func() -> void:
			release_species = sp
			tool = "liberar"
			_tool_label.text = "Clic en el suelo para soltar %s. Clic derecho: cancelar." % info_name(sp)
			Demo.close_modal(_picker)
			_picker = null)
		grid.add_child(b)
	var close_b := Demo.big_button("Cancelar", func() -> void:
		Demo.close_modal(_picker)
		_picker = null, 300)
	close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_picker.add_child(close_b)


func place(kind: String, at: Vector3) -> bool:
	at = clamp_to_map(at)
	if island.is_deep(at):
		event("Ahí hay agua honda: elige tierra firme.")
		return false
	if kind == "liberar":
		var sp := release_species
		var price := int(Ecology.SPECIES[sp]["precio"])
		if Demo.coins < price:
			event("No alcanzan los fondos (%d)." % price)
			return false
		Demo.coins -= price
		var size: Array = Ecology.SPECIES[sp]["manada"]
		add_herd(sp, at, int(size[0]))
		var parts := comfort_parts(sp, at, int(size[0]))
		var tot := 0.0
		for v in parts.values():
			tot += float(v)
		event("Liberaste %s. Confort esperado aquí: %d%s." % [info_name(sp), roundi(tot),
			"" if tot >= 50.0 else " (poco: quizás se mude)"])
		log_day(1, "Liberamos %s." % info_name(sp))
		sfx("exito", at, -4.0)
		counters["release"] = counters.get("release", 0) + 1
		return true
	var price2 := int(Ecology.ITEMS[kind][1])
	if Demo.coins < price2:
		event("No alcanzan los fondos (%d)." % price2)
		return false
	Demo.coins -= price2
	_spawn_item(kind, at)
	counters["place"] = counters.get("place", 0) + 1
	sfx("metal", at, -6.0)
	juice.dust(at, 6, 0.6)
	event("Pusiste %s." % String(Ecology.ITEMS[kind][0]).to_lower())
	return true


## Crea el objeto en la isla. plants: [[tipo, posición], ...] guardadas (vacío = elegirlas al azar).
func _spawn_item(kind: String, at: Vector3, plants: Array = []) -> void:
	var node := Node3D.new()
	node.position = at
	_items_root.add_child(node)
	match kind:
		"bebedero":
			_item_mesh(node, _box_vox(Vector3i(5, 1, 3), Color(0.5, 0.48, 0.44), Color(0.3, 0.5, 0.55)), 0.35)
		"comedero":
			_item_mesh(node, _box_vox(Vector3i(4, 2, 4), Color(0.45, 0.32, 0.2), Color(0.62, 0.25, 0.22)), 0.35)
		"helechos", "arboleda":
			if plants.is_empty():
				for k in (7 if kind == "helechos" else 3):
					var p := at + Vector3(_rng.randf_range(-3, 3), 0, _rng.randf_range(-3, 3))
					p.y = ground(p)
					var t := "helecho" if kind == "helechos" else ("frondoso" if k == 0 else "conifera")
					plants.append([t, p])
			for pl in plants:
				var pp: Vector3 = pl[1]
				island.add_plant(String(pl[0]), pp)
				_plant_node(node, String(pl[0]), pp - at)
		"mirador":
			_item_mesh(node, _tower_vox(), 0.3)
		"generador":
			_item_mesh(node, _box_vox(Vector3i(3, 3, 2), Color(0.35, 0.37, 0.32), Color(0.85, 0.7, 0.2)), 0.3)
	items.append({"kind": kind, "pos": at, "node": node, "plants": plants, "wear": 1.0})


func _item_mesh(parent: Node3D, vox: Dictionary, v: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMesher.voxels(vox, v, Vector3(-1.0, 0, -0.5))
	parent.add_child(mi)


func _plant_node(parent: Node3D, t: String, off: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = IslandGen.plant_mesh(t)
	mi.position = off
	mi.rotation.y = _rng.randf() * TAU
	parent.add_child(mi)


static func _box_vox(sz: Vector3i, rim: Color, fill: Color) -> Dictionary:
	var vox := {}
	VoxelMesher.fill(vox, Vector3i.ZERO, sz, rim)
	VoxelMesher.fill(vox, Vector3i(1, sz.y, 1), Vector3i(sz.x - 1, sz.y, sz.z - 1), fill)
	return vox


static func _tower_vox() -> Dictionary:
	var vox := {}
	var wood := Color(0.48, 0.36, 0.24)
	for p in [Vector3i(0, 0, 0), Vector3i(5, 0, 0), Vector3i(0, 0, 5), Vector3i(5, 0, 5)]:
		VoxelMesher.fill(vox, p, p + Vector3i(0, 11, 0), wood)
	VoxelMesher.fill(vox, Vector3i(-1, 12, -1), Vector3i(6, 12, 6), wood.lightened(0.1))
	VoxelMesher.fill(vox, Vector3i(-1, 18, -1), Vector3i(6, 18, 6), Color(0.4, 0.42, 0.3))
	return vox


func _unhandled_input(e: InputEvent) -> void:
	if net and net.ocupado():
		return
	if is_guest():
		net.tecla(e)
		return
	if e is InputEventMouseButton and not e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if _drag_build and _rect_from != Vector2i(-1, -1):
			var gpr: Variant = _ground_point((e as InputEventMouseButton).position)
			if gpr != null:
				_build_rect(_rect_from, cell_of(gpr))
			_rect_from = Vector2i(-1, -1)
		if _drag_build and tool.begins_with("terreno:"):
			island.refresh_water()
		_drag_build = false
	if e is InputEventMouseMotion and _drag_build and not possessed and _rect_from == Vector2i(-1, -1):
		var gpm: Variant = _ground_point((e as InputEventMouseMotion).position)
		if gpm != null and tool.begins_with("pieza:"):
			_build_at(gpm)
		elif gpm != null and tool.begins_with("terreno:") and _t_live - _brush_t > 0.09:
			_terrain_at(gpm)
		return
	if e is InputEventKey and e.pressed and not e.echo and possessed and survival():
		if (e as InputEventKey).keycode == KEY_G:
			hand_harvest()
			get_viewport().set_input_as_handled()
			return
		if (e as InputEventKey).keycode == KEY_B:
			flare()
			get_viewport().set_input_as_handled()
			return
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_Z and (e as InputEventKey).ctrl_pressed:
		undo()
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_R and (tool.begins_with("pieza:") or tool.begins_with("prefab:")):
		_rot = (_rot + 1) % 4
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_L:
		toggle_diary()
		get_viewport().set_input_as_handled()
		return
	if tool != "" and e is InputEventMouseButton and e.pressed and not possessed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			var gp: Variant = _ground_point(mb.position)
			if gp != null and tool == "recolectar":
				_mark_area(gp)
				get_viewport().set_input_as_handled()
				return
			if gp != null and tool.begins_with("terreno:"):
				_terrain_at(gp)
				_drag_build = true
				get_viewport().set_input_as_handled()
				return
			if gp != null and tool.begins_with("prefab:"):
				place_prefab(tool.trim_prefix("prefab:"), gp)
				get_viewport().set_input_as_handled()
				return
			if gp != null and tool.begins_with("pieza:") and _rect_mode and String(PIECES[tool.trim_prefix("pieza:")][2]) == "muro":
				_rect_from = cell_of(gp)
				_drag_build = true
				get_viewport().set_input_as_handled()
				return
			if gp != null and tool.begins_with("pieza:"):
				_begin_action()
				_build_at(gp)
				_drag_build = true
				get_viewport().set_input_as_handled()
				return
			if gp != null and tool == "quitar":
				_remove_at(gp)
				get_viewport().set_input_as_handled()
				return
			if gp != null and (_repair_click(gp) if tool == "reparar" else place(tool, gp)):
				if tool == "liberar":
					tool = ""
			get_viewport().set_input_as_handled()
			if tool == "":
				_tool_label.text = ""
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			tool = ""
			_tool_label.text = ""
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(e)


# ------------------------------------------------------------------ encargos y eventos
const ACTS_BY_DIET := {"herb": ["pastar", "beber", "pasear", "dormir", "huir"], "omni": ["pastar", "beber", "huir", "pasear"],
	"carn": ["cazar", "beber", "pasear", "dormir"], "pez": ["volar", "descansar"]}


func _new_encargo() -> void:
	var present: Array[String] = []
	for h in herds:
		if not (h["members"] as Array).is_empty() and not h["sp"] in present:
			present.append(h["sp"])
	if present.is_empty():
		return
	var sp: String = present[_rng.randi_range(0, present.size() - 1)]
	var r := _rng.randf()
	var e := {}
	if r < 0.55:
		var acts: Array = ACTS_BY_DIET[Ecology.SPECIES[sp]["dieta"]]
		var act: String = acts[_rng.randi_range(0, acts.size() - 1)]
		var stars := 1 if _rng.randf() < 0.6 else 2
		e = {"kind": "foto", "sp": sp, "act": act, "stars": stars, "pago": 30 + 20 * stars,
			"texto": "Foto de %s %s (%s)" % [info_name(sp), Dinopedia.act_label(act), "★".repeat(stars)]}
	elif r < 0.75 and int(Ecology.SPECIES[sp]["manada"][1]) >= 3:
		e = {"kind": "manada", "sp": sp, "n": 3, "pago": 60, "texto": "Foto de 3 o más %s juntos" % info_name(sp)}
	elif r < 0.9:
		e = {"kind": "confort", "sp": sp, "min": 75.0, "pago": 70, "texto": "Que una manada de %s llegue a confort 75" % info_name(sp)}
	else:
		e = {"kind": "rara", "sp": "", "pago": 90, "texto": "Foto de cualquier variante rara (color poco común)"}
	for o in encargos:
		if o["texto"] == e["texto"]:
			return
	encargos.append(e)


## La llama PhotoMode.record con cada foto.
func on_photo(r: Dictionary) -> void:
	if is_guest():  # la foto y la Dinopedia son tuyas; los encargos los lleva el anfitrión
		return
	_stats["fotos"] += 1
	if int(r.get("stars", 0)) >= 3:
		log_day(2, "Foto de tres estrellas: %s, %s." % [r["especie"], r["beh_label"]])
	for e in encargos.duplicate():
		var ok := false
		match String(e["kind"]):
			"foto":
				ok = r["key"] == e["sp"] and r.get("act", "") == e["act"] and int(r["stars"]) >= int(e["stars"])
			"manada":
				ok = r["key"] == e["sp"] and int(r.get("herd", 1)) >= int(e["n"])
			"rara":
				ok = bool(r.get("rare", false))
		if ok:
			_complete(e)


func _check_encargos_live() -> void:
	for e in encargos.duplicate():
		if e["kind"] == "confort":
			for h in herds:
				if h["sp"] == e["sp"] and float(h["comfort"]) >= float(e["min"]):
					_complete(e)
					break


func _complete(e: Dictionary) -> void:
	if not e in encargos:
		return
	encargos.erase(e)
	Demo.coins += int(e["pago"])
	done_encargos += 1
	event("Encargo cumplido: %s (+%d fondos)" % [e["texto"], int(e["pago"])])
	log_day(1, "Encargo cumplido: %s." % e["texto"])
	sfx("moneda", null, -2.0)
	_new_encargo()
	if encargos.size() < 3:
		_new_encargo()


func _random_event() -> void:
	var r := _rng.randf()
	var live := herds.filter(func(h): return not (h["members"] as Array).is_empty())
	if live.is_empty():
		return
	if r < 0.4:
		var runners := live.filter(func(h): return h["sp"] in ["gallimimus", "parasaurolofo", "triceratops"])
		if not runners.is_empty():
			var h: Dictionary = runners[_rng.randi_range(0, runners.size() - 1)]
			var c := _center(h)
			_set_do(h, "huir", c + Vector3(_rng.randf_range(-30, 30), 0, _rng.randf_range(-30, 30)), 7.0)
			event("¡Estampida de %s! Buena ocasión para una foto en movimiento." % info_name(h["sp"]))
			return
	if r < 0.7:
		var hunters := live.filter(func(h): return Ecology.is_big_hunter(h["sp"]))
		if not hunters.is_empty():
			var h: Dictionary = hunters[_rng.randi_range(0, hunters.size() - 1)]
			h["hunger"] = 2.0
			h["busy"] = 0.0
			event("Los guardaparques avisan: %s tiene hambre y salió a cazar." % info_name(h["sp"]))
			return
	var comfy := live.filter(func(h): return float(h["comfort"]) >= 55.0)
	if not comfy.is_empty():
		var h: Dictionary = comfy[_rng.randi_range(0, comfy.size() - 1)]
		if _add_member(h, _center(h), true):
			births += 1
			event("¡Eclosionó un nido de %s! Hay una cría nueva." % info_name(h["sp"]))
			_stats["crias"] += 1
			log_day(2, "Eclosionó un nido de %s." % info_name(h["sp"]))


# ------------------------------------------------------------------ mundo vivo
## Equipo del campamento. look = [piel, pelo, color de pelo] (ver VoxelHuman.crew).
func add_crew(n: String, role: String, look: Array, at: Vector3, acc := "") -> Figurita:
	var f := Figurita.new()
	add_child(f)
	f.setup(self, n, false, VoxelHuman.crew(role, int(look[0]), String(look[1]), int(look[2])), at)
	f.set_meta("rol", role)
	f.set_meta("look", look)
	if acc != "":
		f.set_accessory(acc)
	figures.append(f)
	return f


## Un depredador atrapó a una figurita: se deshace en píxeles. Al dino se le pasan el hambre, el
## aburrimiento y buena parte del estrés. Mañana llega un reemplazo en el bote de suministros.
func kill_figure(f: Figurita, by: WildDino, h: Dictionary) -> void:
	if not is_instance_valid(f) or not f in figures:
		return
	if (f == possessed or f.has_meta("puesto")) and int(tools_owned.get("lanza", 0)) > 0 and is_instance_valid(by):
		tools_owned["lanza"] = int(tools_owned["lanza"]) - 1
		_set_do(h, "huir", by.pos + (by.pos - f.pos).normalized() * 22.0, 6.0)
		f.say("¡Atrás!", 1.2)
		if net:
			net.dice(f, "¡Atrás!")
		juice.dust(f.pos, 5, 0.6)
		event("La lanza espantó al %s (se rompió)." % String(h["sp"]))
		return
	var player := net != null and f.has_meta("puesto")
	if possessed == f and not player:
		unpossess()
	if f.vehicle:
		leave_jeep(f)
	if selected == f:
		selected = null
	release(f)
	f.job = {}
	var at := f.pos
	juice.pixels(at, PIXEL_COLORS, 46, ground(at))
	juice.hit_stop(0.08)
	juice.shake(0.5, at)
	scream(f)
	if player:
		net.revive(f)
	else:
		figures.erase(f)
		f.queue_free()
		_pending_crew += 1
	h["hunger"] = 0.0
	h["bored"] = 0.0
	h["stress"] = maxf(0.0, float(h.get("stress", 0.0)) - 0.5)
	_set_do(h, "comer", at, 8.0)
	var mind: PackMind = h.get("mind")
	var who := info_name(h["sp"]).to_lower()
	if mind != null:
		mind.on_catch(self, h)
		if mind.name != "":
			who = mind.name
	calm_t = maxf(calm_t, 150.0)
	_stats["atrapados"] += 1
	counters["atrapados"] = counters.get("atrapados", 0) + 1
	event(("¡%s atrapó a %s y explotó en píxeles! Reaparece en el campamento." if player else "¡%s atrapó a %s y explotó en píxeles! Mañana llega alguien nuevo en el bote.") % [who.capitalize() if mind == null or mind.name == "" else who, f.nombre])
	log_day(5, "%s atrapó a %s." % [who.capitalize() if mind == null or mind.name == "" else who, f.nombre])
	if by:
		by.act = "comer"


## Llegan los reemplazos (al amanecer).
func _arrive_crew() -> void:
	while _pending_crew > 0:
		_pending_crew -= 1
		var used := figures.map(func(x: Figurita) -> String: return x.nombre)
		var free := CREW_NAMES.filter(func(n: String) -> bool: return not n in used)
		var n: String = free[_rng.randi_range(0, free.size() - 1)] if not free.is_empty() else "Novato"
		var fixer := figures.any(func(x: Figurita) -> bool: return x.accessory == "llave")
		var hairs := ["corto", "largo", "cola", "rulos", "rapado"]
		var look := [_rng.randi_range(0, 5), hairs[_rng.randi_range(0, hairs.size() - 1)], _rng.randi_range(0, 3)]
		var at := clamp_to_map(island.camp + Vector3(_rng.randf_range(-2, 2), 0, _rng.randf_range(-2, 2)))
		add_crew(n, "guardaparque" if fixer else "cuidador", look, at, "" if fixer else "llave")
		event("Llega %s en el bote de suministros para unirse al equipo." % n)
		log_day(3, "Llegó %s al campamento." % n)


func in_camp(p: Vector3) -> bool:
	return absf(p.x - island.camp.x) < camp_r and absf(p.z - island.camp.z) < camp_r


func _generator() -> Variant:
	for it in items:
		if it["kind"] == "generador":
			return it
	return null


func powered() -> bool:
	var g: Variant = _generator()
	return g != null and item_works(g)


func item_works(it: Dictionary) -> bool:
	return float(it.get("wear", 1.0)) >= Ecology.BROKEN


## Escondido: en el bosque o entre helechos y arboledas (los depredadores ven menos).
func hidden_at(p: Vector3) -> bool:
	return _roofs.has(island.idx(p)) or int(island.biome_at(p)) == Ecology.B.BOSQUE or _items_count(p, "helechos", 4.5) > 0 or _items_count(p, "arboleda", 5.0) > 0


## Como can_walk, más la cerca eléctrica: con luz, ningún dino entra al campamento (salir sí).
func dino_can_walk(d: WildDino, a: Vector3, b: Vector3) -> bool:
	if not can_walk(a, b):
		return false
	var door: Variant = _walls.get(island.idx(b))
	if door != null and not d.flyer and island.idx(b) != island.idx(a):
		return _door_try(d)
	if not d.flyer and powered() and in_camp(b) and not in_camp(a):
		_fence_touch(d)
		return false
	return true


func _fence_touch(d: WildDino) -> void:
	var id := d.get_instance_id()
	if _t_live - float(_shock_t.get(id, -99.0)) < 4.0:
		return
	_shock_t[id] = _t_live
	d.act = "mareado"
	d.timer = 1.2
	sfx("metal", d.pos, -4.0)
	juice.dust(d.pos + Vector3(0, 0.5, 0), 5, 0.5, Color(1.0, 0.95, 0.5))
	var h := d.herd
	if not h.is_empty():
		h["stress"] = minf(1.0, float(h.get("stress", 0.0)) + 0.2)
		var mind: PackMind = h.get("mind")
		if mind != null:
			mind.on_shock(self, h)
	if _rng.randf() < 0.5:
		event("¡Bzzz! La cerca eléctrica espantó a un %s." % d.especie.to_lower())
		log_day(1, "La cerca espantó a un %s." % d.especie.to_lower())


func _needs_tick(h: Dictionary, dt: float) -> void:
	var smart := float(Ecology.SMART.get(h["sp"], 0.0))
	var b := float(h.get("bored", 0.0)) + dt * (1.0 / 500.0 + smart / 160.0) * (2.0 if season == "celo" and smart > 0.0 else 1.0)
	match String(h["do"]):
		"pasear", "llamar":
			b -= dt * (1.0 / 90.0 if smart == 0.0 else 1.0 / 400.0)
		"cazar", "cazar_humano", "buscar", "acechar", "emboscada", "huir":
			b -= dt / 70.0
		"pastar", "comer", "beber":
			b -= dt / 200.0
	h["bored"] = clampf(b, 0.0, 1.0)
	var target := clampf((60.0 - float(h["comfort"])) / 60.0, 0.0, 1.0) * 0.6
	if weather == "tormenta":
		target += 0.3
	if season == "celo" and not Ecology.is_herbivore(h["sp"]):
		target += 0.2
	h["stress"] = move_toward(float(h.get("stress", 0.0)), clampf(target, 0.0, 1.0), dt / 60.0)


## Adónde corre cada miembro de una manada que persigue a una figurita. Si aprendieron a rodear,
## los que no son el líder van a cortarle el paso por los costados.
func _chase_point(d: WildDino, lead: WildDino, human: Figurita, mind: PackMind) -> Vector3:
	if d == lead or not mind.knows("flanqueo"):
		return human.pos + (Vector3.ZERO if d == lead else d.slot * 0.3)
	var to := human.pos - lead.pos
	to.y = 0
	if to.length() < 0.1:
		return human.pos
	var side := Vector3(-to.z, 0, to.x).normalized() * (5.0 if d.slot.x >= 0.0 else -5.0)
	var cut := human.pos + to.normalized() * 3.0 + side
	if Vector2(d.pos.x - human.pos.x, d.pos.z - human.pos.z).length() < 6.0:
		return human.pos
	if not mind.revealed.has("flanqueo"):
		mind._reveal("flanqueo", self)
	return cut


func _living_tick(delta: float) -> void:
	_t_live += delta
	calm_t = maxf(0.0, calm_t - delta)
	_flash = maxf(0.0, _flash - delta * 3.0)
	var hi := int(hour)
	if hi != _last_hour:
		if _last_hour >= 0:
			_hour_tick(hi)
		_last_hour = hi
	if weather == "tormenta":
		weather_t -= delta * 24.0 / DAY_LEN
		_bolt_t -= delta
		if _bolt_t <= 0.0:
			_bolt_t = _rng.randf_range(6.0, 15.0)
			_lightning()
		if weather_t <= 0.0:
			weather = ""
			event("Pasó la tormenta.")
	if _rain:
		_rain.emitting = weather == "tormenta"
		_rain.global_position = _cam_target + Vector3(0, 22, 0)
	var pw := powered()
	if pw != _was_powered:
		_power_changed(pw)
	_live_think_t -= delta
	if _live_think_t <= 0.0:
		_live_think_t = 0.5
		_crew_react()
		_director(0.5)


func _hour_tick(hi: int) -> void:
	if hi == 6:
		new_dawn()
	if weather == "" and day_n >= 2 and _rng.randf() < minf(0.12, 0.02 + 0.012 * day_n):
		start_storm()


func start_storm() -> void:
	weather = "tormenta"
	weather_t = _rng.randf_range(2.0, 4.0)
	_bolt_hit = false
	_bolt_t = 3.0
	event("Se viene una tormenta: los herbívoros se refugian y los objetos se gastan más rápido.")
	log_day(2, "Hubo tormenta.")


func _lightning() -> void:
	_flash = 1.0
	sfx("golpe", _cam_target, 0.0)
	juice.shake(0.15)
	var g: Variant = _generator()
	if not _bolt_hit and g != null and item_works(g) and _rng.randf() < 0.3:
		_bolt_hit = true
		g["wear"] = 0.05
		_mark_item(g)
		event("¡Un rayo dio en el generador!")
		log_day(4, "Un rayo dio en el generador y la cerca se quedó sin luz.")


func _power_changed(on: bool) -> void:
	_was_powered = on
	if _wire_mat:
		_wire_mat.emission_enabled = on
		_wire_mat.albedo_color = Color(0.85, 0.8, 0.45) if on else Color(0.3, 0.3, 0.3)
	if on:
		event("Volvió la luz a la cerca del campamento.")
		return
	event("¡La cerca del campamento se quedó sin luz! Hay que arreglar el generador.")
	log_day(3, "La cerca del campamento se quedó sin luz.")
	for h in herds:
		var mind: PackMind = h.get("mind")
		if mind != null and not (h["members"] as Array).is_empty() and _center(h).distance_to(island.camp) < 70.0:
			mind.on_power_cut(self, h)


## Las figuritas del equipo corren al campamento si ven que un depredador las acecha.
func _crew_react() -> void:
	for f in figures:
		if f.possessed or f.vehicle != null or not f.is_available() or f.order != Vector3.INF or in_camp(f.pos):
			continue
		for h in herds:
			var mind: PackMind = h.get("mind")
			if mind == null or (h["members"] as Array).is_empty() or not mind.state in ["acecho", "carga"]:
				continue
			if (h["members"][0] as WildDino).pos.distance_to(f.pos) < 20.0:
				f.order = clamp_to_map(island.camp + Vector3(_rng.randf_range(-2, 2), 0, _rng.randf_range(-2, 2)))
				f.say("¡Al campamento!", 1.5)
				break


## El director (en secreto): si el peligro se acerca demasiado tiempo, aleja a los depredadores un
## rato; si hace mucho que no pasa nada, una manada lista "oye" algo cerca de alguien del equipo.
func _director(dt: float) -> void:
	var close := false
	for h in herds:
		var mind: PackMind = h.get("mind")
		if mind != null and mind.state in ["acecho", "carga"]:
			close = true
	if close:
		_menace += dt / 20.0
		_quiet_t = 0.0
	else:
		_menace = maxf(0.0, _menace - dt / 40.0)
		_quiet_t += dt
	if _menace >= 1.0:
		_menace = 0.0
		calm_t = maxf(calm_t, 60.0)
	if _quiet_t > 240.0 and calm_t <= 0.0:
		_quiet_t = 0.0
		var outside := figures.filter(func(f: Figurita) -> bool: return f.vehicle == null and not in_camp(f.pos))
		if outside.is_empty():
			return
		for h in herds:
			var mind: PackMind = h.get("mind")
			if mind != null and not (h["members"] as Array).is_empty() and Ecology.awake(h["sp"], hour) and PackMind.drive(h) > 0.4:
				var f: Figurita = outside[_rng.randi_range(0, outside.size() - 1)]
				mind.state = "buscar"
				mind.state_t = 0.0
				mind.last_seen = clamp_to_map(f.pos + Vector3(_rng.randf_range(-15, 15), 0, _rng.randf_range(-15, 15)))
				return


func _wear_tick(dt: float) -> void:
	for it in items:
		var rate := float(Ecology.WEAR.get(it["kind"], 0.0))
		if rate <= 0.0:
			continue
		var was := item_works(it)
		it["wear"] = maxf(0.0, float(it.get("wear", 1.0)) - rate * dt / DAY_LEN * (3.0 if weather == "tormenta" else 1.0))
		if was and not item_works(it):
			_mark_item(it)
			if it["kind"] != "generador":
				var nm := String(Ecology.ITEMS[it["kind"]][0])
				event("%s se rompió. Arréglalo (Reparar) o espera a que vaya alguien con la llave." % nm)
				log_day(1, "Se rompió un %s." % nm.to_lower())


## Cartel "ROTO" (o "SIN LUZ") sobre un objeto que dejó de servir.
func _mark_item(it: Dictionary) -> void:
	var node: Node3D = it["node"]
	if not is_instance_valid(node) or float(Ecology.WEAR.get(it["kind"], 0.0)) <= 0.0:
		return
	var lb := node.get_node_or_null("Roto") as Label3D
	if lb == null:
		lb = Label3D.new()
		lb.name = "Roto"
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.pixel_size = 0.01
		lb.font_size = 48
		lb.outline_size = 12
		lb.modulate = Color(1.0, 0.45, 0.35)
		lb.position = Vector3(0, 2.4 if it["kind"] != "mirador" else 6.5, 0)
		node.add_child(lb)
	lb.text = "SIN LUZ" if it["kind"] == "generador" else "ROTO"
	lb.visible = not item_works(it)


func repair_item(it: Dictionary, f: Figurita = null) -> bool:
	if Demo.coins < REPAIR_COST:
		if f:
			f.say("Faltan fondos", 1.5)
		else:
			event("No alcanzan los fondos para repuestos (%d)." % REPAIR_COST)
		return false
	Demo.coins -= REPAIR_COST
	it["wear"] = 1.0
	_mark_item(it)
	sfx("metal", it["pos"], -6.0)
	juice.dust(it["pos"], 5, 0.5)
	_stats["arreglos"] += 1
	counters["repair"] = counters.get("repair", 0) + 1
	if f:
		f.say("¡Listo!", 1.2)
	return true


func _repair_click(at: Vector3) -> bool:
	var best: Variant = null
	var bd := 4.0
	for it in items:
		if float(Ecology.WEAR.get(it["kind"], 0.0)) > 0.0 and float(it.get("wear", 1.0)) < 0.99:
			var d := Vector2(at.x - it["pos"].x, at.z - it["pos"].z).length()
			if d < bd:
				bd = d
				best = it
	if best == null:
		event("Haz clic junto a un objeto gastado o roto.")
		return false
	return repair_item(best)


# trabajos del equipo: quien lleva la llave mantiene los objetos (el generador primero)
func find_job(f: Figurita) -> Dictionary:
	var plan_job := _plan_job(f)
	if f.accessory != "llave":
		if not plan_job.is_empty():
			return plan_job
		var hj := _harvest_job(f)
		return hj if not hj.is_empty() else super.find_job(f)
	var broken := items.any(func(it: Dictionary) -> bool: return float(Ecology.WEAR.get(it["kind"], 0.0)) > 0.0 and not item_works(it))
	if not broken and not plan_job.is_empty():
		return plan_job
	release(f) if not plan_job.is_empty() else null
	if Demo.coins < REPAIR_COST:
		return {}
	var best: Variant = null
	var best_key := ""
	var bd := INF
	for it in items:
		if float(Ecology.WEAR.get(it["kind"], 0.0)) <= 0.0 or float(it.get("wear", 1.0)) > 0.55:
			continue
		if (it["pos"] as Vector3).distance_to(island.camp) > 70.0:
			continue
		var key := "it%d" % (it["node"] as Node).get_instance_id()
		if _is_reserved(key):
			continue
		var d := f.pos.distance_to(it["pos"]) - (30.0 if not item_works(it) else 0.0) - (100.0 if it["kind"] == "generador" else 0.0)
		if d < bd:
			bd = d
			best = it
			best_key = key
	if best == null:
		return {}
	return _reserve(f, {"kind": "mantener", "key": best_key, "item": best, "time": 3.0, "reach": 1.8})


func job_valid(f: Figurita, job: Dictionary) -> bool:
	if job["kind"] == "recolectar":
		return _find_mark(job["t"], job["k"]) >= 0 and island.plant_alive(job["t"], job["k"])
	if job["kind"] == "construir":
		return job["piece"] in pieces and bool(job["piece"].get("plan", false))
	if job["kind"] == "mantener":
		return job["item"] in items and float(job["item"].get("wear", 1.0)) < 0.95
	return super.job_valid(f, job)


func job_target(f: Figurita, job: Dictionary) -> Vector3:
	if job["kind"] == "recolectar":
		return island.plant_pos(job["t"], job["k"])
	if job["kind"] == "construir":
		return _cell_pos(job["piece"]["c"]) + Vector3(0.9, 0, 0.9)
	if job["kind"] == "mantener":
		return job["item"]["pos"]
	return super.job_target(f, job)


func finish_job(f: Figurita, job: Dictionary) -> void:
	if job["kind"] == "recolectar":
		harvest(job["t"], job["k"], f)
		release(f)
		return
	if job["kind"] == "construir":
		if job["piece"] in pieces and bool(job["piece"].get("plan", false)):
			finish_plan(job["piece"])
			f.say("¡Uno más!", 0.8)
		release(f)
		return
	if job["kind"] == "mantener":
		if job["item"] in items:
			repair_item(job["item"], f)
		release(f)
		return
	super.finish_job(f, job)


# ------------------------------------------------------------------ diario de la isla
func log_day(prio: int, text: String) -> void:
	_today.append([prio, text])
	if _today.size() > 40:
		_today.pop_front()


## Amanece: se cierra el diario del día anterior, se decide la estación del día y llegan reemplazos.
func new_dawn() -> void:
	_close_diary_day(maxi(1, day_n - 1))
	season = ""
	var r := _rng.randf()
	if day_n >= 3 and r < 0.28:
		season = "sequia"
		event("Sequía: hoy las manadas tienen más sed. Los bebederos valen oro.")
		log_day(2, "Día de sequía.")
	elif day_n >= 4 and r < 0.5:
		season = "celo"
		event("Temporada de celo: los carnívoros andan inquietos y con hambre. Cuidado fuera del campamento.")
		log_day(2, "Temporada de celo.")
	_arrive_crew()


func _close_diary_day(d: int) -> void:
	var sorted := _today.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var lines: Array = []
	for e in sorted:
		if lines.size() >= 4:
			break
		if not String(e[1]) in lines:
			lines.append(String(e[1]))
	if lines.is_empty():
		lines.append("Un día tranquilo en la isla.")
	var st := "Fotos: %d · Crías: %d · Arreglos: %d" % [_stats["fotos"], _stats["crias"], _stats["arreglos"]]
	if int(_stats["atrapados"]) > 0:
		st += " · Atrapados: %d" % _stats["atrapados"]
	lines.append(st)
	diary.append({"day": d, "lines": lines})
	_today.clear()
	for k in _stats:
		_stats[k] = 0
	_show_diary_card(diary[-1])


func _diary_text(e: Dictionary) -> String:
	var out := "DÍA %d\n" % int(e["day"])
	for l in e["lines"]:
		out += "· %s\n" % l
	return out


func _show_diary_card(e: Dictionary) -> void:
	if _diary_card:
		_diary_card.queue_free()
	_diary_card = PanelContainer.new()
	_diary_card.add_theme_stylebox_override("panel", Demo.panel_style())
	_diary_card.theme = Demo.ui_theme()
	_diary_card.anchor_left = 0.5
	_diary_card.anchor_right = 0.5
	_diary_card.offset_left = -260
	_diary_card.offset_right = 260
	_diary_card.offset_top = 70
	var lb := Label.new()
	lb.text = "DIARIO DE LA ISLA · " + _diary_text(e).strip_edges()
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diary_card.add_child(lb)
	_ui_layer.add_child(_diary_card)
	var card := _diary_card
	get_tree().create_timer(14.0).timeout.connect(func() -> void:
		if is_instance_valid(card):
			card.queue_free())


func toggle_diary() -> void:
	if _diary_win:
		_diary_win.queue_free()
		_diary_win = null
		return
	_diary_win = PanelContainer.new()
	_diary_win.add_theme_stylebox_override("panel", Demo.panel_style())
	_diary_win.theme = Demo.ui_theme()
	_diary_win.anchor_left = 0.5
	_diary_win.anchor_right = 0.5
	_diary_win.anchor_top = 0.5
	_diary_win.anchor_bottom = 0.5
	_diary_win.offset_left = -300
	_diary_win.offset_right = 300
	_diary_win.offset_top = -230
	_diary_win.offset_bottom = 230
	var vb := VBoxContainer.new()
	_diary_win.add_child(vb)
	var t := Label.new()
	t.text = "DIARIO DE LA ISLA %d   (L: cerrar)" % Demo.reserve_seed
	t.add_theme_color_override("font_color", UI_COLOR)
	vb.add_child(t)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	var lb := Label.new()
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(560, 0)
	var txt := ""
	if not _today.is_empty():
		txt += "HOY (día %d, hasta ahora)\n" % day_n
		for e in _today.slice(maxi(0, _today.size() - 6)):
			txt += "· %s\n" % e[1]
		txt += "\n"
	for i in range(diary.size() - 1, -1, -1):
		txt += _diary_text(diary[i]) + "\n"
	lb.text = txt if txt != "" else "Todavía no hay nada escrito. El diario se cierra cada amanecer."
	sc.add_child(lb)
	_ui_layer.add_child(_diary_win)


# ------------------------------------------------------------------ construir
## Piezas modulares en una grilla de 1 m. Muro: pared, ventana, puerta y valla (bloquean a los dinos;
## la puerta deja pasar a las figuritas y al jeep). Suelo y techo son de adorno; bajo techo uno queda
## escondido de los depredadores. R gira, arrastrar construye en línea, "Quitar" devuelve la mitad.
const PIECES := {"pared": ["Pared", 4, "muro"], "ventana": ["Ventana", 5, "muro"], "puerta": ["Puerta", 6, "muro"],
	"valla": ["Valla", 2, "muro"], "suelo": ["Suelo", 2, "suelo"], "techo": ["Techo", 3, "techo"]}
const PIECE_COLORS := [Color(0.62, 0.48, 0.32), Color(0.78, 0.74, 0.62), Color(0.45, 0.5, 0.36), Color(0.55, 0.56, 0.58),
	Color(0.7, 0.36, 0.28), Color(0.32, 0.42, 0.5)]
var pieces: Array[Dictionary] = []   # {k, c: Vector2i, r, col, node}
var _walls := {}                     # idx de celda -> pieza de muro
var _roofs := {}                     # idx de celda -> techo
var _rot := 0
var _col := 0
var _drag_build := false
var _ghost: MeshInstance3D
var _builder: PanelContainer
var _door_t := {}


func _open_builder() -> void:
	if _builder:
		_builder.queue_free()
		_builder = null
		return
	_builder = PanelContainer.new()
	_builder.add_theme_stylebox_override("panel", Demo.panel_style())
	_builder.theme = Demo.ui_theme()
	_builder.anchor_left = 1.0
	_builder.anchor_right = 1.0
	_builder.anchor_top = 0.5
	_builder.anchor_bottom = 0.5
	_builder.offset_left = -500
	_builder.offset_right = -250
	_builder.offset_top = -170
	var vb := VBoxContainer.new()
	_builder.add_child(vb)
	var t := Label.new()
	t.text = "CONSTRUIR (R: girar · arrastra: en línea)"
	t.add_theme_color_override("font_color", UI_COLOR)
	t.add_theme_font_size_override("font_size", 13)
	vb.add_child(t)
	var g := GridContainer.new()
	g.columns = 2
	vb.add_child(g)
	for k in PIECES:
		var b := Button.new()
		b.text = "%s · %s" % [PIECES[k][0], cost_text(piece_cost(k))]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			tool = "pieza:" + k
			_tool_label.text = "Clic o arrastra para poner: %s. R: girar. Clic derecho: cancelar." % PIECES[k][0])
		g.add_child(b)
	var rect := Button.new()
	rect.text = "Rectángulo: no"
	rect.focus_mode = Control.FOCUS_NONE
	rect.pressed.connect(func() -> void:
		_rect_mode = not _rect_mode
		rect.text = "Rectángulo: " + ("sí (arrastra de esquina a esquina)" if _rect_mode else "no"))
	vb.add_child(rect)
	var pt := Label.new()
	pt.text = "PREFABRICADOS (los levanta el equipo)"
	pt.add_theme_font_size_override("font_size", 13)
	vb.add_child(pt)
	var g2 := GridContainer.new()
	g2.columns = 2
	vb.add_child(g2)
	for id in PREFABS:
		var pb := Button.new()
		pb.text = "%s · %s" % [PREFABS[id][0], cost_text(prefab_cost(id))]
		pb.focus_mode = Control.FOCUS_NONE
		pb.pressed.connect(func() -> void:
			tool = "prefab:" + id
			_tool_label.text = "Clic para poner el plano de %s. R: girar. Clic derecho: cancelar." % PREFABS[id][0])
		g2.add_child(pb)
	var ub := Button.new()
	ub.text = "Deshacer (Ctrl+Z)"
	ub.focus_mode = Control.FOCUS_NONE
	ub.pressed.connect(undo)
	vb.add_child(ub)
	var q := Button.new()
	q.text = "Quitar (devuelve la mitad)"
	q.focus_mode = Control.FOCUS_NONE
	q.pressed.connect(func() -> void:
		tool = "quitar"
		_tool_label.text = "Clic en una pieza para quitarla. Clic derecho: cancelar.")
	vb.add_child(q)
	var row := HBoxContainer.new()
	vb.add_child(row)
	for i in PIECE_COLORS.size():
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(32, 32)
		sw.focus_mode = Control.FOCUS_NONE
		var st := StyleBoxFlat.new()
		st.bg_color = PIECE_COLORS[i]
		sw.add_theme_stylebox_override("normal", st)
		sw.add_theme_stylebox_override("hover", st)
		sw.tooltip_text = "Color %d" % (i + 1)
		sw.pressed.connect(func() -> void: _col = i)
		row.add_child(sw)
	_ui_layer.add_child(_builder)


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x)), int(floor(p.z)))


func _cell_pos(c: Vector2i) -> Vector3:
	var p := Vector3(c.x + 0.5, 0, c.y + 0.5)
	p.y = ground(p)
	return p


func _layer_has(c: Vector2i, layer: String) -> Variant:
	for pc in pieces:
		if pc["c"] == c and String(PIECES[pc["k"]][2]) == layer:
			return pc
	return null


func _build_at(at: Vector3) -> void:
	var k := tool.trim_prefix("pieza:")
	var c := cell_of(at)
	var p := _cell_pos(c)
	if not island.in_map(p) or island.is_deep(p) or island.trunks.has(island.idx(p)):
		return
	if _layer_has(c, String(PIECES[k][2])) != null:
		return
	var cost := piece_cost(k)
	if not can_pay(cost):
		event("Faltan materiales: %s." % cost_text(cost))
		_drag_build = false
		return
	add_cost(cost, -1.0)
	_add_piece(k, c, _rot, _col)
	counters["build"] = counters.get("build", 0) + 1
	sfx("metal", p, -12.0)


func _add_piece(k: String, c: Vector2i, r: int, col: int, plan := false) -> Dictionary:
	var node := _piece_node(k, col, plan)
	node.position = _cell_pos(c)
	node.rotation.y = r * PI * 0.5
	_items_root.add_child(node)
	var pc := {"k": k, "c": c, "r": r, "col": col, "node": node, "plan": plan}
	pieces.append(pc)
	if _action != null:
		(_action as Array).append(pc)
	if plan:
		return pc
	_register(pc)
	return pc


func _register(pc: Dictionary) -> void:
	var i := island.idx(_cell_pos(pc["c"]))
	var k: String = pc["k"]
	match String(PIECES[k][2]):
		"muro":
			_walls[i] = pc
		"techo":
			_roofs[i] = pc


func _remove_at(at: Vector3) -> void:
	var c := cell_of(at)
	for layer in ["techo", "muro", "suelo"]:
		var pc: Variant = _layer_has(c, layer)
		if pc != null:
			var i := island.idx(_cell_pos(c))
			if layer == "muro":
				_walls.erase(i)
			elif layer == "techo":
				_roofs.erase(i)
			(pc["node"] as Node).queue_free()
			pieces.erase(pc)
			add_cost(piece_cost(pc["k"]), 0.5)
			sfx("escombros", _cell_pos(c), -8.0)
			return


func _pieces_data() -> Array:
	var out := []
	for pc in pieces:
		out.append({"k": pc["k"], "c": pc["c"], "r": pc["r"], "col": pc["col"], "plan": pc.get("plan", false)})
	return out


## Malla de una pieza (cajas simples). ghost = transparente, para la vista previa.
func _piece_node(k: String, col: int, ghost: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c: Color = PIECE_COLORS[col]
	match k:
		"pared":
			_box(st, Vector3(0, 1.2, 0), Vector3(1.0, 2.4, 0.2), c)
		"ventana":
			_box(st, Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.2), c)
			_box(st, Vector3(0, 2.1, 0), Vector3(1.0, 0.6, 0.2), c)
			_box(st, Vector3(-0.45, 1.35, 0), Vector3(0.1, 0.9, 0.2), c)
			_box(st, Vector3(0.45, 1.35, 0), Vector3(0.1, 0.9, 0.2), c)
		"puerta":
			_box(st, Vector3(-0.42, 1.2, 0), Vector3(0.16, 2.4, 0.22), c)
			_box(st, Vector3(0.42, 1.2, 0), Vector3(0.16, 2.4, 0.22), c)
			_box(st, Vector3(0, 2.2, 0), Vector3(1.0, 0.4, 0.22), c)
			_box(st, Vector3(0, 1.0, 0), Vector3(0.68, 2.0, 0.08), c.darkened(0.35))
		"valla":
			_box(st, Vector3(-0.45, 0.55, 0), Vector3(0.12, 1.1, 0.12), c)
			_box(st, Vector3(0.45, 0.55, 0), Vector3(0.12, 1.1, 0.12), c)
			_box(st, Vector3(0, 0.45, 0), Vector3(1.0, 0.1, 0.06), c)
			_box(st, Vector3(0, 0.9, 0), Vector3(1.0, 0.1, 0.06), c)
		"suelo":
			_box(st, Vector3(0, 0.05, 0), Vector3(1.0, 0.1, 1.0), c)
		"techo":
			_box(st, Vector3(0, 2.46, 0), Vector3(1.1, 0.12, 1.1), c)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	if ghost:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1, 1, 1, 0.5)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	return mi


static func _box(st: SurfaceTool, ctr: Vector3, sz: Vector3, c: Color) -> void:
	var h := sz * 0.5
	var faces := [[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)]]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var shade := 0.8 + 0.2 * maxf(0.0, n.y) - 0.1 * absf(n.x)
		var cc := Color(c.r * shade, c.g * shade, c.b * shade)
		var o := ctr + n * h
		var du := u * h
		var dv := v * h
		var q := [o - du - dv, o + du - dv, o + du + dv, o - du + dv]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(cc)
			st.set_normal(n)
			st.add_vertex(q[idx])


func _ghost_tick() -> void:
	_prefab_ghost_tick()
	var on := tool.begins_with("pieza:") and not possessed
	if not on:
		if _ghost:
			_ghost.visible = false
		return
	var k := tool.trim_prefix("pieza:")
	if _ghost == null or _ghost.get_meta("k", "") != "%s%d" % [k, _col]:
		if _ghost:
			_ghost.queue_free()
		_ghost = _piece_node(k, _col, true)
		_ghost.set_meta("k", "%s%d" % [k, _col])
		add_child(_ghost)
	var gp: Variant = _ground_point(get_viewport().get_mouse_position())
	_ghost.visible = gp != null
	if gp != null:
		_ghost.position = _cell_pos(cell_of(gp))
		_ghost.rotation.y = _rot * PI * 0.5


# ------------------------------------------------------------------ prefabricados, rectángulo, deshacer, terreno
## Prefabricados: se colocan como plano (vista previa entera, R gira) y el equipo los levanta pieza
## por pieza, como en un RTS. Se pagan al poner el plano (10 % de descuento sobre las piezas sueltas).
const PREFABS := {"refugio": ["Refugio 3×3", 3, 3, "pared", true, false], "caseta": ["Caseta 4×4", 4, 4, "ventana", true, false],
	"garaje": ["Garaje 4×3", 4, 3, "pared", true, true], "recinto": ["Recinto 8×8", 8, 8, "valla", false, false]}
var _rect_mode := false
var _rect_from := Vector2i(-1, -1)
var _undo: Array = []
var _action: Variant = null
var _brush := 2.0
var _brush_t := 0.0
var _terrain_win: PanelContainer
var _prefab_ghost: Node3D
var _prefab_ghost_key := ""


## Lista de piezas [dx, dz, tipo, giro] de un prefabricado (sin girar).
static func prefab_layout(id: String) -> Array:
	var p: Array = PREFABS[id]
	var w: int = p[1]
	var h: int = p[2]
	var wall: String = p[3]
	var roof: bool = p[4]
	var open_front: bool = p[5]
	var out := []
	for z in h:
		for x in w:
			var edge := x == 0 or z == 0 or x == w - 1 or z == h - 1
			if edge:
				if z == h - 1 and open_front:
					pass
				elif z == h - 1 and x == w / 2:
					out.append([x, z, "puerta", 0])
				elif wall == "ventana" and (x == 0 or x == w - 1) and z != 0 and z != h - 1:
					out.append([x, z, "ventana", 1])
				else:
					out.append([x, z, "pared" if wall == "ventana" else wall, 0 if (z == 0 or z == h - 1) else 1])
			if roof:
				out.append([x, z, "techo", 0])
	return out


static func prefab_price(id: String) -> int:
	var tot := 0
	for e in prefab_layout(id):
		tot += int(PIECES[e[2]][1])
	return int(ceil(tot * 0.9))


func _prefab_cells(id: String, at: Vector3, r: int) -> Array:
	var p: Array = PREFABS[id]
	var origin := cell_of(at) - Vector2i(int(p[1]) / 2, int(p[2]) / 2)
	var out := []
	for e in prefab_layout(id):
		var d := Vector2i(int(e[0]), int(e[1])) - Vector2i(int(p[1]) / 2, int(p[2]) / 2)
		for k in r:
			d = Vector2i(-d.y, d.x)
		out.append([cell_of(at) + d, String(e[2]), (int(e[3]) + r) % 4])
	return out


func place_prefab(id: String, at: Vector3) -> bool:
	var cost := prefab_cost(id)
	if not can_pay(cost):
		event("Faltan materiales: %s." % cost_text(cost))
		return false
	add_cost(cost, -1.0)
	_begin_action()
	_action_cost = cost
	var n := 0
	for e in _prefab_cells(id, at, _rot):
		var c: Vector2i = e[0]
		var p := _cell_pos(c)
		if not island.in_map(p) or island.is_deep(p) or island.trunks.has(island.idx(p)):
			continue
		if _layer_has(c, String(PIECES[e[1]][2])) != null:
			continue
		_add_piece(e[1], c, e[2], _col, true)
		n += 1
	_end_action()
	sfx("ui", at, -4.0)
	event("Plano de %s listo: el equipo lo va a construir (%d piezas)." % [String(PREFABS[id][0]).to_lower(), n])
	log_day(1, "Empezamos a construir: %s." % String(PREFABS[id][0]).to_lower())
	counters["prefab"] = counters.get("prefab", 0) + 1
	return true


func _plan_job(f: Figurita) -> Dictionary:
	var best: Variant = null
	var bd := INF
	var bk := ""
	for pc in pieces:
		if not bool(pc.get("plan", false)):
			continue
		var key := "pl%d" % (pc["node"] as Node).get_instance_id()
		if _is_reserved(key):
			continue
		var d := f.pos.distance_to(_cell_pos(pc["c"]))
		if d < bd:
			bd = d
			best = pc
			bk = key
	if best == null:
		return {}
	return _reserve(f, {"kind": "construir", "key": bk, "piece": best, "time": 1.0, "reach": 1.9})


func finish_plan(pc: Dictionary) -> void:
	var old: Node3D = pc["node"]
	var node := _piece_node(pc["k"], int(pc["col"]), false)
	node.position = old.position
	node.rotation = old.rotation
	_items_root.add_child(node)
	old.queue_free()
	pc["node"] = node
	pc["plan"] = false
	_register(pc)
	sfx("metal", node.position, -14.0)
	juice.dust(node.position, 3, 0.4)
	if not pieces.any(func(x: Dictionary) -> bool: return bool(x.get("plan", false))):
		event("¡El equipo terminó de construir!")


func _prefab_ghost_tick() -> void:
	var on := tool.begins_with("prefab:") and not possessed
	var gp: Variant = _ground_point(get_viewport().get_mouse_position()) if on else null
	var key := "%s%d%d" % [tool, _rot, _col]
	if not on or gp == null:
		if _prefab_ghost:
			_prefab_ghost.visible = false
		return
	if _prefab_ghost == null or _prefab_ghost_key != key:
		if _prefab_ghost:
			_prefab_ghost.queue_free()
		_prefab_ghost = Node3D.new()
		_prefab_ghost_key = key
		add_child(_prefab_ghost)
		for e in _prefab_cells(tool.trim_prefix("prefab:"), Vector3.ZERO, _rot):
			var mi := _piece_node(e[1], _col, true)
			var c: Vector2i = e[0]
			mi.position = Vector3(c.x, 0, c.y)
			mi.rotation.y = int(e[2]) * PI * 0.5
			_prefab_ghost.add_child(mi)
	_prefab_ghost.visible = true
	var base := cell_of(gp)
	_prefab_ghost.position = Vector3(base.x + 0.5, ground(gp), base.y + 0.5)


## Rectángulo de muro de A a B (las paredes se giran solas según el lado).
func _build_rect(a: Vector2i, b: Vector2i) -> void:
	var k := tool.trim_prefix("pieza:")
	var x0 := mini(a.x, b.x)
	var x1 := maxi(a.x, b.x)
	var z0 := mini(a.y, b.y)
	var z1 := maxi(a.y, b.y)
	_begin_action()
	var keep := _rot
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			if x != x0 and x != x1 and z != z0 and z != z1:
				continue
			_rot = 0 if (z == z0 or z == z1) else 1
			_build_at(Vector3(x + 0.5, 0, z + 0.5))
	_rot = keep
	_end_action()


var _action_cost: Variant = -1


func _begin_action() -> void:
	_action = []
	_action_cost = -1


func _end_action() -> void:
	if _action != null and not (_action as Array).is_empty():
		_undo.append([_action, _action_cost])
		if _undo.size() > 30:
			_undo.pop_front()
	_action = null


## Ctrl+Z: deshace la última construcción (devuelve todo lo pagado).
func undo() -> void:
	if _action != null:
		_end_action()
	if _undo.is_empty():
		event("No hay nada que deshacer.")
		return
	var last: Array = _undo.pop_back()
	var refund := {}
	for pc: Dictionary in last[0]:
		if not pc in pieces:
			continue
		var i := island.idx(_cell_pos(pc["c"]))
		if _walls.get(i) == pc:
			_walls.erase(i)
		if _roofs.get(i) == pc:
			_roofs.erase(i)
		(pc["node"] as Node).queue_free()
		pieces.erase(pc)
		var pcost := piece_cost(pc["k"])
		for mk in pcost:
			refund[mk] = int(refund.get(mk, 0)) + int(pcost[mk])
	if last[1] is Dictionary:
		refund = last[1]
	add_cost(refund, 1.0)
	event("Deshecho (+%s)." % cost_text(refund))


func _open_terrain() -> void:
	if _terrain_win:
		_terrain_win.queue_free()
		_terrain_win = null
		return
	_terrain_win = PanelContainer.new()
	_terrain_win.add_theme_stylebox_override("panel", Demo.panel_style())
	_terrain_win.theme = Demo.ui_theme()
	_terrain_win.anchor_left = 1.0
	_terrain_win.anchor_right = 1.0
	_terrain_win.anchor_top = 0.5
	_terrain_win.anchor_bottom = 0.5
	_terrain_win.offset_left = -500
	_terrain_win.offset_right = -250
	_terrain_win.offset_top = 40
	var vb := VBoxContainer.new()
	_terrain_win.add_child(vb)
	var t := Label.new()
	t.text = "TERRENO (arrastra para pintar · 1 fondo)"
	t.add_theme_color_override("font_color", UI_COLOR)
	t.add_theme_font_size_override("font_size", 13)
	vb.add_child(t)
	var g := GridContainer.new()
	g.columns = 2
	vb.add_child(g)
	var tools := [["Subir", "terreno:subir"], ["Bajar", "terreno:bajar"], ["Aplanar", "terreno:aplanar"], ["Agua", "terreno:agua"]]
	for b in [Ecology.B.PRADERA, Ecology.B.BOSQUE, Ecology.B.PANTANO, Ecology.B.ARENAL, Ecology.B.PLAYA, Ecology.B.MONTANA]:
		tools.append([String(Ecology.BIOME_NAMES[b]), "terreno:bioma:%d" % b])
	for e in tools:
		var bt := Button.new()
		bt.text = e[0]
		bt.focus_mode = Control.FOCUS_NONE
		var tt: String = e[1]
		bt.pressed.connect(func() -> void:
			tool = tt
			_tool_label.text = "Arrastra sobre la isla: %s. Clic derecho: cancelar." % e[0])
		g.add_child(bt)
	var row := HBoxContainer.new()
	vb.add_child(row)
	var lb := Label.new()
	lb.text = "Pincel: %d" % int(_brush)
	var minus := Button.new()
	minus.text = "−"
	minus.focus_mode = Control.FOCUS_NONE
	minus.pressed.connect(func() -> void:
		_brush = maxf(1.0, _brush - 1.0)
		lb.text = "Pincel: %d" % int(_brush))
	var plus := Button.new()
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	plus.pressed.connect(func() -> void:
		_brush = minf(8.0, _brush + 1.0)
		lb.text = "Pincel: %d" % int(_brush))
	row.add_child(minus)
	row.add_child(lb)
	row.add_child(plus)
	_ui_layer.add_child(_terrain_win)


func _terrain_at(at: Vector3) -> void:
	_brush_t = _t_live
	if Demo.coins < 1:
		event("No alcanzan los fondos.")
		return
	Demo.coins -= 1
	var parts := tool.split(":")
	var mode: String = parts[1]
	var arg := int(parts[2]) if parts.size() > 2 else 0
	island.brush(at, _brush, mode, arg)
	var reach := _brush + 1.5
	for it in items:
		var ip: Vector3 = it["pos"]
		if Vector2(ip.x - at.x, ip.z - at.z).length() <= reach:
			ip.y = ground(ip)
			it["pos"] = ip
			(it["node"] as Node3D).position.y = ip.y
	for pc in pieces:
		var pn: Node3D = pc["node"]
		if Vector2(pn.position.x - at.x, pn.position.z - at.z).length() <= reach:
			pn.position.y = ground(pn.position)
	counters["terreno"] = counters.get("terreno", 0) + 1


# ------------------------------------------------------------------ supervivencia: recursos y crafteo
## Reglas de la Isla: Supervivencia (materiales, hambre) o Creativo (todo libre).
const HARVEST := {"conifera": ["madera", 3], "frondoso": ["madera", 3], "seco": ["madera", 1], "roca": ["piedra", 2],
	"helecho": ["fibra", 1], "junco": ["fibra", 1], "arbusto": ["comida", 2], "cicada": ["comida", 1]}
const PIECE_MATS := {"pared": {"madera": 2}, "ventana": {"madera": 2, "fibra": 1}, "puerta": {"madera": 3},
	"valla": {"madera": 1}, "suelo": {"piedra": 1}, "techo": {"madera": 1, "fibra": 1}}
const RECIPES := {"hacha": ["Hacha", {"madera": 3, "piedra": 2}, "talar el doble de rápido"],
	"pico": ["Pico", {"madera": 2, "piedra": 3}, "picar piedra el doble de rápido"],
	"lanza": ["Lanza", {"madera": 2, "piedra": 1, "fibra": 1}, "si un dino atrapa a tu figurita, lo espanta (se rompe)"],
	"bengala": ["Bengala", {"fibra": 2, "piedra": 1}, "metido en una figurita, B: los dinos cercanos huyen"]}
const EAT_EVERY := 90.0
var mats := {"madera": 12, "piedra": 4, "fibra": 2, "comida": 8}
var tools_owned := {}
var _marks: Array = []        # [tipo, índice, marcador]
var _hungry := false
var _eat_t := 0.0
var _mats_label: Label
var _craft_win: PanelContainer
var _craft_upd: Array[Callable] = []   # refrescan "tienes N" de cada receta


func survival() -> bool:
	return not Demo.reserve_creative


func piece_cost(k: String) -> Dictionary:
	return {"fondos": int(PIECES[k][1])} if Demo.reserve_creative else (PIECE_MATS[k] as Dictionary)


func prefab_cost(id: String) -> Dictionary:
	var tot := {}
	for e in prefab_layout(id):
		var c := piece_cost(String(e[2]))
		for m in c:
			tot[m] = int(tot.get(m, 0)) + int(c[m])
	for m in tot:
		tot[m] = int(ceil(int(tot[m]) * 0.9))
	return tot


func can_pay(c: Dictionary) -> bool:
	for m in c:
		var have: int = Demo.coins if m == "fondos" else int(mats.get(m, 0))
		if have < int(c[m]):
			return false
	return true


## Suma (f > 0) o cobra (f < 0) un costo.
func add_cost(c: Dictionary, f: float) -> void:
	for m in c:
		var d := int(floor(absf(f) * int(c[m]))) * (1 if f > 0.0 else -1)
		if m == "fondos":
			Demo.coins += d
		else:
			mats[m] = int(mats.get(m, 0)) + d


static func cost_text(c: Dictionary) -> String:
	var parts := []
	for m in c:
		parts.append("%d %s" % [int(c[m]), m])
	return ", ".join(parts) if not parts.is_empty() else "gratis"


func _survival_tick(delta: float) -> void:
	_eat_t += delta
	if _eat_t >= EAT_EVERY:
		_eat_t = 0.0
		var need := figures.filter(func(f: Figurita) -> bool: return not f.turista).size()
		if int(mats["comida"]) >= need:
			mats["comida"] = int(mats["comida"]) - need
			if _hungry:
				event("El equipo comió y vuelve a trabajar a buen ritmo.")
			_hungry = false
		else:
			mats["comida"] = 0
			if not _hungry:
				event("¡El equipo tiene hambre! Recolecta bayas (arbustos y cícadas): mientras, trabajan más lento.")
				log_day(1, "Pasamos hambre.")
			_hungry = true
	if _mats_label:
		_mats_label.text = "Madera %d · Piedra %d\nFibra %d · Comida %d%s" % [mats["madera"], mats["piedra"], mats["fibra"], mats["comida"], "\n¡HAMBRE!" if _hungry else ""]


func _find_mark(t: String, k: int) -> int:
	for i in _marks.size():
		if _marks[i][0] == t and int(_marks[i][1]) == k:
			return i
	return -1


func _mark(t: String, k: int) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.9, 0.12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.45, 0.0)
	bm.material = mat
	mi.mesh = bm
	mi.position = island.plant_pos(t, k) + Vector3(0.35, 0.45, 0.35)
	_items_root.add_child(mi)
	_marks.append([t, k, mi])


func _unmark(t: String, k: int) -> void:
	var i := _find_mark(t, k)
	if i >= 0:
		(_marks[i][2] as Node).queue_free()
		_marks.remove_at(i)


func _mark_area(at: Vector3) -> void:
	var n := 0
	for e in island.plants_in(at, 3.0, HARVEST.keys()):
		if _find_mark(e[0], e[1]) < 0:
			_mark(e[0], e[1])
			n += 1
	if n == 0:
		event("Aquí no hay nada para recolectar (árboles, rocas, helechos, arbustos).")
	else:
		sfx("ui", at, -8.0)
		counters["marcar"] = counters.get("marcar", 0) + 1


func _harvest_job(f: Figurita) -> Dictionary:
	var best: Array = []
	var bd := INF
	for m in _marks:
		var key := "hv%s_%d" % [m[0], m[1]]
		if _is_reserved(key) or not island.plant_alive(m[0], m[1]):
			continue
		var d := f.pos.distance_to(island.plant_pos(m[0], m[1]))
		if d < bd:
			bd = d
			best = m
	if best.is_empty():
		return {}
	var what: String = HARVEST[best[0]][0]
	var time := 2.2
	if what == "madera" and tools_owned.has("hacha") or what == "piedra" and tools_owned.has("pico"):
		time *= 0.5
	if _hungry:
		time *= 2.0
	return _reserve(f, {"kind": "recolectar", "key": "hv%s_%d" % [best[0], best[1]], "t": best[0], "k": best[1], "time": time, "reach": 1.3})


func harvest(t: String, k: int, by: Figurita) -> void:
	if not island.plant_alive(t, k):
		return
	var at := island.plant_pos(t, k)
	island.remove_plant(t, k)
	_unmark(t, k)
	var y: Array = HARVEST[t]
	mats[y[0]] = int(mats.get(y[0], 0)) + int(y[1])
	juice.dust(at, 4, 0.5)
	sfx("escombros", at, -12.0)
	if by:
		by.say("+%d %s" % [int(y[1]), y[0]], 0.9)
	counters["recolectar"] = counters.get("recolectar", 0) + 1


## Metido en una figurita: G recoge lo más cercano a mano.
func hand_harvest(f: Figurita = null) -> String:
	if f == null:
		f = possessed
	var e := island.nearest_plant(f.pos, 1.9, HARVEST.keys())
	if e.is_empty():
		f.say("Nada para recoger aquí.", 1.0)
		return ""
	harvest(e[0], e[1], f)
	return "+%d %s" % [int(HARVEST[e[0]][1]), HARVEST[e[0]][0]]


## Metido en una figurita: B enciende una bengala y los dinos cercanos huyen.
func flare(f: Figurita = null) -> void:
	if f == null:
		f = possessed
	if int(tools_owned.get("bengala", 0)) <= 0:
		f.say("No tengo bengalas.", 1.0)
		return
	tools_owned["bengala"] = int(tools_owned["bengala"]) - 1
	var at := f.pos
	flare_burst(at)
	if net:
		net.bengala(at)
	var n := 0
	for h in herds:
		var ms: Array = h["members"]
		if ms.is_empty():
			continue
		var c: Vector3 = (ms[0] as WildDino).pos
		if c.distance_to(at) < 18.0:
			_set_do(h, "huir", c + (c - at).normalized() * 24.0, 7.0)
			n += 1
	event("¡Bengala! %d manadas se alejan." % n)


func flare_burst(at: Vector3) -> void:
	juice.pixels(at + Vector3(0, 1.5, 0), [Color(1, 0.4, 0.1), Color(1, 0.85, 0.3), Color(1, 0.2, 0.1)], 40, ground(at))


## Los materiales y las herramientas son de toda la isla. by: quién fabrica, si es un invitado.
func craft(id: String, by: Figurita = null) -> bool:
	var r: Array = RECIPES[id]
	if is_guest():  # descuenta el anfitrión
		if can_pay(r[1]):
			net.pedir_fabricar(id)
			return true
		event("Faltan materiales para %s: %s." % [String(r[0]).to_lower(), cost_text(r[1])])
		return false
	if by and not can_pay(r[1]):
		return false
	if not can_pay(r[1]):
		event("Faltan materiales para %s: %s." % [String(r[0]).to_lower(), cost_text(r[1])])
		return false
	add_cost(r[1], -1.0)
	tools_owned[id] = int(tools_owned.get(id, 0)) + 1
	if net:
		event("%s fabricó: %s." % [(by if by else net.yo).nombre, String(r[0]).to_lower()])
	else:
		event("Fabricaste: %s." % String(r[0]).to_lower())
	sfx("metal", island.camp, -8.0)
	return true


func _open_craft() -> void:
	_craft_upd.clear()
	if _craft_win:
		_craft_win.queue_free()
		_craft_win = null
		return
	_craft_win = PanelContainer.new()
	_craft_win.add_theme_stylebox_override("panel", Demo.panel_style())
	_craft_win.theme = Demo.ui_theme()
	_craft_win.anchor_left = 1.0
	_craft_win.anchor_right = 1.0
	_craft_win.anchor_top = 0.5
	_craft_win.anchor_bottom = 0.5
	_craft_win.offset_left = -560
	_craft_win.offset_right = -250
	_craft_win.offset_top = -120
	var vb := VBoxContainer.new()
	_craft_win.add_child(vb)
	var t := Label.new()
	t.text = "MESA DE TRABAJO (campamento)"
	t.add_theme_color_override("font_color", UI_COLOR)
	t.add_theme_font_size_override("font_size", 13)
	vb.add_child(t)
	for id in RECIPES:
		var r: Array = RECIPES[id]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var upd := func() -> void:
			b.text = "%s (tienes %d) · %s\n   %s" % [r[0], int(tools_owned.get(id, 0)), cost_text(r[1]), r[2]]
		upd.call()
		_craft_upd.append(upd)
		b.pressed.connect(func() -> void:
			craft(id)
			upd.call())
		vb.add_child(b)
	_ui_layer.add_child(_craft_win)


## Un dino contra una puerta: no pasa. Salvo un raptor que aprendió a vigilar la cerca: a veces la abre.
func _door_try(d: WildDino) -> bool:
	if d.species != "raptor" or d.herd.is_empty():
		return false
	var mind: PackMind = d.herd.get("mind")
	if mind == null or not mind.knows("cerca"):
		return false
	var id := d.get_instance_id()
	if _t_live - float(_door_t.get(id, -99.0)) < 5.0:
		return false
	_door_t[id] = _t_live
	if _rng.randf() < 0.25:
		var who := mind.name if mind.name != "" else "Un raptor"
		event("¡%s abrió una puerta!" % who)
		log_day(4, "%s aprendió a abrir puertas." % who)
		return true
	return false


# ------------------------------------------------------------------ cerca eléctrica y lluvia
func _build_fence() -> void:
	_wire_mat = StandardMaterial3D.new()
	_wire_mat.albedo_color = Color(0.85, 0.8, 0.45)
	_wire_mat.emission_enabled = true
	_wire_mat.emission = Color(0.9, 0.85, 0.3)
	_wire_mat.emission_energy_multiplier = 0.6
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.42, 0.34, 0.24)
	var post := BoxMesh.new()
	post.size = Vector3(0.18, 1.5, 0.18)
	post.material = post_mat
	var c := island.camp
	var pts: Array[Vector3] = []
	var n := int(camp_r)  # un poste cada 2 m
	for side in 4:
		for k in n:
			var u := -camp_r + k * 2.0
			var p: Vector3
			match side:
				0: p = Vector3(c.x + u, 0, c.z - camp_r)
				1: p = Vector3(c.x + camp_r, 0, c.z + u)
				2: p = Vector3(c.x - u, 0, c.z + camp_r)
				_: p = Vector3(c.x - camp_r, 0, c.z - u)
			p = clamp_flat(p)
			p.y = ground(p)
			pts.append(p)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		if island.is_deep(a):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = post
		mi.position = a + Vector3(0, 0.75, 0)
		add_child(mi)
		if island.is_deep(b):
			continue
		for hgt in [0.55, 1.2]:
			var w := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var len := a.distance_to(b)
			bm.size = Vector3(0.04, 0.04, len)
			bm.material = _wire_mat
			w.mesh = bm
			add_child(w)
			w.position = (a + b) * 0.5 + Vector3(0, hgt, 0)
			if len > 0.01:
				w.look_at_from_position(w.position, b + Vector3(0, hgt, 0), Vector3.UP)


func _build_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.amount = 500
	_rain.lifetime = 1.2
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(35, 1, 35)
	_rain.direction = Vector3(0.1, -1, 0)
	_rain.spread = 3.0
	_rain.initial_velocity_min = 20.0
	_rain.initial_velocity_max = 25.0
	var m := BoxMesh.new()
	m.size = Vector3(0.03, 0.5, 0.03)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.8, 0.92)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	_rain.mesh = m
	_rain.emitting = false
	add_child(_rain)


# ------------------------------------------------------------------ guardar y cargar
## La isla se vuelve a generar con su semilla; se guarda solo lo que cambió: la hora, los fondos,
## las manadas (cada dino con su lugar, color y si es cría), los objetos puestos, los encargos,
## la Dinopedia y el álbum (las fotos van como PNG en una carpeta al lado).
const SAVE_VERSION := 1


func save_game(path := "") -> bool:
	if not _loaded:
		return false
	if path == "":
		path = Demo.reserve_save_path
	var data := world_data()
	data["dex"] = Demo.dex.duplicate(true)
	data["photos"] = save_photos(path)
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(var_to_str(data))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)
	return true


## La isla entera como datos, sin la Dinopedia ni el álbum (que son de cada persona): sirve para
## guardar y para mandársela a quien entra a la sala.
func world_data() -> Dictionary:
	var hs := []
	for h in herds:
		var ms := []
		for d: WildDino in h["members"]:
			if is_instance_valid(d):
				ms.append({"pos": d.pos, "heading": d.heading, "rare": d.rare, "baby": d.baby, "pal": d.palette, "timer": d.timer})
		if not ms.is_empty():
			var hm: PackMind = h.get("mind")
			hs.append({"sp": h["sp"], "home": h["home"], "comfort": h["comfort"], "thirst": h["thirst"],
				"hunger": h["hunger"], "comfy_t": h["comfy_t"], "sad_t": h["sad_t"], "members": ms,
				"stress": h.get("stress", 0.0), "bored": h.get("bored", 0.0), "mind": hm.to_dict() if hm != null else {}})
	var its := []
	for it in items:
		its.append({"kind": it["kind"], "pos": it["pos"], "plants": it.get("plants", []), "wear": it.get("wear", 1.0)})
	var crew := []
	for f in figures:
		if is_instance_valid(f) and not f.turista and not f.has_meta("puesto"):
			crew.append({"n": f.nombre, "rol": f.get_meta("rol", "guardaparque"), "look": f.get_meta("look", [0, "corto", 0]),
				"pos": f.pos, "acc": f.accessory})
	return {"v": SAVE_VERSION, "seed": Demo.reserve_seed, "hour": hour, "day": day_n, "coins": Demo.coins,
		"done": done_encargos, "births": births, "encargos": encargos.duplicate(true), "herds": hs, "items": its,
		"jeep": [jeep.position, jeep.heading] if jeep else [],
		"size": IslandGen.N, "creative": Demo.reserve_creative, "edits": island.edits.duplicate(), "pieces": _pieces_data(), "mats": mats.duplicate(), "tools": tools_owned.duplicate(), "harvested": island.harvested.duplicate(), "marks": _marks.map(func(m: Array) -> Array: return [m[0], m[1]]), "hungry": _hungry, "crew": crew, "pending": _pending_crew, "weather": weather, "weather_t": weather_t,
		"season": season, "diary": diary.duplicate(true), "today": _today.duplicate(true), "stats": _stats.duplicate(), "fecha": Time.get_datetime_string_from_system(false, true)}


## Las fotos nuevas se escriben como PNG; devuelve el álbum sin las imágenes (solo el archivo).
static func save_photos(path: String) -> Array:
	var dir := path.get_basename() + "_fotos"
	DirAccess.make_dir_recursive_absolute(dir)
	var out := []
	for i in Demo.photos.size():
		var p: Dictionary = Demo.photos[i]
		if p.get("img") != null and String(p.get("file", "")) == "":
			var file := dir.path_join("foto_%d_%d.png" % [Time.get_ticks_usec(), i])
			if (p["img"] as Image).save_png(file) == OK:
				p["file"] = file
		var q := p.duplicate()
		q.erase("img")
		out.append(q)
	return out


## Lee un guardado ({} si no hay o está roto).
static func read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var v: Variant = str_to_var(FileAccess.get_file_as_string(path))
	if not v is Dictionary or not (v as Dictionary).has("seed") or int(v.get("v", 0)) > SAVE_VERSION:
		return {}
	return v


## Pasa la Dinopedia y el álbum de un guardado al juego (las fotos se cargan desde sus PNG).
static func load_album(data: Dictionary) -> void:
	Demo.dex = (data.get("dex", {}) as Dictionary).duplicate(true)
	Demo.photos = []
	for p: Dictionary in data.get("photos", []):
		var q := p.duplicate()
		q["img"] = null
		var file := String(q.get("file", ""))
		if file != "" and FileAccess.file_exists(file):
			q["img"] = Image.load_from_file(file)
		Demo.photos.append(q)


func _restore(data: Dictionary, guest := false) -> void:
	hour = float(data.get("hour", 8.5))
	day_n = int(data.get("day", 1))
	done_encargos = int(data.get("done", 0))
	births = int(data.get("births", 0))
	if not guest:
		load_album(data)
	for it: Dictionary in data.get("items", []):
		_spawn_item(String(it["kind"]), it["pos"], (it.get("plants", []) as Array).duplicate(true))
		items[-1]["wear"] = float(it.get("wear", 1.0))
	for m in data.get("mats", {}):
		mats[m] = int(data["mats"][m])
	tools_owned = (data.get("tools", {}) as Dictionary).duplicate()
	_hungry = bool(data.get("hungry", false))
	for hv: Array in data.get("harvested", []):
		island.remove_plant(String(hv[0]), int(hv[1]))
	for mk: Array in data.get("marks", []):
		if island.plant_alive(String(mk[0]), int(mk[1])):
			_mark(String(mk[0]), int(mk[1]))
	for pd: Dictionary in data.get("pieces", []):
		_add_piece(String(pd["k"]), pd["c"], int(pd["r"]), int(pd["col"]), bool(pd.get("plan", false)))
	if _generator() == null:
		_spawn_item("generador", clamp_to_map(island.camp + Vector3(5.5, 0, -6.0)))
	if data.has("crew"):
		for f in figures.duplicate():
			figures.erase(f)
			f.queue_free()
		for c: Dictionary in ([] if guest else data["crew"]):
			add_crew(String(c["n"]), String(c["rol"]), c["look"], clamp_to_map(c["pos"]), String(c.get("acc", "")))
	_pending_crew = int(data.get("pending", 0))
	weather = String(data.get("weather", ""))
	weather_t = float(data.get("weather_t", 0.0))
	season = String(data.get("season", ""))
	diary = (data.get("diary", []) as Array).duplicate(true)
	_today = (data.get("today", []) as Array).duplicate(true)
	for k in (data.get("stats", {}) as Dictionary):
		_stats[k] = int(data["stats"][k])
	for hd: Dictionary in ([] if guest else data.get("herds", [])):
		var sp := String(hd["sp"])
		if not Ecology.SPECIES.has(sp):
			continue
		var h := {"sp": sp, "members": [], "home": hd["home"], "goal": hd["home"], "do": "pasear",
			"comfort": float(hd["comfort"]), "thirst": float(hd["thirst"]), "hunger": float(hd["hunger"]), "busy": 0.0,
			"prey": null, "comfy_t": float(hd["comfy_t"]), "sad_t": float(hd["sad_t"]), "why": "",
			"stress": float(hd.get("stress", 0.0)), "bored": float(hd.get("bored", 0.0)), "mind": null}
		if Ecology.SMART.has(sp):
			h["mind"] = PackMind.from_dict(hd.get("mind", {}), float(Ecology.SMART[sp]))
		herds.append(h)
		for m: Dictionary in hd["members"]:
			var d := _add_member(h, m["pos"], bool(m["baby"]), {"rare": m["rare"], "pal": m["pal"]})
			if d:
				d.heading = float(m["heading"])
				d.timer = float(m["timer"])
	for e: Dictionary in data.get("encargos", []):
		encargos.append(e)
	while encargos.size() < 3 and not herds.is_empty():
		var before := encargos.size()
		_new_encargo()
		if encargos.size() == before:
			break
	var jd: Array = data.get("jeep", [])
	if jd.size() == 2 and jeep:
		jeep.position = clamp_to_map(jd[0])
		jeep.heading = float(jd[1])
		_cam_target = jeep.position
	_apply_light()


func _exit_tree() -> void:
	save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()


# ------------------------------------------------------------------ interfaz
func _update_ui() -> void:
	for upd in _craft_upd:
		upd.call()
	var lines := PackedStringArray()
	lines.append("Día %d · %02d:%02d%s · Fondos: %d" % [day_n, int(hour), int(fmod(hour, 1.0) * 60.0),
		" · noche" if is_night() else "", Demo.coins])
	var sky := PackedStringArray()
	if weather == "tormenta":
		sky.append("Tormenta")
	if season != "":
		sky.append({"sequia": "Sequía", "celo": "Temporada de celo"}[season])
	sky.append("Cerca: con luz" if powered() else "Cerca: SIN LUZ")
	lines.append(" · ".join(sky))
	var shown := 0
	var sorted := herds.filter(func(h): return not (h["members"] as Array).is_empty())
	sorted.sort_custom(func(a, b): return float(a["comfort"]) < float(b["comfort"]))
	for h in sorted:
		if shown >= 6:
			break
		var why: String = {"bioma": "bioma", "agua": "falta agua", "comida": "falta comida", "grupo": "grupo",
			"tranquilidad": "depredadores cerca"}.get(h["why"], "")
		var mood := ""
		if float(h.get("stress", 0.0)) > 0.6:
			mood = " · estresados"
		elif float(h.get("bored", 0.0)) > 0.75:
			mood = " · aburridos"
		var hm: PackMind = h.get("mind")
		var nm := info_name(h["sp"]) + (" «%s»" % hm.name if hm != null and hm.name != "" else "")
		lines.append("%s ×%d · confort %d%s%s" % [nm, (h["members"] as Array).size(),
			roundi(float(h["comfort"])), (" · " + why) if why != "" else "", mood])
		shown += 1
	lines.append("ENCARGOS:")
	for e in encargos:
		lines.append("  · %s (+%d)" % [e["texto"], int(e["pago"])])
	_status.text = net.texto_estado() if is_guest() else "\n".join(lines)
	if possessed and possessed.vehicle:
		_sel_label.text = "%s en el jeep — W/S acelerar y frenar · A/D doblar · C: cámara · E: bajarse · rueda abajo: volver" % possessed.nombre
	elif possessed and jeep and jeep.can_board(possessed.pos):
		_sel_label.text = "Dentro de %s — E: subirse al jeep · C: cámara" % possessed.nombre
	elif possessed:
		_sel_label.text = "Dentro de %s — W/S avanzar · A/D girar · C: cámara · rueda abajo: volver" % possessed.nombre
	elif selected:
		_sel_label.text = "%s — rueda hacia adelante para meterte · J: jeep" % selected.nombre
	else:
		_sel_label.text = "J: ir en jeep · Tab: Dinopedia · panel derecho: hábitat"
	if is_guest():
		_sel_label.text = "W/S avanzar · A/D girar · G: recoger · M: fabricar · B: bengala · C: cámara · Enter: chat · Esc: menú"
		if possessed and possessed.vehicle:
			_sel_label.text = "En el jeep — W/S acelerar y frenar · A/D doblar · E: bajarse · C: cámara · Enter: chat"
		elif possessed and jeep.can_board(possessed.pos):
			_sel_label.text = "E: subirse al jeep · " + _sel_label.text
	_hint.text = "" if possessed else "WASD: mover cámara · Q/E o clic derecho: girar\nRueda: zoom · J: jeep · C: cámara · Tab: Dinopedia\nEsc: pausa"
	_slow_label.visible = holding != null
