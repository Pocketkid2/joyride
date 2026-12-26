extends SceneTree
## Loads every script and shader, because importing the project does not say when
## one of them no longer compiles. Exit code is the number of broken ones.
##   godot --headless --path . --script tests/check_scripts.gd


func _initialize() -> void:
	var broken := 0
	var many := 0
	var open: Array[String] = ["res://"]
	while not open.is_empty():
		var dir: String = open.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			if not sub.begins_with("."):
				open.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() in ["gd", "gdshader"]:
				many += 1
				var res := load(dir.path_join(file))
				if res == null or res is GDScript and not (res as GDScript).can_instantiate():
					printerr("BROKEN ", dir.path_join(file))
					broken += 1
	print("%d scripts and shaders, %d broken" % [many, broken])
	quit(broken)
