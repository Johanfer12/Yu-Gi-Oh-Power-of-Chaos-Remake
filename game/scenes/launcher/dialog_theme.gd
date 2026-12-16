extends RefCounted
## Estilo dorado de las ventanas del selector (reiniciar, Google Drive, actualizar, errores),
## igual que el panel de ajustes: fondo oscuro, marco dorado, titulo dorado y botones con borde.

const LauncherStyle = preload("res://scenes/launcher/launcher_style.gd")
const GOLD := Color(1.0, 0.82, 0.3)
const GOLD_LIGHT := Color(1.0, 0.95, 0.7)
const OUTLINE := Color(0.35, 0.08, 0.02)
const BACKGROUND := Color(0.055, 0.036, 0.105)
const DANGER := Color(0.24, 0.045, 0.06)
const TITLE_HEIGHT := 54
const CLOSE_SVG := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#%s' stroke-width='2.4' stroke-linecap='round'><line x1='18' y1='6' x2='6' y2='18'/><line x1='6' y1='6' x2='18' y2='18'/></svg>"

static var _theme: Theme


## Aplica el tema a una ventana de dialogo. danger: el boton Aceptar destruye algo (rojo).
static func apply(dialog: AcceptDialog, danger := false) -> void:
	dialog.theme = theme()
	# Sin fondo propio: las esquinas redondeadas del contenido dejan ver el marco, no negro.
	dialog.transparent_bg = true
	dialog.get_ok_button().focus_mode = Control.FOCUS_ALL
	if Paths.android_platform() and not dialog.has_meta("_touch_wired"):
		dialog.set_meta("_touch_wired", true)
		dialog.window_input.connect(_touch_window.bind(dialog))
	if danger:
		dialog.get_ok_button().add_theme_stylebox_override("normal", LauncherStyle.forged_style("danger", 16.0, 7.0))
		dialog.get_ok_button().add_theme_stylebox_override("hover", LauncherStyle.forged_style("danger_hover", 16.0, 7.0))
		dialog.get_ok_button().add_theme_stylebox_override("pressed", LauncherStyle.forged_style("danger_hover", 16.0, 7.0))


static func _touch_window(event: InputEvent, window: Window) -> void:
	# Las ventanas incrustadas reciben el toque directamente, fuera del adaptador móvil.
	if not event is InputEventScreenTouch or event.index != 0:
		return
	# En la barra de título, Godot solo entrega pressed=true a window_input (no el release):
	# cerramos directamente si el toque cae sobre el medallón superior derecho de cerrar.
	if event.pressed and not window.borderless:
		var close_rect := Rect2(window.size.x - 44.0, -TITLE_HEIGHT, 52.0, TITLE_HEIGHT)
		if close_rect.has_point(event.position):
			window.notification(Window.NOTIFICATION_WM_CLOSE_REQUEST)
			return
	var tree := window.get_tree()
	if tree == null:
		return
	var root := tree.root
	var point: Vector2 = root.get_screen_transform().affine_inverse() * (window.get_screen_transform() * event.position)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input.call_deferred(motion, true)
	var click := InputEventMouseButton.new()
	click.position = point
	click.global_position = point
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if event.pressed else 0
	click.pressed = event.pressed
	click.canceled = event.canceled
	root.push_input.call_deferred(click, true)


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var mobile := OS.has_feature("mobile") or Paths.cmdline_value("mobile-controls") == "true"
	_theme = Theme.new()
	_theme.default_font_size = 17
	# Marco de la ventana incrustada: el margen superior deja sitio a la barra de titulo.
	var border: LauncherStyle.ForgedStyleBox = LauncherStyle.forged_style("panel", 0.0, 0.0).duplicate()
	border.expand_margin_left = 14
	border.expand_margin_right = 14
	border.expand_margin_bottom = 14
	border.expand_margin_top = TITLE_HEIGHT + 6
	_theme.set_stylebox("embedded_border", "Window", border)
	_theme.set_stylebox("embedded_unfocused_border", "Window", border)
	_theme.set_constant("title_height", "Window", TITLE_HEIGHT)
	_theme.set_font("title_font", "Window", LauncherStyle.title_font())
	_theme.set_color("title_color", "Window", Color(0.98, 0.83, 0.36))
	_theme.set_font_size("title_font_size", "Window", LauncherStyle.MODAL_TITLE_SIZE)
	_theme.set_constant("title_outline_size", "Window", 0)
	_theme.set_icon("close", "Window", LauncherStyle.close_medallion_texture(false))
	_theme.set_icon("close_pressed", "Window", LauncherStyle.close_medallion_texture(true))
	_theme.set_constant("close_h_offset", "Window", 34)
	_theme.set_constant("close_v_offset", "Window", 40)
	# Contenido interior transparente con margen limpio (el marco exterior ya trae su filete dorado).
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.055, 0.036, 0.105, 0.0)
	panel.draw_center = false
	panel.set_content_margin_all(18)
	panel.content_margin_bottom = 16
	_theme.set_stylebox("panel", "AcceptDialog", panel)
	_theme.set_constant("buttons_separation", "AcceptDialog", 16)
	_theme.set_constant("buttons_min_width", "AcceptDialog", 128)
	_theme.set_constant("buttons_min_height", "AcceptDialog", 48 if mobile else 38)
	_theme.set_color("font_color", "Label", GOLD_LIGHT)
	_theme.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.7))
	_theme.set_constant("outline_size", "Label", 3)
	_theme.set_constant("line_spacing", "Label", 4)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		_theme.set_stylebox(state, "Button", LauncherStyle.forged_style(state, 16.0, 7.0))
	_theme.set_font("font", "Button", LauncherStyle.bold_ui_font())
	_theme.set_color("font_color", "Button", Color(0.98, 0.96, 0.91))
	_theme.set_color("font_hover_color", "Button", Color.WHITE)
	_theme.set_color("font_pressed_color", "Button", Color.WHITE)
	_theme.set_color("font_focus_color", "Button", Color.WHITE)
	_theme.set_color("font_disabled_color", "Button", Color(GOLD_LIGHT, 0.38))
	_theme.set_font_size("font_size", "Button", 15)
	return _theme


static func _close_icon(color: Color) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string(CLOSE_SVG % color.to_html(false), 0.9)
	return ImageTexture.create_from_image(image)
