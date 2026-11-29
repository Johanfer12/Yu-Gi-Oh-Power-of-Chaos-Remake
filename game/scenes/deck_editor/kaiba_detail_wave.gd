extends RefCounted
## Kaiba 448a00: franjas de ocho líneas del panel de descripción.

const STARTS := [0, 600, 700]

var clock := 0
var bands: Array[Dictionary] = []


func tick(has_card: bool, right_held: bool, panel_height: int, text_height: int) -> void:
	bands.clear()
	if has_card:
		for start: int in STARTS:
			var age := clock - start
			if age <= 0 or age >= 511:
				continue
			var y := (panel_height - 8) * age / 512
			if y >= text_height - 8:
				continue
			var alpha := (DuelVisualMath.cos_fx((age + 64) % 256 - 128) * 112 >> 16) + 96
			var shifts := PackedInt32Array()
			for row in 8:
				shifts.append((UiRandom.draw() & 3) - 2)
			bands.append({"y": y, "alpha": alpha, "shifts": shifts})
		# 4490a2 consulta el botón derecho. El bucle exterior avanza otro tick.
		clock = (clock + int(not right_held)) % 1500
	clock += 1
