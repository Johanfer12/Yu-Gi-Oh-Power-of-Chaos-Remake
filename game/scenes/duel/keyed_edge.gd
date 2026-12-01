extends RefCounted
## Suaviza los bordes de gráficos con color clave (cartel de inicio/fin, cifras de daño).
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

static func apply(item: CanvasItem) -> void:
	if item != null and item.material == null: item.material = material()
