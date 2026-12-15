extends RefCounted
## Estilo visual compartido del launcher: tipografía egipcia, marcos de oro metálico forjado
## adaptados dinámicamente a la resolución real del viewport (PC 1080p/4K y teléfonos) y patrón egipcio.

const GOLD := Color(1.0, 0.85, 0.34)
const GOLD_LIGHT := Color(1.0, 0.97, 0.78)
const MODAL_TITLE_SIZE := 28

const TITLE_FONT_PATH := "res://assets/fonts/CinzelDecorative-Bold.ttf"
const EGYPT_ICONS := [
	"res://assets/icons/egypt/eye-of-horus.svg",
	"res://assets/icons/egypt/ankh.svg",
	"res://assets/icons/egypt/gold-scarab.svg",
	"res://assets/icons/egypt/great-pyramid.svg",
	"res://assets/icons/egypt/anubis.svg",
	"res://assets/icons/egypt/horus.svg",
	"res://assets/icons/egypt/djed-pillar.svg",
]

const PATTERN_GRID := 6
const PATTERN_TILE := 512 # potencia de dos exacta (512/1024/2048) para GL_REPEAT en cualquier GPU Android
const GOLD_TEXT_SHADER := preload("res://scenes/launcher/gold_text.gdshader")

static var _title_font: Font
static var _bold_font: Font
static var _style_cache := {}
static var _pattern_cache := {}


## Factor entero HiDPI según la altura física real de la ventana/pantalla (1x..4x).
static func ui_scale() -> int:
	if DisplayServer.get_name() == "headless":
		return 2
	var win := DisplayServer.window_get_size()
	var h := float(maxi(win.y, 600))
	return clampi(int(ceilf(h / 600.0)), 1, 4)


## StyleBox 9-slice adaptativo: genera y dibuja la textura a la densidad física actual del viewport
## sin mipmaps en el 9-slice (evita sangrado oscuro en los bordes laterales) y sin borrosidad.
class ForgedStyleBox extends StyleBox:
	@export var variant := "normal"
	@export var expand_margin_left := 0.0
	@export var expand_margin_right := 0.0
	@export var expand_margin_top := 0.0
	@export var expand_margin_bottom := 0.0

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		var s: int = LauncherStyleScript.ui_scale()
		var tex: ImageTexture = LauncherStyleScript.forged_texture(variant, s)
		if tex == null:
			return
		var draw_rect := Rect2(
			rect.position - Vector2(expand_margin_left, expand_margin_top),
			rect.size + Vector2(expand_margin_left + expand_margin_right, expand_margin_top + expand_margin_bottom)
		)
		var slice_logical := 20.0 if variant == "panel" else 14.0
		var margin := Vector2(slice_logical * float(s), slice_logical * float(s))
		var inv := 1.0 / float(s)
		RenderingServer.canvas_item_add_set_transform(to_canvas_item, Transform2D(0.0, Vector2(inv, inv), 0.0, draw_rect.position))
		RenderingServer.canvas_item_add_nine_patch(
			to_canvas_item,
			Rect2(Vector2.ZERO, draw_rect.size * float(s)),
			Rect2(Vector2.ZERO, tex.get_size()),
			tex.get_rid(),
			margin,
			margin,
			RenderingServer.NINE_PATCH_STRETCH,
			RenderingServer.NINE_PATCH_STRETCH,
			true
		)
		RenderingServer.canvas_item_add_set_transform(to_canvas_item, Transform2D.IDENTITY)


const LauncherStyleScript = preload("res://scenes/launcher/launcher_style.gd")


static func bold_ui_font() -> Font:
	if _bold_font != null:
		return _bold_font
	var fv := FontVariation.new()
	fv.base_font = ThemeDB.fallback_font
	fv.variation_embolden = 0.35
	_bold_font = fv
	return _bold_font


static func gold_text_material(font: Font, font_size: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GOLD_TEXT_SHADER
	update_gold_text_material(mat, font, font_size)
	return mat


static func update_gold_text_material(mat: ShaderMaterial, font: Font, font_size: int) -> void:
	var ascent := font.get_ascent(font_size)
	mat.set_shader_parameter("y_top", ascent * 0.22)
	mat.set_shader_parameter("y_bottom", ascent * 0.98)


## Medallón circular de oro metálico forjado generado por SDF analítico a resolución adaptativa.
static func medallion_texture(hot: bool, scale_override := 0) -> ImageTexture:
	var s := clampi(scale_override if scale_override > 0 else ui_scale(), 1, 4)
	var key := "medallion_%s_%d" % ["hot" if hot else "idle", s]
	if _style_cache.has(key):
		return _style_cache[key]
	var dim := 64 * s
	var img := Image.create_empty(dim, dim, false, Image.FORMAT_RGBA8)
	var center := Vector2(dim * 0.5, dim * 0.5)
	var outer_r := dim * 0.46
	var ring_w := 4.6 * float(s)
	var inner_r := outer_r - ring_w
	var dark_edge := Color(0.24, 0.14, 0.02, 1.0)
	var fill_top := Color(0.155, 0.095, 0.255, 1.0) if hot else Color(0.088, 0.056, 0.155, 1.0)
	var fill_bot := Color(0.080, 0.048, 0.145, 1.0) if hot else Color(0.044, 0.026, 0.085, 1.0)
	var bright := 1.16 if hot else 1.04
	var edge_w := 0.8 * float(s)
	var glint_scale := 1.1 / float(s)
	for y in dim:
		var vt := clampf((float(y) - (dim * 0.5 - outer_r)) / (outer_r * 2.0), 0.0, 1.0)
		var gold_col := _gold_gradient(vt, bright, 1.0)
		var fill_col := fill_top.lerp(fill_bot, vt)
		for x in dim:
			var p := Vector2(x + 0.5, y + 0.5) - center
			var dist := p.length()
			var d_out := dist - outer_r
			var outer_cov := clampf(0.5 - d_out, 0.0, 1.0)
			if outer_cov <= 0.001:
				continue
			var d_in := dist - inner_r
			var fill_cov := clampf(0.5 - d_in, 0.0, 1.0)
			var ring_cov := clampf(outer_cov - fill_cov, 0.0, 1.0)
			var edge_shade := clampf((-d_out) / edge_w, 0.0, 1.0)
			var bevel_col := dark_edge.lerp(gold_col, edge_shade)
			var inner_glint := clampf(1.0 - absf(d_in + 0.5 * float(s)) * glint_scale, 0.0, 1.0) * 0.34
			bevel_col = bevel_col.lerp(GOLD_LIGHT, inner_glint)
			var out_col := Color(0, 0, 0, 0)
			if fill_cov > 0.001:
				out_col = Color(fill_col.r, fill_col.g, fill_col.b, fill_cov)
			if ring_cov > 0.001:
				var total_a := ring_cov + out_col.a * (1.0 - ring_cov)
				if total_a > 0.001:
					out_col = Color(
						(bevel_col.r * ring_cov + out_col.r * out_col.a * (1.0 - ring_cov)) / total_a,
						(bevel_col.g * ring_cov + out_col.g * out_col.a * (1.0 - ring_cov)) / total_a,
						(bevel_col.b * ring_cov + out_col.b * out_col.a * (1.0 - ring_cov)) / total_a,
						total_a
					)
			img.set_pixel(x, y, out_col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_style_cache[key] = tex
	return tex


## Icono de cerrar (medallón circular dorado + X centrada). size_px=30 para Window, 96 para TextureButton.
static func close_medallion_texture(hot: bool, size_px := 30) -> ImageTexture:
	var key := "close_medallion_%s_%d" % ["hot" if hot else "idle", size_px]
	if _style_cache.has(key):
		return _style_cache[key]
	var base: Image = medallion_texture(hot, 2).get_image().duplicate()
	base.clear_mipmaps()
	base.convert(Image.FORMAT_RGBA8)
	var dim: int = base.get_width() # 128
	var col := GOLD_LIGHT if hot else GOLD
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#%s' stroke-width='2.3' stroke-linecap='round' stroke-linejoin='round'><line x1='18' y1='6' x2='6' y2='18'/><line x1='6' y1='6' x2='18' y2='18'/></svg>" % col.to_html(false)
	var x_img := Image.new()
	if x_img.load_svg_from_string(svg, 2.7) == OK:
		x_img.convert(Image.FORMAT_RGBA8)
		var ox := (dim - x_img.get_width()) / 2
		var oy := (dim - x_img.get_height()) / 2
		base.blend_rect(x_img, Rect2i(Vector2i.ZERO, x_img.get_size()), Vector2i(ox, oy))
	if size_px > 0 and size_px != dim:
		base.resize(size_px, size_px, Image.INTERPOLATE_LANCZOS)
	base.generate_mipmaps()
	var tex := ImageTexture.create_from_image(base)
	_style_cache[key] = tex
	return tex


## Filete decorativo reutilizable: dos líneas doradas que se desvanecen hacia fuera y rombo central.
static func make_rule(height := 14.0) -> Control:
	var rule := Control.new()
	rule.custom_minimum_size = Vector2(0, height)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.draw.connect(func() -> void:
		var mid := rule.size.x * 0.5
		var y := rule.size.y * 0.5
		var half := maxf(mid - 16.0, 24.0)
		for dir: float in [-1.0, 1.0]:
			rule.draw_polyline_colors(
				PackedVector2Array([Vector2(mid + dir * 10.0, y), Vector2(mid + dir * half, y)]),
				PackedColorArray([Color(GOLD, 0.85), Color(GOLD, 0.0)]), 1.6, true)
		var d := 5.0
		rule.draw_colored_polygon(PackedVector2Array([
			Vector2(mid, y - d), Vector2(mid + d, y), Vector2(mid, y + d), Vector2(mid - d, y)
		]), GOLD_LIGHT))
	return rule


static func title_font() -> Font:
	if _title_font != null:
		return _title_font
	if ResourceLoader.exists(TITLE_FONT_PATH):
		var loaded := ResourceLoader.load(TITLE_FONT_PATH)
		if loaded is FontFile:
			var font: FontFile = loaded.duplicate()
			font.fallbacks = [ThemeDB.fallback_font]
			_title_font = font
			return _title_font
		if loaded is Font:
			_title_font = loaded
			return _title_font
	_title_font = ThemeDB.fallback_font
	return _title_font


## Patrón egipcio potencia de dos exacta (512/1024/2048) con mipmaps para PC y cualquier GPU Android.
static func egypt_pattern_for_scale(scale_factor: int) -> ImageTexture:
	var pot_scale := 1 if scale_factor <= 1 else (2 if scale_factor <= 2 else 4)
	if OS.has_feature("mobile") and pot_scale > 2:
		pot_scale = 2
	if _pattern_cache.has(pot_scale):
		return _pattern_cache[pot_scale]
	var icons: Array[Image] = []
	var icon_px := 58 * pot_scale
	for path: String in EGYPT_ICONS:
		var img := _load_svg_image(path, icon_px)
		if img != null and not img.is_empty():
			icons.append(img)
	if icons.is_empty():
		return null
	var tile_px := PATTERN_TILE * pot_scale
	var cell_px := float(tile_px) / float(PATTERN_GRID)
	var tile := Image.create_empty(tile_px, tile_px, false, Image.FORMAT_RGBA8)
	var count := icons.size()
	for row in PATTERN_GRID:
		var shift_x := (cell_px * 0.5) if (row % 2 == 1) else 0.0
		for col in PATTERN_GRID:
			var icon: Image = icons[(col + row * 2) % count]
			var cx := int(roundf(fposmod(float(col) * cell_px + shift_x + cell_px * 0.5, float(tile_px))))
			var cy := int(roundf(float(row) * cell_px + cell_px * 0.5))
			var ox := cx - icon_px / 2
			var oy := cy - icon_px / 2
			_blit_wrapped(tile, icon, ox, oy)
	tile.generate_mipmaps()
	var tex := ImageTexture.create_from_image(tile)
	_pattern_cache[pot_scale] = tex
	return tex


static func egypt_pattern_scale(scale_factor: int) -> int:
	var pot_scale := 1 if scale_factor <= 1 else (2 if scale_factor <= 2 else 4)
	if OS.has_feature("mobile") and pot_scale > 2:
		pot_scale = 2
	return pot_scale


static func _load_svg_image(path: String, target_px: int) -> Image:
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is Texture2D:
			var img: Image = (res as Texture2D).get_image()
			if img != null and not img.is_empty():
				img.convert(Image.FORMAT_RGBA8)
				if img.get_width() != target_px or img.get_height() != target_px:
					img.resize(target_px, target_px, Image.INTERPOLATE_LANCZOS)
				return img
	if FileAccess.file_exists(path):
		var svg := FileAccess.get_file_as_string(path)
		var img := Image.new()
		if img.load_svg_from_string(svg, float(target_px) / 512.0) == OK and not img.is_empty():
			img.convert(Image.FORMAT_RGBA8)
			if img.get_width() != target_px or img.get_height() != target_px:
				img.resize(target_px, target_px, Image.INTERPOLATE_LANCZOS)
			return img
	return null


static func _blit_wrapped(dst: Image, src: Image, ox: int, oy: int) -> void:
	var tw := dst.get_width()
	var th := dst.get_height()
	var sw := src.get_width()
	var sh := src.get_height()
	for sy in sh:
		var dy := posmod(oy + sy, th)
		for sx in sw:
			var c := src.get_pixel(sx, sy)
			var mask := c.get_luminance() * c.a
			if mask <= 0.01:
				continue
			var dx := posmod(ox + sx, tw)
			dst.set_pixel(dx, dy, Color(1.0, 1.0, 1.0, mask))


## Devuelve un ForgedStyleBox adaptativo a la resolución real de pantalla.
static func forged_style(variant: String, pad_x := 16.0, pad_y := 8.0) -> ForgedStyleBox:
	var key := "%s:%.1f:%.1f" % [variant, pad_x, pad_y]
	if _style_cache.has(key):
		return _style_cache[key]
	var style := ForgedStyleBox.new()
	style.variant = variant
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	_style_cache[key] = style
	return style


static func forged_texture(variant: String, scale_factor: int) -> ImageTexture:
	var s := clampi(scale_factor, 1, 4)
	var key := "tex:%s:%d" % [variant, s]
	if _style_cache.has(key):
		return _style_cache[key]
	var tex := _build_forged_texture(variant, s)
	_style_cache[key] = tex
	return tex


static func _gold_gradient(t: float, brightness: float, saturation := 1.0) -> Color:
	var stops := [
		[0.00, Color(1.00, 0.99, 0.84)],
		[0.20, Color(1.00, 0.88, 0.40)],
		[0.50, Color(0.88, 0.65, 0.18)],
		[0.78, Color(0.72, 0.49, 0.12)],
		[1.00, Color(0.98, 0.82, 0.36)],
	]
	var ct := clampf(t, 0.0, 1.0)
	var col: Color = stops[-1][1]
	for i in stops.size() - 1:
		var t0: float = stops[i][0]
		var t1: float = stops[i + 1][0]
		if ct <= t1:
			var f := (ct - t0) / maxf(t1 - t0, 0.0001)
			col = (stops[i][1] as Color).lerp(stops[i + 1][1] as Color, f)
			break
	if saturation < 1.0:
		var lum := col.r * 0.299 + col.g * 0.587 + col.b * 0.114
		col = Color(lum, lum, lum).lerp(col, saturation)
	return Color(clampf(col.r * brightness, 0.0, 1.0), clampf(col.g * brightness, 0.0, 1.0), clampf(col.b * brightness, 0.0, 1.0), 1.0)


static func _sd_rounded_box(p: Vector2, half: Vector2, radius: float) -> float:
	var q := Vector2(absf(p.x), absf(p.y)) - half + Vector2(radius, radius)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius


static func _build_forged_texture(variant: String, s: int) -> ImageTexture:
	var is_panel := variant == "panel"
	# Franja central compacta (8 px lógicos) y SIN mipmaps: nunca se comprime ni sangra en los bordes laterales.
	var slice_logical := 20.0 if is_panel else 14.0
	var dim := int((slice_logical * 2.0 + 8.0) * float(s))
	var radius := (14.0 if is_panel else 10.0) * float(s)
	var border_w := (3.8 if is_panel else (2.6 if variant in ["control", "control_hot"] else 3.2)) * float(s)
	var fill_top := Color(0.088, 0.056, 0.150, 0.96)
	var fill_bot := Color(0.048, 0.030, 0.092, 0.97)
	var gold_bright := 1.04
	var gold_sat := 1.0
	var draw_fill := true
	var inner_line := is_panel

	match variant:
		"panel":
			fill_top = Color(0.075, 0.048, 0.135, 0.98)
			fill_bot = Color(0.042, 0.025, 0.082, 0.99)
			gold_bright = 1.08
		"hover":
			fill_top = Color(0.165, 0.100, 0.260, 0.98)
			fill_bot = Color(0.095, 0.058, 0.168, 0.98)
			gold_bright = 1.18
		"pressed":
			fill_top = Color(0.105, 0.065, 0.180, 0.98)
			fill_bot = Color(0.150, 0.092, 0.235, 0.98)
			gold_bright = 1.12
		"focus":
			draw_fill = false
			gold_bright = 1.18
		"disabled":
			fill_top = Color(0.055, 0.040, 0.085, 0.85)
			fill_bot = Color(0.038, 0.028, 0.062, 0.88)
			gold_bright = 0.56
			gold_sat = 0.55
		"accent":
			fill_top = Color(0.150, 0.090, 0.250, 0.97)
			fill_bot = Color(0.082, 0.050, 0.155, 0.98)
			gold_bright = 1.10
		"danger":
			fill_top = Color(0.265, 0.058, 0.078, 0.97)
			fill_bot = Color(0.150, 0.030, 0.044, 0.98)
			gold_bright = 1.02
		"danger_hover":
			fill_top = Color(0.355, 0.082, 0.102, 0.98)
			fill_bot = Color(0.205, 0.042, 0.058, 0.99)
			gold_bright = 1.16
		"control":
			fill_top = Color(0.058, 0.038, 0.105, 0.96)
			fill_bot = Color(0.038, 0.025, 0.074, 0.97)
			gold_bright = 0.98
		"control_hot":
			fill_top = Color(0.130, 0.082, 0.215, 0.98)
			fill_bot = Color(0.078, 0.048, 0.140, 0.98)
			gold_bright = 1.16

	var img := Image.create_empty(dim, dim, false, Image.FORMAT_RGBA8)
	var pad := 1.5 * float(s)
	var half := Vector2(dim * 0.5 - pad, dim * 0.5 - pad)
	var center := Vector2(dim * 0.5, dim * 0.5)
	var dark_edge := Color(0.24, 0.13, 0.02, 1.0)
	var inner_inset := 7.0 * float(s)
	var edge_w := 0.7 * float(s)
	var glint_scale := 1.3 / float(s)
	var hair_w := 0.75 * float(s)

	for y in dim:
		var vt := float(y) / float(dim - 1)
		var fill_col := fill_top.lerp(fill_bot, vt)
		var gold_col := _gold_gradient(vt, gold_bright, gold_sat)
		for x in dim:
			var p := Vector2(x + 0.5, y + 0.5) - center
			var d := _sd_rounded_box(p, half, radius)
			var outer_cov := clampf(0.5 - d, 0.0, 1.0)
			if outer_cov <= 0.001:
				continue
			var d_in := d + border_w
			var fill_cov := clampf(0.5 - d_in, 0.0, 1.0)
			var border_cov := clampf(outer_cov - fill_cov, 0.0, 1.0)
			var edge_shade := clampf((-d) / edge_w, 0.0, 1.0)
			var bevel_col := dark_edge.lerp(gold_col, edge_shade)
			var inner_glint := clampf(1.0 - absf(d_in + 0.4 * float(s)) * glint_scale, 0.0, 1.0) * 0.32
			bevel_col = bevel_col.lerp(GOLD_LIGHT, inner_glint)

			var out_col := Color(0, 0, 0, 0)
			if draw_fill and fill_cov > 0.001:
				var fcol := fill_col
				if inner_line:
					var d_hair := absf(d + inner_inset)
					if d_hair < hair_w:
						var hair_a := (1.0 - d_hair / hair_w) * 0.28
						fcol = fcol.lerp(GOLD, hair_a)
				out_col = Color(fcol.r, fcol.g, fcol.b, fcol.a * fill_cov)
			if border_cov > 0.001:
				var ba := border_cov
				var total_a := ba + out_col.a * (1.0 - ba)
				if total_a > 0.001:
					out_col = Color(
						(bevel_col.r * ba + out_col.r * out_col.a * (1.0 - ba)) / total_a,
						(bevel_col.g * ba + out_col.g * out_col.a * (1.0 - ba)) / total_a,
						(bevel_col.b * ba + out_col.b * out_col.a * (1.0 - ba)) / total_a,
						total_a
					)
			img.set_pixel(x, y, out_col)
	return ImageTexture.create_from_image(img)
