extends Node
## Sincroniza saves/system.json entre PC y Android a traves de Google Drive.
## Vinculacion por navegador en escritorio (PKCE y respuesta a un puerto local 127.0.0.1).
## Android usa Google Play Services. El codigo de dispositivo se conserva para sesiones antiguas
## y como respaldo en escritorio cuando falta su cliente OAuth.
## Permiso drive.file (solo ve lo que crea el juego) y la
## API REST v3 sin SDK. A diferencia de SmartTube no sobrescribe a ciegas: compara los MD5
## local y remoto con los del ultimo acuerdo y, si cambiaron ambos, pregunta al jugador.

signal changed
signal save_replaced
## El duelo en curso o una repetición cambiaron en disco por una descarga o un borrado de Drive.
signal files_replaced

const SCOPE := "https://www.googleapis.com/auth/drive.file"
const DEVICE_GRANT := "urn:ietf:params:oauth:grant-type:device_code"
const FOLDER_NAME := "Power of Chaos Remake"
const FOLDER_MIME := "application/vnd.google-apps.folder"
const FILE_FIELDS := "id,md5Checksum,modifiedTime,appProperties"
const ENTRY_TIMEOUT := "Se agotó el tiempo de sincronización. / Sync timed out."
const SAVE_CHANGED := "La partida cambió. Vuelve a sincronizar antes de elegir. / The save changed. Sync again before choosing."
const UNVERIFIED_SAVE := "No se pudo verificar la partida de Drive. / Could not verify the Drive save."
const PENDING := "Hay cambios en Drive; se aplicarán en la próxima sincronización del selector. / Drive changes will apply the next time the game selector syncs."
const Store = preload("res://core/save_store.gd")
const CHECKPOINT_KEY := "duel-in-progress.bin"
const BINARY_MIME := "application/octet-stream"

## off, linking, idle, syncing, conflict, error
var state := "off"
var detail := ""
var user_code := ""
var verification_url := ""
var last_sync := 0
## {"local": resumen, "remote": resumen} mientras state == "conflict".
var conflict := {}
var upload_delay := 5.0

var _oauth := "https://oauth2.googleapis.com"
var _api := "https://www.googleapis.com"
var _client_id := ""
var _client_secret := ""
## Cliente "App de escritorio" (vinculacion por navegador).
var _desktop_id := ""
var _desktop_secret := ""
## Cliente con el que se emitio el refresh token guardado: "tv" (dispositivo) o "desktop".
## Cada token se renueva con su cliente, asi que quien ya estaba vinculado no repite nada.
var _token_client := "tv"
var browser_mode := false
var _refresh_token := ""
var _android_account := "" # ID de permiso de Drive, liga los tokens nuevos a la misma cuenta.
var _android_auth: Object
var _android_request := 0
var _access_token := ""
var _access_expiry := 0.0
var _sync := {}
var _remote := {}
var _remote_body := PackedByteArray()
var _busy := false
var _unlinking := false
var _queued := false
var _queued_download := false
var _entry_sync_complete := false
var _entry_sync_started := false
var _entry_deadline := 0
var _entry_timeout_ms := 12000
var offline_for_session := false
var _notice := ""
var _link_serial := 0
var _upload_timer := Timer.new()


func _ready() -> void:
	if OS.has_feature("android") and Engine.has_singleton("DriveAuthorization"):
		_android_auth = Engine.get_singleton("DriveAuthorization")
	_client_id = str(ProjectSettings.get_setting("cloud_sync/client_id", ""))
	_client_secret = str(ProjectSettings.get_setting("cloud_sync/client_secret", ""))
	_desktop_id = str(ProjectSettings.get_setting("cloud_sync/desktop_client_id", ""))
	_desktop_secret = str(ProjectSettings.get_setting("cloud_sync/desktop_client_secret", ""))
	# Cliente propio sin recompilar: PoC Data/cloud.cfg con [client] id/secret y desktop_id/desktop_secret.
	var config := ConfigFile.new()
	if config.load(Paths.storage_dir.path_join("cloud.cfg")) == OK:
		_client_id = str(config.get_value("client", "id", _client_id))
		_client_secret = str(config.get_value("client", "secret", _client_secret))
		_desktop_id = str(config.get_value("client", "desktop_id", _desktop_id))
		_desktop_secret = str(config.get_value("client", "desktop_secret", _desktop_secret))
	_upload_timer.one_shot = true
	_upload_timer.timeout.connect(sync_now.bind(false))
	add_child(_upload_timer)
	SaveData.saved.connect(_on_saved)
	reload()


## Relee token y estado del ultimo acuerdo (tambien tras cambiar Paths en pruebas).
func reload() -> void:
	_sync = {}
	_reset_entry_sync()
	var config := ConfigFile.new()
	if config.load(_state_path()) == OK:
		for key in ["folder_id", "file_id", "local_md5", "remote_md5"]:
			_sync[key] = str(config.get_value("sync", key, ""))
		var files: Variant = config.get_value("sync", "files", {})
		_sync["files"] = files if files is Dictionary else {}
		last_sync = int(config.get_value("sync", "last_sync", 0))
	_refresh_token = ""
	_android_account = ""
	_access_token = ""
	_token_client = "tv"
	var file := FileAccess.open_encrypted_with_pass(_token_path(), FileAccess.READ, _token_key())
	if file != null:
		_refresh_token = file.get_as_text().strip_edges()
		if _refresh_token.begins_with("desktop:"):
			_token_client = "desktop"
			_refresh_token = _refresh_token.trim_prefix("desktop:")
		elif _refresh_token.begins_with("android:"):
			_token_client = "android"
			_android_account = _refresh_token.trim_prefix("android:")
			_refresh_token = ""
	_set_state("idle" if linked() else "off")


## Los secretos no estan en las fuentes publicas: GitHub Actions los anade al compilar
## (GOOGLE_OAUTH_CLIENT_SECRET y GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET). En local, PoC Data/cloud.cfg.
func available() -> bool:
	if Paths.storage_error:
		return false
	if _token_client == "android" or (not linked() and uses_android_auth()):
		return is_instance_valid(_android_auth)
	if linked():
		var credentials := _token_credentials()
		return credentials[0] != "" and credentials[1] != ""
	return _use_browser_link() or (_client_id != "" and _client_secret != "")


func _use_browser_link() -> bool:
	return not Paths.android_platform() and _desktop_id != "" and _desktop_secret != ""


func uses_android_auth() -> bool:
	return OS.has_feature("android") or is_instance_valid(_android_auth)


## [id, secreto] del cliente que emitio el token guardado.
func _token_credentials() -> Array:
	return [_desktop_id, _desktop_secret] if _token_client == "desktop" else [_client_id, _client_secret]


func linked() -> bool:
	return _refresh_token != "" or _android_account != ""


func blocks_game_entry() -> bool:
	return state in ["linking", "conflict"] or (linked() and not offline_for_session and not _entry_sync_complete)


func start_launcher_sync() -> void:
	if linked() and not _entry_sync_started and not offline_for_session:
		retry_entry_sync()


func retry_entry_sync() -> void:
	offline_for_session = false
	if linked() and not available():
		_entry_sync_started = true
		_set_state("error", "Google Drive no está disponible. / Google Drive is unavailable.")
		return
	sync_now(true)


func can_play_offline() -> bool:
	return linked() and _entry_sync_started and not _entry_sync_complete and not offline_for_session \
		and not _busy and state == "error" and Store.valid(SaveData.data) and SaveData.persistence_error == ""


func play_offline() -> void:
	if can_play_offline():
		offline_for_session = true
		_upload_timer.stop()
		_set_state("idle")


func _reset_entry_sync() -> void:
	_entry_sync_complete = false
	_entry_sync_started = false
	_entry_deadline = 0
	offline_for_session = false


func can_sync() -> bool:
	return not offline_for_session and not _unlinking and linked() and available() and state not in ["linking", "conflict"]


func _on_saved() -> void:
	if not can_sync():
		return
	var local_md5 := FileAccess.get_md5(SaveData.path()) if FileAccess.file_exists(SaveData.path()) else ""
	var synced_md5 := str(_sync.get("local_md5", ""))
	if local_md5 != "" and local_md5 == synced_md5:
		_upload_timer.stop()
		return
	_upload_timer.start(upload_delay)


## El mazo se guardó, pero la nueva etapa del match aún necesita un reintento.
func defer_upload() -> void:
	_upload_timer.stop()


# --- vinculacion ---------------------------------------------------------------------------

func link() -> void:
	if linked() or not available() or state == "linking":
		return
	_link_serial += 1
	var serial := _link_serial
	user_code = ""
	verification_url = ""
	browser_mode = _use_browser_link()
	_set_state("linking")
	if uses_android_auth():
		await _link_android(serial)
		return
	if browser_mode:
		await _link_browser(serial)
		return
	var response := await _post_form(_oauth + "/device/code", {"client_id": _client_id, "scope": SCOPE})
	if serial != _link_serial:
		return
	var data := _json(response)
	if response.code != 200 or not data.has("device_code"):
		_set_state("off", _error_text(response, data))
		return
	user_code = str(data.get("user_code", ""))
	verification_url = str(data.get("verification_url", data.get("verification_uri", "https://www.google.com/device")))
	changed.emit()
	var interval := float(data.get("interval", 5))
	var deadline := Time.get_unix_time_from_system() + float(data.get("expires_in", 1800))
	while Time.get_unix_time_from_system() < deadline:
		await get_tree().create_timer(interval).timeout
		if serial != _link_serial:
			return
		response = await _post_form(_oauth + "/token", {"client_id": _client_id, "client_secret": _client_secret,
				"device_code": data.device_code, "grant_type": DEVICE_GRANT})
		if serial != _link_serial:
			return
		var token := _json(response)
		match str(token.get("error", "")):
			"authorization_pending":
				continue
			"slow_down":
				interval += 5.0
				continue
			"":
				if response.code == 200 and token.has("refresh_token"):
					_accept_token(token)
					if not _store_token(str(token.refresh_token), "tv"):
						_set_state("off", "No se pudo guardar la sesión. / Could not store the session.")
						return
					_sync = {}
					user_code = ""
					verification_url = ""
					_set_state("idle")
					sync_now(true)
					return
		_set_state("off", _error_text(response, token))
		return
	if serial == _link_serial:
		_set_state("off", "El código caducó. / The code expired.")


func _link_android(serial: int) -> void:
	var rejected := ""
	var result := {}
	var lookup := {}
	for attempt in 2:
		result = await _authorize_android(true, rejected)
		if serial != _link_serial:
			return
		if result.token == "":
			_set_state("off", "" if result.error == "cancelled" else _android_error(result.error))
			return
		lookup = await _drive_account(result.token)
		if serial != _link_serial:
			return
		if lookup.code != 401 or attempt == 1:
			break
		rejected = result.token
	var account: String = lookup.account
	if account.is_empty():
		var reason := str(lookup.error)
		_set_state("off", "No se pudo comprobar la cuenta en Drive. / Could not verify the account in Drive."
				if reason.is_empty() else reason)
		return
	if not _store_token(account, "android"):
		_set_state("off", "No se pudo guardar la vinculación de Drive. / Could not save the Drive connection.")
		return
	_accept_token({"access_token": result.token})
	_sync = {}
	_set_state("idle")
	sync_now(true)


func _authorize_android(interactive: bool, rejected_token := "") -> Dictionary:
	if not is_instance_valid(_android_auth):
		return {"token": "", "error": "unavailable"}
	_android_request += 1
	var request := _android_request
	var serial := _link_serial
	var result := {}
	var receive := func(id: int, token: String, error: String) -> void:
		if id == request:
			result.merge({"token": token, "error": error})
	var signal_result := Signal(_android_auth, &"authorization_result")
	signal_result.connect(receive)
	_android_auth.authorize(request, interactive, rejected_token)
	var deadline := Time.get_ticks_msec() + (125000 if interactive else 35000)
	if not interactive and _entry_deadline > 0:
		deadline = mini(deadline, _entry_deadline)
	while result.is_empty() and serial == _link_serial and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(0.1).timeout
	signal_result.disconnect(receive)
	if result.is_empty():
		_android_auth.cancelAuthorization(request)
	return result if not result.is_empty() else {"token": "", "error": "timeout"}


func _drive_account(token: String) -> Dictionary:
	var about := await _request(HTTPClient.METHOD_GET, _api + "/drive/v3/about?fields=user(permissionId)",
			["Authorization: Bearer " + token], PackedByteArray())
	var data := _json(about)
	if about.code != 200:
		return {"account": "", "code": int(about.get("code", 0)), "error": _error_text(about, data)}
	return {"account": str(data.get("user", {}).get("permissionId", "")), "code": 200, "error": ""}


func _android_error(error: String) -> String:
	if error == "consent_required":
		return "Drive requiere autorización. Desconecta y vuelve a conectar. / Drive requires authorization. Disconnect and reconnect."
	if error == "timeout":
		return "Google Play no respondió a tiempo. / Google Play did not respond in time."
	return "Google Play no pudo autorizar Drive (%s). / Google Play could not authorize Drive." % error


## Navegador del sistema con la pagina de Google; la respuesta llega a 127.0.0.1:<puerto>.
func _link_browser(serial: int) -> void:
	var server := TCPServer.new()
	if server.listen(0, "127.0.0.1") != OK:
		_set_state("off", "No se pudo abrir el puerto local. / Could not open the local port.")
		return
	var redirect := "http://127.0.0.1:%d" % server.get_local_port()
	var verifier := _random_text(64)
	var expected_state := _random_text(24)
	var params := {"client_id": _desktop_id, "redirect_uri": redirect, "response_type": "code", "scope": SCOPE,
			"code_challenge": pkce_challenge(verifier), "code_challenge_method": "S256", "state": expected_state,
			"access_type": "offline", "prompt": "consent"}
	var query := PackedStringArray()
	for key in params:
		query.append("%s=%s" % [key, str(params[key]).uri_encode()])
	verification_url = "https://accounts.google.com/o/oauth2/v2/auth?" + "&".join(query)
	changed.emit()
	OS.shell_open(verification_url)
	var answer := {}
	var deadline := Time.get_unix_time_from_system() + 600.0
	while answer.is_empty() and Time.get_unix_time_from_system() < deadline:
		await get_tree().create_timer(0.1).timeout
		if serial != _link_serial:
			server.stop()
			return
		if server.is_connection_available():
			answer = await _read_redirect(server.take_connection())
			# Peticiones sin respuesta de OAuth (p. ej. /favicon.ico): seguir esperando.
			if not answer.has("code") and not answer.has("error"):
				answer = {}
	server.stop()
	if serial != _link_serial:
		return
	if answer.is_empty():
		_set_state("off", "Se agotó el tiempo. / Timed out.")
		return
	if str(answer.get("state", "")) != expected_state or not answer.has("code"):
		_set_state("off", "Google no dio acceso (%s). / Google did not grant access." % answer.get("error", "?"))
		return
	var response := await _post_form(_oauth + "/token", {"client_id": _desktop_id, "client_secret": _desktop_secret,
			"code": answer.code, "code_verifier": verifier, "redirect_uri": redirect, "grant_type": "authorization_code"})
	if serial != _link_serial:
		return
	var token := _json(response)
	if response.code != 200 or not token.has("refresh_token"):
		_set_state("off", _error_text(response, token))
		return
	_accept_token(token)
	if not _store_token(str(token.refresh_token), "desktop"):
		_set_state("off", "No se pudo guardar la sesión. / Could not store the session.")
		return
	_sync = {}
	verification_url = ""
	_set_state("idle")
	sync_now(true)


## Lee la peticion GET del navegador, contesta con una pagina breve y devuelve su query.
func _read_redirect(peer: StreamPeerTCP) -> Dictionary:
	var request := PackedByteArray()
	var until := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < until and request.get_string_from_utf8().find("\r\n\r\n") < 0:
		peer.poll()
		var pending := peer.get_available_bytes()
		if pending > 0:
			var chunk: Array = peer.get_data(pending)
			if chunk[0] == OK: request.append_array(chunk[1])
		else:
			await get_tree().process_frame
	var result := parse_redirect(request.get_string_from_utf8().get_slice("\r\n", 0))
	var ok := result.has("code")
	var page := ("<!doctype html><meta charset=utf-8><title>Power of Chaos Remake</title>" +
		"<body style=\"font-family:sans-serif;background:#140d12;color:#f5e6b3;text-align:center;padding-top:15vh\">" +
		("<h2>Cuenta de Google conectada</h2><p>Ya puedes volver al juego.</p><p>Google account connected. You can return to the game.</p>" if ok
		else "<h2>No se conectó</h2><p>Vuelve al juego e inténtalo de nuevo.</p><p>Not connected. Return to the game and try again.</p>"))
	var body := page.to_utf8_buffer()
	var head := "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()
	peer.put_data(head.to_utf8_buffer() + body)
	peer.poll()
	peer.disconnect_from_host()
	return result


## "GET /?state=..&code=.. HTTP/1.1" -> {"state": ..., "code": ...}
static func parse_redirect(request_line: String) -> Dictionary:
	var parts := request_line.split(" ")
	if parts.size() < 2 or parts[0] != "GET" or parts[1].find("?") < 0:
		return {}
	var result := {}
	for pair in parts[1].get_slice("?", 1).split("&", false):
		result[pair.get_slice("=", 0).uri_decode()] = pair.get_slice("=", 1).uri_decode() if pair.find("=") >= 0 else ""
	return result


## RFC 7636: BASE64URL(SHA256(verificador)) sin relleno.
static func pkce_challenge(verifier: String) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(verifier.to_ascii_buffer())
	return Marshalls.raw_to_base64(digest.finish()).replace("+", "-").replace("/", "_").replace("=", "")


static func _random_text(length: int) -> String:
	const ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
	var bytes := Crypto.new().generate_random_bytes(length)
	var out := ""
	for b in bytes:
		out += ALPHABET[b % ALPHABET.length()]
	return out


func cancel_link() -> void:
	if state == "linking":
		_link_serial += 1
		user_code = ""
		_set_state("off")


func unlink() -> void:
	if _unlinking or _busy:
		return
	_unlinking = true
	_link_serial += 1
	_upload_timer.stop()
	if _token_client == "android" and linked():
		_set_state("syncing")
		if await _ensure_token():
			_post_form(_oauth + "/revoke", {"token": _access_token})
			if is_instance_valid(_android_auth) and _android_auth.has_method(&"clearToken"):
				_android_auth.clearToken(_access_token)
	if _refresh_token != "":
		_post_form(_oauth + "/revoke", {"token": _refresh_token}) # sin esperar: basta con olvidarlo aqui
	_forget_session()
	_unlinking = false
	_set_state("off")


func _forget_session() -> void:
	_refresh_token = ""
	_android_account = ""
	_token_client = "tv"
	_access_token = ""
	_sync = {}
	_reset_entry_sync()
	conflict = {}
	DirAccess.remove_absolute(_token_path())
	DirAccess.remove_absolute(_state_path())


# --- sincronizacion ------------------------------------------------------------------------

## allow_download: solo desde el selector de juegos, donde reemplazar la partida es seguro.
## Tras un guardado en mitad del juego solo se sube; lo remoto espera al selector.
func sync_now(allow_download := true) -> void:
	if not can_sync():
		return
	if allow_download:
		_entry_sync_complete = false
		_entry_sync_started = true
	if _busy:
		_queued = true
		_queued_download = _queued_download or allow_download
		return
	_busy = true
	_entry_deadline = Time.get_ticks_msec() + _entry_timeout_ms if allow_download else 0
	_upload_timer.stop()
	_notice = ""
	_set_state("syncing")
	var error := await _sync_once(allow_download)
	if error != "" and _entry_deadline > 0 and Time.get_ticks_msec() >= _entry_deadline:
		error = ENTRY_TIMEOUT
	_entry_deadline = 0
	_finish_sync(error, allow_download)


func _finish_sync(error: String, entry_checked: bool) -> void:
	_busy = false
	var rerun := _queued
	var download := _queued_download
	_queued = false
	_queued_download = false
	if not linked():
		return # la sesion se revoco durante la sincronizacion
	if state != "syncing":
		return # el conflicto se resuelve en el selector
	if entry_checked and error == "" and not download:
		_entry_sync_complete = true
	if rerun and (error == "" or not entry_checked):
		sync_now(download or (entry_checked and not _entry_sync_complete))
	else:
		_set_state("error" if error != "" else "idle", error if error != "" else _notice)


func _sync_once(allow_download: bool) -> String:
	if SaveData.data.is_empty() or SaveData.persistence_error != "":
		return ("No se pudo cargar la partida local. / Could not load the local save."
				if allow_download else "")
	if SaveData.write_pending:
		# No tomar el archivo anterior en disco como el progreso de esta sesión.
		if not allow_download or not SaveData.save():
			return "No se pudo guardar la partida local. / Could not write the local save."
		_upload_timer.stop() # esta misma sincronización ya se encarga del guardado
	if not await _ensure_token():
		return detail
	var lookup := await _find_remote()
	if lookup.has("error"):
		return lookup.error
	_remote = lookup.get("file", {})
	var error := await _sync_save(allow_download)
	# Tampoco propagar bajas del duelo o de repeticiones si el perfil aún
	# necesita una descarga o una decisión desde el selector.
	if error != "" or state == "conflict" or _notice == PENDING:
		return error
	return await _sync_files(allow_download)


func _sync_save(allow_download: bool) -> String:
	var local_md5 := FileAccess.get_md5(SaveData.path()) if FileAccess.file_exists(SaveData.path()) else ""
	var remote_md5 := str(_remote.get("md5Checksum", ""))
	if not _remote.is_empty() and (remote_md5.length() != 32 or not remote_md5.is_valid_hex_number(false)):
		return UNVERIFIED_SAVE
	var recovering := FileAccess.file_exists(SaveData.recovery_path())
	var action := decide(local_md5, remote_md5, _sync.get("local_md5", ""), _sync.get("remote_md5", ""))
	if recovering and remote_md5 != "":
		# El MD5 de un respaldo antiguo también parece un cambio local.
		action = "none" if local_md5 == remote_md5 else "conflict"
	match action:
		"none":
			_record(local_md5, remote_md5)
			return ""
		"upload":
			return await _upload()
		"download", "conflict":
			if not allow_download:
				_notice = PENDING
				return ""
			var body := await _download()
			if body.has("error"):
				return body.error
			if FileAccess.get_md5(SaveData.path()) != local_md5:
				return SAVE_CHANGED
			if action == "download":
				return _apply_remote(body.data, remote_md5)
			var parsed: Variant = Store.parse_save(body.data.get_string_from_utf8())
			if not Store.valid(parsed):
				return _invalid_remote(parsed)
			_remote_body = body.data
			conflict = {
				"local_md5": local_md5,
				"recovery": recovering,
				"local": summary(SaveData.data, device_name(), FileAccess.get_modified_time(SaveData.path())),
				"remote": summary(parsed, str(_remote.get("appProperties", {}).get("device", "?")),
						int(Time.get_unix_time_from_datetime_string(str(_remote.get("modifiedTime", "")).left(19)))),
			}
			_set_state("conflict")
	return ""


## Decision pura a partir de los MD5 actuales y los del ultimo acuerdo. Se guardan ambos
## porque la partida descargada se reescribe con las preferencias locales del launcher y
## su MD5 local ya no coincide con el remoto.
static func decide(local_md5: String, remote_md5: String, last_local: String, last_remote: String) -> String:
	if remote_md5 == "":
		return "upload" if local_md5 != "" else "none"
	if local_md5 == "":
		return "download"
	var local_changed := local_md5 != last_local
	var remote_changed := remote_md5 != last_remote
	if local_changed and remote_changed:
		return "none" if local_md5 == remote_md5 else "conflict"
	if local_changed:
		return "upload"
	return "download" if remote_changed else "none"


## Duelo en curso y repeticiones: archivos sueltos junto a system.json. Igual que la partida,
## cada uno guarda los MD5 local/remoto del ultimo acuerdo, que distinguen una copia nueva de
## un borrado (el duelo termina o se descarta en un dispositivo y desaparece en el otro).
## Si cambiaron en ambos lados gana el mas reciente: no hay nada que mezclar.
static func decide_file(local_md5: String, remote_md5: String, last_local: String, last_remote: String) -> String:
	if local_md5 == "" and remote_md5 == "":
		return "forget"
	if remote_md5 == "":
		if last_remote != "" and local_md5 == last_local:
			return "delete_local"
		return "upload"
	if local_md5 == "":
		if last_local != "" and remote_md5 == last_remote:
			return "delete_remote"
		return "download"
	if local_md5 == remote_md5:
		return "none"
	var local_changed := local_md5 != last_local
	var remote_changed := remote_md5 != last_remote
	if local_changed and remote_changed:
		return "newest"
	if local_changed:
		return "upload"
	return "download" if remote_changed else "none"


## Clave de sincronizacion -> ruta local de los archivos sueltos presentes en este dispositivo.
static func local_files() -> Dictionary:
	var out := {CHECKPOINT_KEY: Paths.save_dir.path_join(CHECKPOINT_KEY)}
	for game_id in ["yugi", "kaiba", "joey"]:
		var dir := Paths.save_dir.path_join("replays").path_join(game_id)
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for file in DirAccess.get_files_at(dir):
			if file.get_extension().to_lower() == "ydr":
				out["replays/%s/%s" % [game_id, file]] = dir.path_join(file)
	return out


static func local_path(key: String) -> String:
	if key == CHECKPOINT_KEY:
		return Paths.save_dir.path_join(key)
	var parts := key.split("/")
	if parts.size() != 3 or parts[0] != "replays" or parts[1] not in ["yugi", "kaiba", "joey"] \
			or parts[2].get_extension().to_lower() != "ydr" or parts[2].get_file() != parts[2] \
			or parts[2].begins_with("."):
		return "" # clave ajena o mal formada: no escribir fuera de saves/replays
	return Paths.save_dir.path_join(key)


func _sync_files(allow_download: bool) -> String:
	var profile := SaveData.data
	var listing := await _remote_files()
	if listing.has("error"):
		return listing.error
	var remote: Dictionary = listing.files
	var records: Dictionary = _sync.get("files", {})
	var present := local_files()
	var keys := {}
	for key in present: keys[key] = true
	for key in remote: keys[key] = true
	for key in records: keys[key] = true
	var changed_here := false
	var error := ""
	for key: String in keys:
		if not is_same(profile, SaveData.data):
			return FILE_SYNC_CHANGED
		var path := local_path(key)
		if path == "":
			continue
		var record: Array = records.get(key, ["", "", ""])
		var meta: Dictionary = remote.get(key, {})
		var exists := FileAccess.file_exists(path)
		# Si Windows se cerró entre los dos cambios de nombre, la descarga
		# pendiente distingue esa interrupción de un descarte voluntario.
		var pending := path + ".download"
		if not exists and FileAccess.file_exists(pending) and FileAccess.file_exists(pending + ".previous"):
			if DirAccess.rename_absolute(pending + ".previous", path) != OK:
				error = "No se pudo restaurar %s. / Could not restore %s." % [key, key]
				break
			DirAccess.remove_absolute(pending)
			exists = true
			changed_here = true
		var local_md5 := FileAccess.get_md5(path) if exists else ""
		if (exists and local_md5 == "") or DirAccess.dir_exists_absolute(path):
			error = "No se pudo leer %s. / Could not read %s." % [key, key]
			break
		var remote_md5 := str(meta.get("md5Checksum", ""))
		var action := decide_file(local_md5, remote_md5, record[1], record[2])
		if action == "newest":
			var remote_time := int(Time.get_unix_time_from_datetime_string(str(meta.get("modifiedTime", "")).left(19)))
			action = "upload" if FileAccess.get_modified_time(path) >= remote_time else "download"
		if action in ["download", "delete_local"] and not allow_download:
			_notice = PENDING
			continue
		match action:
			"forget":
				records.erase(key)
			"none":
				records[key] = [str(meta.get("id", record[0])), local_md5, remote_md5]
			"upload":
				var uploaded := await _upload_file(key, path, str(meta.get("id", record[0])))
				if uploaded.has("error"):
					error = uploaded.error
					break
				records[key] = [uploaded.id, uploaded.local, uploaded.remote]
			"download":
				var body := await _api_request(HTTPClient.METHOD_GET, "%s/drive/v3/files/%s?alt=media" % [_api, meta.id])
				if body.code != 200:
					error = _error_text(body, _json(body))
					break
				# El jugador pudo importar otra partida o cambiar el archivo durante la petición.
				if not is_same(profile, SaveData.data):
					return FILE_SYNC_CHANGED
				if exists != FileAccess.file_exists(path) or (exists and local_md5 != FileAccess.get_md5(path)):
					error = FILE_SYNC_CHANGED
					break
				var err := _write_file(path, body.body, remote_md5)
				if err != OK:
					error = "No se pudo guardar %s (%s). / Could not save %s (%s)." % [key, error_string(err), key, error_string(err)]
					break
				records[key] = [str(meta.id), remote_md5, remote_md5]
				changed_here = true
			"delete_local":
				if DirAccess.remove_absolute(path) != OK:
					error = "No se pudo borrar %s. / Could not delete %s." % [key, key]
					break
				records.erase(key)
				changed_here = true
			"delete_remote":
				var trashed := await _api_request(HTTPClient.METHOD_PATCH, "%s/drive/v3/files/%s?fields=id" % [_api, meta.id],
						["Content-Type: application/json"], JSON.stringify({"trashed": true}).to_utf8_buffer())
				if trashed.code not in [200, 404]:
					error = _error_text(trashed, _json(trashed))
					break
				records.erase(key)
	# Si falla un archivo, conservar los acuerdos ya aplicados y refrescar Continuar.
	_sync["files"] = records
	_save_state()
	if changed_here:
		files_replaced.emit()
	return error


const FILE_SYNC_CHANGED := "Los datos locales cambiaron. Vuelve a sincronizar. / Local data changed. Sync again."
const INCOMPLETE_LIST := "La lista de archivos de Drive está incompleta. / The Drive file list is incomplete."


func _remote_files() -> Dictionary:
	if _sync.get("folder_id", "") == "":
		return {"error": INCOMPLETE_LIST}
	# Solo una lista completa permite inferir que el otro equipo borró un archivo.
	var fields := "nextPageToken,incompleteSearch,files(%s)" % FILE_FIELDS
	var url := "%s/drive/v3/files?q=%s&pageSize=1000&fields=%s&spaces=drive" % [_api,
			("'%s' in parents and trashed = false" % _sync.folder_id).uri_encode(), fields.uri_encode()]
	var out := {}
	var known := {}
	var records: Dictionary = _sync.get("files", {})
	for key in records:
		var record: Variant = records[key]
		if not record is Array or record.size() != 3:
			return {"error": INCOMPLETE_LIST}
		known[record[0]] = key
	var seen := {}
	var page := url
	var found_save := false
	while true:
		var response := await _api_request(HTTPClient.METHOD_GET, page)
		var data := _json(response)
		if response.code != 200:
			return {"error": _error_text(response, data)}
		if not data.get("files") is Array or data.get("incompleteSearch", false):
			return {"error": INCOMPLETE_LIST}
		for file: Variant in data.files:
			if not file is Dictionary or not file.get("id") is String or file.id == "" \
					or not file.get("appProperties", {}) is Dictionary:
				return {"error": INCOMPLETE_LIST}
			if file.id == _sync.get("file_id", ""):
				found_save = true
			var key := str(file.get("appProperties", {}).get("sync_key", ""))
			if known.has(file.id) and known[file.id] != key:
				return {"error": INCOMPLETE_LIST}
			if local_path(key) == "":
				continue
			if not file.get("md5Checksum") is String or file.md5Checksum.length() != 32 \
					or not file.md5Checksum.is_valid_hex_number(false):
				return {"error": INCOMPLETE_LIST}
			if not out.has(key):
				out[key] = file
		var token: Variant = data.get("nextPageToken", "")
		if not token is String or seen.has(token):
			return {"error": INCOMPLETE_LIST}
		if token == "":
			break
		seen[token] = true
		page = url + "&pageToken=" + token.uri_encode()
	# Una carpeta inaccesible también puede devolver 200 con cero resultados.
	if not found_save:
		return {"error": INCOMPLETE_LIST}
	return {"files": out}


func _upload_file(key: String, path: String, file_id: String) -> Dictionary:
	var content := FileAccess.get_file_as_bytes(path)
	if content.is_empty() or not _valid_file(path, key == CHECKPOINT_KEY):
		return {"error": "Archivo local dañado: %s. / Damaged local file: %s." % [key, key]}
	var local_md5 := _save_md5(content)
	var properties := {"sync_key": key, "device": device_name(), "platform": OS.get_name()}
	var response: Dictionary
	if file_id != "":
		response = await _multipart(HTTPClient.METHOD_PATCH, "/" + file_id, {"appProperties": properties}, content, BINARY_MIME)
		if response.code == 404:
			file_id = ""
	if file_id == "":
		var folder := await _ensure_folder()
		if folder != "":
			return {"error": folder}
		response = await _multipart(HTTPClient.METHOD_POST, "", {"name": key.replace("/", "-"), "parents": [_sync.folder_id],
				"mimeType": BINARY_MIME, "appProperties": properties}, content, BINARY_MIME)
	var meta := _json(response)
	if response.code != 200 or not meta.has("md5Checksum") or not meta.has("id"):
		return {"error": _error_text(response, meta)}
	if meta.md5Checksum != local_md5:
		return {"error": "Drive recibió datos distintos. / Drive received different data."}
	return {"id": str(meta.id), "local": local_md5, "remote": str(meta.md5Checksum)}


static func _valid_file(path: String, checkpoint: bool) -> bool:
	if checkpoint:
		return not preload("res://core/duel_checkpoint_store.gd").read_path(path).is_empty()
	return load("res://duel/core/ydr.gd").load_file(path) != null


## Comprobar en disco el contenido recibido antes de sustituir la copia local.
static func _write_file(path: String, content: PackedByteArray, expected_md5: String) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var temporary := path + ".download"
	var previous := temporary + ".previous"
	if FileAccess.file_exists(previous):
		err = DirAccess.remove_absolute(previous)
		if err != OK:
			return err
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(content)
	file.flush()
	err = file.get_error()
	file.close()
	if err == OK and (FileAccess.get_md5(temporary) != expected_md5 \
			or not _valid_file(temporary, path.get_file() == CHECKPOINT_KEY)):
		err = ERR_FILE_CORRUPT
	# En Windows DirAccess puede eliminar el destino antes de mover el temporal.
	# Apartarlo en la misma carpeta permite deshacer el cambio si falla el segundo paso.
	var keep := OS.has_feature("windows") and FileAccess.file_exists(path)
	if err == OK and keep:
		err = DirAccess.rename_absolute(path, previous)
	if err == OK:
		err = DirAccess.rename_absolute(temporary, path)
		if keep:
			if err == OK:
				DirAccess.remove_absolute(previous)
			elif not FileAccess.file_exists(path) and DirAccess.rename_absolute(previous, path) != OK:
				return err # Conservar ambos archivos para reintentar la recuperación.
	if err != OK:
		DirAccess.remove_absolute(temporary)
	return err


func _ensure_folder() -> String:
	if _sync.get("folder_id", "") != "":
		return ""
	var created := await _api_request(HTTPClient.METHOD_POST, _api + "/drive/v3/files?fields=id",
			["Content-Type: application/json"], JSON.stringify({"name": FOLDER_NAME, "mimeType": FOLDER_MIME}).to_utf8_buffer())
	var folder := _json(created)
	if created.code != 200 or not folder.has("id"):
		return _error_text(created, folder)
	_sync["folder_id"] = str(folder.id)
	return ""


## keep: "local" sube esta partida sobre Drive; "remote" aplica la de Drive aqui.
func resolve_conflict(keep: String) -> void:
	if state != "conflict" or _busy or keep not in ["local", "remote"]:
		return
	_busy = true
	_notice = ""
	_set_state("syncing")
	var error := ""
	if not await _ensure_token():
		error = detail
	else:
		# La ventana puede quedar abierta mientras otro dispositivo sigue jugando.
		var lookup := await _find_remote()
		var latest: Dictionary = lookup.get("file", {})
		if lookup.has("error"):
			error = lookup.error
		elif latest.get("id") != _remote.get("id") or latest.get("md5Checksum") != _remote.get("md5Checksum") \
				or FileAccess.get_md5(SaveData.path()) != conflict.local_md5:
			error = SAVE_CHANGED
		elif keep == "remote":
			error = _apply_remote(_remote_body, str(_remote.md5Checksum))
		else:
			error = await _upload()
	conflict = {}
	_remote_body = PackedByteArray()
	if error == "":
		error = await _sync_files(true)
	_finish_sync(error, true)


## Nombre visible en el aviso de conflicto del otro dispositivo.
static func device_name() -> String:
	if OS.has_feature("mobile"):
		return OS.get_model_name()
	var host := OS.get_environment("COMPUTERNAME")
	return host if host != "" else OS.get_name()


static func summary(save: Dictionary, device: String, time: int) -> Dictionary:
	var cards := 0
	for key in save.get("collection", {}):
		cards += int(save.collection[key])
	var stats: Dictionary = save.get("stats", {}).get("yugi", {})
	return {"device": device, "time": time, "cards": cards, "distinct": save.get("collection", {}).size(),
		"wins": int(stats.get("wins", 0)), "losses": int(stats.get("losses", 0))}


func _apply_remote(body: PackedByteArray, remote_md5: String) -> String:
	var parsed: Variant = Store.parse_save(body.get_string_from_utf8())
	if not Store.valid(parsed):
		return _invalid_remote(parsed)
	# Volumen, silencio y modo tactil son de cada dispositivo.
	if SaveData.data.has("launcher"):
		parsed["launcher"] = SaveData.data["launcher"]
	else:
		parsed.erase("launcher")
	var err := Store.write_save(SaveData.path(), parsed)
	if err != OK:
		return "No se pudo escribir la partida: %s" % error_string(err)
	SaveData.load_or_create()
	_upload_timer.stop() # la recarga puede guardar (migracion); no es un cambio propio
	if SaveData.persistence_error != "" or SaveData.write_pending:
		return "No se pudo recargar la partida local. / Could not reload the local save."
	_record(FileAccess.get_md5(SaveData.path()), remote_md5)
	save_replaced.emit()
	return ""


func _invalid_remote(parsed: Variant) -> String:
	if parsed is Dictionary and parsed.has("version") and not Store.supported_version(parsed["version"]):
		return "La partida de Drive es de una versión más nueva: actualiza el juego. / The Drive save is newer: update the game."
	return "La partida de Drive no es válida; no se aplicó. / The Drive save is invalid; it was not applied."


func _record(local_md5: String, remote_md5: String) -> void:
	_sync["local_md5"] = local_md5
	_sync["remote_md5"] = remote_md5
	last_sync = int(Time.get_unix_time_from_system())
	_save_state()
	if local_md5 != "" and remote_md5 != "" and FileAccess.file_exists(SaveData.recovery_path()) \
			and local_md5 == FileAccess.get_md5(SaveData.path()):
		DirAccess.remove_absolute(SaveData.recovery_path())


# --- Drive ---------------------------------------------------------------------------------

func _find_remote() -> Dictionary:
	if _sync.get("file_id", "") != "":
		var response := await _api_request(HTTPClient.METHOD_GET, "%s/drive/v3/files/%s?fields=%s,trashed" % [_api, _sync.file_id, FILE_FIELDS])
		var meta := _json(response)
		if response.code == 200 and not meta.get("trashed", false):
			if meta.get("id") != _sync.file_id:
				return {"error": UNVERIFIED_SAVE}
			return {"file": meta}
		if response.code not in [404, 200]:
			return {"error": _error_text(response, meta)}
		_sync.erase("file_id") # borrado o en la papelera: buscar de nuevo
	var folder := await _query("name = '%s' and mimeType = '%s' and trashed = false" % [FOLDER_NAME, FOLDER_MIME], "id")
	if folder.has("error"):
		return folder
	# Los identificadores y las bajas pertenecen a la carpeta del último
	# acuerdo. Una carpeta distinta o recién creada empieza sin historial.
	var folder_id: String = "" if folder.files.is_empty() else folder.files[0].id
	if folder_id == "" or folder_id != _sync.get("folder_id", ""):
		for key in ["files", "local_md5", "remote_md5"]:
			_sync.erase(key)
	if folder.files.is_empty():
		_sync.erase("folder_id")
		return {}
	_sync["folder_id"] = folder_id
	var found := await _query("name = '%s' and '%s' in parents and trashed = false" % [SaveData.FILE_NAME, _sync.folder_id], FILE_FIELDS)
	if found.has("error"):
		return found
	if found.files.is_empty():
		return {}
	_sync["file_id"] = str(found.files[0].id)
	_save_state()
	return {"file": found.files[0]}


func _query(q: String, fields: String) -> Dictionary:
	var requested := "nextPageToken,incompleteSearch,files(%s)" % fields
	var url := "%s/drive/v3/files?q=%s&orderBy=modifiedTime%%20desc&fields=%s&spaces=drive" % [_api, q.uri_encode(), requested.uri_encode()]
	var response := await _api_request(HTTPClient.METHOD_GET, url)
	var data := _json(response)
	if response.code != 200 or not data.get("files") is Array:
		return {"error": _error_text(response, data)}
	if data.get("incompleteSearch", false) or (data.files.is_empty() and data.get("nextPageToken", "") != ""):
		return {"error": INCOMPLETE_LIST}
	if not data.files.is_empty():
		var first: Variant = data.files[0]
		if not first is Dictionary or not first.get("id") is String or first.id.is_empty():
			return {"error": UNVERIFIED_SAVE}
	return {"files": data.files}


func _upload() -> String:
	var content := FileAccess.get_file_as_bytes(SaveData.path())
	if content.is_empty() or not Store.valid(Store.parse_save(content.get_string_from_utf8())):
		return "No se pudo leer la partida local. / Could not read the local save."
	var uploaded_md5 := _save_md5(content)
	var properties := {"device": device_name(), "platform": OS.get_name()}
	var response: Dictionary
	if _sync.get("file_id", "") != "":
		response = await _multipart(HTTPClient.METHOD_PATCH, "/" + str(_sync.file_id), {"appProperties": properties}, content)
	else:
		var folder := await _ensure_folder()
		if folder != "":
			return folder
		response = await _multipart(HTTPClient.METHOD_POST, "", {"name": SaveData.FILE_NAME, "parents": [_sync.folder_id],
				"mimeType": "application/json", "appProperties": properties}, content)
	var meta := _json(response)
	if response.code != 200 or not meta.has("id"):
		return _error_text(response, meta)
	if meta.get("md5Checksum") != uploaded_md5:
		return "Drive no confirmó la partida enviada. / Drive did not confirm the uploaded save."
	_sync["file_id"] = str(meta.id)
	_remote = meta
	# Otro guardado puede reemplazar el archivo mientras Drive recibe estos bytes.
	_record(uploaded_md5, str(meta.md5Checksum))
	return ""


func _multipart(method: int, suffix: String, metadata: Dictionary, content: PackedByteArray, mime := "application/json") -> Dictionary:
	var boundary := "poc-%d" % randi()
	return await _api_request(method, "%s/upload/drive/v3/files%s?uploadType=multipart&fields=%s" % [_api, suffix, FILE_FIELDS],
			["Content-Type: multipart/related; boundary=" + boundary], multipart_body(metadata, content, boundary, mime))


static func multipart_body(metadata: Dictionary, content: PackedByteArray, boundary: String, mime := "application/json") -> PackedByteArray:
	var body := ("--%s\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n%s\r\n--%s\r\nContent-Type: %s\r\n\r\n"
			% [boundary, JSON.stringify(metadata), boundary, mime]).to_utf8_buffer()
	body.append_array(content)
	body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
	return body


static func _save_md5(content: PackedByteArray) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_MD5)
	digest.update(content)
	return digest.finish().hex_encode()


func _download() -> Dictionary:
	var response := await _api_request(HTTPClient.METHOD_GET, "%s/drive/v3/files/%s?alt=media" % [_api, _remote.id])
	if response.code != 200:
		return {"error": _error_text(response, _json(response))}
	if _save_md5(response.body) != _remote.get("md5Checksum"):
		return {"error": SAVE_CHANGED}
	return {"data": response.body}


# --- OAuth y HTTP --------------------------------------------------------------------------

func _ensure_token(rejected_token := "") -> bool:
	if _access_token != "" and Time.get_unix_time_from_system() < _access_expiry - 60.0:
		return true
	if _token_client == "android":
		var serial := _link_serial
		var rejected := rejected_token
		var result := {}
		var lookup := {}
		var attempts := 1 if not rejected.is_empty() else 2
		for attempt in attempts:
			result = await _authorize_android(false, rejected)
			if serial != _link_serial:
				return false
			if result.token == "":
				detail = _android_error(result.error)
				return false
			lookup = await _drive_account(result.token)
			if serial != _link_serial:
				return false
			if lookup.code != 401 or attempt == attempts - 1:
				break
			rejected = result.token
		var account: String = lookup.account
		if account.is_empty() or account != _android_account:
			detail = (str(lookup.error) if account.is_empty() and not str(lookup.error).is_empty()
					else "No se pudo confirmar la cuenta vinculada. / Could not verify the linked account.")
			return false
		_accept_token({"access_token": result.token})
		return true
	var credentials := _token_credentials()
	var response := await _post_form(_oauth + "/token", {"client_id": credentials[0], "client_secret": credentials[1],
			"refresh_token": _refresh_token, "grant_type": "refresh_token"})
	var data := _json(response)
	if response.code == 200 and data.has("access_token"):
		_accept_token(data)
		return true
	if str(data.get("error", "")) == "invalid_grant":
		# Acceso retirado desde la cuenta de Google o sesion caducada: volver a vincular.
		_forget_session()
		_set_state("off", "Sesión de Google caducada; vuelve a conectar. / Google session expired; connect again.")
		return false
	detail = _error_text(response, data)
	return false


func _accept_token(data: Dictionary) -> void:
	_access_token = str(data.access_token)
	_access_expiry = Time.get_unix_time_from_system() + float(data.get("expires_in", 3600))


func _api_request(method: int, url: String, headers: Array = [], body := PackedByteArray()) -> Dictionary:
	for attempt in 2:
		var response := await _request(method, url, headers + ["Authorization: Bearer " + _access_token], body)
		if response.code != 401 or attempt == 1:
			return response
		var rejected_token := _access_token
		_access_token = "" # caducado antes de tiempo: renovar una vez
		if not await _ensure_token(rejected_token):
			return response
	return {}


func _post_form(url: String, fields: Dictionary) -> Dictionary:
	var parts := PackedStringArray()
	for key in fields:
		parts.append("%s=%s" % [key, str(fields[key]).uri_encode()])
	return await _request(HTTPClient.METHOD_POST, url, ["Content-Type: application/x-www-form-urlencoded"], "&".join(parts).to_utf8_buffer())


func _request(method: int, url: String, headers: Array, body: PackedByteArray) -> Dictionary:
	var result := {"code": 0, "body": PackedByteArray()}
	var timeout := 30.0
	if _entry_deadline > 0:
		timeout = minf(timeout, (_entry_deadline - Time.get_ticks_msec()) / 1000.0)
		if timeout <= 0.0:
			result["timed_out"] = true
			return result
	var http := HTTPRequest.new()
	http.timeout = timeout
	http.body_size_limit = 16 * 1024 * 1024
	add_child(http)
	if http.request_raw(url, PackedStringArray(headers), method, body) == OK:
		var done: Array = await http.request_completed
		if done[0] == HTTPRequest.RESULT_SUCCESS:
			result = {"code": done[1], "body": done[3]}
		elif done[0] == HTTPRequest.RESULT_TIMEOUT:
			result["timed_out"] = true
	http.queue_free()
	return result


func _json(response: Dictionary) -> Dictionary:
	var body: PackedByteArray = response.get("body", PackedByteArray())
	if body.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


func _error_text(response: Dictionary, data: Dictionary) -> String:
	if response.get("timed_out", false):
		return ENTRY_TIMEOUT
	if response.get("code", 0) == 0:
		return "Sin conexión con Google. / Cannot reach Google."
	var message: Variant = data.get("error_description", data.get("error", ""))
	if message is Dictionary:
		message = message.get("message", "")
	return "Google %d: %s" % [response.code, message]


# --- estado local --------------------------------------------------------------------------

func _set_state(value: String, message := "") -> void:
	state = value
	detail = message
	changed.emit()


func _state_path() -> String:
	return Paths.storage_dir.path_join("cloud_sync.cfg")


func _token_path() -> String:
	return Paths.storage_dir.path_join("cloud_token.dat")


## Ofuscacion local: el refresh token no queda en claro y no sirve copiado a otro equipo.
func _token_key() -> String:
	return "poc-remake-drive:" + OS.get_unique_id()


func _store_token(token: String, client := "tv") -> bool:
	var file := FileAccess.open_encrypted_with_pass(_token_path(), FileAccess.WRITE, _token_key())
	if file == null:
		return false
	# Android solo guarda la identidad de Drive. Los tokens antiguos llevan su prefijo original.
	file.store_string(token if client == "tv" else client + ":" + token)
	file.close()
	_refresh_token = "" if client == "android" else token
	_android_account = token if client == "android" else ""
	_token_client = client
	return true


func _save_state() -> void:
	var config := ConfigFile.new()
	for key in _sync:
		config.set_value("sync", key, _sync[key])
	config.set_value("sync", "last_sync", last_sync)
	config.save(_state_path())
