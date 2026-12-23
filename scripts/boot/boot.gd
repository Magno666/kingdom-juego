extends Control
## Launcher: checks the server for a newer game build, downloads it as a
## .pck, verifies its SHA-256, loads it over the built-in files and starts
## the game. Works offline with the last downloaded build.
##
## FOR TESTING ONLY. Google Play forbids apps that download code outside the
## store: set UPDATES_ENABLED = false (or drop this scene) before a Play release.
##
## This script must not reference game classes (class_name scripts): they
## have to be loaded *after* the update pack so the new versions are used.
## The build number lives in res://build.json (exported via include_filter);
## once a pack is loaded, that file reports the running build.

const UPDATES_ENABLED := false
## Bump when the launcher itself changes (needs a new APK install).
const LAUNCHER_VERSION := 1
const UPDATES_BASE := "https://servidor.invalid/updates/"
const CHECK_TIMEOUT := 6.0
const DOWNLOAD_TIMEOUT := 120.0
const DIR := "user://update"
const STATE := "user://update/current.json"
const GAME_SCENE := "res://scenes/main.tscn"
const BUILD_FILE := "res://build.json"

var _label: Label
var _http: HTTPRequest
var _remote := {}
var _base := UPDATES_BASE


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 22)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_label)
	_http = HTTPRequest.new()
	add_child(_http)
	DirAccess.make_dir_recursive_absolute(DIR)
	# Local testing: KINGDOM_UPDATES_URL=http://127.0.0.1:8765/ forces the
	# updater on (normally it is skipped when running from the editor).
	var override := OS.get_environment("KINGDOM_UPDATES_URL")
	if override != "":
		_base = override
	# The public web build never self-updates: the server hosting it is the update.
	if UPDATES_ENABLED and not OS.has_feature("web") and (override != "" or not OS.has_feature("editor")):
		_check()
	else:
		_start()


func _check() -> void:
	_label.text = "KINGDOM\n\nBuscando actualizaciones..."
	_http.timeout = CHECK_TIMEOUT
	_http.request_completed.connect(_on_version, CONNECT_ONE_SHOT)
	if _http.request(_base + "version.json") != OK:
		_start()


func _on_version(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_start("Sin conexión: usando la última versión descargada.")
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY or not data.has("build") or not data.has("pck") or not data.has("sha256"):
		_start()
		return
	_remote = data
	if int(data.get("min_launcher", 1)) > LAUNCHER_VERSION:
		_start("Hay un APK nuevo del lanzador: instálalo para seguir recibiendo cambios.")
		return
	if int(data["build"]) <= _current_build():
		_start()
		return
	var name: String = data["pck"]
	if name.contains("/") or name.contains(".."):
		_start()
		return
	_label.text = "KINGDOM\n\nDescargando versión %d..." % int(data["build"])
	_http.timeout = DOWNLOAD_TIMEOUT
	_http.download_file = DIR + "/download.tmp"
	_http.request_completed.connect(_on_download, CONNECT_ONE_SHOT)
	if _http.request(_base + name) != OK:
		_start()


func _on_download(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var tmp := DIR + "/download.tmp"
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(tmp)
		_start("No se pudo descargar la actualización.")
		return
	if FileAccess.get_sha256(tmp) != String(_remote["sha256"]).to_lower():
		DirAccess.remove_absolute(tmp)
		_start("La actualización llegó dañada; se intentará de nuevo la próxima vez.")
		return
	var old := _state()
	var dest := DIR + "/build-%d.pck" % int(_remote["build"])
	DirAccess.rename_absolute(tmp, dest)
	_save_state({"build": int(_remote["build"]), "pck": dest})
	if old.has("pck") and old["pck"] != dest:
		DirAccess.remove_absolute(old["pck"])
	_start()


func _start(note: String = "") -> void:
	var st := _state()
	if st.has("pck") and int(st.get("build", 0)) > _embedded_build() and FileAccess.file_exists(st["pck"]):
		if ProjectSettings.load_resource_pack(st["pck"], true):
			print("KINGDOM: running update build %d" % int(st["build"]))
		else:
			note = "No se pudo cargar la actualización; usando la versión instalada."
	if note != "":
		_label.text = "KINGDOM\n\n" + note
		await get_tree().create_timer(1.5).timeout
	_label.text = "KINGDOM\n\nCreando el mundo..."
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file.call_deferred(GAME_SCENE)


func _current_build() -> int:
	return maxi(_embedded_build(), int(_state().get("build", 0)))


## Build number baked into the installed APK (res://build.json).
static func embedded_build() -> int:
	if not FileAccess.file_exists(BUILD_FILE):
		return 0
	var d = JSON.parse_string(FileAccess.get_file_as_string(BUILD_FILE))
	return int(d.get("build", 0)) if typeof(d) == TYPE_DICTIONARY else 0


func _embedded_build() -> int:
	return embedded_build()


func _state() -> Dictionary:
	if not FileAccess.file_exists(STATE):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(STATE))
	return d if typeof(d) == TYPE_DICTIONARY else {}


func _save_state(d: Dictionary) -> void:
	var f := FileAccess.open(STATE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
