extends SceneTree
## Desfile de figuritas junto al raptor (con ventana):
##   godot --path . --audio-driver Dummy --resolution 1800x1000 -s res://tools/capture_humans.gd -- <carpeta>
## Fila de atrás: el equipo trabajando con su accesorio. Adelante: turistas quietos, caminando y huyendo.

var out := ""
var frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.34, 0.38, 0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.72, 0.8)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, -30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.5, 0.3)
	floor_mi.material_override = fm
	root.add_child(floor_mi)

	var crew := [["Beto", "balde", "cuidador", 3, "cola", 0], ["Tita", "llave", "mecanico", 1, "rapado", 1],
		["Rulo", "red", "captura", 4, "rulos", 0], ["Pía", "escoba", "limpieza", 0, "largo", 4],
		["Beto", "", "cuidador", 3, "cola", 0], ["Tita", "", "mecanico", 1, "rapado", 1]]
	for i in crew.size():
		var c: Array = crew[i]
		var st: int = Figurita.S.WORK if c[1] != "" else Figurita.S.IDLE
		_fig(VoxelHuman.crew(c[2], c[3], c[4], c[5]), c[1], st, false, Vector3(-6.5 + i * 1.5, 0, -1.2), 0.25 + i * 0.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 9:
		var st: int = [Figurita.S.IDLE, Figurita.S.WALK, Figurita.S.WALK][i % 3]
		_fig(VoxelHuman.tourist(rng), "", st, i % 3 == 2, Vector3(-6.5 + i * 1.3, 0, 1.2), 0.15 + i * 0.37)
	var holder := Node3D.new()
	root.add_child(holder)
	var dino := DinoRig.new()
	holder.add_child(dino)
	var g := DinoDNA.preset("raptor")
	dino.build(g)
	holder.position = Vector3(6.0, 0, -0.3)
	holder.rotation.y = -1.2
	dino.pose("windup", 0.4, 0.0, 0.0, false)

	var cam := Camera3D.new()
	cam.fov = 34
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 5.0, 15.5), Vector3(0.0, 0.9, 0))
	cam.current = true


func _fig(look: Dictionary, acc: String, st: int, scared: bool, at: Vector3, ph: float) -> void:
	var f := Figurita.new()
	root.add_child(f)
	f.setup(null, "x", scared, look, at)
	f.process_mode = Node.PROCESS_MODE_DISABLED
	if acc != "":
		f.accessory = acc
		f._acc.mesh = VoxelMesher.voxels(Figurita._acc_voxels(acc), 0.07, Vector3(-0.035, 0, -0.035))
	f.state = st
	f.scared = 3.0 if scared else 0.0
	f.heading = 0.35 if st != Figurita.S.WALK else 1.2
	f._gait = ph
	f._frame = int(ph * 10)
	f._pose(ph * 3.0, false)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 8:
		root.get_texture().get_image().save_png(out.path_join("figuritas_estilo.png"))
		print("captura figuritas_estilo")
		quit()
	return false
