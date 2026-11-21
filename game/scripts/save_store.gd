extends RefCounted

const VERSION := 1

var folder: String

func _init(path: String = "user://phase3") -> void:
	folder = path

func _path(slot: int, suffix: String = "") -> String:
	return folder.path_join("slot_%d.save%s" % [slot, suffix])

func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 33:
		return {}
	var digest := file.get_buffer(32)
	var bytes := file.get_buffer(file.get_length() - 32)
	if digest != _digest(bytes):
		return {}
	var envelope: Variant = bytes_to_var(bytes)
	if envelope is Dictionary and envelope.get("version", 0) == VERSION and envelope.get("state") is Dictionary:
		return envelope.state
	return {}

func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()

func load_slot(slot: int) -> Dictionary:
	var data := _read(_path(slot))
	return _read(_path(slot, ".previous")) if data.is_empty() else data

func write_slot(slot: int, state: Dictionary) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(folder)
	if error != OK:
		return error
	var temporary := _path(slot, ".tmp")
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var bytes := var_to_bytes({"version": VERSION, "state": state})
	file.store_buffer(_digest(bytes))
	file.store_buffer(bytes)
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		return error
	var current := _path(slot)
	if not _read(current).is_empty():
		error = DirAccess.rename_absolute(current, _path(slot, ".previous"))
		if error != OK:
			return error
	return DirAccess.rename_absolute(temporary, current)
