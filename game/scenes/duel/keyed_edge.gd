extends RefCounted
## Suaviza los bordes y mejora la nitidez de gráficos con color clave (alfa 0/255).
const SHADER := preload("res://scenes/duel/keyed_edge.gdshader")
const PREFIXES := ["duel_start_", "duel_win_", "duel_lose_", "duel_draw_"]
static var _material: ShaderMaterial

static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material

static func wants(name: String) -> bool:
	for prefix in PREFIXES:
		if name.begins_with(prefix): return true
	return false

static func is_keyed(texture: Texture2D) -> bool:
	return texture != null and bool(texture.get_meta("keyed_alpha", false))

static func apply(item: CanvasItem) -> void:
	if item != null and item.material == null: item.material = material()

static func apply_if_keyed(item: CanvasItem, texture: Texture2D = null) -> void:
	if item == null or item.material != null:
		return
	if item.texture_filter in [CanvasItem.TEXTURE_FILTER_NEAREST, CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS]:
		return
	var tex := texture
	if tex == null and item is Sprite2D:
		tex = (item as Sprite2D).texture
	elif tex == null and item is TextureRect:
		tex = (item as TextureRect).texture
	if is_keyed(tex):
		item.material = material()
