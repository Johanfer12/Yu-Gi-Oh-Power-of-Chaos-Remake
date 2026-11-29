extends Panel

const COLORS := {
	"yugi": [Color("#291a10"), Color("#ffdb93"), Color("#173e47")],
	"kaiba": [Color("#101e30"), Color("#b8deff"), Color("#264968")],
	"joey": [Color("#131e24"), Color("#b7d4db"), Color("#304952")],
}

var variant := ""
var _top: Texture2D
var _middle: Texture2D
var _bottom: Texture2D
var _side: Texture2D
var _normal_option: StyleBox
var _pressed_option: StyleBox
var _joey_rule: Texture2D
var _joey_rule_pressed: Texture2D
var _highlighted: Button


func configure(game: String) -> void:
	variant = game
	_highlighted = null
	if variant.is_empty():
		remove_theme_stylebox_override("panel")
		queue_redraw()
		return
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var directory := "%s/duel/dialog/" % variant
	var pieces: Array = {"yugi": ["yoko_u", "back", "yoko_d"], "kaiba": ["win_top", "win_mid", "win_bot_non"],
		"joey": ["", "dial_base", "dial_bott"]}[variant]
	_top = Assets.texture(directory + pieces[0] + ".png") if not pieces[0].is_empty() else null
	_middle = Assets.texture(directory + pieces[1] + ".png")
	_bottom = Assets.texture(directory + pieces[2] + ".png")
	_side = Assets.texture(directory + "tate.png") if variant == "yugi" else null
	match variant:
		"yugi":
			_normal_option = _option_style(directory + "sentaku_1.png", 23, false)
			_pressed_option = _option_style(directory + "sentaku_3.png", 23, true)
		"kaiba":
			_normal_option = _option_style(directory + "3taku_off.png", 20, false)
			_pressed_option = _option_style(directory + "3taku_on.png", 8, true, 22)
		"joey":
			_pressed_option = _option_style(directory + "3taku_on2.png", 0, true)
			_joey_rule = Assets.texture(directory + "3taku_waku.png")
			_joey_rule_pressed = Assets.texture(directory + "3taku_waku2.png")
	queue_redraw()


func ink() -> Color:
	return COLORS[variant][1] if not variant.is_empty() else Color.WHITE


func highlight(button: Button) -> void:
	_highlighted = button
	queue_redraw()


func _option_style(path: String, cap: int, pressed: bool, row_height := 0) -> StyleBox:
	var texture := Assets.texture(path)
	if texture != null:
		var box := StyleBoxTexture.new()
		box.texture = texture
		if row_height > 0:
			box.region_rect = Rect2(0, 0, texture.get_width(), row_height)
		box.set_texture_margin(SIDE_LEFT, cap)
		box.set_texture_margin(SIDE_RIGHT, cap)
		return box
	var colors: Array = COLORS[variant]
	var style := StyleBoxFlat.new()
	style.bg_color = colors[2].lightened(0.24) if pressed else colors[2]
	style.border_color = colors[1] if pressed else colors[1].darkened(0.22)
	style.set_border_width_all(1)
	style.border_width_bottom = 2
	style.set_corner_radius_all(1)
	style.shadow_color = Color(0, 0, 0, 0.65)
	style.shadow_size = 1
	style.shadow_offset = Vector2(0, 2)
	return style


func _draw() -> void:
	if variant.is_empty(): return
	var colors: Array = COLORS[variant]
	var top_height := 24.0
	var bottom_height := 19.0 if variant == "yugi" else 25.0
	var body := Rect2(2, top_height - 4, size.x - 4, size.y - top_height - bottom_height + 9)
	var pillar := Rect2()
	var body_region := Rect2()
	var fill := body
	if variant == "yugi" and _top != null and _side != null:
		# El marco del diálogo deja 14 píxeles antes de cada pilar en yoko_u.
		var scale_x := size.x / _top.get_width()
		pillar = Rect2(14.0 * scale_x, top_height - 1, _side.get_width() * scale_x,
			size.y - top_height - bottom_height + 2)
		var inset := pillar.end.x - 1
		body = Rect2(inset, pillar.position.y, size.x - 2 * inset, pillar.size.y)
		fill = body
	elif variant == "kaiba" and _middle != null and _top != null and _bottom != null:
		# Las filas 9 a 152 de win_mid enlazan los pilares de win_top y win_bot_non.
		body = Rect2(0, top_height, size.x, size.y - top_height - bottom_height)
		var inset := 15.0 * size.x / _middle.get_width()
		fill = body.grow_individual(-inset, 1, -inset, 1)
		body_region = Rect2(0, 9, _middle.get_width(), 144)
	elif variant == "joey":
		body = Rect2(0, 0, size.x, size.y - bottom_height + 8)
		fill = body
		var shadow := Rect2(4, top_height, size.x - 4, size.y - top_height - bottom_height + 7)
		draw_rect(shadow, Color(0, 0, 0, 0.55))
	if variant != "joey" or _middle == null:
		draw_rect(fill, colors[0])
	if _middle != null:
		if body_region.has_area():
			draw_texture_rect_region(_middle, body, body_region)
		else:
			draw_texture_rect(_middle, body, false)
		if variant in ["yugi", "joey"]:
			var shade := Rect2(9, top_height, size.x - 18, size.y - top_height - bottom_height + 3)
			draw_rect(shade, Color(0, 0, 0, 0.25 if variant == "yugi" else 0.42))
	if pillar.has_area():
		draw_texture_rect(_side, pillar, false)
		pillar.position.x = size.x - pillar.end.x
		draw_texture_rect(_side, pillar, false)
	if _top != null:
		draw_texture_rect(_top, Rect2(0, 0, size.x, top_height), false)
	if _bottom != null:
		draw_texture_rect(_bottom, Rect2(0, size.y - bottom_height, size.x, bottom_height), false)
	for child in get_children():
		if child is not Button or not child.visible: continue
		var button: Rect2 = child.get_rect()
		var pressed := child == _highlighted
		var strip := Rect2(button.position + Vector2(2, 9), Vector2(button.size.x - 4, button.size.y - 18))
		if variant == "joey":
			if pressed: draw_style_box(_pressed_option, strip)
			var rule := _joey_rule_pressed if pressed else _joey_rule
			if rule != null:
				for y in [strip.position.y - 3, strip.end.y - 3]:
					draw_texture_rect(rule, Rect2(strip.position.x, y, strip.size.x, 6), false)
		else:
			draw_style_box(_pressed_option if pressed else _normal_option, strip)
