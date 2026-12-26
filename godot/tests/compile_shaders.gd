extends SceneTree

func _initialize() -> void:
	var dir := "res://shaders"
	var count := 0
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() != "gdshader": continue
		var path := dir.path_join(file)
		var sh := load(path) as Shader
		if sh == null:
			push_error("Failed to load shader: " + path)
			quit(1)
			return
		sh.get_shader_uniform_list()
		count += 1
		print("OK shader: ", path)
	print("Compiled %d shaders cleanly." % count)
	quit(0)
