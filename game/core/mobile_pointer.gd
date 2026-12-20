extends CanvasLayer
## Manejo exclusivo de movil: menu de clics o toque corto/pulsacion larga.
var _menu: Panel = preload("res://core/mobile_duel_menu_frame.gd").new()
var _menu_committing := false
var _cancel_panel: Panel = preload("res://core/mobile_duel_menu_frame.gd").new()
var _cancel_button := Button.new()
var _cancel_variant := ""
var _cancel_committing := false
var _left := Button.new()
var _right := Button.new()
var _target := Vector2.ZERO
var _finger := -1
var _previous_emulation := true
var _pressed_button := MOUSE_BUTTON_NONE
var _dispatching := false
var _hold_time := 0.0
var _holding := false
var _attack_cancel_touch := false
var _chain_cancel_touch := false
var _start := Vector2.ZERO
var _generation := 0
var _pile_request := 0
var _action_label := Label.new()
var _actions: Array[int] = []
var _choices: Array[Button] = []
var _right_available := false
var _preparing := false
var _pending_release := false
var _tribute_hint := Label.new()
var _tribute_sprite := TextureRect.new()
var _deck_touch := false
var _drag_starting := false
var _pending_drop := false
var _selected_card := ""
var _touch_card := ""
var _scroll_axis := ""
var _scroll_kind := ""
var _scroll_node: Node
var _scrolling := false
var _scroll_last := Vector2.ZERO
var _scroll_amount := 0.0
const HOLD_SECONDS := 0.5
const ATTACK_ACTION_MASK := 1 << 2
const CANCEL_ATTACK_ACTION := 13
## Elegir la carta señalada cuando el juego pide una (tributo, objetivo, materiales).
const USE_ACTION := 14
## Volver al cuadro Si/No tras elegir activar trampa, magia rapida o cadena.
const CANCEL_CHAIN_ACTION := 15
const JOEY_VIEW_PILE_ACTION := 1 << 12
const JOEY_PILE_TIMEOUT_MS := 2500
const MENU_TEXT := {
	"s": ["Acciones", "Invocar", "Voltear", "Atacar", "Activar", "Colocar", "Poner en defensa", "Poner en ataque", "Robar", "Rendirse", "Fusión", "Especial en ataque", "Especial en defensa"],
	"e": ["Actions", "Summon", "Flip", "Attack", "Activate", "Set", "Switch to Defense", "Switch to Attack", "Draw", "Surrender", "Fusion", "Special in Attack", "Special in Defense"],
	"f": ["Actions", "Invoquer", "Retourner", "Attaquer", "Activer", "Poser", "Passer en Défense", "Passer en Attaque", "Piocher", "Abandonner", "Fusion", "Spéciale en Attaque", "Spéciale en Défense"],
	"g": ["Aktionen", "Beschwören", "Aufdecken", "Angreifen", "Aktivieren", "Setzen", "In Verteidigung", "In Angriff", "Ziehen", "Aufgeben", "Fusion", "Spezial in Angriff", "Spezial in Verteidigung"],
	"i": ["Azioni", "Evoca", "Scopri", "Attacca", "Attiva", "Posiziona", "Passa in Difesa", "Passa in Attacco", "Pesca", "Arrenditi", "Fusione", "Speciale in Attacco", "Speciale in Difesa"],
	"j": ["アクション", "召喚", "反転", "攻撃", "発動", "セット", "守備表示に変更", "攻撃表示に変更", "ドロー", "降参", "融合", "攻撃表示で特殊召喚", "守備表示で特殊召喚"],
}
const USE_TEXT := {
	"s": "Usar", "e": "Use", "f": "Utiliser", "g": "Verwenden", "i": "Usa", "j": "使用",
}
const CANCEL_ATTACK_TEXT := {
	"s": "Cancelar ataque", "e": "Cancel Attack", "f": "Annuler l’attaque",
	"g": "Angriff abbrechen", "i": "Annulla attacco", "j": "攻撃をキャンセル",
}
const CANCEL_TEXT := {
	"s": "Cancelar", "e": "Cancel", "f": "Annuler",
	"g": "Abbrechen", "i": "Annulla", "j": "キャンセル",
}

func _scene_point(point: Vector2) -> Vector2:
	return Game._screen.get_viewport().get_screen_transform().affine_inverse() * _physical(point)

func _viewport_point(scene_point: Vector2) -> Vector2:
	return get_tree().root.get_final_transform().affine_inverse() * (Game._screen.get_viewport().get_screen_transform() * scene_point)

func _has_right_action(point: Vector2) -> bool:
	var scene: Node = Game._screen
	if not is_instance_valid(scene): return false
	var script_path: String = scene.get_script().resource_path
	var local := _scene_point(point)
	if PlatformInput._normal_duel_active():
		if scene._duel == null or _target_selection(scene) or (not scene._waiting_for_player() and not _can_cancel_chain(scene)) or scene._visual.busy(): return false
		# Los botones Si/No y las fases se eligen directamente. El derecho alterna acciones de cartas.
		if not scene._duel.dialog_open.is_empty() or not scene._duel.list_open.is_empty(): return false
		var hit: Dictionary = scene._hit_card(local)
		return not hit.is_empty() and int(hit.get("p", -1)) == 0 and int(hit.get("loc", -1)) in [0, 5, 11]
	if script_path.ends_with("deck_editor.gd"):
		return scene._modal == null and (scene._button_at(local) == "filter_label" or not scene._hit_at(local).is_empty())
	return false

func _mode() -> String:
	return str(SaveData.data.get("launcher", {}).get("pointer_mode", "menu"))

func _process(delta: float) -> void:
	_update_tribute_hint()
	_update_cancel_button()
	if not _holding or _pressed_button != MOUSE_BUTTON_NONE or _scrolling or (_scroll_kind != "" and _scroll_kind != "bag"): return
	if _touch_card == "pile": return
	if _touch_card == "" and _deck_touch and _mode() == "menu": return
	# Gesture thresholds use real seconds even when gameplay simulation runs at 2x.
	_hold_time += delta / maxf(Engine.time_scale, 0.001)
	if _hold_time >= HOLD_SECONDS:
		_holding = false
		if _attack_cancel_touch:
			if _can_cancel_attack_at(_target):
				_dispatch_click.call_deferred(MOUSE_BUTTON_RIGHT, _target)
		elif _chain_cancel_touch:
			if _can_cancel_chain_at(_target):
				_dispatch_click.call_deferred(MOUSE_BUTTON_RIGHT, _target)
		elif _touch_card.begins_with("duel:") and _actions.size() > 2 and (_mode() == "hold" or _selected_card == _touch_card):
			_selected_card = ""
			_show_at(_target)
		elif _touch_card.begins_with("duel:") and _actions.size() == 2 and (_mode() == "hold" or _selected_card == _touch_card):
			_execute_action.call_deferred(5 if _actions.has(5) else _actions[1], _target)
		elif _touch_card != "" and _selected_card != _touch_card:
			_finish_card_tap(_target)
		elif _right_available: _dispatch_click.call_deferred(MOUSE_BUTTON_RIGHT, _target)

func _ready() -> void:
	layer = 100
	_tribute_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tribute_hint.add_theme_color_override("font_color", Color.WHITE)
	_tribute_hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	_tribute_hint.add_theme_constant_override("shadow_offset_x", 2)
	_tribute_hint.add_theme_constant_override("shadow_offset_y", 2)
	_tribute_hint.add_theme_font_size_override("font_size", 20)
	_tribute_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tribute_hint.hide()
	add_child(_tribute_hint)
	_tribute_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tribute_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tribute_sprite.hide()
	add_child(_tribute_sprite)
	_previous_emulation = Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch = false
	_menu.size = Vector2(264, 82)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.visible = false
	add_child(_menu)
	_action_label.position = Vector2(4, 2)
	_action_label.size = Vector2(256, 24)
	_action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_action_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(_action_label)
	_action_label.text = "Acciones"
	_choices.assign([_left, _right])
	for button in _choices:
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu.add_child(button)
	_cancel_panel.size = Vector2(164, 92)
	_cancel_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cancel_panel.visible = false
	add_child(_cancel_panel)
	_cancel_button.focus_mode = Control.FOCUS_NONE
	_cancel_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cancel_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_cancel_button.add_theme_font_size_override("font_size", 14)
	_cancel_button.add_theme_color_override("font_color", Color.WHITE)
	_cancel_button.add_theme_color_override("font_outline_color", Color("#141213"))
	_cancel_button.add_theme_constant_override("outline_size", 4)
	_cancel_panel.add_child(_cancel_button)

func _exit_tree() -> void:
	Input.emulate_mouse_from_touch = _previous_emulation
	_release()

func cancel() -> void:
	_menu_committing = false
	_cancel_committing = false
	_menu.hide()
	_cancel_panel.highlight(null)
	_cancel_panel.hide()
	_tribute_hint.hide()
	_tribute_sprite.hide()
	_selected_card = ""
	_touch_card = ""
	_scroll_kind = ""
	_scrolling = false
	_finger = -1
	_holding = false
	_attack_cancel_touch = false
	_chain_cancel_touch = false
	_preparing = false
	_drag_starting = false
	_generation += 1
	_release()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if event.index == _finger and _holding:
			if _touch_card == "pile": return
			_target = event.position
			if _scroll_drag(_target): return
			if _drag_starting: return
			if _pressed_button == MOUSE_BUTTON_NONE and _target.distance_to(_start) > 12:
				if _attack_cancel_touch or _chain_cancel_touch: _holding = false
				else: _begin_drag(_start)
				return
			_move_mouse(_target)
		return
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.canceled:
			cancel()
			return
		if not event.pressed:
			if event.index == _finger:
				_finger = -1
				if _scrolling:
					_scrolling = false
					_scroll_kind = ""
					_holding = false
					_selected_card = ""
					return
				_scroll_kind = ""
				if _drag_starting:
					_pending_drop = true
					return
				if _preparing:
					_pending_release = true
					return
				if _holding:
					_holding = false
					if _pressed_button == MOUSE_BUTTON_NONE:
						if _attack_cancel_touch:
							if _mode() == "menu" and _can_cancel_attack_at(_target):
								_actions.assign([CANCEL_ATTACK_ACTION])
								_show_at(_target)
						elif _chain_cancel_touch:
							if _mode() == "menu" and _can_cancel_chain_at(_target):
								_actions.assign([CANCEL_CHAIN_ACTION])
								_show_at(_target)
						elif _touch_card == "pile": _dispatch_click.call_deferred(MOUSE_BUTTON_LEFT, _start, _pile_request)
						elif _touch_card != "": _finish_card_tap(_target)
						elif _deck_touch and _mode() == "menu": _show_at(_target)
						else: _dispatch_click.call_deferred(MOUSE_BUTTON_LEFT, _target)
					else: _release()
			return
		if _dispatching or _preparing or (_finger != -1 and _finger != event.index): return
		_pile_request += 1
		_finger = event.index
		if _cancel_panel.visible and _cancel_panel.get_global_rect().has_point(event.position):
			_trigger_cancel_chain()
			return
		if _menu.visible:
			_choose(event.position)
			return
		if _card_pick_at(event.position):
			# Modo Menú: el toque muestra la carta en el panel y ofrece Usar; tocar fuera no elige.
			_actions.assign([USE_ACTION])
			_touch_card = ""
			_selected_card = ""
			_target = event.position
			_start = _target
			_move_mouse(_target)
			_show_at(_target)
			return
		_actions.clear()
		_attack_cancel_touch = _can_cancel_attack_at(event.position)
		_chain_cancel_touch = not _attack_cancel_touch and _can_cancel_chain_at(event.position)
		_touch_card = "" if _attack_cancel_touch or _chain_cancel_touch else _card_identity(event.position)
		if _touch_card in ["", "pile"]: _selected_card = ""
		_deck_touch = Game._screen.get_script().resource_path.ends_with("deck_editor.gd") and Game._screen._modal == null and not Game._screen._hit_at(_scene_point(event.position)).is_empty()
		_right_available = not _attack_cancel_touch and not _chain_cancel_touch and _has_right_action(event.position)
		_target = event.position
		_start = _target
		_hold_time = 0.0
		_pending_release = false
		_pending_drop = false
		_scroll_candidate(_target)
		_move_mouse(_target)
		if _touch_card == "pile":
			_holding = true
			return
		if _scroll_kind != "":
			_holding = true
			return
		if _right_available and PlatformInput._normal_duel_active():
			_prepare_card(_target)
			return
		_begin_touch(_target)
	elif event is InputEventMouseButton and (_menu.visible or (_cancel_panel.visible and _cancel_panel.get_global_rect().has_point(event.position))):
		get_viewport().set_input_as_handled()
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _cancel_panel.visible and _cancel_panel.get_global_rect().has_point(event.position):
				_trigger_cancel_chain()
			else:
				_choose(event.position)

func _prepare_card(point: Vector2) -> void:
	_preparing = true
	var generation := _generation
	# Dar tiempo a que el motor calcule las acciones de la carta recien senalada.
	await get_tree().create_timer(0.10).timeout
	if generation != _generation: return
	_preparing = false
	var mask: int = Game._screen._duel.m.u16(0xa1340a)
	var can_act := _has_right_action(point)
	_right_available = can_act and mask != 0 and (_mode() == "menu" or (mask & (mask - 1)) != 0)
	_actions.clear()
	var scene: Node = Game._screen
	# Con un único atacante legal, el primer toque ya elige Atacar.
	if can_act and mask == ATTACK_ACTION_MASK and (scene._duel.m.u16(0xa133f2) & 15) == 6 \
			and scene._visual._battle.state == 1 and scene._attackers_available() == 1:
		_touch_card = ""
		_selected_card = ""
		_right_available = false
	if _right_available:
		var d = Game._screen._duel
		var ordered: Array[int] = []
		var action_count := 13 if Game.current_game == "joey" else 12
		for i in action_count:
			var action: int = d.m.u8(0x59df1c + i * 4)
			if action < 12 and (mask & (1 << action)) != 0: ordered.append(action + 1)
		var first := ordered.find(d.cursor_action)
		for i in ordered.size(): _actions.append(ordered[(maxi(0, first) + i) % ordered.size()])
	_begin_touch(point)

func _begin_touch(point: Vector2) -> void:
	if _attack_cancel_touch or _chain_cancel_touch:
		_holding = true
	elif _touch_card != "":
		_holding = true
		if _pending_release:
			_holding = false
			_finish_card_tap(point)
	elif _deck_touch:
		# Esperar movimiento antes de abrir opciones; el arrastre tiene prioridad en ambos modos.
		_holding = true
	elif not _right_available:
		_holding = true
		_press(MOUSE_BUTTON_LEFT, _target)
		if _pending_release:
			_holding = false
			_release()
	elif _mode() == "hold":
		_holding = true
		if _pending_release:
			_holding = false
			_dispatch_click.call_deferred(MOUSE_BUTTON_LEFT, point)
	else: _show_at(point)

func _begin_drag(start: Vector2) -> void:
	var generation := _generation
	_drag_starting = true
	_menu.hide()
	_press(MOUSE_BUTTON_LEFT, start)
	# El editor toma la carta al siguiente tick: no mover el raton al destino antes de agarrarla.
	await get_tree().create_timer(2.0 / NativeClock.HZ).timeout
	if generation != _generation: return
	_drag_starting = false
	_move_mouse(_target)
	if _pending_drop:
		_holding = false
		_release(_target)


func _show_at(point: Vector2) -> void:
	_target = point
	var count := 2 if _actions.is_empty() else _actions.size()
	var duel := not _actions.is_empty()
	var columns := mini(count, 2)
	var width := (180 if columns == 1 else 276) if duel else 360
	var top := 49 if duel else 28
	var pad := 17 if duel and Game.current_game == "yugi" else (14 if duel else 4)
	var gap := 6 if duel else 4
	var button_width := (width - 2 * pad - gap * (columns - 1)) / columns
	var labels: Array = MENU_TEXT.get(Assets.lang, MENU_TEXT["e"])
	_menu.configure(Game.current_game if duel else "")
	_action_label.text = labels[0] if duel else "Acciones"
	_action_label.position = Vector2(4, 21 if duel else 2)
	_action_label.add_theme_color_override("font_color", _menu.ink())
	_action_label.add_theme_font_size_override("font_size", 16)
	_action_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_action_label.add_theme_constant_override("shadow_offset_y", 1)
	var blank := StyleBoxEmpty.new()
	while _choices.size() < count:
		var extra := Button.new()
		extra.focus_mode = Control.FOCUS_NONE
		extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_menu.add_child(extra)
		_choices.append(extra)
	_menu.size = Vector2(width, top + 56 * int(ceil(count / 2.0)) + (21 if duel else 2))
	_action_label.size.x = width - 8
	for i in _choices.size():
		var button := _choices[i]
		button.visible = i < count
		button.position = Vector2(pad + (button_width + gap) * (i % columns), top + 56 * int(i / columns))
		var full_row := duel and columns == 2 and count % 2 == 1 and i == count - 1
		button.size = Vector2(width - 2 * pad if full_row else button_width, 50 if duel else 52)
		button.add_theme_font_size_override("font_size", 14)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if duel else TextServer.AUTOWRAP_OFF
		if duel:
			button.add_theme_stylebox_override("normal", blank)
			button.add_theme_color_override("font_color", Color.WHITE)
			button.add_theme_color_override("font_outline_color", Color("#141213"))
			button.add_theme_constant_override("outline_size", 4)
		else:
			button.remove_theme_stylebox_override("normal")
			button.remove_theme_color_override("font_color")
			button.remove_theme_color_override("font_outline_color")
			button.remove_theme_constant_override("outline_size")
		if i < _actions.size():
			var action := _actions[i]
			if action == CANCEL_ATTACK_ACTION: button.text = CANCEL_ATTACK_TEXT.get(Assets.lang, CANCEL_ATTACK_TEXT["e"])
			elif action == CANCEL_CHAIN_ACTION: button.text = CANCEL_TEXT.get(Assets.lang, CANCEL_TEXT["e"])
			elif action == USE_ACTION: button.text = USE_TEXT.get(Assets.lang, USE_TEXT["e"])
			else: button.text = labels[action]
		else:
			button.text = "Clic" if i == 0 else "Clic derecho"
		if _actions.is_empty() and Game._screen.get_script().resource_path.ends_with("deck_editor.gd"):
			button.text = "Seleccionar" if i == 0 else "Soltar selección" if Game._screen._held != 0 else "Ordenar"
			if Game._screen._button_at(_scene_point(point)) == "filter_label": button.text = "Siguiente filtro" if i == 0 else "Filtro anterior"
	var bounds := get_viewport().get_visible_rect()
	var x := clampf(point.x - _menu.size.x * 0.5, bounds.position.x + 4, bounds.end.x - _menu.size.x - 4)
	var above := point.y
	var below := point.y
	if duel:
		var scene: Node = Game._screen
		var hit: Dictionary = scene._hit_card(_scene_point(point))
		if not hit.is_empty():
			var camera: Transform2D = get_tree().root.get_final_transform().affine_inverse() * scene.get_viewport().get_screen_transform()
			var card: Rect2 = hit["rect"]
			above = (camera * card.position).y
			below = (camera * card.end).y
			# Las cartas de la mano se elevan al señalarlas.
			if hit.get("loc", -1) == DuelMem.LOC_HAND: above -= 18
	var y := above - _menu.size.y - 12
	if y < bounds.position.y + 4: y = below + 12
	y = clampf(y, bounds.position.y + 4, bounds.end.y - _menu.size.y - 4)
	_menu.position = Vector2(x, y)
	_menu.show()
	# La opcion elegida selecciona y ejecuta la accion nativa en un solo paso.
	_move_mouse(point)

func _choose(point: Vector2) -> void:
	if _menu_committing: return
	var chosen := -1
	for i in _choices.size():
		if _choices[i].visible and _choices[i].get_global_rect().has_point(point): chosen = i
	if chosen < 0:
		_menu.hide()
		return
	if chosen < _actions.size():
		var generation := _generation
		_menu_committing = true
		_menu.highlight(_choices[chosen])
		await get_tree().create_timer(0.075, true, false, true).timeout
		if generation != _generation: return
		_menu_committing = false
		_menu.highlight(null)
	_menu.hide()
	if chosen < _actions.size(): _execute_action.call_deferred(_actions[chosen], _target)
	else: _dispatch_click.call_deferred(MOUSE_BUTTON_LEFT if chosen == 0 else MOUSE_BUTTON_RIGHT, _target)

func _execute_action(action: int, point: Vector2) -> void:
	_selected_card = ""
	if action == CANCEL_ATTACK_ACTION:
		if _can_cancel_attack_at(point):
			_dispatch_click(MOUSE_BUTTON_RIGHT, point)
		return
	if action == CANCEL_CHAIN_ACTION:
		if _can_cancel_chain_at(point):
			_dispatch_click(MOUSE_BUTTON_RIGHT, point)
		return
	if action == USE_ACTION:
		_dispatch_click(MOUSE_BUTTON_LEFT, point)
		return
	var generation := _generation
	_dispatching = true
	_move_mouse(point)
	var d = Game._screen._duel
	for attempt in 13:
		if generation != _generation: break
		if d.cursor_action == action:
			# El derecho solo selecciona en el original; el izquierdo ejecuta sin otra interaccion.
			_press(MOUSE_BUTTON_LEFT, point)
			await get_tree().create_timer(2.0 / NativeClock.HZ).timeout
			_release(point)
			break
		var previous: int = d.cursor_action
		_press(MOUSE_BUTTON_RIGHT, point)
		await get_tree().create_timer(2.0 / NativeClock.HZ).timeout
		_release(point)
		var deadline := Time.get_ticks_msec() + 1000
		while generation == _generation and d.cursor_action == previous and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		if d.cursor_action == previous: break
	_dispatching = false

func _physical(point: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * point

func _move_mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = _physical(point)
	motion.global_position = motion.position
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if _pressed_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT if _pressed_button == MOUSE_BUTTON_RIGHT else 0
	Input.parse_input_event(motion)

func _dispatch_click(button: MouseButton, point: Vector2, pile_request := -1) -> void:
	var generation := _generation
	var joey_pile := pile_request >= 0 and Game.current_game == "joey"
	if joey_pile and pile_request != _pile_request: return
	_dispatching = not joey_pile
	_move_mouse(point)
	if pile_request >= 0:
		await get_tree().create_timer(2.0 / NativeClock.HZ).timeout
		if joey_pile:
			# 5a0150 ofrece Rendirse al pulsar el propio mazo. Exigir antes
			# la acción de consulta impide que llegue ese primer clic.
			var scene: Node = Game._screen
			if not is_instance_valid(scene) or not PlatformInput._normal_duel_active(): return
			var hit: Dictionary = scene._hit_card(_scene_point(point))
			var own_deck: bool = hit.get("p", -1) == 0 and hit.get("loc", -1) == 13
			# 5a0010 ofrece la consulta al acabar todos los objetos de la jugada.
			var deadline := Time.get_ticks_msec() + JOEY_PILE_TIMEOUT_MS
			while generation == _generation and pile_request == _pile_request:
				scene = Game._screen
				if not is_instance_valid(scene) or not PlatformInput._normal_duel_active(): return
				if not scene._visual.busy() and scene._waiting_for_player() \
						and (own_deck or (scene._duel.m.u16(0xa1340a) & JOEY_VIEW_PILE_ACTION) != 0):
					break
				if Time.get_ticks_msec() >= deadline: return
				await get_tree().process_frame
			if generation != _generation or pile_request != _pile_request: return
	else:
		await get_tree().process_frame
	if generation != _generation:
		_dispatching = false
		return
	_dispatching = true
	_press(button, point)
	await get_tree().process_frame
	_release(point)
	_dispatching = false

func _press(button: MouseButton, point: Vector2) -> void:
	_pressed_button = button
	var press := InputEventMouseButton.new()
	press.position = _physical(point)
	press.global_position = press.position
	press.button_index = button
	press.button_mask = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	press.pressed = true
	press.set_meta("platform_touch", true)
	Input.parse_input_event(press)

func _release(point: Vector2 = _target) -> void:
	if _pressed_button == MOUSE_BUTTON_NONE: return
	var release := InputEventMouseButton.new()
	release.position = _physical(point)
	release.global_position = release.position
	release.button_index = _pressed_button
	release.pressed = false
	release.set_meta("platform_touch", true)
	Input.parse_input_event(release)
	_pressed_button = MOUSE_BUTTON_NONE


# Solo regiones desplazables: el resto conserva clic, opciones y arrastre.
func _scroll_candidate(point: Vector2) -> void:
	_scroll_kind = ""
	_scroll_node = null
	_scrolling = false
	_scroll_amount = 0.0
	_scroll_axis = ""
	_scroll_last = _scene_point(point)
	var scene: Node = Game._screen
	var path: String = scene.get_script().resource_path
	var local := _scroll_last
	if path.ends_with("deck_editor.gd"):
		if is_instance_valid(scene._modal):
			if scene._modal.get_script().resource_path.ends_with("deck_warning_dialog.gd"):
				var body: Control = scene._modal._body.get_parent()
				if body.get_global_rect().has_point(local):
					_scroll_kind = "bar"
					_scroll_node = scene._modal._scroll
			elif scene._modal.get_script().resource_path.ends_with("deck_file_dialog.gd") and scene._modal._list_rect.has_point(local - scene._modal.position):
				_scroll_kind = "files"
				_scroll_node = scene._modal
			return
		if local.x < 224 and local.y >= 370 and is_instance_valid(scene._detail_scroll):
			_scroll_kind = "bar"
			_scroll_node = scene._detail_scroll
		elif not scene._swap and scene._zone_at(local) == scene.BAG and scene._button_at(local) == "":
			_scroll_kind = "bag"
			_scroll_node = scene
	elif path.ends_with("card_list.gd"):
		if scene._text_clip.get_rect().has_point(local):
			if scene.has_method("_scroll_text"):
				_scroll_kind = "text"
				_scroll_node = scene
			else:
				_scroll_kind = "bar"
				_scroll_node = scene._scroll
		elif scene.has_method("_hit_slot"):
			if scene._hit_slot(local) != -1:
				_scroll_kind = "pages"
				_scroll_node = scene
		elif scene._hit(Vector2i(local)) >= 0 and scene._hit(Vector2i(local)) < scene.PER_PAGE:
			_scroll_kind = "pages"
			_scroll_node = scene
	elif PlatformInput._normal_duel_active() and is_instance_valid(scene._list_window):
		var list: Node = scene._list_window
		if list.has_scroll and Rect2(Vector2(list.center) - Vector2(list.size) / 2, Vector2(list.size)).has_point(local):
			_scroll_kind = "list"
			_scroll_node = list
	if _scroll_kind == "":
		_scroll_node = _scroll_control(scene, local)
		if _scroll_node != null: _scroll_kind = "control"

func _scroll_control(node: Node, point: Vector2) -> Node:
	for child in node.get_children():
		var found := _scroll_control(child, point)
		if found != null: return found
	if node is ScrollContainer and node.is_visible_in_tree() and node.get_global_rect().has_point(point): return node
	return null

func _scroll_drag(point: Vector2) -> bool:
	if _scroll_kind == "" or not is_instance_valid(_scroll_node): return false
	var local := _scene_point(point)
	var distance := local - _scene_point(_start)
	var horizontal := _scroll_kind in ["pages", "list"]
	if not _scrolling:
		if distance.length() < 12: return true
		# En bolsa, gesto vertical recorre la lista; horizontal arrastra la carta.
		if _scroll_kind == "bag" and absf(distance.x) > absf(distance.y):
			_scroll_kind = ""
			return false
		_scrolling = true
		_selected_card = ""
		_scroll_axis = "x" if horizontal and absf(distance.x) > absf(distance.y) else "y"
		_menu.hide()
		_release()
	var delta := _scroll_last - local
	_scroll_last = local
	match _scroll_kind:
		"bar", "control":
			_scroll_amount += delta.y
			var pixels := int(_scroll_amount)
			_scroll_amount -= pixels
			if _scroll_kind == "bar": _scroll_node.set_value(_scroll_node.value + pixels)
			else: _scroll_node.scroll_vertical += pixels
		"text": _scroll_node._scroll_text(delta.y)
		_:
			_scroll_amount += delta.x if _scroll_axis == "x" else delta.y
			var pitch := 80.0 if _scroll_kind == "pages" else 32.0
			while absf(_scroll_amount) >= pitch:
				var step := 1 if _scroll_amount > 0 else -1
				_scroll_amount -= step * pitch
				if _scroll_kind == "pages":
					if _scroll_node.has_method("_turn_page"): _scroll_node._turn_page(step)
					else:
						var page := clampi(_scroll_node._page + step, 0, maxi(0, _scroll_node._pages - 1))
						if page != _scroll_node._page: _scroll_node._set_page(page, step > 0)
				elif _scroll_kind == "bag": _scroll_node._trunk_scroll = clampi(_scroll_node._trunk_scroll + step, 0, maxi(0, _scroll_node._view.size() - _scroll_node.TRUNK_ROWS))
				elif _scroll_kind == "files":
					_scroll_node._scroll = clampi(_scroll_node._scroll + step, 0, maxi(0, _scroll_node._files.size() - _scroll_node._visible_rows()))
					_scroll_node.queue_redraw()
				else:
					_scroll_node.row = clampi(_scroll_node.row + step, _scroll_node.row_min, _scroll_node.row_max)
					_scroll_node.queue_redraw()
	return true


func _card_identity(point: Vector2) -> String:
	var scene: Node = Game._screen
	var path: String = scene.get_script().resource_path
	var at := _scene_point(point)
	if path.ends_with("deck_editor.gd") and scene._modal == null:
		var hit: Dictionary = scene._hit_at(at)
		if not hit.is_empty(): return "deck:%s" % hit["key"]
	if PlatformInput._normal_duel_active() and scene._duel != null and scene._duel.dialog_open.is_empty() and scene._duel.list_open.is_empty() and not _target_selection(scene):
		var hit: Dictionary = scene._hit_card(at)
		if not hit.is_empty():
			if int(hit["loc"]) >= 12: return "pile"
			if scene._visual._battle.state == 3 and hit["p"] == 1 and hit["loc"] == 0 and not hit["known"]:
				return ""
			return "duel:%s:%s:%s:%s" % [hit["p"], hit["loc"], hit["i"], hit["id"]]
	return ""

func _finish_card_tap(point: Vector2) -> void:
	if _touch_card.begins_with("duel:") and _right_available and not _actions.is_empty() and _mode() == "menu":
		_selected_card = ""
		_show_at(point)
		return
	if _selected_card != _touch_card:
		_selected_card = _touch_card
		var scene: Node = Game._screen
		if _deck_touch:
			var hit: Dictionary = scene._hit_at(_scene_point(point))
			if not hit.is_empty(): scene._show_detail(CardDB.by_id(scene._key_id(hit["key"])))
		return
	if _touch_card.begins_with("duel:") and not _actions.is_empty():
		_execute_action.call_deferred(1 if _actions.has(1) else _actions[0], point)
	else: _dispatch_click.call_deferred(MOUSE_BUTTON_LEFT, point)



## Modo Menú y el juego pide elegir una carta del tablero o de la mano: tributos, objetivos de
## una acción ya elegida (_target_selection) o las ventanas de descarte/materiales (tipos 8/9).
func _card_pick_at(point: Vector2) -> bool:
	if _mode() != "menu" or not PlatformInput._normal_duel_active(): return false
	var scene: Node = Game._screen
	if scene._duel == null or not scene._duel.list_open.is_empty(): return false
	var dialog: Dictionary = scene._duel.dialog_open
	if dialog.is_empty():
		if not _target_selection(scene) or not scene._waiting_for_player() or scene._visual.busy(): return false
		# El objetivo del ataque se elige con un toque; mantener o retocar el atacante lo cancela.
		if int(scene._visual._battle.get("state", 0)) == 3: return false
	elif int(dialog.get("type", -1)) not in [8, 9] or not is_instance_valid(scene._dialog_box) or scene._dialog_box._t != 0:
		return false
	var hit: Dictionary = scene._hit_card(_scene_point(point))
	return not hit.is_empty() and int(hit.get("loc", 99)) < 12


func _material_selection(scene: Node) -> bool:
	if scene._duel == null: return false
	var action: int = scene._duel.m.u32(0xa13408)
	return (action & 2) != 0


## Sacrificios o el objetivo de una accion ya elegida, como el monstruo a equipar: el toque es
## un clic izquierdo directo. 0x53a1a0 deja 0xa1340c en 0/1 mientras se elige la accion de la
## carta y lo sube a 2 al ejecutarla; vuelve a 0 en reposo (el paso 0xa1340d se conserva).
## Seleccionar primero y ejecutar "Activar" pulsaba el derecho, que cancela y vuelve a
## preguntar (issue 4).
func _target_selection(scene: Node) -> bool:
	if scene._duel == null: return false
	return _material_selection(scene) or scene._duel.m.u8(0xa1340c) >= 2


func _can_cancel_attack_at(point: Vector2) -> bool:
	if not PlatformInput._normal_duel_active(): return false
	var scene: Node = Game._screen
	if scene._duel == null or not scene._duel.dialog_open.is_empty() or not scene._duel.list_open.is_empty(): return false
	var battle: Dictionary = scene._visual._battle
	if battle.state != 3 or battle.p != 0: return false
	var hit: Dictionary = scene._hit_card(_scene_point(point))
	return not hit.is_empty() and hit.p == 0 and hit.loc == 0 and hit.i == battle.zone


func _can_cancel_chain(scene: Node) -> bool:
	return is_instance_valid(scene) and PlatformInput._normal_duel_active() and scene._duel != null \
		and not scene._finished and not scene._visual.busy() and scene._dialog_box == null \
		and scene._duel.chain_prompt_selecting()


func _can_cancel_chain_at(point: Vector2) -> bool:
	var scene: Node = Game._screen
	return _can_cancel_chain(scene) and scene._hit_card(_scene_point(point)).is_empty()


func _trigger_cancel_chain() -> void:
	if _cancel_committing or _menu_committing: return
	_menu.hide()
	var generation := _generation
	_cancel_committing = true
	_cancel_panel.highlight(_cancel_button)
	await get_tree().create_timer(0.075, true, false, true).timeout
	if generation != _generation: return
	_cancel_committing = false
	_cancel_panel.highlight(null)
	_cancel_panel.hide()
	if _can_cancel_chain(Game._screen):
		_dispatch_click.call_deferred(MOUSE_BUTTON_RIGHT, _viewport_point(Vector2(4, 4)))


func _update_cancel_button() -> void:
	var scene: Node = Game._screen
	if not _can_cancel_chain(scene):
		if not _cancel_committing:
			_cancel_panel.highlight(null)
			_cancel_panel.hide()
		return
	if _cancel_variant != scene.game:
		_cancel_variant = scene.game
		_cancel_panel.configure(_cancel_variant)
	var pad := 17 if scene.game == "yugi" else 14
	_cancel_panel.size = Vector2(164, 92)
	_cancel_button.position = Vector2(pad, 21)
	_cancel_button.size = Vector2(_cancel_panel.size.x - 2 * pad, 50)
	_cancel_button.text = CANCEL_TEXT.get(Assets.lang, CANCEL_TEXT["e"])
	var bounds := get_viewport().get_visible_rect()
	_cancel_panel.position = Vector2(bounds.end.x - _cancel_panel.size.x - 10, bounds.position.y + 8)
	_cancel_panel.show()

func _update_tribute_hint() -> void:
	_tribute_hint.hide()
	_tribute_sprite.hide()
	var scene: Node = Game._screen
	if not is_instance_valid(scene) or not PlatformInput._normal_duel_active() or scene._duel == null: return
	var d = scene._duel
	var action: int = d.m.u32(0xa13408)
	if not _material_selection(scene) or ((action >> 2) & 15) not in [0, 4] or not d.dialog_open.is_empty(): return
	# Colocar o activar magia/trampa también usa el paso 2 del selector compartido.
	# El aviso es para un monstruo de la mano local que requiere sacrificios.
	if d.m.u8(0xa1340f) != (DuelMem.LOC_HAND << 1) or (d.m.u16(0xa133f2) & 1) != 0: return
	var card_index: int = d.m.u16(0xa13404)
	if card_index == 0: return
	var level: int = d.f4457d0(card_index)
	if level <= 4: return
	var state: int = d.m.u8(0xa1340d)
	if state not in [2, 3, 4, 5, 10, 11]: return
	# dlgs 3/4 piden el primer y segundo tributo. El 5 pide el único.
	var message := 5 if state in [10, 11] else (3 if state in [2, 3] else 4)
	_tribute_hint.text = scene._dialog_text({"msg": message}, false)
	var bounds := get_viewport().get_visible_rect()
	_tribute_hint.position = bounds.position + Vector2(4, 8)
	_tribute_hint.size = Vector2(bounds.size.x - 8, 36)
	if level <= 6:
		var texture := Assets.texture("%s/duel/help/help01_?.yga" % scene.game)
		if texture != null:
			_tribute_sprite.texture = texture
			_tribute_sprite.position = _tribute_hint.position
			_tribute_sprite.size = Vector2(_tribute_hint.size.x, texture.get_height())
			_tribute_sprite.show()
			_tribute_hint.position.y += _tribute_sprite.size.y
	_tribute_hint.visible = not _tribute_hint.text.is_empty()
