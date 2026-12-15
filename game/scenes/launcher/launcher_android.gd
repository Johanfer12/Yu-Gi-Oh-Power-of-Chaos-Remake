extends Node2D
## Selector de juego: lo unico que no existe en el original. Une los tres juegos en uno
## mostrando el logo de cada uno; el resto del juego es el original.

## Composicion pensada en 800x600; se centra en la pantalla visible, que en el selector se
## estira al formato del monitor (aspecto EXPAND). El resto del juego sigue en 4:3 (KEEP).
const DESIGN := Vector2(800, 600)
const SLOT := Vector2(225, 150)          # caja en la que se encaja cada logo
const SLOT_GAP := 25.0
const LOGO_Y := 365.0                    # centro vertical de la fila de logos (en DESIGN)
const TITLE_Y := 185.0
const TITLE_SIZE := 52
const SELECTED_SCALE := 1.15
const IDLE_SCALE := 0.9
const DIM := Color(0.4, 0.4, 0.45)
const GOLD := Color(1.0, 0.82, 0.3)
const GOLD_LIGHT := Color(1.0, 0.95, 0.7)
const OUTLINE := Color(0.35, 0.08, 0.02)
const BG_TOP := Color(0.03, 0.03, 0.08)
const BG_BOTTOM := Color(0.12, 0.05, 0.16)

## Musica propia del selector (no es del original): arranca de golpe al abrir y despues sale y
## vuelve a entrar con fundido en cada vuelta.
const MUSIC := preload("res://assets/music/launcher_theme.mp3")
const MUSIC_DB := 0.0
const SILENT_DB := -60.0
const LOOP_FADE := 2.5                    # segundos de fundido al empezar y al acabar la vuelta
const EXIT_FADE := 0.4                    # fundido de salida al elegir juego
const SUPPORTED_LANGUAGES := ["s", "e"]

var _selected := 0
var _music := AudioStreamPlayer.new()
var _controls: Node2D = preload("res://scenes/launcher/launcher_controls.gd").new()
var _leaving := false
var _started := false                     # ya sono la primera vuelta
var _looped := false                      # vuelta actual es una repeticion (entra con fundido)
var _logos: Array[Sprite2D] = []
var _fit: Array[float] = []              # escala que encaja cada logo en SLOT
var _emphasis: Array[float] = []         # 0..1, animado hacia 1 en el seleccionado
var _halo: Sprite2D
const LauncherStyle = preload("res://scenes/launcher/launcher_style.gd")
var _time := 0.0
var _font := ThemeDB.fallback_font
var _title_font: Font
var _title_label := Label.new()
var _title_mat: ShaderMaterial
var _egypt_pattern: ImageTexture
var _egypt_scale := 0
var _screen := DESIGN                    # pantalla visible
const Tips = preload("res://scenes/launcher/tooltip_texts.gd")
var _language := OptionButton.new()
var _resources := Button.new()
var _continue_duel := preload("res://scenes/launcher/continue_duel.gd").new()
var _resource_import: Node
var _release_footer := preload("res://scenes/launcher/release_footer.gd").new()
var _origin := Vector2.ZERO              # esquina de la composicion DESIGN centrada en ella


func _enter_tree() -> void:
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND


func _exit_tree() -> void:
	_music.stop()
	_music.stream = null


func _ready() -> void:
	_title_font = LauncherStyle.title_font()
	_refresh_pattern()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_override("font", _title_font)
	_title_label.add_theme_color_override("font_color", Color.WHITE)
	_title_label.add_theme_constant_override("outline_size", 0)
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.78))
	_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_title_label.add_theme_constant_override("shadow_offset_y", 3)
	_title_label.add_theme_constant_override("shadow_outline_size", 3)
	_title_mat = LauncherStyle.gold_text_material(_title_font, TITLE_SIZE)
	_title_label.material = _title_mat
	add_child(_title_label)
	_halo = Sprite2D.new()
	_halo.texture = _halo_texture()
	add_child(_halo)
	for game in Game.GAMES:
		var logo := Sprite2D.new()
		if _available(_logos.size()):
			logo.texture = TitleArt.logo_texture(game)
		var size := logo.texture.get_size() if logo.texture != null else SLOT
		_fit.append(minf(SLOT.x / size.x, SLOT.y / size.y))
		_emphasis.append(0.0)
		add_child(logo)
		_logos.append(logo)
		logo.visible = _available(_logos.size() - 1)
	for i in Game.GAMES.size():
		if _available(i):
			_selected = i
			break
	_emphasis[_selected] = 1.0
	_layout()
	get_viewport().size_changed.connect(_layout)
	_halo.position = _logos[_selected].position
	_apply()
	_resource_import = load("res://scenes/launcher/resource_import_dialog.gd").new()
	add_child(_resource_import)
	_resources.theme = preload("res://scenes/launcher/dialog_theme.gd").theme()
	_resources.pressed.connect(func() -> void: _resource_import.open([] as Array[String]))
	_resources.disabled = Paths.storage_error
	add_child(_resources)
	add_child(_controls)
	_controls.exit_requested.connect(func() -> void: get_tree().quit())
	_controls.update_requested.connect(func() -> void: _release_footer.open_update())
	add_child(_release_footer)
	Updates.changed.connect(func() -> void: _controls.update_available = Updates.state == "available")
	_controls.update_available = Updates.state == "available"
	for code in SUPPORTED_LANGUAGES:
		_language.add_item(Assets.LANGUAGES[code])
	_language.item_selected.connect(func(index: int) -> void:
		Assets.remember_language(SUPPORTED_LANGUAGES[index])
		_language_updated())
	_language.add_theme_font_override("font", LauncherStyle.bold_ui_font())
	_language.add_theme_font_size_override("font_size", 15)
	_language.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
	_language.add_theme_color_override("font_hover_color", Color.WHITE)
	_language.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_language.add_theme_stylebox_override(state, LauncherStyle.forged_style(state, 14.0, 7.0))
	add_child(_language)
	_continue_duel.sync_required.connect(_controls.open_cloud_dialog)
	add_child(_continue_duel)
	_language_updated()
	_layout()

	Audio.stop_music()
	_music.stream = MUSIC
	_music.bus = Audio.LAUNCHER_MUSIC_BUS
	_controls.changed.connect(_update_music_mute)
	_controls.changed.connect(_language_updated)
	_update_music_mute()
	_music.finished.connect(_start_music)
	add_child(_music)
	_start_music()


func _language_updated() -> void:
	if Assets.lang not in SUPPORTED_LANGUAGES:
		Assets.set_language(Assets.LANG_FALLBACK)
	_language.select(SUPPORTED_LANGUAGES.find(Assets.lang))
	_language.tooltip_text = Tips.text("language", Assets.lang)
	_refresh_resources()
	_continue_duel.refresh()
	_release_footer.refresh()
	queue_redraw()


func _refresh_resources() -> void:
	_resources.text = _resource_import.text("resources")


func _refresh_pattern() -> void:
	var s := LauncherStyle.egypt_pattern_scale(LauncherStyle.ui_scale())
	if s != _egypt_scale or _egypt_pattern == null:
		_egypt_scale = s
		_egypt_pattern = LauncherStyle.egypt_pattern_for_scale(s)


## Recoloca los logos al cambiar el tamano visible (ventana redimensionada o maximizada).
func _layout() -> void:
	_refresh_pattern()
	_screen = get_viewport_rect().size
	_origin = ((_screen - DESIGN) / 2.0).floor()
	var x := _screen.x / 2.0 - (SLOT.x + SLOT_GAP)
	for logo in _logos:
		logo.position = Vector2(x, _origin.y + LOGO_Y)
		x += SLOT.x + SLOT_GAP
	if not _logos.is_empty() and _halo != null:
		_halo.position = _logos[_selected].position
	_language.position = Vector2(_screen.x - 170, 24)
	_language.size = Vector2(146, 38)
	_resources.size = Vector2(275, 52)
	_resources.position = Vector2((_screen.x - _resources.size.x) / 2.0, _origin.y + 471)
	_continue_duel.size = Vector2(264, 58)
	_continue_duel.position = Vector2((_screen.x - _continue_duel.size.x) / 2.0, _origin.y + 222)
	queue_redraw()


func _start_music() -> void:
	if _leaving:
		return
	_looped = _started
	_started = true
	_music.volume_db = SILENT_DB if _looped else _volume_db(1.0)
	_music.play()


## Nivel del fundido (0..1) por el volumen y el silencio elegidos en los botones.
func _volume_db(fade: float) -> float:
	var linear: float = fade * _controls.level()
	return maxf(linear_to_db(maxf(linear, 0.00001)), SILENT_DB) + MUSIC_DB


## Volumen segun la posicion en la vuelta: sube al empezar y baja antes del final. Se
## interpola en lineal (no en dB) para que el fundido se oiga uniforme.
func _update_music() -> void:
	if _leaving or not _music.playing:
		return
	var pos := _music.get_playback_position()
	var length := MUSIC.get_length()
	# La primera vuelta entra de golpe al abrir el launcher; las siguientes, con fundido.
	var fade_in := LOOP_FADE if _looped else 0.0
	var level := clampf((length - pos) / LOOP_FADE, 0.0, 1.0)
	if fade_in > 0.0:
		level = minf(level, pos / fade_in)
	_music.volume_db = _volume_db(level)


func _update_music_mute() -> void:
	Audio.set_launcher_music_muted(_controls.level() == 0.0)


func _available(index: int) -> bool:
	var inventory: Variant = JSON.parse_string(FileAccess.get_file_as_string(Paths.data_dir.path_join("inventory.json")))
	return inventory is Dictionary and inventory.get("games", {}).has(Game.GAMES[index])


func _choose(index: int) -> void:
	if _leaving or not _available(index):
		return
	_continue_duel.choose_game(_open_game.bind(index))


func _open_game(index: int) -> void:
	_leaving = true
	_continue_duel.disabled = true
	_controls.set_process_input(false)
	var cover := CanvasLayer.new()
	cover.layer = 100
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.modulate.a = 0.0
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.add_child(black)
	# Sobrevive al launcher: el cambio de formato ocurre completamente bajo negro.
	get_tree().root.add_child(cover)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_music, "volume_db", SILENT_DB, EXIT_FADE)
	tween.tween_property(black, "modulate:a", 1.0, EXIT_FADE)
	tween.chain().tween_callback(Game.open_title.bind(Game.GAMES[index], "", cover))


func _process(delta: float) -> void:
	_time += delta
	_update_music()
	var k := 1.0 - exp(-delta * 12.0)
	for i in _logos.size():
		_emphasis[i] = lerpf(_emphasis[i], 1.0 if i == _selected else 0.0, k)
	_halo.position = _halo.position.lerp(_logos[_selected].position, k)
	_apply()
	queue_redraw()


func _sync_locked() -> bool:
	return CloudSync.blocks_game_entry()


func _apply() -> void:
	var locked := _sync_locked()
	var pulse := 1.0 + 0.03 * sin(_time * 3.0)
	for i in _logos.size():
		var e := 0.0 if locked else _emphasis[i]
		var s := lerpf(IDLE_SCALE, SELECTED_SCALE * pulse, e)
		_logos[i].scale = Vector2.ONE * _fit[i] * s
		_logos[i].modulate = Color(0.28, 0.28, 0.34, 0.72) if locked else DIM.lerp(Color.WHITE, e)
	_halo.modulate.a = 0.0 if locked else (0.75 + 0.25 * sin(_time * 3.0))
	if not _leaving:
		_continue_duel.modulate.a = 0.45 if locked else 1.0


func _draw() -> void:
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(_screen.x, 0), _screen, Vector2(0, _screen.y)]),
			PackedColorArray([BG_TOP, BG_TOP, BG_BOTTOM, BG_BOTTOM]))
	if _egypt_pattern != null:
		var tile := float(LauncherStyle.PATTERN_TILE)
		var shift := fmod(_time * 14.0, tile)
		var sc := float(maxi(_egypt_scale, 1))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 / sc, 1.0 / sc))
		draw_texture_rect(_egypt_pattern, Rect2(Vector2(-shift, -shift) * sc, (_screen + Vector2(tile, tile)) * sc), true, Color(0.98, 0.84, 0.46, 0.12))
		draw_set_transform(Vector2.ZERO)
	_draw_title()
	if _sync_locked():
		_draw_sync_banner()


func _sync_banner_text() -> String:
	var spanish := Assets.lang == "s"
	var dots := ".".repeat(int(fmod(_time * 2.5, 3.0)) + 1)
	match CloudSync.state:
		"syncing":
			return ("Sincronizando con Google Drive" if spanish else "Syncing with Google Drive") + dots
		"conflict":
			return "Conflicto de partida en Drive" if spanish else "Drive save conflict"
		"error":
			return "Sin conexión con Drive · Toca el icono de nube" if spanish else "Drive sync error · Tap the cloud icon"
		"linking":
			return ("Vinculando con Google Drive" if spanish else "Linking Google Drive") + dots
		_:
			return ("Sincronizando" if spanish else "Syncing") + dots


func _draw_sync_banner() -> void:
	var label := _sync_banner_text()
	var font_size := 17
	var text_size := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad := Vector2(22, 10)
	var box_size := Vector2(text_size.x + pad.x * 2.0, text_size.y + pad.y * 2.0)
	var center_y := _origin.y + (296.0 if _continue_duel.visible else 252.0)
	var rect := Rect2(Vector2((_screen.x - box_size.x) / 2.0, center_y - box_size.y / 2.0), box_size)
	draw_rect(rect, Color(0.06, 0.045, 0.09, 0.94), true)
	draw_rect(rect, GOLD, false, 1.5)
	var text_y := rect.position.y + (box_size.y + _font.get_ascent(font_size) - _font.get_descent(font_size)) / 2.0
	draw_string(_font, Vector2(rect.position.x + pad.x, text_y), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, GOLD_LIGHT)


## Titulo dorado con degradado metálico vertical, destello suave y filete decorativo.
func _draw_title() -> void:
	var font := _title_font if _title_font != null else _font
	var title := Assets.port_label(0)
	var natural_width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
	var title_size := mini(TITLE_SIZE, int(700.0 * TITLE_SIZE / maxf(natural_width, 1.0)))
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var title_y := _origin.y + TITLE_Y
	var ascent := font.get_ascent(title_size)
	var line_h := font.get_height(title_size)
	_title_label.text = title
	_title_label.add_theme_font_size_override("font_size", title_size)
	_title_label.position = Vector2((_screen.x - width) / 2.0 - 20.0, title_y - ascent)
	_title_label.size = Vector2(width + 40.0, line_h + 10.0)
	if _title_mat != null:
		LauncherStyle.update_gold_text_material(_title_mat, font, title_size)
		var shine := (fmod(_time * 0.45, 2.2) - 0.3) * (width + 40.0)
		_title_mat.set_shader_parameter("shine_pos", shine)
	# Filete: dos lineas que se desvanecen hacia fuera y un rombo en el centro.
	var y := title_y + 22.0
	var half := width / 2.0 + 60.0
	var mid := _screen.x / 2.0
	for dir in [-1.0, 1.0]:
		var pts := PackedVector2Array([Vector2(mid + dir * 12.0, y), Vector2(mid + dir * half, y)])
		draw_polyline_colors(pts, PackedColorArray([GOLD, Color(GOLD, 0.0)]), 2.0, true)
	var d := 6.0
	draw_colored_polygon(PackedVector2Array([Vector2(mid, y - d), Vector2(mid + d, y),
			Vector2(mid, y + d), Vector2(mid - d, y)]), GOLD_LIGHT)


func _unhandled_input(event: InputEvent) -> void:
	if _sync_locked() and CloudSync.state == "syncing":
		return
	if event.is_action_pressed("ui_left"):
		_move(-1)
	elif event.is_action_pressed("ui_right"):
		_move(1)
	elif event.is_action_pressed("ui_accept"):
		_choose(_selected)
	elif event is InputEventMouseMotion:
		var hit := _hit(event.position)
		if hit != -1:
			_selected = hit
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _hit(event.position)
		if hit != -1:
			_choose(hit)


func _move(step: int) -> void:
	for unused in _logos.size():
		_selected = wrapi(_selected + step, 0, _logos.size())
		if _available(_selected):
			break


## Cada juego responde en toda su ranura, no solo sobre los pixeles del logo.
func _hit(screen_pos: Vector2) -> int:
	var local := get_global_transform_with_canvas().affine_inverse() * screen_pos
	for i in _logos.size():
		if _available(i) and Rect2(_logos[i].position - SLOT / 2.0, SLOT).has_point(local):
			return i
	return -1


func _halo_texture() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 0.85, 0.45, 0.45))
	gradient.set_color(1, Color(1.0, 0.6, 0.2, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 360
	tex.height = 240
	return tex
