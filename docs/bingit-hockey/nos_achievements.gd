class_name NosAchievements
extends RefCounted
## Shows a game's achievements in Game Manager on nOS. Format 1, for Godot 4.
##
## Your game keeps its own achievements, and this keeps a copy where Game Manager
## looks for it. Away from nOS every function does nothing, so one build can go
## everywhere. It needs no plugin, no internet and no account.
##
##     NosAchievements.setup("org.nos.native.YourGame", "Your Game", LIST)
##     NosAchievements.sync(unlocked)      # {id: unix time}, once at the start
##     NosAchievements.unlock("some_id")   # whenever one is earned
##
## LIST is {id: {"name": ..., "description": ..., "hidden": bool}}. "icon" may be
## added too: the res:// path of a square picture. "hidden" and "icon" are optional.

const FORMAT := 1

static var _file := ""
static var _data := {}


## True on a computer running nOS, also for a game started by Steam, which runs
## games in a box with its own /etc.
static func on_nos() -> bool:
	if OS.get_name() != "Linux":
		return false
	for path: String in ["/etc/os-release", "/run/host/os-release", "/run/host/etc/os-release"]:
		if FileAccess.file_exists(path):
			for line in FileAccess.get_file_as_string(path).split("\n"):
				if line.strip_edges() == "ID=nos":
					return true
	return false


## Call once, before the others. What was unlocked before stays unlocked.
static func setup(game_id: String, game_name: String, list: Dictionary) -> void:
	if not on_nos() or not game_id.is_valid_filename():
		return
	var folder := OS.get_data_dir().path_join("nos/achievements")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return
	_file = folder.path_join(game_id + ".json")
	var before := {}
	if FileAccess.file_exists(_file):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(_file)) == OK and json.data is Dictionary:
			var kept: Variant = json.data.get("achievements")
			if kept is Dictionary:
				before = kept
	var all := {}
	for id: Variant in list:
		var from: Dictionary = list[id]
		var old: Variant = before.get(str(id))
		if not old is Dictionary:
			old = {}
		var entry := {
			"name": str(from.get("name", id)),
			"description": str(from.get("description", "")),
			"hidden": bool(from.get("hidden", false)),
			"unlocked": int(old.get("unlocked", 0)),
		}
		if old.has("goal"):
			entry["progress"] = old.get("progress", 0)
			entry["goal"] = old["goal"]
		var icon := _save_icon(folder.path_join(game_id), str(id), str(from.get("icon", "")))
		if icon != "":
			entry["icon"] = icon
		all[str(id)] = entry
	_data = {"format": FORMAT, "game": game_id, "name": game_name, "achievements": all}
	_save()


## Everything earned so far: {id: unix time}. Safe to call with all of them every time.
static func sync(unlocked: Dictionary) -> void:
	var changed := false
	for id: Variant in unlocked:
		changed = _mark(str(id), int(unlocked[id])) or changed
	if changed:
		_save()


## One was just earned.
static func unlock(id: String) -> void:
	if _mark(id, int(Time.get_unix_time_from_system())):
		_save()


## Optional, for ones that count up, such as 40 of 100 goals. It doesn't unlock by itself.
static func progress(id: String, value: float, goal: float) -> void:
	var entry: Variant = _data.get("achievements", {}).get(id)
	if entry is Dictionary and (entry.get("progress") != value or entry.get("goal") != goal):
		entry["progress"] = value
		entry["goal"] = goal
		_save()


static func _mark(id: String, time: int) -> bool:
	var entry: Variant = _data.get("achievements", {}).get(id)
	if not entry is Dictionary or entry["unlocked"] > 0:
		return false
	entry["unlocked"] = time if time > 0 else int(Time.get_unix_time_from_system())
	return true


static func _save_icon(folder: String, id: String, path: String) -> String:
	if path == "" or not id.is_valid_filename() or not ResourceLoader.exists(path):
		return ""
	var picture := load(path) as Texture2D
	if picture == null or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var image := picture.get_image()
	if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK):
		return ""
	var file := folder.path_join(id + ".png")
	return file if image.save_png(file) == OK else ""


# Written beside the old one and then swapped in, so it's never read half done.
static func _save() -> void:
	if _file == "":
		return
	var file := FileAccess.open(_file + ".new", FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_data, "  "))
	file.close()
	DirAccess.rename_absolute(_file + ".new", _file)
