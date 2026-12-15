extends AcceptDialog
## Ventana de Google Drive del selector: vincular, sincronizar, desconectar y elegir partida
## cuando este dispositivo y Drive cambiaron por separado.

const LauncherStyle = preload("res://scenes/launcher/launcher_style.gd")
var _buttons: Array[Button] = []
var _copied_code := ""
var _body := VBoxContainer.new()
var _message := Label.new()


func _ready() -> void:
	title = "GOOGLE DRIVE"
	min_size = Vector2i(490, 0)
	max_size = Vector2i(560, 480)
	wrap_controls = true
	_body.add_theme_constant_override("separation", 12)
	_body.add_child(LauncherStyle.make_rule(10.0))
	_message.custom_minimum_size = Vector2(440, 0)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(_message)
	add_child(_body)
	CloudSync.changed.connect(_refresh)
	custom_action.connect(_action)
	about_to_popup.connect(_refresh)


func _refresh() -> void:
	for button in _buttons:
		remove_button(button)
		button.queue_free()
	_buttons.clear()
	var spanish := Assets.lang == "s"
	get_ok_button().text = "Cerrar" if spanish else "Close"
	var lines := PackedStringArray()
	var localized_detail := CloudSync.detail.split(" / ", true, 1)
	var detail := localized_detail[1] if not spanish and localized_detail.size() > 1 else localized_detail[0]
	if not CloudSync.available():
		lines.append("Google Drive no está disponible en esta versión." if spanish
				else "Google Drive is unavailable in this build.")
		if CloudSync.linked():
			if CloudSync.can_play_offline():
				lines.append("Puedes jugar con la partida guardada en este dispositivo." if spanish
						else "You can play using the save on this device.")
				_add("Jugar sin conexión" if spanish else "Play offline", "offline")
			_add("Desconectar" if spanish else "Disconnect", "unlink")
	else:
		match CloudSync.state:
			"off":
				lines.append("Sincroniza cartas, barajas y resultados entre PC y Android con tu Google Drive. El juego solo puede ver los archivos que crea él mismo." if spanish
						else "Sync cards, decks and results between PC and Android through your Google Drive. The game can only see the files it creates.")
				_add("Conectar" if spanish else "Connect", "link")
			"linking":
				if CloudSync.uses_android_auth():
					lines.append("Elige una cuenta de Google y permite el acceso a Drive." if spanish
							else "Choose a Google account and grant Drive access.")
				elif CloudSync.browser_mode:
					lines.append("Se abrió tu navegador con la página de Google: elige tu cuenta y permite el acceso. Esta ventana se actualizará sola." if spanish
							else "Your browser opened Google's page: choose your account and allow access. This window updates by itself.")
					if CloudSync.verification_url != "":
						_add("Abrir de nuevo" if spanish else "Open again", "open")
				elif CloudSync.user_code == "":
					lines.append("Conectando con Google…" if spanish else "Contacting Google…")
				else:
					if _copied_code != CloudSync.user_code:
						_copied_code = CloudSync.user_code
						DisplayServer.clipboard_set(CloudSync.user_code)
					lines.append_array(["1. Abre %s" % CloudSync.verification_url, "2. Escribe este código (ya copiado):",
						"        %s" % CloudSync.user_code, "3. Elige tu cuenta, permite el acceso y vuelve al juego. La sincronización comenzará automáticamente."] if spanish
						else ["1. Open %s" % CloudSync.verification_url, "2. Enter this code (already copied):",
						"        %s" % CloudSync.user_code, "3. Choose your account, allow access, and return to the game. Sync will start automatically."])
					_add("Abrir página" if spanish else "Open page", "open")
				_add("Cancelar" if spanish else "Cancel", "cancel")
			"conflict":
				if CloudSync.conflict.get("recovery", false):
					lines.append("No se pudo cargar la partida local original. La copia de este dispositivo puede tener menos progreso. Elige qué partida conservar antes de sincronizar." if spanish
							else "The original local save could not be loaded. This device may have less progress. Choose which save to keep before syncing.")
				else:
					lines.append("Esta partida y la de Drive cambiaron por separado. ¿Cuál conservar? La descartada sigue disponible: aquí como respaldo .bak y en Drive en su historial de versiones." if spanish
							else "This save and the Drive save changed separately. Which one to keep? The other stays available: here as a .bak backup and in Drive's version history.")
				lines.append("")
				lines.append(_describe(CloudSync.conflict.local, "Este dispositivo" if spanish else "This device", spanish))
				lines.append(_describe(CloudSync.conflict.remote, "Drive", spanish))
				_add("Usar la de Drive" if spanish else "Use Drive save", "remote")
				_add("Usar la de este dispositivo" if spanish else "Use this device", "local")
			_:
				match CloudSync.state:
					"syncing":
						lines.append("Sincronizando…" if spanish else "Syncing…")
					"error":
						lines.append("Error: " + detail)
					_:
						if CloudSync.offline_for_session:
							lines.append("Jugando sin conexión durante esta sesión." if spanish else "Playing offline for this session.")
						else:
							lines.append(("Conectado. Última sincronización: %s" if spanish else "Connected. Last sync: %s")
									% (_date(CloudSync.last_sync) if CloudSync.last_sync > 0 else ("nunca" if spanish else "never")))
						if CloudSync.detail != "":
							lines.append(detail)
				if CloudSync.can_play_offline():
					lines.append("Puedes jugar con la partida guardada en este dispositivo." if spanish
							else "You can play using the save on this device.")
					_add("Jugar sin conexión" if spanish else "Play offline", "offline")
				if CloudSync.state != "syncing":
					_add("Sincronizar ahora" if spanish else "Sync now", "sync")
					_add("Desconectar" if spanish else "Disconnect", "unlink")
		if CloudSync.state == "off" and CloudSync.detail != "":
			lines.append(detail)
	_message.text = "\n".join(lines)
	size = Vector2i(490, 0)
	reset_size()


func _add(text: String, action: String) -> void:
	_buttons.append(add_button(text, false, action))


func _action(action: StringName) -> void:
	match action:
		"link":
			CloudSync.link()
		"open":
			OS.shell_open(CloudSync.verification_url)
		"cancel":
			CloudSync.cancel_link()
		"sync":
			CloudSync.retry_entry_sync()
		"offline":
			CloudSync.play_offline()
			if CloudSync.offline_for_session:
				hide()
		"unlink":
			CloudSync.unlink()
		"local", "remote":
			CloudSync.resolve_conflict(action)


static func _describe(side: Dictionary, label: String, spanish: bool) -> String:
	return ("%s (%s, %s)\nCartas %d · Distintas %d · Victorias %d · Derrotas %d" if spanish
			else "%s (%s, %s)\nCards %d · Unique %d · Wins %d · Losses %d") % [label, side.device, _date(side.time),
			side.cards, side.distinct, side.wins, side.losses]


static func _date(unix: int) -> String:
	var local := unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(local, true).left(16)
