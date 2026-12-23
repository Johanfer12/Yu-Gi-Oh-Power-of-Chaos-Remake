extends AcceptDialog
## Ventana de packs de recursos personalizados (cartas HD, fundas, tapetes, voces).
## Permite importar archivos .zip en PC y Android, activar/desactivar, ordenar prioridad y borrar.

signal changed

const DialogTheme = preload("res://scenes/launcher/dialog_theme.gd")
const LauncherStyle = preload("res://scenes/launcher/launcher_style.gd")
const AssetPacks = preload("res://core/asset_packs.gd")
const GUIDE_URL := "https://github.com/Johanfer12/Yu-Gi-Oh-Power-of-Chaos-Remake/blob/main/docs/CUSTOM_PACKS.md"
const SVG_INFO := "<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20' viewBox='0 0 24 24' fill='none' stroke='#ffecae' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'><circle cx='12' cy='12' r='10'/><line x1='12' y1='16' x2='12' y2='12'/><line x1='12' y1='8' x2='12.01' y2='8'/></svg>"

var _body := VBoxContainer.new()
var _header := HBoxContainer.new()
var _info := Label.new()
var _info_button := Button.new()
var _status := Label.new()
var _list := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _add_button: Button
var _folder_button: Button
var _picker := FileDialog.new()


func _ready() -> void:
	min_size = Vector2i(560, 0)
	max_size = Vector2i(620, 480)
	_body.add_theme_constant_override("separation", 8)
	_body.add_child(LauncherStyle.make_rule(12.0))
	_header.add_theme_constant_override("separation", 8)
	_header.alignment = BoxContainer.ALIGNMENT_BEGIN
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(_info)
	var svg_img := Image.new()
	if svg_img.load_svg_from_string(SVG_INFO, 2.0) == OK:
		svg_img.resize(20, 20, Image.INTERPOLATE_LANCZOS)
		svg_img.generate_mipmaps()
		_info_button.icon = ImageTexture.create_from_image(svg_img)
		_info_button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:
		_info_button.text = "i"
	_info_button.custom_minimum_size = Vector2(32, 32)
	_info_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_info_button.pressed.connect(func() -> void: OS.shell_open(GUIDE_URL))
	_header.add_child(_info_button)
	_body.add_child(_header)
	_scroll.custom_minimum_size = Vector2(0, 140)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	_scroll.add_child(_list)
	_body.add_child(_scroll)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	_body.add_child(_status)
	add_child(_body)

	_add_button = add_button("", false, "add_zip")
	if not OS.has_feature("android"):
		_folder_button = add_button("", false, "open_folder")
	custom_action.connect(_on_action)
	about_to_popup.connect(_refresh)

	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.use_native_dialog = true
	_picker.filters = PackedStringArray(["*.zip ; Asset Pack (.zip)"])
	_picker.file_selected.connect(_on_zip_selected)
	add_child(_picker)
	DialogTheme.apply(self)


func _refresh() -> void:
	var spanish := Assets.lang == "s"
	title = "PACKS DE RECURSOS" if spanish else "ASSET PACKS"
	get_ok_button().text = "Cerrar" if spanish else "Close"
	_add_button.text = "Añadir .zip…" if spanish else "Add .zip…"
	if _folder_button != null:
		_folder_button.text = "Abrir carpeta" if spanish else "Open folder"
	_info.text = ("Importa packs en .zip (cartas HD, fundas, tapetes o voces). Se aplican por encima de data/ sin modificar tus archivos originales; el primero de la lista tiene mayor prioridad."
		if spanish else
		"Import .zip packs (HD cards, sleeves, mats, or voices). They override data/ cleanly without modifying your original imported files; top pack has highest priority.")
	_info_button.tooltip_text = "Cómo crear un pack de recursos (abrir guía)" if spanish else "How to create an asset pack (open guide)"

	for child in _list.get_children():
		child.queue_free()

	var packs := AssetPacks.list_packs()
	if packs.is_empty():
		var empty := Label.new()
		empty.text = "No hay packs instalados." if spanish else "No packs installed."
		empty.modulate = Color(1, 1, 1, 0.65)
		_list.add_child(empty)
		return

	for i in packs.size():
		var pack := packs[i]
		var id := str(pack["id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var toggle := CheckBox.new()
		toggle.button_pressed = bool(pack.get("enabled", true))
		toggle.toggled.connect(func(on: bool) -> void:
			AssetPacks.set_enabled(id, on)
			_apply_changes())
		row.add_child(toggle)

		var label := Label.new()
		var meta_parts: Array[String] = []
		if str(pack.get("version", "")) != "":
			meta_parts.append("v" + str(pack["version"]))
		if str(pack.get("author", "")) != "":
			meta_parts.append(str(pack["author"]))
		var count := int(pack.get("files", 0))
		meta_parts.append("%d %s" % [count, ("archivos" if spanish else "files")])
		label.text = "%s  (%s)" % [str(pack.get("name", id)), " · ".join(meta_parts)]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(label)

		var up := Button.new()
		up.text = "↑"
		up.disabled = i == 0
		up.pressed.connect(func() -> void:
			AssetPacks.move_pack(id, -1)
			_apply_changes())
		row.add_child(up)

		var down := Button.new()
		down.text = "↓"
		down.disabled = i == packs.size() - 1
		down.pressed.connect(func() -> void:
			AssetPacks.move_pack(id, 1)
			_apply_changes())
		row.add_child(down)

		var del := Button.new()
		del.text = "✕"
		del.tooltip_text = "Eliminar pack" if spanish else "Remove pack"
		del.pressed.connect(func() -> void:
			AssetPacks.remove_pack(id)
			_status.visible = false
			_apply_changes())
		row.add_child(del)

		_list.add_child(row)
	size = Vector2i(560, 380)


func _on_action(action: StringName) -> void:
	if action == &"add_zip":
		var spanish := Assets.lang == "s"
		_picker.title = "Elegir pack (.zip)" if spanish else "Choose asset pack (.zip)"
		if OS.has_feature("android"):
			# Algunos proveedores de documentos en Android informan .zip con otros tipos MIME.
			_picker.clear_filters()
			_picker.popup_file_dialog.call_deferred()
		else:
			_picker.popup_centered_ratio.call_deferred(0.75)
	elif action == &"open_folder":
		DirAccess.make_dir_recursive_absolute(Paths.packs_dir())
		OS.shell_open(Paths.packs_dir())


func _on_zip_selected(path: String) -> void:
	var spanish := Assets.lang == "s"
	var res := AssetPacks.import_zip(path)
	if bool(res.get("ok", false)):
		var pack: Dictionary = res["pack"]
		_status.text = ("Pack importado: %s (%d archivos)." if spanish else "Imported pack: %s (%d files).") % [str(pack["name"]), int(pack["files"])]
		_status.modulate = Color(0.7, 1.0, 0.75)
		_status.visible = true
		_apply_changes()
	else:
		_status.text = str(res.get("error", "Error"))
		_status.modulate = Color(1.0, 0.65, 0.65)
		_status.visible = true


func _apply_changes() -> void:
	Assets.reindex()
	_refresh()
	changed.emit()
