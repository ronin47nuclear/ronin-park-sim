extends Node3D
## Laboratorio de híbridos: eliges dos ADN, mezclas los genes y el dino voxel se arma en vivo
## dentro de la incubadora. "Exportar .glb" guarda el modelo y su genoma en ../modelos/hibridos/.

const FIT_LENGTH := 5.4   # largo máximo dentro del tubo (unidades de pantalla)
const FIT_HEIGHT := 4.8
const NEON := Color(0.3, 1.0, 0.55)

var genome: Dictionary = DinoDNA.preset("trex")
var auto_rotate := true
var rng := RandomNumberGenerator.new()
var result: Dictionary = {}

var _pivot: Node3D
var _dino: MeshInstance3D
var _camera: Camera3D
var _dragging := false
var _syncing := false
var _gene_buttons := {}
var _opt_a: OptionButton
var _opt_b: OptionButton
var _name_edit: LineEdit
var _size_slider: HSlider
var _size_label: Label
var _info: Label
var _status: Label


func _ready() -> void:
	rng.randomize()
	add_child(MenuMusic.new())
	_build_world()
	_build_ui()
	set_genome(genome, true)


func set_genome(g: Dictionary, animate := false) -> void:
	genome = g.duplicate()
	result = VoxelDinoBuilder.build(genome)
	if _dino:
		_dino.queue_free()
	_dino = MeshInstance3D.new()
	_dino.mesh = result["mesh"]
	_pivot.add_child(_dino)
	var sz: Vector3 = result["size"]
	var sc := minf(FIT_LENGTH / maxf(sz.x, sz.z), FIT_HEIGHT / maxf(sz.y, 0.1))
	_dino.position.y = 1.4 if genome["plan"] == "volador" else 0.0
	var target := Vector3.ONE * sc
	if animate:
		_dino.scale = target * 0.05
		var tw := create_tween()
		tw.tween_property(_dino, "scale", target, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_dino.scale = target
	_name_edit.text = DinoDNA.name_of(genome)
	_sync_ui()


# ------------------------------------------------------------------ mundo
func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.05, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.75, 0.7)
	env.ambient_light_energy = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	add_child(sun)
	var neon := OmniLight3D.new()
	neon.light_color = NEON
	neon.light_energy = 1.6
	neon.omni_range = 9.0
	neon.position = Vector3(0, 5.6, 1.5)
	add_child(neon)

	_add_mesh(_plane(40.0), _mat(Color(0.06, 0.09, 0.09)), Vector3.ZERO)
	var metal := _mat(Color(0.22, 0.27, 0.29))
	metal.metallic = 0.6
	metal.roughness = 0.4
	_add_mesh(_cyl(3.3, 3.5, 0.5), metal, Vector3(0, 0.25, 0))
	_add_mesh(_cyl(3.3, 3.3, 0.4), metal, Vector3(0, 6.4, 0))
	for y in [0.55, 6.15]:
		var ring := TorusMesh.new()
		ring.inner_radius = 3.05
		ring.outer_radius = 3.3
		_add_mesh(ring, _glow(NEON, 2.5), Vector3(0, y, 0))
	for i in 3:
		var ang := TAU * i / 3.0 + 0.5
		_add_mesh(_cyl(0.12, 0.12, 5.6), metal, Vector3(cos(ang) * 3.15, 3.3, sin(ang) * 3.15))
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.4, 1.0, 0.7, 0.04)
	glass.emission_enabled = true
	glass.emission = NEON
	glass.emission_energy_multiplier = 0.08
	var tube := _cyl(3.0, 3.0, 5.6)
	tube.cap_top = false
	tube.cap_bottom = false
	_add_mesh(tube, glass, Vector3(0, 3.3, 0))

	_pivot = Node3D.new()
	_pivot.position = Vector3(0, 0.5, 0)
	_pivot.rotation_degrees.y = -35
	add_child(_pivot)
	_camera = Camera3D.new()
	_camera.fov = 42
	_camera.position = Vector3(0, 3.8, 10.0)
	_camera.h_offset = 1.9
	add_child(_camera)
	_camera.look_at(Vector3(0, 2.3, 0))


func _plane(size: float) -> PlaneMesh:
	var m := PlaneMesh.new()
	m.size = Vector2(size, size)
	return m


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 48
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(c)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _process(delta: float) -> void:
	if auto_rotate and not _dragging:
		_pivot.rotate_y(delta * 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_camera.fov = clampf(_camera.fov - 2.0, 20.0, 60.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_camera.fov = clampf(_camera.fov + 2.0, 20.0, 60.0)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file(Demo.MENU)
	elif event is InputEventMouseMotion and _dragging:
		_pivot.rotate_y(event.relative.x * 0.01)


# ------------------------------------------------------------------ interfaz
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -400
	panel.offset_right = -16
	panel.offset_top = 16
	panel.offset_bottom = -16
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.09, 0.07, 0.9)
	sb.border_color = NEON
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	var back := Button.new()
	back.text = "← Menú (Esc)"
	back.position = Vector2(16, 16)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(Demo.MENU))
	layer.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "LABORATORIO DE HÍBRIDOS"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", NEON)
	box.add_child(title)

	_opt_a = _species_option()
	_opt_b = _species_option()
	_opt_b.select(DinoDNA.SPECIES.keys().find("raptor"))
	_row(box, "ADN A", _opt_a)
	_row(box, "ADN B", _opt_b)
	var btns := HBoxContainer.new()
	box.add_child(btns)
	_button(btns, "Especie pura (A)", _on_pure)
	_button(btns, "Mezclar A + B", _on_mix)
	box.add_child(HSeparator.new())

	for gene in DinoDNA.GENES:
		var ob := OptionButton.new()
		for id in DinoDNA.OPTIONS[gene]:
			ob.add_item(DinoDNA.LABELS[id])
		ob.item_selected.connect(_on_gene.bind(gene))
		_gene_buttons[gene] = ob
		_row(box, DinoDNA.GENE_LABELS[gene], ob)

	_size_slider = HSlider.new()
	_size_slider.min_value = 1.0
	_size_slider.max_value = 30.0
	_size_slider.step = 0.5
	_size_slider.value_changed.connect(func(v: float) -> void: _size_label.text = "Tamaño %.1f m" % v)
	_size_slider.drag_ended.connect(_on_size_done)
	_size_label = Label.new()
	box.add_child(_size_label)
	box.add_child(_size_slider)
	box.add_child(HSeparator.new())

	_name_edit = LineEdit.new()
	_row(box, "Nombre", _name_edit)
	_button(box, "Exportar .glb", _on_export)
	_info = Label.new()
	box.add_child(_info)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 340
	_status.add_theme_color_override("font_color", NEON)
	box.add_child(_status)


func _row(parent: Control, text: String, control: Control) -> void:
	var hb := HBoxContainer.new()
	var lb := Label.new()
	lb.text = text
	lb.custom_minimum_size.x = 100
	hb.add_child(lb)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(control)
	parent.add_child(hb)


func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)


func _species_option() -> OptionButton:
	var ob := OptionButton.new()
	for id in DinoDNA.SPECIES:
		ob.add_item(DinoDNA.SPECIES[id]["nombre"])
	return ob


func _species_id(ob: OptionButton) -> String:
	return DinoDNA.SPECIES.keys()[ob.selected]


func _sync_ui() -> void:
	_syncing = true
	_opt_a.select(DinoDNA.SPECIES.keys().find(genome.get("a", "trex")))
	_opt_b.select(DinoDNA.SPECIES.keys().find(genome.get("b", "trex")))
	for gene in DinoDNA.GENES:
		_gene_buttons[gene].select(DinoDNA.OPTIONS[gene].find(genome[gene]))
	_gene_buttons["brazos"].disabled = not DinoDNA.PLAN_HAS_ARMS[genome["plan"]]
	_size_slider.value = genome["tamano"]
	_size_label.text = "Tamaño %.1f m" % genome["tamano"]
	var sz: Vector3 = result["size"]
	_info.text = "Largo %.1f m · alto %.1f m · ancho %.1f m\n%d triángulos · voxel de %d cm" % [
		sz.z, sz.y, sz.x, result["tris"], roundi(result["voxel"] * 100.0)]
	_syncing = false


func _on_gene(idx: int, gene: String) -> void:
	if _syncing:
		return
	genome[gene] = DinoDNA.OPTIONS[gene][idx]
	set_genome(genome)


func _on_size_done(_changed: bool) -> void:
	genome["tamano"] = _size_slider.value
	set_genome(genome)


func _on_pure() -> void:
	set_genome(DinoDNA.preset(_species_id(_opt_a)), true)


func _on_mix() -> void:
	set_genome(DinoDNA.hybrid(_species_id(_opt_a), _species_id(_opt_b), rng), true)


func _on_export() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../modelos/hibridos").simplify_path()
	DirAccess.make_dir_recursive_absolute(dir)
	var file_id := DinoDNA.slug(_name_edit.text)
	var path := dir.path_join(file_id + ".glb")
	var err := VoxelDinoBuilder.save_glb(result["mesh"], file_id, path)
	if err == OK:
		var g := genome.duplicate()
		g["nombre"] = _name_edit.text
		var f := FileAccess.open(dir.path_join(file_id + ".json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(g, "\t"))
		_status.text = "Guardado: " + path
	else:
		_status.text = "No se pudo exportar (error %d)" % err
