extends SceneTree
## Primer plano de cabezas (con ventana): fila de arriba = figuritas (peinados y sombreros),
## fila de abajo = cabezas de dinos.
##   godot --path . --audio-driver Dummy --resolution 1800x1000 -s res://tools/capture_heads.gd -- <carpeta>

var out := ""
var frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.86, 0.84, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.72, 0.78)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -25, 0)
	root.add_child(sun)
	var looks := [VoxelHuman.crew("cuidador", 3, "cola", 0), VoxelHuman.crew("mecanico", 1, "rapado", 1),
		VoxelHuman.crew("captura", 4, "rulos", 0), VoxelHuman.crew("limpieza", 0, "largo", 4),
		VoxelHuman.crew("guardaparque", 2, "corto", 2)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 4:
		var t := VoxelHuman.tourist(rng)
		looks.append(t)
	var bald := VoxelHuman.tourist(rng)
	bald["pelo"] = "calvo"
	bald["sombrero"] = "ninguno"
	bald["barba"] = true
	looks.append(bald)
	for i in looks.size():
		var f := Figurita.new()
		root.add_child(f)
		f.setup(null, "x", false, looks[i], Vector3(-4.5 + i * 1.0, 0, 0))
		f.process_mode = Node.PROCESS_MODE_DISABLED
		f.heading = 0.35
		f._pose(0.0, false)
	var ids := ["raptor", "trex", "triceratops", "dilofosaurio", "parasaurolofo"]
	for i in ids.size():
		var holder := Node3D.new()
		root.add_child(holder)
		var rig := DinoRig.new()
		holder.add_child(rig)
		var g := DinoDNA.preset(ids[i])
		g["tamano"] = 2.2
		rig.build(g)
		rig.pose("idle", 0.0)
		# Se ve la cabeza de tres cuartos: el dino mira hacia la cámara y un poco al costado.
		holder.position = Vector3(40.0 - 4.4 + i * 2.2, 0, 0)
		holder.rotation.y = 0.75
	var cam := Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 2.2, 9.0), Vector3(0.0, 1.3, 0))
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 8:
		root.get_texture().get_image().save_png(out.path_join("cabezas.png"))
		var cam := root.get_camera_3d()
		cam.look_at_from_position(Vector3(40.0, 2.4, 8.0), Vector3(40.0, 1.0, 0))
	if frames == 14:
		root.get_texture().get_image().save_png(out.path_join("cabezas_dinos.png"))
		print("captura cabezas")
		quit()
	return false
