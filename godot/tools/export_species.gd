extends SceneTree
## Exporta un .glb por especie base a ../modelos/especies/ (headless):
##   godot --headless --path . -s res://tools/export_species.gd

func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../modelos/especies").simplify_path()
	DirAccess.make_dir_recursive_absolute(dir)
	for id in DinoDNA.SPECIES:
		var r := VoxelDinoBuilder.build(DinoDNA.preset(id))
		var err := VoxelDinoBuilder.save_glb(r["mesh"], id, dir.path_join(id + ".glb"))
		print("%s.glb err=%d %d tris" % [id, err, r["tris"]])
	quit()
