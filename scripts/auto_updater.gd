class_name AutoUpdater
extends Node

signal update_status(message: String, color: Color)
signal update_available(version_tag: String, download_url: String, release_url: String, notes: String)
signal download_progress(ratio: float)

const APP_VERSION := "1.4.0"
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
				if aname.ends_with(".exe") and not aname.contains("3d"):
					download_url = str(a.get("browser_download_url", ""))
					break

	if _is_newer_version(clean_tag, APP_VERSION):
		latest_version = tag
		update_status.emit("Yeni sürüm bulundu: %s (Mevcut: v%s)" % [tag, APP_VERSION], Color("#4ade80"))
		update_available.emit(tag, download_url, release_url, notes)
	else:
		update_status.emit("Sürüm: v%s • En güncel sürümde!" % APP_VERSION, Color("#4ade80"))


func _get_safe_temp_dir() -> String:
	var t := OS.get_environment("TEMP")
	if t.is_empty():
		t = OS.get_environment("TMP")
	if t.is_empty():
		t = ProjectSettings.globalize_path("user://")
	return t.replace("/", "\\").trim_suffix("\\")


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

	# Save to TEMP directory (avoids '&' in "Bumblebee & Optimus Co-op" user:// path!)
	_dl_path = _get_safe_temp_dir() + "\\transformers_update_new.exe"
	if FileAccess.file_exists(_dl_path):
		DirAccess.remove_absolute(_dl_path)

	_http_dl.download_file = _dl_path
	_is_downloading = true
	update_status.emit("Güncelleme indiriliyor (%s)..." % latest_version, Color("#3cf2ff"))
	var headers := [
		"User-Agent: BumblebeeOptimusCoop/" + APP_VERSION,
		"Accept: application/octet-stream"
	]
	var err := _http_dl.request(download_url, headers)
	if err != OK:
		_is_downloading = false
		update_status.emit("İndirme başlatılamadı (Hata %d)." % err, Color("#f87171"))


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_is_downloading = false
	if result != HTTPRequest.RESULT_SUCCESS or (response_code != 200 and response_code != 206):
		update_status.emit("İndirme başarısız (HTTP %d)." % response_code, Color("#f87171"))
		return

	# Validate downloaded EXE exists, is > 1 MB, and has valid Windows 'MZ' PE header
	if not FileAccess.file_exists(_dl_path):
		update_status.emit("İndirilen dosya bulunamadı.", Color("#f87171"))
		return
	var f := FileAccess.open(_dl_path, FileAccess.READ)
	if f == null:
		update_status.emit("İndirilen dosya okunamadı.", Color("#f87171"))
		return
	var file_size := f.get_length()
	var header_bytes := f.get_buffer(2)
	f.close()
	var valid_pe := header_bytes.size() == 2 and header_bytes[0] == 0x4D and header_bytes[1] == 0x5A
	if file_size < 1000000 or not valid_pe:
		DirAccess.remove_absolute(_dl_path)
		update_status.emit("İndirilen dosya geçersiz veya eksik.", Color("#f87171"))
		return

	download_progress.emit(1.0)
	update_status.emit("Güncelleme kuruluyor ve yeniden başlatılıyor...", Color("#4ade80"))
	_apply_windows_update_and_restart()


func _apply_windows_update_and_restart() -> void:
	var exe_path := OS.get_executable_path().replace("/", "\\")
	var src_path := _dl_path.replace("/", "\\")
	var ps1_path := _get_safe_temp_dir() + "\\transformers_apply_update.ps1"
	var cur_pid := OS.get_process_id()

	# PowerShell updater uses -LiteralPath so '&' and spaces in paths NEVER break installation!
	var ps1 := ""
	ps1 += "param([int]$OldPid, [string]$SrcPath, [string]$DstPath)\r\n"
	ps1 += "if ($OldPid -gt 0) {\r\n"
	ps1 += "  try { Wait-Process -Id $OldPid -Timeout 15 -ErrorAction SilentlyContinue } catch {}\r\n"
	ps1 += "}\r\n"
	ps1 += "Start-Sleep -Milliseconds 600\r\n"
	ps1 += "$ok = $false\r\n"
	ps1 += "for ($i = 0; $i -lt 25; $i++) {\r\n"
	ps1 += "  try {\r\n"
	ps1 += "    Copy-Item -LiteralPath $SrcPath -Destination $DstPath -Force -ErrorAction Stop\r\n"
	ps1 += "    $ok = $true\r\n"
	ps1 += "    break\r\n"
	ps1 += "  } catch {\r\n"
	ps1 += "    Start-Sleep -Milliseconds 400\r\n"
	ps1 += "  }\r\n"
	ps1 += "}\r\n"
	ps1 += "if ($ok) {\r\n"
	ps1 += "  Remove-Item -LiteralPath $SrcPath -Force -ErrorAction SilentlyContinue\r\n"
	ps1 += "  $workDir = Split-Path -Parent $DstPath\r\n"
	ps1 += "  Start-Process -FilePath $DstPath -WorkingDirectory $workDir\r\n"
	ps1 += "}\r\n"
	ps1 += "Remove-Item -LiteralPath $MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue\r\n"

	var f := FileAccess.open(ps1_path, FileAccess.WRITE)
	if f == null:
		update_status.emit("Güncelleme betiği oluşturulamadı.", Color("#f87171"))
		return
	f.store_string(ps1)
	f.close()

	var args := PackedStringArray([
		"-NoProfile",
		"-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden",
		"-File", ps1_path,
		"-OldPid", str(cur_pid),
		"-SrcPath", src_path,
		"-DstPath", exe_path,
	])
	var child_pid := OS.create_process("powershell.exe", args)
	if child_pid <= 0:
		update_status.emit("Güncelleyici başlatılamadı; yeni EXE: %s" % src_path, Color("#f87171"))
		return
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
