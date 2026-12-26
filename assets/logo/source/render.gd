extends SceneTree
## SVG in, PNG out: godot --headless -s render.gd -- <svg> <png> <scale>, and so on.


func _init() -> void:
	var what := OS.get_cmdline_user_args()
	for k in range(0, what.size(), 3):
		var img := Image.new()
		var err := img.load_svg_from_string(FileAccess.get_file_as_string(what[k]), float(what[k + 2]))
		if err == OK:
			err = img.save_png(what[k + 1])
		print(what[k + 1], "  ", img.get_size(), "  ", error_string(err))
	quit()
