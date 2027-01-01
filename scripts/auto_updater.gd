class_name AutoUpdater
extends Node

signal update_status(message: String, color: Color)
signal update_available(version_tag: String, download_url: String, release_url: String, notes: String)
signal download_progress(ratio: float)

const APP_VERSION := "1.2.0"
const GITHUB_REPO := "Kaanbot23/transformers"
const LATEST_RELEASE_API := "https://api.github.com/repos/%s/releases/latest" % GITHUB_REPO

var latest_version := ""
var download_url := ""
var release_url := ""
var _http_check: HTTPRequest
var _http_dl: HTTPRequest
var _is_downloading := false
var _dl_path := ""


func _ready() -> void:
	_http_check = HTTPRequest.new()
	_http_check.timeout = 12.0
	_http_check.use_threads = true
	add_child(_http_check)
	_http_check.request_completed.connect(_on_check_completed)

	_http_dl = HTTPRequest.new()
	_http_dl.timeout = 180.0
	_http_dl.use_threads = true
	_http_dl.max_redirects = 10
	add_child(_http_dl)
	_http_dl.request_completed.connect(_on_download_completed)


func _process(_delta: float) -> void:
	if _is_downloading and _http_dl != null:
		var total := _http_dl.get_body_size()
		var got := _http_dl.get_downloaded_bytes()
		if total > 0:
			var ratio := clampf(float(got) / float(total), 0.0, 1.0)
			download_progress.emit(ratio)
			update_status.emit("İndiriliyor (%s): %%%d" % [latest_version, int(ratio * 100.0)], Color("#3cf2ff"))


func check_for_updates() -> void:
	var headers := [
		"User-Agent: BumblebeeOptimusCoop/" + APP_VERSION,
		"Accept: application/vnd.github+json"
	]
	update_status.emit("Güncellemeler kontrol ediliyor... (v%s)" % APP_VERSION, Color("#94a3b8"))
	var err := _http_check.request(LATEST_RELEASE_API, headers)
	if err != OK:
		update_status.emit("Sürüm: v%s (Güncelleme kontrolü başlatılamadı)" % APP_VERSION, Color("#94a3b8"))


func _on_check_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		update_status.emit("Sürüm: v%s • Çevrimdışı (kontrol atlandı)" % APP_VERSION, Color("#94a3b8"))
		return
	if response_code == 404:
		update_status.emit("Sürüm: v%s • Güncel (Henüz Release yok)" % APP_VERSION, Color("#94a3b8"))
		return
	if response_code != 200:
		update_status.emit("Sürüm: v%s • Kontrol hatası (HTTP %d)" % [APP_VERSION, response_code], Color("#94a3b8"))
		return

	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK:
		return
	var data = json.data
	if not (data is Dictionary):
		return

	var tag := str(data.get("tag_name", "")).strip_edges()
	var clean_tag := tag.trim_prefix("v").trim_prefix("V")
	release_url = str(data.get("html_url", "https://github.com/%s/releases" % GITHUB_REPO))
	var notes := str(data.get("body", ""))

	download_url = ""
	var assets = data.get("assets", [])
	if assets is Array:
		for a in assets:
			if a is Dictionary:
				var aname := str(a.get("name", "")).to_lower()
				if aname.ends_with(".exe"):
					download_url = str(a.get("browser_download_url", ""))
					break

	if _is_newer_version(clean_tag, APP_VERSION):
		latest_version = tag
		update_status.emit("Yeni sürüm bulundu: %s (Mevcut: v%s)" % [tag, APP_VERSION], Color("#4ade80"))
		update_available.emit(tag, download_url, release_url, notes)
	else:
		update_status.emit("Sürüm: v%s • En güncel sürümde!" % APP_VERSION, Color("#4ade80"))


func start_download_and_apply() -> void:
	if _is_downloading:
		return
	if download_url.is_empty():
		if not release_url.is_empty():
			OS.shell_open(release_url)
		update_status.emit("EXE bulunamadı, GitHub sürüm sayfası açıldı.", Color("#fde047"))
		return

	if OS.has_feature("editor"):
		OS.shell_open(release_url)
		update_status.emit("Editör modundasınız; sürüm sayfası tarayıcıda açıldı.", Color("#fde047"))
		return

	_dl_path = ProjectSettings.globalize_path("user://update_new.exe")
	if FileAccess.file_exists(_dl_path):
		DirAccess.remove_absolute(_dl_path)

	_http_dl.download_file = _dl_path
	_is_downloading = true
	update_status.emit("Güncelleme indiriliyor (%s)..." % latest_version, Color("#3cf2ff"))
	var headers := ["User-Agent: BumblebeeOptimusCoop/" + APP_VERSION]
	var err := _http_dl.request(download_url, headers)
	if err != OK:
		_is_downloading = false
		update_status.emit("İndirme başlatılamadı (Hata %d)." % err, Color("#f87171"))


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_is_downloading = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		update_status.emit("İndirme başarısız (HTTP %d)." % response_code, Color("#f87171"))
		return

	# Validate downloaded EXE is complete and non-empty (> 1 MB)
	if not FileAccess.file_exists(_dl_path):
		update_status.emit("İndirilen dosya bulunamadı.", Color("#f87171"))
		return
	var f := FileAccess.open(_dl_path, FileAccess.READ)
	var file_size := f.get_length() if f != null else 0
	if f != null:
		f.close()
	if file_size < 1000000:
		DirAccess.remove_absolute(_dl_path)
		update_status.emit("İndirilen dosya geçersiz veya eksik.", Color("#f87171"))
		return

	download_progress.emit(1.0)
	update_status.emit("Güncelleme indirildi! Uygulama yeniden başlatılıyor...", Color("#4ade80"))
	_apply_windows_update_and_restart()


func _apply_windows_update_and_restart() -> void:
	var exe_path := OS.get_executable_path().replace("/", "\\")
	var src_path := _dl_path.replace("/", "\\")
	var bat_path := ProjectSettings.globalize_path("user://apply_update.bat")

	# Retry loop ensures copy succeeds even if game or antivirus briefly locks the EXE
	var bat_content := "@echo off\r\n"
	bat_content += "set /a tries=0\r\n"
	bat_content += ":retry\r\n"
	bat_content += "set /a tries+=1\r\n"
	bat_content += "ping 127.0.0.1 -n 2 >nul\r\n"
	bat_content += "copy /Y \"%s\" \"%s\" >nul 2>&1\r\n" % [src_path, exe_path]
	bat_content += "if errorlevel 1 (\r\n"
	bat_content += "  if %tries% LSS 15 goto retry\r\n"
	bat_content += "  echo Guncelleme uygulanamadi. Lutfen manuel yeniden baslatin.\r\n"
	bat_content += "  pause\r\n"
	bat_content += "  exit /b 1\r\n"
	bat_content += ")\r\n"
	bat_content += "del /F /Q \"%s\" >nul 2>&1\r\n" % src_path
	bat_content += "start \"\" \"%s\"\r\n" % exe_path
	bat_content += "del \"%~f0\" >nul 2>&1\r\n"

	var f := FileAccess.open(bat_path, FileAccess.WRITE)
	if f == null:
		update_status.emit("Güncelleme betiği oluşturulamadı.", Color("#f87171"))
		return
	f.store_string(bat_content)
	f.close()

	OS.create_process("cmd.exe", ["/c", bat_path.replace("/", "\\")])
	get_tree().quit()


func _is_newer_version(remote: String, local: String) -> bool:
	var r_parts := remote.split(".")
	var l_parts := local.split(".")
	var max_len := maxi(r_parts.size(), l_parts.size())
	for i in range(max_len):
		var rv := int(r_parts[i]) if i < r_parts.size() else 0
		var lv := int(l_parts[i]) if i < l_parts.size() else 0
		if rv > lv:
			return true
		if rv < lv:
			return false
	return false
