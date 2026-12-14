extends "res://scenes/deck_editor/deck_warning_dialog.gd"
## El aviso conserva el fondo, el botón y la entrada de cada juego.

const MESSAGES := {
	"s": "No se pudo guardar la partida.\nComprueba el espacio libre y los permisos de escritura.\nPulsa OK para reintentar.",
	"e": "Could not save your game.\nCheck free space and write permissions.\nPress OK to retry.",
	"g": "Speichern fehlgeschlagen.\nPrüfe den freien Speicherplatz und die Schreibrechte.\nMit OK erneut versuchen.",
	"f": "Échec de la sauvegarde.\nVérifiez l’espace disponible et les droits d’écriture.\nAppuyez sur OK pour réessayer.",
	"i": "Salvataggio non riuscito.\nControlla lo spazio libero e i permessi di scrittura.\nPremi OK per riprovare.",
	"j": "セーブできませんでした。\n空き容量と書き込み権限を\n確認してください。\nOKで再試行します。",
}


func _init(variant: String) -> void:
	var dir := "%s/deck_c/" % variant
	var layout := Assets.layout(dir + "warning.txt")
	var message: String = MESSAGES.get(Assets.lang, MESSAGES.e)
	super(Assets.texture(dir + layout.resource(0)), Vector2(-1, -1), message.split("\n"), variant)
	var button := Assets.layout(dir + "dlg_text_ok.txt")
	add_button("retry", Vector2(button.position(0)), Assets.texture(dir + button.resource(0)),
			Assets.texture(dir + button.resource(1)))
