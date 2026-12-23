class_name Telemetry
extends Node
## Telemetry for the owner's test phone: uploads the save (so problems can be
## checked on the real game), game errors and a daily summary to
## https://servidor.invalid/telemetry/ (tools/server/setup_telemetry.sh).
## Anonymous: a random device id, nothing personal. Never blocks the game;
## without network it keeps the events and sends them later.
## Like the self-updates, turn it off (ENABLED = false) before a Play release.
##
## In the PUBLIC web build (kingdom.produccioneschafas.com) none of the above
## runs: only a few anonymous numbers go to the same site's /t through
## window.pcT (the page's /t.js; it respects Do Not Track / GPC, no cookies):
## "juego_listo" {ms}, "rendimiento" {fps, mem_mb} each minute and "trabado"
## {ms, escena, zona} when a frame takes over 2 s. No device id, no save.

signal save_sent(ok: bool)

const ENABLED := false
const BASE := "https://servidor.invalid/telemetry/"
const KEY := "66099f3382013c37cfe98dc7e6ce26f4"
const ID_FILE := "user://telemetry_id"
const QUEUE_FILE := "user://telemetry_queue.json"
## Real seconds between uploads of the autosave.
const SAVE_EVERY := 300.0
const FLUSH_EVERY := 60.0
const MAX_QUEUE := 400
## The same error is reported once per session (then only counted).
const MAX_ERRORS := 60

var device := ""
var build := 0
var active := false
var _queue: Array = []
var _logger: ErrorLogger
var _flush_t := 0.0
var _last_save := -1e9
## While you play, look every few minutes for a newer build and tell you to
## restart (updates are only loaded when the game opens).
signal update_ready(new_build: int)
const UPDATE_CHECK_EVERY := 600.0
const VERSION_URL := "https://servidor.invalid/updates/version.json"
var _update_http: HTTPRequest
var _update_t := 540.0
var _update_told := 0
var _events_http: HTTPRequest
var _save_http: HTTPRequest
var _sending := []
## Public web build: anonymous stats to /t (see the header).
const WEB_EVERY := 60.0
const WEB_STALL_MS := 2000.0
const WEB_MAX_STALLS := 10
var web := false
var _web_ready_sent := false
var _web_t0 := 0
var _web_frames := 0
var _web_stalls := 0
var _web_hidden := 0


## Catches engine and script errors (may be called from any thread: it only
## queues them; never print from here).
class ErrorLogger extends Logger:
	const MAX_ERRORS := 60
	var mutex := Mutex.new()
	var pending: Array = []
	var seen := {}

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var key := "%s:%d:%s" % [file, line, code]
		mutex.lock()
		if seen.has(key):
			seen[key] += 1
		elif seen.size() < MAX_ERRORS:
			seen[key] = 1
			var bt := ""
			for b in script_backtraces:
				if b != null and not b.is_empty():
					bt = b.format()
					break
			pending.append({"type": "error", "kind": error_type, "func": function, "file": file, "line": line,
				"msg": code.left(500), "why": rationale.left(500), "trace": bt.left(1500)})
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass

	func take() -> Array:
		mutex.lock()
		var out := pending
		pending = []
		mutex.unlock()
		return out


func _ready() -> void:
	# Off in the headless tests (unless a test asks for it).
	# Off in the public web build too: it is only for the owner's test phone.
	active = ENABLED and not OS.has_feature("web") \
			and (DisplayServer.get_name() != "headless" or OS.has_environment("KINGDOM_TELEMETRY_TEST"))
	if not active:
		web = ENABLED and OS.has_feature("web")
		if web:
			process_mode = Node.PROCESS_MODE_ALWAYS
			_web_t0 = Time.get_ticks_usec()
			# Counts tab hides: a frame that spans a hidden tab is not a stall.
			JavaScriptBridge.eval("window.__kdOculto=0;document.addEventListener('visibilitychange'," \
				+ "function(){window.__kdOculto++})", true)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	device = _device_id()
	var bf := FileAccess.get_file_as_string("res://build.json")
	var bd = JSON.parse_string(bf) if bf != "" else null
	build = int(bd.get("build", 0)) if typeof(bd) == TYPE_DICTIONARY else 0
	_load_queue()
	_logger = ErrorLogger.new()
	OS.add_logger(_logger)
	_events_http = HTTPRequest.new()
	_events_http.timeout = 20.0
	add_child(_events_http)
	_events_http.request_completed.connect(_on_events_done)
	_save_http = HTTPRequest.new()
	_save_http.timeout = 60.0
	add_child(_save_http)
	_save_http.request_completed.connect(_on_save_done)
	_update_http = HTTPRequest.new()
	_update_http.timeout = 15.0
	add_child(_update_http)
	_update_http.request_completed.connect(_on_version)
	event("start", {"model": OS.get_model_name(), "os": OS.get_name(), "os_version": OS.get_version(),
		"screen": str(DisplayServer.screen_get_size()), "locale": OS.get_locale()})


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)
	if active:
		_save_queue()


func _process(delta: float) -> void:
	if web:
		_web_process(delta)
		return
	if not active:
		return
	for e in _logger.take():
		_add(e)
	_update_t += delta
	if _update_t >= UPDATE_CHECK_EVERY:
		_update_t = 0.0
		if _update_http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			_update_http.request(VERSION_URL)
	_flush_t += delta
	if _flush_t >= FLUSH_EVERY:
		_flush_t = 0.0
		flush()


func _on_version(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var d = JSON.parse_string(body.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY:
		return
	var nb := int(d.get("build", 0))
	if nb > build and nb > _update_told:
		_update_told = nb
		update_ready.emit(nb)


func _web_process(delta: float) -> void:
	if not _web_ready_sent:
		# First frame of the main scene: the game can be played.
		_web_ready_sent = true
		_web_send("juego_listo", {"ms": Time.get_ticks_msec()})
		_web_t0 = Time.get_ticks_usec()
		_web_frames = 0
		return
	_web_frames += 1
	if delta * 1000.0 > WEB_STALL_MS:
		var hidden := int(JavaScriptBridge.eval("window.__kdOculto||0", true))
		if hidden != _web_hidden:
			_web_hidden = hidden
			_web_t0 = Time.get_ticks_usec()
			_web_frames = 0
			return
		if _web_stalls < WEB_MAX_STALLS:
			_web_stalls += 1
			_web_send("trabado", {"ms": roundi(delta * 1000.0), "escena": _web_scene(), "zona": _web_zone()})
	var secs := (Time.get_ticks_usec() - _web_t0) / 1000000.0
	if secs >= WEB_EVERY:
		var hidden2 := int(JavaScriptBridge.eval("window.__kdOculto||0", true))
		if hidden2 == _web_hidden:
			var d := {"fps": snappedf(_web_frames / secs, 0.1)}
			# Static memory is 0 in web release builds: then it is left out.
			var mem := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
			if mem > 0.0:
				d["mem_mb"] = snappedf(mem, 0.1)
			_web_send("rendimiento", d)
		_web_hidden = hidden2
		_web_t0 = Time.get_ticks_usec()
		_web_frames = 0


func _web_scene() -> String:
	var sc := get_tree().current_scene
	return String(sc.name).left(60) if sc != null else "?"


## Where you are: the world region and the day (no position, nothing personal).
func _web_zone() -> String:
	var m := get_parent()
	if m == null or m.get("world") == null or m.get("player") == null:
		return "?"
	var r: int = m.world.region_at(m.player.cell)
	return ("%s, día %d" % [WorldGen.region_name(r), int(m.get("_day"))]).left(60)


func _web_send(kind: String, data: Dictionary) -> void:
	JavaScriptBridge.eval("window.pcT&&pcT('%s',%s)" % [kind, JSON.stringify(data)], true)


## Queue an event (sent within a minute).
func event(type: String, data := {}) -> void:
	if not active:
		return
	var e := data.duplicate()
	e["type"] = type
	_add(e)


func _add(e: Dictionary) -> void:
	e["build"] = build
	e["t"] = Time.get_datetime_string_from_system(true)
	_queue.append(e)
	if _queue.size() > MAX_QUEUE:
		_queue = _queue.slice(_queue.size() - MAX_QUEUE)


func flush() -> void:
	if not active or _queue.is_empty() or _events_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_sending = _queue.duplicate()
	var lines := PackedStringArray()
	for e in _sending:
		lines.append(JSON.stringify(e))
	var err := _events_http.request(BASE + "events?dev=" + device, _headers("application/x-ndjson"),
		HTTPClient.METHOD_POST, "\n".join(lines))
	if err != OK:
		_sending = []


func _on_events_done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		_queue = _queue.slice(_sending.size())
	else:
		_save_queue()
	_sending = []


## Uploads the save on disk: on its own every few minutes, or now (force)
## when you ask from the menu.
func upload_save(force := false) -> void:
	if not active:
		if force:
			save_sent.emit(false)
		return
	var now := Time.get_ticks_msec() / 1000.0
	if not force and now - _last_save < SAVE_EVERY:
		return
	if _save_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	var bytes := FileAccess.get_file_as_bytes(SaveGame.path)
	if bytes.is_empty():
		if force:
			save_sent.emit(false)
		return
	_last_save = now
	var err := _save_http.request_raw(BASE + "save?dev=%s&build=%d" % [device, build],
		_headers("application/octet-stream"), HTTPClient.METHOD_POST, bytes)
	if err != OK:
		_last_save = -1e9
		save_sent.emit(false)


func _on_save_done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200
	if not ok:
		_last_save = -1e9
	save_sent.emit(ok)


func _headers(content: String) -> PackedStringArray:
	return PackedStringArray(["X-Kingdom-Key: " + KEY, "Content-Type: " + content])


func _device_id() -> String:
	var id := FileAccess.get_file_as_string(ID_FILE).strip_edges()
	if id.length() >= 16:
		return id
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	id = ""
	for i in 32:
		id += "0123456789abcdef"[rng.randi_range(0, 15)]
	var f := FileAccess.open(ID_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(id)
	return id


func _save_queue() -> void:
	var f := FileAccess.open(QUEUE_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_queue))


func _load_queue() -> void:
	var s := FileAccess.get_file_as_string(QUEUE_FILE)
	var q = JSON.parse_string(s) if s != "" else null
	if typeof(q) == TYPE_ARRAY:
		_queue = q
	DirAccess.remove_absolute(QUEUE_FILE)
