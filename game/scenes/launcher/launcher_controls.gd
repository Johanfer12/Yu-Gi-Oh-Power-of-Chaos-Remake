extends Node2D
## Botones propios del selector: ajustes y sonido abajo a la izquierda, salir a la derecha.
## Medallones dorados. La
## configuracion: musica, aspecto, FPS y velocidad de simulacion.
## Audio en SaveData; aspecto, FPS y simulacion en LauncherSettings (content.cfg).

signal changed
signal exit_requested
signal update_requested
var update_available := false

const RADIUS := 24.0
const MARGIN := 18.0
const ICON_SIZE := 22.0
const GOLD := Color(1.0, 0.82, 0.3)
const GOLD_LIGHT := Color(1.0, 0.95, 0.7)
const GOLD_DARK := Color(0.42, 0.27, 0.06)
const BRONZE := Color(0.62, 0.43, 0.12)
const STONE := Color(0.07, 0.05, 0.04)
const OUTLINE := Color(0.35, 0.08, 0.02)
const PANEL_SIZE := Vector2(540, 508)
const ROW_TOP := 92.0             # primera fila bajo la cabecera del panel
const ROW_PITCH := 50.0
const CONTROL_X := 220.0          # columna de valores, alineada en todas las filas
const KEY_STEP := 0.05
const OPTION_KEYS := ["aspect", "fps", "speed", "fast_play", "translations"]
const Tips = preload("res://scenes/launcher/tooltip_texts.gd")
const TOOLTIP_DELAY := 0.45

# Iconos de linea estilo Feather (viewBox 24), trazo blanco para tintarlos al dibujar.
const SVG_HEAD := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#ffffff' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'>"
const SVG_SOUND := SVG_HEAD + "<polygon points='11 5 6 9 2 9 2 15 6 15 11 19 11 5'/><path d='M19.07 4.93a10 10 0 0 1 0 14.14M15.54 8.46a5 5 0 0 1 0 7.07'/></svg>"
const SVG_MUTED := SVG_HEAD + "<polygon points='11 5 6 9 2 9 2 15 6 15 11 19 11 5'/><line x1='23' y1='9' x2='17' y2='15'/><line x1='17' y1='9' x2='23' y2='15'/></svg>"
const SVG_GEAR := SVG_HEAD + "<circle cx='12' cy='12' r='3'/><path d='M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z'/></svg>"
const SVG_CLOSE := SVG_HEAD + "<line x1='18' y1='6' x2='6' y2='18'/><line x1='6' y1='6' x2='18' y2='18'/></svg>"
const SVG_EXIT := SVG_HEAD + "<path d='M18.36 6.64a9 9 0 1 1-12.73 0'/><line x1='12' y1='2' x2='12' y2='12'/></svg>"
const SVG_UPDATE := SVG_HEAD + "<path d='M20 7a9 9 0 1 0 1 9'/><polyline points='20 2 20 8 14 8'/></svg>"
const SVG_CLOUD := SVG_HEAD + "<path d='M18 10h-1.26A8 8 0 1 0 9 20h9a5 5 0 0 0 0-10z'/></svg>"

const DEFAULT_VOLUME := 0.5
var volume := DEFAULT_VOLUME
var muted := false
var pointer_mode := "menu"
var panel_open := false

var _icons := {}             # nombre -> {tex, offset} (offset = centrado optico medido)
var _hover := ""             # "sound", "settings", "close", "slider", "mute"
var _dragging := false
var _focused_row := 0
var _time := 0.0
var _tip_key := ""
var _tip_point := Vector2.ZERO
var _tip_at := 0.0
var _tip_text := ""
var _tip_paragraph := TextParagraph.new()
var _font := ThemeDB.fallback_font
var _bold_font: Font
var _title_font: Font
var _panel_title := Label.new()
var _keyboard_focus := false
var _reset_dialog := ConfirmationDialog.new()
var _reset_result := AcceptDialog.new()
var _export_picker := FileDialog.new()
var _cloud_dialog: AcceptDialog = preload("res://scenes/launcher/cloud_dialog.gd").new()
const DialogTheme = preload("res://scenes/launcher/dialog_theme.gd")
const LauncherStyle = preload("res://scenes/launcher/launcher_style.gd")
var _save_choice := "reset"  # fila Partida: "reset" o "pack" (Importar .pck, solo Android)


func _ready() -> void:
	_title_font = LauncherStyle.title_font()
	_bold_font = LauncherStyle.bold_ui_font()
	_panel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_title.add_theme_font_override("font", _title_font)
	_panel_title.add_theme_font_size_override("font_size", LauncherStyle.MODAL_TITLE_SIZE)
	_panel_title.add_theme_color_override("font_color", Color.WHITE)
	_panel_title.add_theme_constant_override("outline_size", 0)
	_panel_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	_panel_title.add_theme_constant_override("shadow_offset_x", 0)
	_panel_title.add_theme_constant_override("shadow_offset_y", 2)
	_panel_title.add_theme_constant_override("shadow_outline_size", 2)
	_panel_title.material = LauncherStyle.gold_text_material(_title_font, LauncherStyle.MODAL_TITLE_SIZE)
	_panel_title.visible = false
	add_child(_panel_title)
	z_index = 10
	add_child(_reset_dialog)
	add_child(_reset_result)
	_reset_dialog.confirmed.connect(_confirm_reset)
	_export_picker.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_picker.access = FileDialog.ACCESS_FILESYSTEM
	_export_picker.use_native_dialog = true
	_export_picker.current_file = SaveData.FILE_NAME
	_export_picker.file_selected.connect(_on_export_selected)
	add_child(_export_picker)
	add_child(_cloud_dialog)
	DialogTheme.apply(_reset_dialog, true)
	DialogTheme.apply(_reset_result)
	DialogTheme.apply(_cloud_dialog)
	CloudSync.changed.connect(_cloud_changed)
	get_window().mouse_exited.connect(_clear_tooltip)
	get_viewport().size_changed.connect(_clear_tooltip)
	# Los iconos se rasterizan grandes y se dibujan reducidos: con mipmaps no se ven dentados.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var saved: Dictionary = SaveData.data.get("launcher", {})
	var config := ConfigFile.new()
	config.load(Paths.settings_path())
	volume = clampf(float(config.get_value("launcher", "music_volume", saved.get("music_volume", DEFAULT_VOLUME))), 0.0, 1.0)
	muted = bool(config.get_value("launcher", "music_muted", saved.get("music_muted", false)))
	pointer_mode = str(saved.get("pointer_mode", "menu"))
	for pair in [["sound", SVG_SOUND], ["muted", SVG_MUTED], ["gear", SVG_GEAR],
			["close", SVG_CLOSE], ["exit", SVG_EXIT], ["update", SVG_UPDATE], ["cloud", SVG_CLOUD]]:
		_icons[pair[0]] = _rasterize(pair[1])
	_icons["reimport"] = _rasterize(SVG_UPDATE.replace("stroke-width='2'", "stroke-width='3.4'"))


## Volumen efectivo de la musica (0..1).
func level() -> float:
	return 0.0 if muted else volume


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


# --- geometria -----------------------------------------------------------------------------

## Pantalla visible: el selector se estira al ancho del monitor (aspecto EXPAND), asi que los
## botones van a las esquinas reales y el panel al centro real.
func _screen() -> Vector2:
	return get_viewport_rect().size


func _sound_center() -> Vector2:
	return _settings_center() + Vector2(RADIUS * 2.0 + 14.0, 0)


func _exit_center() -> Vector2:
	return Vector2(_screen().x - MARGIN - RADIUS, _screen().y - MARGIN - RADIUS)


## Google Drive: medallon propio junto al de salir (antes en el panel de ajustes).
func _cloud_center() -> Vector2:
	return _exit_center() - Vector2(RADIUS * 2.0 + 14.0, 0)


func _update_center() -> Vector2:
	return _cloud_center() - Vector2(RADIUS * 2.0 + 14.0, 0)


func _settings_center() -> Vector2:
	return Vector2(MARGIN + RADIUS, _screen().y - MARGIN - RADIUS)


func _panel_rect() -> Rect2:
	var panel_size := Vector2(540, 566) if _mobile_controls() else PANEL_SIZE
	return Rect2((_screen() - panel_size) / 2.0, panel_size)


func _mobile_controls() -> bool:
	return OS.has_feature("mobile") or Paths.cmdline_value("mobile-controls") == "true"


func _mode_rect(mode: String) -> Rect2:
	var box := _control_rect(6)
	var width := (box.size.x - 8.0) / 2.0
	return Rect2(box.position + Vector2(width + 8.0 if mode == "menu" else 0.0, 0), Vector2(width, box.size.y))


func _export_row() -> int:
	return 7 if _mobile_controls() else 6


func _export_rect() -> Rect2:
	return _control_rect(_export_row())


func _reset_row() -> int:
	return 8 if _mobile_controls() else 7


## Android con recursos importados: Importar .pck sustituye el paquete (p. ej. para añadir Kaiba).
func _pack_available() -> bool:
	return Paths.android_platform() and FileAccess.file_exists(Paths.user_content_pack_path())


## Fila Partida: reiniciar; en Android con recursos, a la derecha Importar .pck.
func _save_rect(choice: String) -> Rect2:
	var box := _control_rect(_reset_row())
	if not _pack_available():
		return box if choice == "reset" else Rect2()
	var width := (box.size.x - 8.0) / 2.0
	return Rect2(box.position + Vector2(width + 8.0 if choice == "pack" else 0.0, 0), Vector2(width, box.size.y))


func _close_center() -> Vector2:
	var r := _panel_rect()
	return Vector2(r.end.x - 34, r.position.y + 36)


## Fila completa del panel: 0 = musica, 1..5 = selectores.
func _row_rect(row: int) -> Rect2:
	var r := _panel_rect()
	return Rect2(r.position.x + 18, r.position.y + ROW_TOP + row * ROW_PITCH, r.size.x - 36, ROW_PITCH - 6)


## Caja de valor de una fila, con la misma columna y anchura para musica y selectores.
func _control_rect(row: int) -> Rect2:
	var line := _row_rect(row)
	var x := _panel_rect().position.x + CONTROL_X
	return Rect2(x, line.get_center().y - 17, line.end.x - 14 - x, 34)


func _slider_rect() -> Rect2:
	var box := _control_rect(0)
	return Rect2(box.position.x + 14, box.get_center().y - 4, box.size.x - 86, 8)


func _option_rect(row: int) -> Rect2:
	return _control_rect(row + 1)


func _hit(pos: Vector2) -> String:
	if panel_open:
		if _export_rect().has_point(pos):
			return "export"
		for choice in ["reset", "pack"]:
			if _save_rect(choice).has_point(pos):
				return choice
		if _mobile_controls():
			for mode in ["hold", "menu"]:
				if _mode_rect(mode).has_point(pos):
					return mode
		if pos.distance_to(_close_center()) <= 16:
			return "close"
		if _slider_rect().grow_individual(8, 12, 8, 12).has_point(pos):
			return "slider"
		for row in 5:
			if _option_rect(row).has_point(pos):
				return OPTION_KEYS[row]
		return "panel" if _panel_rect().has_point(pos) else "outside"
	if pos.distance_to(_sound_center()) <= RADIUS:
		return "sound"
	if pos.distance_to(_settings_center()) <= RADIUS:
		return "settings"
	if pos.distance_to(_exit_center()) <= RADIUS:
		return "exit"
	if pos.distance_to(_cloud_center()) <= RADIUS:
		return "cloud"
	if update_available and pos.distance_to(_update_center()) <= RADIUS:
		return "update"
	return ""


# --- entrada -------------------------------------------------------------------------------

## _input: va antes que el _unhandled_input del selector, que asi no mueve la seleccion
## ni abre un juego mientras se usan estos botones o el panel.
func _input(event: InputEvent) -> void:
	if _dialog_visible():
		_clear_tooltip()
		return
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		_clear_tooltip()
	var local_pos := Vector2.ZERO
	if event is InputEventMouse:
		local_pos = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventMouseMotion:
		_keyboard_focus = false
		_hover = _hit(local_pos)
		if event.device != InputEvent.DEVICE_ID_EMULATION and not _dragging and event.button_mask == 0:
			_track_tooltip(local_pos)
		else:
			_clear_tooltip()
		if _dragging:
			_set_volume_from(local_pos.x)
		if panel_open or _hover != "":
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if _dragging:
				_dragging = false
				_save()
			if panel_open:
				get_viewport().set_input_as_handled()
			return
		match _hit(local_pos):
			"sound":
				_toggle_mute()
			"settings":
				_open_panel(true)
			"exit":
				exit_requested.emit()
			"update":
				update_requested.emit()
			"export":
				_focused_row = _export_row()
				_request_export()
			"reset":
				_focused_row = _reset_row()
				_save_choice = "reset"
				_request_reset()
			"cloud":
				open_cloud_dialog()
			"pack":
				_focused_row = _reset_row()
				_save_choice = "pack"
				_import_pack()
			"hold", "menu":
				pointer_mode = _hit(local_pos)
				_focused_row = 6
				_save_pointer_mode()
			"close", "outside":
				_open_panel(false)
			"slider":
				_focused_row = 0
				_dragging = true
				_set_volume_from(local_pos.x)
			"aspect", "fps", "speed", "fast_play", "translations":
				_focused_row = OPTION_KEYS.find(_hit(local_pos)) + 1
				_cycle_option(_focused_row - 1, 1)
			"panel":
				pass
			_:
				return
		get_viewport().set_input_as_handled()
		return
	if not panel_open:
		return
	# Arriba/abajo eligen fila; izquierda/derecha cambian su valor.
	if event.is_action_pressed("ui_cancel"):
		_open_panel(false)
	elif event.is_action_pressed("ui_up"):
		_keyboard_focus = true
		_focused_row = wrapi(_focused_row - 1, 0, _reset_row() + 1)
	elif event.is_action_pressed("ui_down"):
		_keyboard_focus = true
		_focused_row = wrapi(_focused_row + 1, 0, _reset_row() + 1)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var step := -1 if event.is_action_pressed("ui_left") else 1
		if _focused_row == 0:
			_set_volume(volume + KEY_STEP * step)
			_save()
		elif _focused_row < _export_row():
			_cycle_option(_focused_row - 1, step)
		elif _focused_row == _reset_row() and _pack_available():
			_save_choice = "pack" if _save_choice == "reset" else "reset"
	elif event.is_action_pressed("ui_accept"):
		if _focused_row == _export_row():
			_request_export()
		elif _focused_row == _reset_row():
			if _save_choice == "pack" and _pack_available():
				_import_pack()
			else:
				_request_reset()
		elif _focused_row >= 1:
			_cycle_option(_focused_row - 1, 1)
	get_viewport().set_input_as_handled()


func _import_pack() -> void:
	var setup: Control = load("res://scenes/launcher/android_content_setup.gd").new()
	setup.replace = true
	Game.goto(setup)


func _request_export() -> void:
	var spanish := Assets.lang == "s"
	_export_picker.title = "Exportar partida (system.json)" if spanish else "Export save data (system.json)"
	_export_picker.current_file = SaveData.FILE_NAME
	if OS.has_feature("android"):
		_export_picker.filters = PackedStringArray(["*.json;Save data (.json);application/json"])
		_export_picker.popup_file_dialog.call_deferred()
	else:
		_export_picker.filters = PackedStringArray(["*.json ; Save data (.json)"])
		_export_picker.popup_centered_ratio.call_deferred(0.75)


func _on_export_selected(dest: String) -> void:
	var spanish := Assets.lang == "s"
	var res := SaveData.export_save_json(dest)
	if bool(res.get("ok", false)):
		_reset_result.title = "Partida exportada" if spanish else "Save exported"
		_reset_result.dialog_text = ("Copia de seguridad guardada correctamente."
			if spanish else "Save backup exported successfully.")
		if not dest.begins_with("content://"):
			_reset_result.dialog_text += "\n" + dest
	else:
		_reset_result.title = "Error al exportar" if spanish else "Export failed"
		_reset_result.dialog_text = str(res.get("error", "Error"))
	_reset_result.popup_centered.call_deferred()


func _request_reset() -> void:
	var spanish := Assets.lang == "s"
	_reset_dialog.title = "Reiniciar juego" if spanish else "Reset game"
	_reset_dialog.dialog_text = ("¿Volver al estado inicial?\nSe reiniciarán cartas, barajas, resultados, progreso, repeticiones y ajustes.\nLas tres barajas iniciales quedarán listas. Tus recursos importados se conservan.\nSe guardará una copia de seguridad del estado anterior."
		if spanish else "Return to the initial state?\nCards, decks, results, progress, replays and settings will be reset.\nAll three starter decks will be ready. Imported resources are preserved.\nA backup of the previous state will be kept.")
	_reset_dialog.ok_button_text = "Reiniciar" if spanish else "Reset"
	_reset_dialog.cancel_button_text = "Cancelar" if spanish else "Cancel"
	_reset_dialog.popup_centered()
	_reset_dialog.get_cancel_button().grab_focus()


func _confirm_reset() -> void:
	var spanish := Assets.lang == "s"
	var result := SaveData.reset_game()
	if result.error == "":
		LauncherSettings.reload_preferences()
		LauncherSettings.apply_timing()
		Assets.set_language(Assets.preferred_language())
		volume = DEFAULT_VOLUME
		muted = false
		pointer_mode = "menu"
		if is_instance_valid(Game._mobile_pointer):
			Game._mobile_pointer.cancel()
		_dragging = false
		_focused_row = 0
		changed.emit()
	_reset_result.title = ("Juego reiniciado" if spanish else "Game reset") if result.error == "" else ("Error al reiniciar" if spanish else "Reset failed")
	_reset_result.dialog_text = (("Estado inicial restaurado.\nCopia de seguridad: " if spanish else "Initial state restored.\nBackup: ") + result.backup) if result.error == "" else str(result.error)
	_reset_result.popup_centered.call_deferred()


## Abre el diálogo de Drive desde el selector.
func open_cloud_dialog() -> void:
	if not _cloud_dialog.visible:
		_cloud_dialog.popup_centered()


func _cloud_changed() -> void:
	if (CloudSync.state == "conflict" or CloudSync.can_play_offline()) and not _cloud_dialog.visible and not _reset_dialog.visible and not _reset_result.visible:
		_cloud_dialog.popup_centered()


func _cycle_option(row: int, step: int) -> void:
	match row:
		0:
			var choices := LauncherSettings.ASPECTS
			LauncherSettings.aspect = choices[wrapi(choices.find(LauncherSettings.aspect) + step, 0, choices.size())]
		1:
			var choices := LauncherSettings.FRAME_RATES
			LauncherSettings.frame_rate = choices[wrapi(choices.find(LauncherSettings.frame_rate) + step, 0, choices.size())]
		2:
			LauncherSettings.simulation_speed = 2.0 if LauncherSettings.simulation_speed == 1.0 else 1.0
		3:
			LauncherSettings.fast_play = not LauncherSettings.fast_play
		4:
			LauncherSettings.improved_card_texts = not LauncherSettings.improved_card_texts
		5:
			pointer_mode = "hold" if pointer_mode == "menu" else "menu"
			_save_pointer_mode()
	LauncherSettings.save_preferences()
	if row == 4 and LauncherSettings.improved_card_texts:
		CardTranslations.ensure_spanish_pack()
	queue_redraw()


func _open_panel(open: bool) -> void:
	panel_open = open
	_panel_title.visible = open
	_keyboard_focus = false
	_dragging = false
	_hover = ""
	_clear_tooltip()


func _toggle_mute() -> void:
	muted = not muted
	_save()


func _set_volume_from(x: float) -> void:
	var r := _slider_rect()
	_set_volume((x - r.position.x) / r.size.x)


func _set_volume(v: float) -> void:
	volume = snappedf(clampf(v, 0.0, 1.0), 0.01)
	# Subir el volumen desde el panel quita el silencio, como en cualquier mezclador.
	if volume > 0.0 and muted:
		muted = false
	changed.emit()


func _save() -> void:
	var config := ConfigFile.new()
	config.load(Paths.settings_path())
	config.set_value("launcher", "music_volume", volume)
	config.set_value("launcher", "music_muted", muted)
	var error := config.save(Paths.settings_path())
	if error != OK:
		push_error("No se pudo guardar el sonido del launcher: " + error_string(error))
	changed.emit()


func _save_pointer_mode() -> void:
	SaveData.data.get_or_add("launcher", {})["pointer_mode"] = pointer_mode
	if Paths.has_data():
		SaveData.save()
	changed.emit()


# --- dibujo --------------------------------------------------------------------------------

func _draw() -> void:
	_medallion(_settings_center(), RADIUS, "gear", _hover == "settings" or panel_open)
	_medallion(_sound_center(), RADIUS, "muted" if muted else "sound", _hover == "sound")
	_medallion(_exit_center(), RADIUS, "exit", _hover == "exit")
	_medallion(_cloud_center(), RADIUS, "cloud", _hover == "cloud")
	draw_circle(_cloud_center() + Vector2(17, -17), 5, _cloud_dot())
	if update_available:
		_medallion(_update_center(), RADIUS, "update", _hover == "update")
		draw_circle(_update_center() + Vector2(17, -17), 5, GOLD_LIGHT)
	if panel_open:
		_draw_panel()
	_draw_tooltip()


func _dialog_visible() -> bool:
	return _reset_dialog.visible or _reset_result.visible or _export_picker.visible or _cloud_dialog.visible


func _clear_tooltip() -> void:
	_tip_key = ""


func _track_tooltip(point: Vector2) -> void:
	var key := _hover
	if key == "panel":
		# Los rótulos explican el mismo ajuste sin ampliar su área de clic.
		key = ""
		for row in OPTION_KEYS.size() + 1:
			if _row_rect(row).has_point(point):
				key = "slider" if row == 0 else OPTION_KEYS[row - 1]
				break
	elif key == "outside":
		key = ""
	if key != _tip_key:
		_tip_key = key
		_tip_at = _time
	_tip_point = point


func _tooltip_text() -> String:
	if _tip_key.is_empty() or _time - _tip_at < TOOLTIP_DELAY or _dialog_visible():
		return ""
	match _tip_key:
		"sound": return Tips.text("unmute" if muted else "mute", Assets.lang)
		"update": return Tips.text("update", Assets.lang) % Updates.available if update_available else ""
	return Tips.text(_tip_key, Assets.lang)


func _draw_tooltip() -> void:
	var text := _tooltip_text()
	if text.is_empty():
		return
	if text != _tip_text:
		_tip_text = text
		_tip_paragraph.clear()
		_tip_paragraph.width = minf(290, ceilf(_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x))
		_tip_paragraph.add_string(text, _font, 15)
	var size := _tip_paragraph.get_size().ceil() + Vector2(20, 14)
	var point := _tip_point + Vector2(14, 20)
	var screen := _screen()
	if point.y + size.y > screen.y - 8:
		point.y = _tip_point.y - size.y - 12
	point = point.clamp(Vector2(8, 8), (screen - size - Vector2(8, 8)).max(Vector2(8, 8)))
	_round_rect(Rect2(point, size), Color(0.04, 0.03, 0.05, 0.98), 6, Color(GOLD, 0.55))
	_tip_paragraph.draw(get_canvas_item(), (point + Vector2(10, 7)).round(), GOLD_LIGHT)


## Punto de estado de Drive: gris sin vincular, verde al dia, oro trabajando, rojo error o conflicto.
func _cloud_dot() -> Color:
	var status := "off" if CloudSync.offline_for_session else CloudSync.state
	return {"off": Color(0.45, 0.42, 0.38), "idle": Color(0.35, 0.8, 0.4), "syncing": GOLD,
		"linking": GOLD}.get(status, Color(0.9, 0.3, 0.25))


## Medallon dorado forjado con SDF + mipmaps e icono vectorizado suave.
func _medallion(c: Vector2, r: float, icon: String, hot: bool) -> void:
	var s := r * (1.07 if hot else 1.0)
	if hot:
		for k in 4:
			draw_circle(c, s + 9 - k * 2.2, Color(GOLD, 0.05 + k * 0.035), true, -1.0, true)
	draw_circle(c + Vector2(0.0, 2.5), s + 0.5, Color(0, 0, 0, 0.55), true, -1.0, true)
	var tex := LauncherStyle.medallion_texture(hot)
	var d := s / 0.46
	draw_texture_rect(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false)
	var icon_scale := ICON_SIZE * (s / RADIUS)
	draw_icon_on(self, icon, c, icon_scale, GOLD_LIGHT if hot else GOLD)


func draw_icon_on(surface: CanvasItem, name: String, center: Vector2, size: float, color: Color) -> void:
	var icon: Dictionary = _icons[name]
	var tex: Texture2D = icon["tex"]
	var k := size / tex.get_width()
	var rect := Rect2(center - tex.get_size() * k / 2.0 + icon["offset"] * size, tex.get_size() * k)
	surface.draw_texture_rect(tex, rect, false, color)


func _draw_panel() -> void:
	draw_rect(Rect2(Vector2.ZERO, _screen()), Color(0.01, 0.0, 0.02, 0.72))
	var r := _panel_rect()
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = Color(0, 0, 0, 0)
	shadow.set_corner_radius_all(14)
	shadow.shadow_color = Color(0, 0, 0, 0.65)
	shadow.shadow_size = 20
	shadow.shadow_offset = Vector2(0, 8)
	draw_style_box(shadow, r)
	draw_style_box(LauncherStyle.forged_style("panel"), r)
	# Cabecera: titulo y filete con rombo, igual que el titulo de la biblioteca.
	_title_text(Assets.port_label(1).to_upper(), Vector2(r.get_center().x, r.position.y + 49), LauncherStyle.MODAL_TITLE_SIZE)
	_rule(r.get_center().x, r.position.y + 68, r.size.x / 2.0 - 40)
	_medallion(_close_center(), 15.0, "close", _hover == "close")
	var spanish := Assets.lang == "s"
	var names := [Assets.port_label(2)]
	names.append_array(["Aspecto", "FPS", "Simulación", "Juego rápido", "Traducciones"] if spanish else ["Aspect", "FPS", "Simulation", "Quick play", "Translations"])
	var aspects := ["Estirado", "Original sin fondo", "Overlay"] if spanish else ["Stretched", "Original, no background", "Overlay"]
	var values := [str(aspects[LauncherSettings.ASPECTS.find(LauncherSettings.aspect)]),
		("Display (%d Hz)" % LauncherSettings.display_fps()) if LauncherSettings.frame_rate == 0 else str(LauncherSettings.frame_rate),
		"Normal" if LauncherSettings.simulation_speed == 1.0 else "2×",
		("Activado" if LauncherSettings.fast_play else "Desactivado") if spanish else ("On" if LauncherSettings.fast_play else "Off"),
		("Mejoradas (ES)" if spanish else "Enhanced (ES)") if LauncherSettings.improved_card_texts else ("Originales" if spanish else "Original")]
	var keys := ["slider"] + OPTION_KEYS
	for row in 6:
		var line := _row_rect(row)
		var hot: bool = (_keyboard_focus and _focused_row == row) or _hover == keys[row] or (row == 0 and _dragging)
		if _keyboard_focus and _focused_row == row:
			_round_rect(line, Color(GOLD, 0.07), 8)
		_label_mid(names[row], Vector2(r.position.x + 36, line.get_center().y), 16, Color(0.96, 0.93, 0.85), true)
		var box := _control_rect(row)
		draw_style_box(LauncherStyle.forged_style("control_hot" if hot else "control"), box)
		if row == 0:
			_draw_slider()
		else:
			_draw_selector(box, values[row - 1], hot)
	if _mobile_controls():
		_label_mid("Control táctil" if spanish else "Touch controls", Vector2(r.position.x + 36, _control_rect(6).get_center().y), 16, Color(0.96, 0.93, 0.85), true)
		for mode in ["hold", "menu"]:
			var box := _mode_rect(mode)
			var selected: bool = pointer_mode == mode
			draw_style_box(LauncherStyle.forged_style("accent" if selected else "control"), box)
			var label := ("Mantener" if spanish else "Hold") if mode == "hold" else ("Menú" if spanish else "Menu")
			var lbl_font := _bold_font if (selected and _bold_font != null) else _font
			var width := lbl_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			_label_mid(label, box.get_center() - Vector2(width / 2.0, 0), 15, Color.WHITE if selected else Color(GOLD_LIGHT, 0.72), selected)
	var export_box := _export_rect()
	var export_hot := _hover == "export" or (_keyboard_focus and _focused_row == _export_row())
	var btn_font := _bold_font if _bold_font != null else _font
	_label_mid("Respaldo" if spanish else "Backup", Vector2(r.position.x + 36, export_box.get_center().y), 16, Color(0.96, 0.93, 0.85), true)
	draw_style_box(LauncherStyle.forged_style("control_hot" if export_hot else "control"), export_box)
	var export_label := "Exportar partida…" if spanish else "Export save…"
	_label_mid(export_label, export_box.get_center() - Vector2(btn_font.get_string_size(export_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / 2.0, 0), 15, Color(0.98, 0.96, 0.92), true)
	var reset_box := _save_rect("reset")
	var reset_hot := _hover == "reset" or (_keyboard_focus and _focused_row == _reset_row() and _save_choice == "reset")
	_label_mid("Partida" if spanish else "Save data", Vector2(r.position.x + 36, reset_box.get_center().y), 16, Color(0.96, 0.93, 0.85), true)
	draw_style_box(LauncherStyle.forged_style("danger_hover" if reset_hot else "danger"), reset_box)
	var reset_label := "Reiniciar…" if spanish else "Reset…"
	_label_mid(reset_label, reset_box.get_center() - Vector2(btn_font.get_string_size(reset_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / 2.0, 0), 15, Color(0.98, 0.96, 0.92), true)
	if _pack_available():
		var pack_box := _save_rect("pack")
		var pack_hot := _hover == "pack" or (_keyboard_focus and _focused_row == _reset_row() and _save_choice == "pack")
		draw_style_box(LauncherStyle.forged_style("control_hot" if pack_hot else "control"), pack_box)
		var pack_label := "Importar .pck…" if spanish else "Import .pck…"
		_label_mid(pack_label, pack_box.get_center() - Vector2(btn_font.get_string_size(pack_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x / 2.0, 0), 15, Color(0.98, 0.96, 0.92), true)


## Selector: valor centrado entre dos chevrones que indican que se puede cambiar.
func _draw_selector(box: Rect2, value: String, hot: bool) -> void:
	var color := GOLD_LIGHT if hot else GOLD
	var y := box.get_center().y
	for side: float in [-1.0, 1.0]:
		var x := box.get_center().x + side * (box.size.x / 2.0 - 16)
		draw_polyline(PackedVector2Array([Vector2(x - side * 3.5, y - 6), Vector2(x + side * 2.5, y), Vector2(x - side * 3.5, y + 6)]),
				Color(color, 0.9 if hot else 0.55), 2.0, true)
	var width := _font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_label_mid(value, Vector2(box.get_center().x - width / 2.0, y), 16, Color.WHITE if hot else GOLD_LIGHT)


func _draw_slider() -> void:
	var t := _slider_rect()
	var on := not muted
	_round_rect(t, Color(0.0, 0.0, 0.0, 0.6), 4, Color(GOLD, 0.3))
	if volume > 0.0:
		_round_rect(Rect2(t.position, Vector2(maxf(t.size.x * volume, 8.0), t.size.y)), GOLD if on else Color(0.4, 0.35, 0.3), 4)
	var knob := Vector2(t.position.x + t.size.x * volume, t.get_center().y)
	var hot := _hover == "slider" or _dragging
	var radius := 9.0 if hot else 8.0
	draw_circle(knob + Vector2(1, 2), radius, Color(0, 0, 0, 0.5), true, -1.0, true)
	draw_circle(knob, radius, GOLD_DARK, true, -1.0, true)
	draw_circle(knob, radius - 1.5, GOLD_LIGHT if hot else GOLD, true, -1.0, true)
	draw_circle(knob, 3, GOLD_DARK, true, -1.0, true)
	var text := "%d%%" % roundi(volume * 100)
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_label_mid(text, Vector2(_control_rect(0).end.x - 16 - width, t.get_center().y), 16, GOLD_LIGHT)


## Texto centrado verticalmente en `left_mid.y` (por altura de letra, no por linea base).
func _label_mid(text: String, left_mid: Vector2, size: int, color: Color, bold := false) -> void:
	var font := _bold_font if (bold and _bold_font != null) else _font
	var pos := Vector2(left_mid.x, left_mid.y + _baseline(size))
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color(0, 0, 0, 0.65))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _baseline(size: int) -> float:
	return (_font.get_ascent(size) - _font.get_descent(size)) / 2.0


func _round_rect(rect: Rect2, fill: Color, radius: int, border := Color.TRANSPARENT) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(1)
	draw_style_box(box, rect)


## Filete: dos lineas que se desvanecen hacia fuera y un rombo en el centro.
func _rule(mid: float, y: float, half: float) -> void:
	for dir: float in [-1.0, 1.0]:
		draw_polyline_colors(PackedVector2Array([Vector2(mid + dir * 10.0, y), Vector2(mid + dir * half, y)]),
				PackedColorArray([Color(GOLD, 0.8), Color(GOLD, 0.0)]), 1.5, true)
	_diamond(Vector2(mid, y), 5.0, GOLD_LIGHT)


func _title_text(text: String, center: Vector2, size: int) -> void:
	var font := _title_font if _title_font != null else _font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var ascent := font.get_ascent(size)
	var line_h := font.get_height(size)
	_panel_title.text = text
	_panel_title.add_theme_font_size_override("font_size", size)
	_panel_title.position = Vector2(center.x - w / 2.0 - 16.0, center.y - ascent)
	_panel_title.size = Vector2(w + 32.0, line_h + 8.0)
	if _panel_title.material is ShaderMaterial:
		LauncherStyle.update_gold_text_material(_panel_title.material as ShaderMaterial, font, size)


func _diamond(c: Vector2, d: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0),
			c + Vector2(0, d), c + Vector2(-d, 0)]), color)


## Rasteriza el SVG a 4x y mide su centroide de alfa: `offset` (en fracciones del tamano)
## desplaza el icono para que su centro visual, no su caja, quede en el centro del medallon.
static func _rasterize(svg: String) -> Dictionary:
	var image := Image.new()
	image.load_svg_from_string(svg, 4.0)
	var sum := Vector2.ZERO
	var total := 0.0
	for y in image.get_height():
		for x in image.get_width():
			var a := image.get_pixel(x, y).a
			if a > 0.0:
				sum += Vector2(x + 0.5, y + 0.5) * a
				total += a
	var size := Vector2(image.get_size())
	var centroid := sum / total if total > 0.0 else size / 2.0
	image.generate_mipmaps()
	return {"tex": ImageTexture.create_from_image(image), "offset": (size / 2.0 - centroid) / size.x}
