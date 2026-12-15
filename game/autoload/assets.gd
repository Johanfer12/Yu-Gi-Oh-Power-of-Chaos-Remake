extends Node
## Acceso a data/ (fuera de res://, porque los assets de Konami no van en el proyecto).
## - Busqueda sin distinguir mayusculas: los scripts dicen "TITLE1.bmp" y el archivo es
##   "title1.png"; en Android el sistema de archivos si distingue.
## - ".bmp"/".yga" se resuelven al ".png" convertido.
## - "?" es la letra de idioma; si el recurso no existe en ese idioma se usa el ingles.

const LANG_FALLBACK := "e"
const LANGUAGES := {"s": "Español", "e": "English", "g": "Deutsch", "f": "Français", "i": "Italiano", "j": "日本語"}
const TEXT_LANGUAGES := {"s": "spa", "e": "eng", "g": "ger", "f": "fra", "i": "ita", "j": "jpn"}
# Rotulos propios del selector; traducciones del port, no recursos del original.
const PORT_LABELS := {
	"s": ["ELIGE JUEGO", "CONFIGURACIÓN", "Música", "Silenciar", "Idioma"],
	"e": ["CHOOSE GAME", "SETTINGS", "Music", "Mute", "Language"],
	"g": ["SPIEL WÄHLEN", "EINSTELLUNGEN", "Musik", "Stumm", "Sprache"],
	"f": ["CHOISIR UN JEU", "PARAMÈTRES", "Musique", "Muet", "Langue"],
	"i": ["SCEGLI GIOCO", "IMPOSTAZIONI", "Musica", "Silenzia", "Lingua"],
	"j": ["ゲームを選択", "設定", "音楽", "ミュート", "言語"],
}

func port_label(index: int) -> String:
	return str(PORT_LABELS.get(lang, PORT_LABELS[LANG_FALLBACK])[index])


const MAX_HD_TEXTURES := 120
const AssetPacks = preload("res://core/asset_packs.gd")

var lang := "s"
var _index := {}        # ruta relativa en minusculas -> ruta absoluta
var _pack_paths := {}   # ruta absoluta -> true si proviene de un pack personalizado
var _textures := {}     # ruta absoluta -> Texture2D
var _hd_lru: Array[String] = [] # cola LRU para texturas HD de packs (>256 px) para acotar RAM en Android
var _layouts := {}      # ruta absoluta -> Layout
var _missing := {}      # Un aviso por recurso ausente, aunque se solicite cada fotograma.
var _voice_packs := {}
## Mods aplicados al indice (ver ModRegistry) y lo que han reemplazado o rechazado.
var active_mods: Array = []
var mod_skipped: Array = []
var mod_overrides: Array = []   # {path, by, replaced: "base" | id de otro mod}
var mod_rejected: Array = []    # {path, by, reason}


func _ready() -> void:
	reindex()


func reindex() -> void:
	_index.clear()
	_pack_paths.clear()
	_textures.clear()
	_hd_lru.clear()
	_layouts.clear()
	_missing.clear()
	var index_file := Paths.cmdline_value("asset-index")
	if index_file != "" and FileAccess.file_exists(index_file):
		var cached: Variant = JSON.parse_string(FileAccess.get_file_as_string(index_file))
		if cached is Dictionary:
			var root_a := str(cached.get("root", "")).replace("\\", "/").rstrip("/")
			var root_b := Paths.data_dir.replace("\\", "/").rstrip("/")
			if root_a == root_b and cached.get("files") is Dictionary:
				_index = cached["files"].duplicate()
	if _index.is_empty() and DirAccess.dir_exists_absolute(Paths.data_dir):
		_scan(Paths.data_dir, "")
	# Capa de overrides de packs personalizados (cartas HD, fundas, tapetes, voces).
	# Se escanean despues de data/ en orden de prioridad sin modificar los archivos importados.
	if Paths.cmdline_value("no-packs") == "":
		for pack_dir in AssetPacks.enabled_pack_dirs():
			_scan(pack_dir, "", true)
	_apply_mods()
	_voice_packs.clear()
	var voices: Variant = read_json("voice_manifest.json")
	if voices is Dictionary:
		_voice_packs = voices.get("games", {})


func voice_language(game: String) -> String:
	var pack: Dictionary = _voice_packs.get(game, {})
	var available: Array = pack.get("languages", [])
	if available.has(lang):
		return lang
	return str(pack.get("default", ""))


## Preferencia del port; los originales se instalaban con un idioma fijo.
func set_language(value: String) -> bool:
	if not LANGUAGES.has(value):
		return false
	lang = value
	return true


func system_language(locale: String = OS.get_locale_language()) -> String:
	return {"es": "s", "en": "e", "de": "g", "fr": "f", "it": "i", "ja": "j"}.get(locale.replace("-", "_").get_slice("_", 0).to_lower(), "e")


func preferred_language() -> String:
	var config := ConfigFile.new()
	config.load(Paths.settings_path())
	var value := str(config.get_value("preferences", "language", SaveData.data.get("settings", {}).get("language", system_language())))
	return value if LANGUAGES.has(value) else system_language()


func remember_language(value: String) -> void:
	if not set_language(value):
		return
	var config := ConfigFile.new()
	config.load(Paths.settings_path())
	config.set_value("preferences", "language", value)
	config.save(Paths.settings_path())
	if Paths.has_data():
		SaveData.data.get_or_add("settings", {})["language"] = value
		SaveData.save()


func text_language() -> String:
	return TEXT_LANGUAGES.get(lang, "spa")


func dialog_texts() -> Variant:
	var texts: Variant = read_json("common/db/dlg_%s.json" % text_language())
	return texts if texts != null else read_json("common/db/dlg_eng.json")


## Ruta absoluta de un recurso, o "" si no existe.
func resolve(rel_path: String) -> String:
	var rel := rel_path.replace("\\", "/").to_lower()
	var parts := rel.split("/")
	if parts.size() == 4 and parts[1] == "voice" and parts[2] in ["stream", "internal"]:
		var pack: Dictionary = _voice_packs.get(parts[0], {})
		var choices: Array = [lang, pack.get("default", ""), "e"]
		choices.append_array(pack.get("languages", []))
		for language in choices:
			var localized := "%s/voice/%s/%s/%s" % [parts[0], language, parts[2], parts[3]]
			var voice := _lookup(localized)
			if voice != "":
				return voice
	for ext in [".bmp", ".yga"]:
		if rel.ends_with(ext):
			rel = rel.trim_suffix(ext) + ".png"
	if rel.contains("?"):
		var found: String = _lookup(rel.replace("?", lang))
		if found == "":
			found = _lookup(rel.replace("?", LANG_FALLBACK))
		return found
	return _lookup(rel)


func _lookup(rel: String) -> String:
	var path: String = _index.get(rel, "")
	# La copia optimizada conserva los nombres WAV en scripts y tablas nativas.
	if path == "" and rel.ends_with(".wav"):
		path = _index.get(rel.trim_suffix(".wav") + ".ogg", "")
	if path == "" and rel.ends_with(".png"):
		var stem := rel.trim_suffix(".png")
		path = _index.get(stem + ".webp", "")
		if path == "":
			path = _index.get(stem + ".jpg", "")
		if path == "":
			path = _index.get(stem + ".jpeg", "")
	return path


func exists(rel_path: String) -> bool:
	return resolve(rel_path) != ""


func texture(rel_path: String) -> Texture2D:
	var path := resolve(rel_path)
	if path == "":
		if not _missing.has(rel_path):
			_missing[rel_path] = true
			push_warning("Recurso no encontrado: %s" % rel_path)
		return null
	if not _textures.has(path):
		var image := Image.load_from_file(path)
		if image == null:
			push_error("No se pudo cargar %s" % path)
			return null
		# Detecta en C++ si el recurso usa color clave binario (alfa 0/255) para aplicar
		# reconstrucción vectorial de bordes solo donde corresponde (nunca en alfa suave 8-bit).
		var is_keyed := image.detect_alpha() == Image.ALPHA_BIT
		# Equivale a la opcion de importacion fix_alpha_border: evita que el color clave que
		# queda bajo los pixeles transparentes "sangre" al escalar con filtrado.
		image.fix_alpha_edges()
		var is_hd := _pack_paths.has(path) and (image.get_width() > 256 or image.get_height() > 256)
		if is_hd and not image.has_mipmaps():
			image.generate_mipmaps()
		var tex := ImageTexture.create_from_image(image)
		if is_keyed:
			tex.set_meta("keyed_alpha", true)
		_textures[path] = tex
		if is_hd:
			_hd_lru.append(path)
			while _hd_lru.size() > MAX_HD_TEXTURES:
				var oldest: String = _hd_lru.pop_front()
				_textures.erase(oldest)
	elif _hd_lru.has(path):
		_hd_lru.erase(path)
		_hd_lru.append(path)
	return _textures[path]


func layout(rel_txt_path: String) -> Layout:
	var rel := rel_txt_path.trim_suffix(".txt") + ".layout.json"
	var path := resolve(rel)
	if path == "":
		push_error("Script de maquetacion no encontrado: %s" % rel_txt_path)
		return Layout.new()
	if not _layouts.has(path):
		_layouts[path] = Layout.from_json(FileAccess.get_file_as_string(path), rel_txt_path)
	return _layouts[path]


func read_json(rel_path: String) -> Variant:
	var path := resolve(rel_path)
	if path == "":
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Superpone los mods activos al indice base: el ultimo de la lista gana.
func _apply_mods() -> void:
	active_mods.clear()
	mod_skipped.clear()
	mod_overrides.clear()
	mod_rejected.clear()
	ModCards.active_storage = "" if Paths.storage_error else Paths.storage_dir
	if Paths.storage_error:
		return
	var owner := {}   # ruta relativa en minusculas -> id del mod que la aporto
	for mod: Dictionary in ModRegistry.active(Paths.storage_dir, mod_skipped):
		active_mods.append(mod)
		_scan_mod(mod, mod["dir"].path_join("assets"), "", owner)


func _scan_mod(mod: Dictionary, abs_dir: String, rel_dir: String, owner: Dictionary) -> void:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var abs_path := abs_dir.path_join(name)
		var rel := name if rel_dir == "" else rel_dir + "/" + name
		if dir.current_is_dir():
			_scan_mod(mod, abs_path, rel, owner)
		else:
			var key := rel.to_lower()
			if ModRegistry.is_protected(key):
				mod_rejected.append({"path": rel, "by": mod["id"], "reason": "tabla protegida"})
			elif ModRegistry.wrong_game(key, mod["manifest"]):
				mod_rejected.append({"path": rel, "by": mod["id"], "reason": "juego no declarado"})
			else:
				if _index.has(key):
					mod_overrides.append({"path": rel, "by": mod["id"], "replaced": owner.get(key, "base")})
				_index[key] = abs_path
				owner[key] = mod["id"]
		name = dir.get_next()


func _scan(abs_dir: String, rel_dir: String, from_pack := false) -> void:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var abs_path := abs_dir.path_join(name)
		var rel := name if rel_dir == "" else rel_dir + "/" + name
		if dir.current_is_dir():
			if not name.begins_with("."):
				_scan(abs_path, rel, from_pack)
		else:
			var key := rel.to_lower()
			if from_pack and key == AssetPacks.PACK_META_NAME:
				name = dir.get_next()
				continue
			_index[key] = abs_path
			if from_pack:
				_pack_paths[abs_path] = true
				# Permite que un pack en .webp/.jpg sobreescriba un .png de data/, y .ogg a .wav.
				for ext in [".webp", ".jpg", ".jpeg"]:
					if key.ends_with(ext):
						_index[key.trim_suffix(ext) + ".png"] = abs_path
						break
				if key.ends_with(".ogg"):
					_index[key.trim_suffix(".ogg") + ".wav"] = abs_path
		name = dir.get_next()
