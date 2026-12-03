extends SceneTree
## Capturas del laboratorio (con ventana, no headless):
##   godot --path . -s res://tools/capture.gd -- <carpeta_absoluta>
## Saca las 5 especies y 4 híbridos fijos (semilla 7).

var _lab: Node
var _shots := []
var _frame := 0
var _out := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("capturas")
	DirAccess.make_dir_recursive_absolute(_out)
	_lab = load("res://scenes/lab.tscn").instantiate()
	root.add_child(_lab)
	var only := args.slice(1)  # ids opcionales para capturar solo esas especies
	for id in DinoDNA.SPECIES:
		if only.is_empty() or only.has(id):
			_shots.append([id, DinoDNA.preset(id)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for pair in [["raptor", "triceratops"], ["trex", "pteranodon"], ["braquiosaurio", "raptor"], ["triceratops", "trex"],
			["estegosaurio", "raptor"], ["anquilosaurio", "dilofosaurio"], ["gallimimus", "parasaurolofo"]]:
		var g := DinoDNA.hybrid(pair[0], pair[1], rng)
		_shots.append(["hibrido_" + DinoDNA.slug(DinoDNA.name_of(g)), g])


func _process(_delta: float) -> bool:
	_frame += 1
	var i := _frame / 30
	var f := _frame % 30
	if i >= _shots.size():
		quit()
		return true
	if f == 1:
		_lab.auto_rotate = false
		_lab.set_genome(_shots[i][1])
		_lab._pivot.rotation_degrees.y = -35.0
	elif f == 25:
		root.get_texture().get_image().save_png(_out.path_join(_shots[i][0] + ".png"))
		print("captura ", _shots[i][0], " ", _shots[i][1])
	return false
