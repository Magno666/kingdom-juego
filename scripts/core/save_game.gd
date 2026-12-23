class_name SaveGame
extends RefCounted
## One autosave slot on disk (user://saves). Written to a temp file and then
## renamed, so a crash mid-save never leaves a broken file. VERSION goes up
## when the format changes; older saves are then converted in migrate().

const VERSION := 1

static var path := "user://saves/auto.save"


static func exists() -> bool:
	return FileAccess.file_exists(path)


static func write(data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	data["version"] = VERSION
	var tmp := path + ".tmp"
	# Compressed: a giant map is mostly the same tile over and over.
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	f.store_var(data)
	f.close()
	return DirAccess.rename_absolute(tmp, path) == OK


static func read() -> Dictionary:
	if not exists():
		return {}
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		# Saves from before compression.
		f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	return migrate(d)


static func delete() -> void:
	if exists():
		DirAccess.remove_absolute(path)


## Converts older save formats. Returns {} if the save can't be used.
static func migrate(d: Dictionary) -> Dictionary:
	if int(d.get("version", 0)) == VERSION:
		return d
	return {}
