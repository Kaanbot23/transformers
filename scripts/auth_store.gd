class_name AuthStore
extends RefCounted

const ACCOUNTS_PATH := "user://accounts.cfg"


static func _hash_password(password: String, salt: String) -> String:
	return (salt + ":" + password).sha256_text()


static func register(username: String, password: String) -> Dictionary:
	var uname := username.strip_edges()
	if uname.length() < 2 or uname.length() > 20:
		return {"ok": false, "msg": "Kullanıcı adı 2-20 karakter olmalı."}
	if password.length() < 3:
		return {"ok": false, "msg": "Şifre en az 3 karakter olmalı."}

	var cfg := ConfigFile.new()
	cfg.load(ACCOUNTS_PATH)
	var key := uname.to_lower()
	if cfg.has_section(key):
		return {"ok": false, "msg": "Bu kullanıcı adı zaten kayıtlı."}

	var salt := str(Time.get_unix_time_from_system()) + "_" + str(randi())
	var pw_hash := _hash_password(password, salt)
	cfg.set_value(key, "display_name", uname)
	cfg.set_value(key, "salt", salt)
	cfg.set_value(key, "password_hash", pw_hash)
	cfg.set_value(key, "high_score", 0)
	cfg.set_value(key, "created_at", Time.get_datetime_string_from_system())
	var err := cfg.save(ACCOUNTS_PATH)
	if err != OK:
		return {"ok": false, "msg": "Hesap dosyası kaydedilemedi."}
	return {"ok": true, "msg": "Hesap oluşturuldu!", "display_name": uname}


static func login(username: String, password: String) -> Dictionary:
	var uname := username.strip_edges()
	if uname.is_empty() or password.is_empty():
		return {"ok": false, "msg": "Kullanıcı adı ve şifre girin."}

	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_PATH) != OK:
		return {"ok": false, "msg": "Henüz kayıtlı hesap yok. Önce Kayıt Ol'a basın."}

	var key := uname.to_lower()
	if not cfg.has_section(key):
		return {"ok": false, "msg": "Hesap bulunamadı. Önce Kayıt Ol'a basın."}

	var salt := str(cfg.get_value(key, "salt", ""))
	var saved_hash := str(cfg.get_value(key, "password_hash", ""))
	if _hash_password(password, salt) != saved_hash:
		return {"ok": false, "msg": "Şifre hatalı!"}

	var display_name := str(cfg.get_value(key, "display_name", uname))
	return {"ok": true, "msg": "Giriş başarılı!", "display_name": display_name}


static func get_high_score(username: String) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_PATH) != OK:
		return 0
	var key := username.strip_edges().to_lower()
	if not cfg.has_section(key):
		return 0
	return int(cfg.get_value(key, "high_score", 0))


static func update_high_score(username: String, score: int) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_PATH) != OK:
		return
	var key := username.strip_edges().to_lower()
	if not cfg.has_section(key):
		return
	var prev := int(cfg.get_value(key, "high_score", 0))
	if score > prev:
		cfg.set_value(key, "high_score", score)
		cfg.save(ACCOUNTS_PATH)
