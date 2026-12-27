extends SceneTree
## Writes the licences that go with the packaged game: Godot's own, everything inside it, and the
## fonts'. Run by package_windows.py: godot --headless --path . -s tools/package/licences.gd -- <file>


func _initialize() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_line("Gaelic Football is made with Godot Engine (godotengine.org).\n")
	out.store_line(Engine.get_license_text())
	out.store_line("\nTHE FONTS\n")
	out.store_line(FileAccess.get_file_as_string("res://assets/fonts/OFL.txt"))
	out.store_line("\nINSIDE GODOT ENGINE\n")
	for part in Engine.get_copyright_info():
		out.store_line(part["name"])
		for piece: Dictionary in part["parts"]:
			for owner: String in piece["copyright"]:
				out.store_line("    (c) " + owner)
			out.store_line("    Licence: " + piece["license"])
	var texts := Engine.get_license_info()
	for title: String in texts:
		out.store_line("\n%s\n\n%s" % [title, texts[title]])
	quit()
