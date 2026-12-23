class_name AssetPacks
extends RefCounted
## Gestiona packs de recursos personalizados (cartas HD, fundas, tapetes, voces)
## almacenados en <storage_dir>/packs/<id>/ como capa de override sobre data/.
## Nunca modifica ni elimina archivos de data/.

const ALLOWED_EXTENSIONS := ["png", "webp", "jpg", "jpeg", "wav", "ogg", "json", "txt"]
const MANIFEST_NAME := "packs.json"
const PACK_META_NAME := "pack.json"


static func packs_dir() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and tree.root.has_node("Paths"):
		return str(tree.root.get_node("Paths").packs_dir())
	return ProjectSettings.globalize_path("user://packs")


static func manifest_path(packs_root := "") -> String:
	var root := packs_root if packs_root != "" else packs_dir()
	return root.path_join(MANIFEST_NAME)


static func list_packs(packs_root := "") -> Array[Dictionary]:
	var root := packs_root if packs_root != "" else packs_dir()
	var saved: Array[Dictionary] = []
	var seen := {}
	if FileAccess.file_exists(manifest_path(root)):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path(root)))
		if parsed is Array:
			for item: Variant in parsed:
				if not (item is Dictionary):
					continue
				var id := str(item.get("id", "")).strip_edges()
				if id == "" or not _is_safe_id(id):
					continue
				var folder := root.path_join(id)
				if not DirAccess.dir_exists_absolute(folder):
					continue
				var entry := _normalize_entry(item, folder)
				saved.append(entry)
				seen[id] = true
	# Autodescubrimiento de carpetas copiadas manualmente en packs/ (muy util en PC).
	var discovered := false
	if DirAccess.dir_exists_absolute(root):
		var dir := DirAccess.open(root)
		if dir != null:
			var subdirs: Array[String] = []
			dir.list_dir_begin()
			var entry_name := dir.get_next()
			while entry_name != "":
				if dir.current_is_dir() and not entry_name.begins_with(".") and _is_safe_id(entry_name) and not seen.has(entry_name):
					subdirs.append(entry_name)
				entry_name = dir.get_next()
			dir.list_dir_end()
			subdirs.sort()
			for id in subdirs:
				var folder := root.path_join(id)
				var meta := _read_pack_meta(folder, id)
				saved.append({
					"id": id,
					"name": str(meta.get("name", id)),
					"author": str(meta.get("author", "")),
					"version": str(meta.get("version", "")),
					"enabled": true,
					"files": _count_files(folder),
				})
				discovered = true
	if discovered:
		save_manifest(saved, root)
	return saved


## Devuelve los directorios de los packs activos en orden de aplicacion
## (menor prioridad primero; el primero de list_packs() tiene mayor prioridad y gana).
static func enabled_pack_dirs() -> Array[String]:
	var packs := list_packs()
	var dirs: Array[String] = []
	var root := packs_dir()
	for i in range(packs.size() - 1, -1, -1):
		var pack := packs[i]
		if bool(pack.get("enabled", true)):
			var folder := root.path_join(str(pack["id"]))
			if DirAccess.dir_exists_absolute(folder):
				dirs.append(folder)
	return dirs


static func save_manifest(packs: Array[Dictionary], packs_root := "") -> Error:
	var root := packs_root if packs_root != "" else packs_dir()
	DirAccess.make_dir_recursive_absolute(root)
	var file := FileAccess.open(manifest_path(root), FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(packs, "  ") + "\n")
	file.close()
	return OK


static func _set_progress(progress: Dictionary, phase: String, done: int, total: int) -> void:
	if progress.is_empty():
		return
	var mutex: Variant = progress.get("mutex", null)
	if mutex is Mutex:
		(mutex as Mutex).lock()
	progress["phase"] = phase
	progress["done"] = done
	progress["total"] = total
	if mutex is Mutex:
		(mutex as Mutex).unlock()


static func _cleanup_stale_imports(root: String) -> void:
	if not DirAccess.dir_exists_absolute(root):
		return
	var dir := DirAccess.open(root)
	if dir == null:
		return
	var stale: Array[String] = []
	dir.list_dir_begin()
	var entry_name := dir.get_next()
	while entry_name != "":
		if entry_name.begins_with(".importing_"):
			stale.append(entry_name)
		entry_name = dir.get_next()
	dir.list_dir_end()
	for name in stale:
		var full := root.path_join(name)
		if DirAccess.dir_exists_absolute(full):
			_remove_dir_recursive(full)
		elif FileAccess.file_exists(full):
			DirAccess.remove_absolute(full)


static func _stage_zip_copy(source: String, root: String, progress: Dictionary) -> String:
	var input := FileAccess.open(source, FileAccess.READ)
	if input == null:
		return ""
	var total := input.get_length()
	var temp_zip := root.path_join(".importing_src_%d.zip" % Time.get_ticks_msec())
	var output := FileAccess.open(temp_zip, FileAccess.WRITE)
	if output == null:
		input.close()
		return ""
	var copied := 0
	_set_progress(progress, "copying", 0, total)
	while input.get_position() < total:
		var chunk := input.get_buffer(mini(1024 * 1024, total - input.get_position()))
		if chunk.is_empty():
			output.close()
			input.close()
			DirAccess.remove_absolute(temp_zip)
			return ""
		output.store_buffer(chunk)
		if output.get_error() != OK:
			output.close()
			input.close()
			DirAccess.remove_absolute(temp_zip)
			return ""
		copied += chunk.size()
		_set_progress(progress, "copying", copied, total)
	output.close()
	input.close()
	return temp_zip


static func import_zip(zip_path: String, progress: Dictionary = {}, packs_root := "") -> Dictionary:
	var root := packs_root if packs_root != "" else packs_dir()
	var source := zip_path if zip_path.begins_with("content://") else ProjectSettings.globalize_path(zip_path)
	if source == "" or not FileAccess.file_exists(source):
		return {"ok": false, "error": "Archivo .zip no encontrado."}
	DirAccess.make_dir_recursive_absolute(root)
	_cleanup_stale_imports(root)
	_set_progress(progress, "opening", 0, 0)
	var reader := ZIPReader.new()
	var temp_zip := ""
	var err := reader.open(source)
	if err != OK:
		temp_zip = _stage_zip_copy(source, root, progress)
		if temp_zip != "":
			_set_progress(progress, "opening", 0, 0)
			err = reader.open(temp_zip)
	if err != OK:
		if temp_zip != "" and FileAccess.file_exists(temp_zip):
			DirAccess.remove_absolute(temp_zip)
		return {"ok": false, "error": "No se pudo abrir el archivo .zip (código %d)." % err}
	var raw_files := reader.get_files()
	if raw_files.is_empty():
		reader.close()
		if temp_zip != "" and FileAccess.file_exists(temp_zip):
			DirAccess.remove_absolute(temp_zip)
		return {"ok": false, "error": "El archivo .zip está vacío."}
	var entries: Array[Dictionary] = []
	for raw_name in raw_files:
		if raw_name.ends_with("/"):
			continue
		var norm := _sanitize_rel_path(raw_name)
		if norm == "":
			reader.close()
			if temp_zip != "" and FileAccess.file_exists(temp_zip):
				DirAccess.remove_absolute(temp_zip)
			return {"ok": false, "error": "Ruta no segura dentro del .zip: %s" % raw_name}
		var ext := norm.get_extension().to_lower()
		if ext not in ALLOWED_EXTENSIONS:
			continue
		entries.append({"raw": raw_name, "rel": norm})
	if entries.is_empty():
		reader.close()
		if temp_zip != "" and FileAccess.file_exists(temp_zip):
			DirAccess.remove_absolute(temp_zip)
		return {"ok": false, "error": "El .zip no contiene recursos compatibles (.png, .webp, .jpg, .wav, .ogg, .json)."}
	# Si todos los archivos cuelgan de una unica carpeta raiz envolvente (p. ej. "HD_Pack/common/..."),
	# la retiramos automaticamente para que coincidan con las rutas relativas de data/.
	var prefix := _common_wrapper_prefix(entries)
	if prefix != "":
		for e in entries:
			e["rel"] = str(e["rel"]).trim_prefix(prefix)
	var decoded_name := source.uri_decode() if source.begins_with("content://") else source
	var base_name := decoded_name.get_file().get_basename()
	var slug := _slugify(base_name)
	var packs := list_packs(root)
	var staging := root.path_join(".importing_%s_%d" % [slug, Time.get_ticks_msec()])
	if DirAccess.dir_exists_absolute(staging):
		_remove_dir_recursive(staging)
	DirAccess.make_dir_recursive_absolute(staging)
	var extracted := 0
	var total := entries.size()
	_set_progress(progress, "extracting", 0, total)
	for i in total:
		var e: Dictionary = entries[i]
		var rel: String = e["rel"]
		if rel == "" or rel.begins_with("/") or rel.contains(".."):
			_set_progress(progress, "extracting", i + 1, total)
			continue
		var target := staging.path_join(rel)
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		var data := reader.read_file(str(e["raw"]))
		var out := FileAccess.open(target, FileAccess.WRITE)
		if out == null:
			reader.close()
			_remove_dir_recursive(staging)
			if temp_zip != "" and FileAccess.file_exists(temp_zip):
				DirAccess.remove_absolute(temp_zip)
			return {"ok": false, "error": "No se pudo escribir %s." % rel}
		out.store_buffer(data)
		out.close()
		if rel.to_lower() != PACK_META_NAME:
			extracted += 1
		_set_progress(progress, "extracting", i + 1, total)
	reader.close()
	if temp_zip != "" and FileAccess.file_exists(temp_zip):
		DirAccess.remove_absolute(temp_zip)
	_set_progress(progress, "finalizing", total, total)
	var dest := root.path_join(slug)
	if DirAccess.dir_exists_absolute(dest):
		_remove_dir_recursive(dest)
	var rename_err := DirAccess.rename_absolute(staging, dest)
	if rename_err != OK:
		_remove_dir_recursive(staging)
		return {"ok": false, "error": "No se pudo activar el pack importado (código %d)." % rename_err}
	var meta := _read_pack_meta(dest, base_name)
	var pack_entry := {
		"id": slug,
		"name": str(meta.get("name", base_name)),
		"author": str(meta.get("author", "")),
		"version": str(meta.get("version", "")),
		"enabled": true,
		"files": extracted,
	}
	var updated: Array[Dictionary] = [pack_entry]
	for existing in packs:
		if str(existing.get("id", "")) != slug:
			updated.append(existing)
	var save_err := save_manifest(updated, root)
	if save_err != OK:
		return {"ok": false, "error": "No se pudo guardar packs.json (código %d)." % save_err}
	_set_progress(progress, "done", total, total)
	return {"ok": true, "pack": pack_entry}


static func set_enabled(id: String, enabled: bool) -> bool:
	var packs := list_packs()
	var changed := false
	for pack in packs:
		if str(pack.get("id", "")) == id:
			pack["enabled"] = enabled
			changed = true
			break
	if changed:
		save_manifest(packs)
	return changed


static func move_pack(id: String, delta: int) -> bool:
	var packs := list_packs()
	var idx := -1
	for i in packs.size():
		if str(packs[i].get("id", "")) == id:
			idx = i
			break
	if idx < 0:
		return false
	var target := clampi(idx + delta, 0, packs.size() - 1)
	if target == idx:
		return false
	var item := packs[idx]
	packs.remove_at(idx)
	packs.insert(target, item)
	save_manifest(packs)
	return true


static func remove_pack(id: String) -> bool:
	if not _is_safe_id(id):
		return false
	var packs := list_packs()
	var kept: Array[Dictionary] = []
	var found := false
	for pack in packs:
		if str(pack.get("id", "")) == id:
			found = true
		else:
			kept.append(pack)
	var folder := packs_dir().path_join(id)
	if DirAccess.dir_exists_absolute(folder):
		_remove_dir_recursive(folder)
		found = true
	if found:
		save_manifest(kept)
	return found


static func _normalize_entry(item: Dictionary, folder: String) -> Dictionary:
	var id := str(item.get("id", ""))
	var meta := _read_pack_meta(folder, str(item.get("name", id)))
	return {
		"id": id,
		"name": str(item.get("name", meta.get("name", id))),
		"author": str(item.get("author", meta.get("author", ""))),
		"version": str(item.get("version", meta.get("version", ""))),
		"enabled": bool(item.get("enabled", true)),
		"files": int(item.get("files", _count_files(folder))),
	}


static func _read_pack_meta(folder: String, fallback_name: String) -> Dictionary:
	var path := folder.path_join(PACK_META_NAME)
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			var out: Dictionary = (parsed as Dictionary).duplicate()
			if str(out.get("name", "")).strip_edges() == "":
				out["name"] = fallback_name
			return out
	return {"name": fallback_name, "author": "", "version": ""}


static func _sanitize_rel_path(raw: String) -> String:
	var cleaned := raw.replace("\\", "/")
	if cleaned.begins_with("/") or cleaned.contains(":"):
		return ""
	var parts := cleaned.split("/", false)
	if parts.is_empty():
		return ""
	for part in parts:
		if part == "." or part == "..":
			return ""
	return "/".join(parts)


static func _common_wrapper_prefix(entries: Array[Dictionary]) -> String:
	const KNOWN_ROOTS := ["common", "yugi", "kaiba", "joey", "pack.json"]
	var first_seg := ""
	for e in entries:
		var rel: String = e["rel"]
		var slash := rel.find("/")
		if slash <= 0:
			return ""
		var seg := rel.substr(0, slash)
		if seg.to_lower() in KNOWN_ROOTS:
			return ""
		if first_seg == "":
			first_seg = seg
		elif seg != first_seg:
			return ""
	return (first_seg + "/") if first_seg != "" else ""


static func _is_safe_id(id: String) -> bool:
	if id == "" or id.contains("/") or id.contains("\\") or id.contains("..") or id.contains(":"):
		return false
	return true


static func _slugify(name: String) -> String:
	var s := ""
	for i in name.length():
		var c := name.substr(i, 1).to_lower()
		var code := c.unicode_at(0)
		var is_alnum := (code >= 48 and code <= 57) or (code >= 97 and code <= 122)
		if is_alnum or c in ["-", "_"]:
			s += c
		elif c == " " or c == ".":
			s += "_"
	s = s.strip_edges()
	while s.contains("__"):
		s = s.replace("__", "_")
	s = s.trim_prefix("_").trim_suffix("_")
	return s if s != "" else "pack"


static func _count_files(folder: String) -> int:
	var total := 0
	var dir := DirAccess.open(folder)
	if dir == null:
		return 0
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := folder.path_join(name)
		if dir.current_is_dir():
			if not name.begins_with("."):
				total += _count_files(full)
		elif name.to_lower() != PACK_META_NAME:
			total += 1
		name = dir.get_next()
	dir.list_dir_end()
	return total


static func _remove_dir_recursive(folder: String) -> void:
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := folder.path_join(name)
		if dir.current_is_dir():
			if not name.begins_with("."):
				_remove_dir_recursive(full)
		else:
			DirAccess.remove_absolute(full)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(folder)
