extends SceneTree
## Hoja de poses del rig (con ventana): filas = especies, columnas = animaciones.
##   godot --path . --audio-driver Dummy -s res://tools/capture_rig.gd -- <carpeta_absoluta>

const SPECIES := ["raptor", "trex", "triceratops", "estegosaurio", "braquiosaurio", "pteranodon"]
const POSES := [["idle", 0.0], ["walk", 0.12], ["run", 0.3], ["eat", 0.0], ["windup", 0.0],
	["headbutt", 0.85], ["netted", 0.0], ["dazed", 0.6], ["sleep", 0.0]]

var out := ""
var frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(2400, 1200))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.86, 0.84, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var cell := 4.2
	for r in SPECIES.size():
		for c in POSES.size():
			var g := DinoDNA.preset(SPECIES[r])
			g["tamano"] = 3.4
			var holder := Node3D.new()
			root.add_child(holder)
			var rig := DinoRig.new()
			holder.add_child(rig)
			rig.build(g)
			holder.position = Vector3(c * cell, 0, -r * cell * 2.2)
			holder.rotation.y = PI * 0.5 + 0.35  # perfil, un poco de tres cuartos
			var pz: Array = POSES[c]
			rig.pose(pz[0], 0.7, pz[1], pz[1], false)
			rig._prev = {}
			rig.pose(pz[0], 0.7, pz[1], pz[1], false)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH  # que entren todas las columnas
	cam.size = POSES.size() * cell + cell * 0.6
	var mid := Vector3((POSES.size() - 1) * cell * 0.5, 1.2, -(SPECIES.size() - 1) * cell * 1.1)
	var eye := mid + Vector3(0, 9, 40)
	root.add_child(cam)
	cam.look_at_from_position(eye, mid)
	cam.current = true


func _process(_d: float) -> bool:
	frames += 1
	if frames == 8:
		root.get_texture().get_image().save_png(out.path_join("rig_poses.png"))
		print("captura rig_poses")
		quit()
	return false
