extends Button

signal sync_required

const Store := preload("res://core/duel_checkpoint_store.gd")
const DialogTheme := preload("res://scenes/launcher/dialog_theme.gd")
const RIVALS := {"yugi": "Yugi", "kaiba": "Kaiba", "joey": "Joey"}
var _saved := {}
var _discard := ConfirmationDialog.new()
var _open_game := Callable()


func _ready() -> void:
	name = "ContinueDuel"
	theme = DialogTheme.theme()
	custom_minimum_size = Vector2(264, 58)
	_saved = Store.read(Paths.save_dir)
	refresh()
	pressed.connect(_resume)
	DialogTheme.apply(_discard, true)
	_discard.unresizable = true
	# El Window incrustado debe terminar su señal y perder el foco antes de
	# iniciar el fundido que retira todo el selector y cambia el viewport.
	_discard.confirmed.connect(_confirm_discard, CONNECT_DEFERRED)
	_discard.canceled.connect(func() -> void: _open_game = Callable())
	add_child(_discard)
	# Drive puede traer el duelo de otro dispositivo o retirarlo si allí terminó.
	CloudSync.files_replaced.connect(_reload_saved)
	# Al importar otra partida se archiva el duelo anterior antes del guardado.
	SaveData.saved.connect(refresh)
	if Paths.has_data():
		CloudSync.start_launcher_sync()


func _reload_saved() -> void:
	_saved = Store.read(Paths.save_dir)
	refresh()


func _resume() -> void:
	refresh()
	if not disabled and not _saved.is_empty() and can_enter_game():
		disabled = true
		Game.resume_duel(_saved)


func can_enter_game() -> bool:
	if not CloudSync.blocks_game_entry():
		return true
	sync_required.emit()
	return false


func refresh() -> void:
	if not _saved.is_empty() and not Store.exists(Paths.save_dir):
		_saved = {}
	visible = not _saved.is_empty() and Paths.has_game(_saved.game)
	if visible:
		var title := "Continuar" if Assets.lang == "s" else "Continue"
		var you := "Tú" if Assets.lang == "s" else "You"
		if str(_saved.get("stage", "")) in ["swap", "janken"]:
			var wins := 0
			var losses := 0
			for result in _saved.match[2]:
				var code := int(result) & 3
				if code == 1:
					wins += 1
				elif code == 2:
					losses += 1
			text = "%s (Match)\n%s: %d    %s: %d" % [title, you, wins, RIVALS[_saved.game], losses]
		else:
			text = "%s\n%s: %d LP    %s: %d LP" % [title, you, _saved.lp[0], RIVALS[_saved.game], _saved.lp[1]]


func choose_game(open_game: Callable) -> void:
	if not can_enter_game():
		return
	refresh()
	if _saved.is_empty():
		open_game.call()
		return
	if _discard.visible:
		return
	_open_game = open_game
	var spanish := Assets.lang == "s"
	_discard.title = "Duelo en curso" if spanish else "Duel in progress"
	_discard.dialog_text = ("Si eliges un juego, perderás el duelo en curso.\n¿Quieres seguir?" if spanish
			else "Choosing a game will discard the duel in progress.\nDo you want to proceed?")
	_discard.ok_button_text = "Descartar duelo" if spanish else "Discard duel"
	_discard.cancel_button_text = "Cancelar" if spanish else "Cancel"
	_discard.popup_centered(Vector2i(480, 126))
	_discard.get_cancel_button().grab_focus()


func _confirm_discard() -> void:
	var open_game := _open_game
	_open_game = Callable()
	if not open_game.is_valid() or not can_enter_game():
		return
	if Store.clear(Paths.save_dir) != OK:
		var dialog := AcceptDialog.new()
		dialog.title = _discard.title
		dialog.dialog_text = ("No se pudo descartar el duelo en curso." if Assets.lang == "s"
				else "The duel in progress could not be discarded.")
		DialogTheme.apply(dialog)
		add_child(dialog)
		dialog.confirmed.connect(dialog.queue_free)
		dialog.canceled.connect(dialog.queue_free)
		dialog.popup_centered.call_deferred(Vector2i(430, 108))
		return
	_saved = {}
	hide()
	CloudSync.sync_now(false) # el descarte retira también la copia de Drive
	open_game.call()
